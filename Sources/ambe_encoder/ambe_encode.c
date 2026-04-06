/*
 * AMBE 3600x2400 Encoder — Main orchestrator (D-STAR)
 *
 * First open-source D-STAR AMBE encoder.
 * Transforms 160 samples of 8kHz 16-bit PCM into 9 bytes (72 bits).
 *
 * D-STAR uses AMBE 3600x2400 ("AMBE+"), NOT 3600x2450 (DMR).
 * Key differences from 2450:
 *   - Pitch: formula-based f0, not AmbeW0table lookup
 *   - L from AmbePlusLtable[126] (b0 range 0..125)
 *   - Different codebook tables (AmbePlus* prefix)
 *   - Different bit widths: b1=4, b2=6, b5=4, b8=3(shifted)
 *   - Different ambe_d bit layout
 *
 * Pipeline:
 *   PCM[160] -> window -> pitch_est -> b0, w0, L, f0
 *                      -> spectral_amplitudes -> Ml[1..L]
 *                      -> vuv_classify -> b1
 *                      -> quantize_spectral -> b2..b8
 *                      -> bitpack_encode -> 9 bytes
 */

#include <string.h>
#include <math.h>
#include "ambe_encode.h"
#include "pitch_est.h"
#include "spectral.h"
#include "vuv_classify.h"
#include "quantize.h"
#include "bitpack.h"
#include "fft_util.h"
#include "ambe_tables_extern.h"

void
ambe_encoder_init(ambe_encoder_state *state)
{
    memset(state, 0, sizeof(ambe_encoder_state));
    /* Default pitch: mid-range b0=60 */
    float f0 = powf(2.0f, -4.311767578125f - 0.021336f * 60.5f);
    state->prev_w0 = f0 * 2.0f * (float)M_PI;
    state->prev_L = (int)AmbePlusLtable[60];
    state->prev_gamma = 0.0f;
    state->frame_count = 0;
    /* prev_Ml initialized to 0 by memset */
}

void
ambe_encode_frame(ambe_encoder_state *state, const int16_t pcm[160], uint8_t ambe[9])
{
    int i;
    float pcm_float[160];
    float pcm_windowed[160];
    float window[160];
    float Ml[57];
    float cur_log2Ml[57];
    float w0;
    int L;
    int b0, b1, b2, b3, b4, b5, b6, b7, b8;
    float cur_gamma;
    float f0;

    /* Convert int16 PCM to float */
    for (i = 0; i < 160; i++) {
        pcm_float[i] = (float)pcm[i];
    }

    /* Apply Hamming window */
    hamming_window(window, 160);
    for (i = 0; i < 160; i++) {
        pcm_windowed[i] = pcm_float[i] * window[i];
    }

    /* Stage 1: Pitch estimation -> b0, w0, L */
    b0 = pitch_estimate(pcm_windowed, 160, &w0, &L);

    /* Compute f0 (cycles per sample) for band assignment.
     * In 2400, f0 comes from the formula, not a table lookup. */
    f0 = powf(2.0f, -4.311767578125f - 0.021336f * ((float)b0 + 0.5f));

    /* Stage 2: Spectral analysis -> Ml[1..L] */
    memset(Ml, 0, sizeof(Ml));
    spectral_amplitudes(pcm_windowed, 160, w0, L, Ml);

    /* Stage 3: V/UV classification -> b1 */
    b1 = vuv_classify(pcm_windowed, 160, w0, L, f0);

    /* Stage 4: Quantization -> b2..b8 */
    memset(cur_log2Ml, 0, sizeof(cur_log2Ml));
    quantize_spectral(Ml, L,
                      state->prev_gamma, state->prev_Ml, state->prev_L,
                      &b2, &b3, &b4, &b5, &b6, &b7, &b8,
                      &cur_gamma, cur_log2Ml);

    /* Stage 5: Bit pack + FEC + interleave -> 9 bytes */
    bitpack_encode(b0, b1, b2, b3, b4, b5, b6, b7, b8, ambe);

    /* Update state for next frame */
    state->prev_w0 = w0;
    state->prev_L = L;
    state->prev_gamma = cur_gamma;
    for (i = 0; i <= 56; i++) {
        state->prev_Ml[i] = cur_log2Ml[i];
    }
    state->frame_count++;
}
