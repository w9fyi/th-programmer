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
    int i;
    memset(state, 0, sizeof(ambe_encoder_state));

    /* Initialize state to match what mbe_initMbeParms() seeds in the decoder
     * (mbelib.c lines 95-115). The encoder MUST start with the same predictor
     * state the decoder will be in on its first frame, otherwise our log2Ml
     * prediction (Sum43, BigGamma) diverges and the residual values we send
     * through quantization are meaningless to a real decoder.
     *
     * Verified values from mbelib's mbe_initMbeParms():
     *   prev_mp->w0     = 0.09378
     *   prev_mp->L      = 30
     *   prev_mp->gamma  = 0
     *   prev_mp->log2Ml[l] = 0  (for all l)
     *   prev_mp->Ml[l]     = 0  (for all l)
     *   prev_mp->Vl[l]     = 0  (for all l) */
    state->prev_w0 = 0.09378f;
    state->prev_L = 30;
    state->prev_gamma = 0.0f;
    state->frame_count = 0;
    for (i = 0; i <= 56; i++) {
        state->prev_Ml[i] = 0.0f;
    }
}

/* Internal: shared encode pipeline. If snap is non-NULL, fills it with
 * all intermediate values alongside producing the 9-byte output. */
static void
encode_frame_inner(ambe_encoder_state *state,
                   const int16_t pcm[160],
                   uint8_t ambe[9],
                   ambe_encoder_snapshot *snap)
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

    /* Optional diagnostic snapshot */
    if (snap != NULL) {
        snap->b0 = b0;
        snap->b1 = b1;
        snap->b2 = b2;
        snap->b3 = b3;
        snap->b4 = b4;
        snap->b5 = b5;
        snap->b6 = b6;
        snap->b7 = b7;
        snap->b8 = b8;
        snap->w0 = w0;
        snap->L = L;
        snap->f0 = f0;
        snap->gamma = cur_gamma;
        memset(snap->Ml, 0, sizeof(snap->Ml));
        memset(snap->log2Ml, 0, sizeof(snap->log2Ml));
        memset(snap->Vl, 0, sizeof(snap->Vl));
        for (i = 0; i <= 56; i++) {
            snap->Ml[i] = Ml[i];
            snap->log2Ml[i] = cur_log2Ml[i];
        }
        /* Reconstruct per-harmonic voicing from b1 + band assignment (same as decoder).
         * Decoder does: Vl[l] = AmbePlusVuv[b1][jl] where jl = (int)(l * 16.0 * f0). */
        for (i = 1; i <= L; i++) {
            int jl = (int)((float)i * 16.0f * f0);
            if (jl > 7) jl = 7;
            if (jl < 0) jl = 0;
            snap->Vl[i] = AmbePlusVuv[b1][jl];
        }
    }

    /* Update state for next frame */
    state->prev_w0 = w0;
    state->prev_L = L;
    state->prev_gamma = cur_gamma;
    for (i = 0; i <= 56; i++) {
        state->prev_Ml[i] = cur_log2Ml[i];
    }
    state->frame_count++;
}

void
ambe_encode_frame(ambe_encoder_state *state, const int16_t pcm[160], uint8_t ambe[9])
{
    encode_frame_inner(state, pcm, ambe, NULL);
}

void
ambe_encode_frame_with_snapshot(ambe_encoder_state *state,
                                const int16_t pcm[160],
                                uint8_t ambe[9],
                                ambe_encoder_snapshot *snap)
{
    encode_frame_inner(state, pcm, ambe, snap);
}
