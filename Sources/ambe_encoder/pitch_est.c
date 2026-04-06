/*
 * Pitch estimation for AMBE 3600x2400 encoder (D-STAR)
 *
 * Uses autocorrelation with parabolic interpolation to estimate
 * fundamental frequency, then quantizes to nearest b0 index using
 * the D-STAR pitch formula (not AmbeW0table, which is DMR 2450).
 *
 * D-STAR 2400 pitch formula (from mbe_decodeAmbe2400Parms):
 *   f0 = pow(2, -4.311767578125 - 0.021336 * (b0 + 0.5))
 *   L  = AmbePlusLtable[b0]
 *   b0 range: 0..125 (126/127 = tone frames)
 *
 * Inverse: b0 = (-4.311767578125 - log2(f0)) / 0.021336 - 0.5
 */

#include <math.h>
#include <float.h>
#include "pitch_est.h"
#include "ambe_tables_extern.h"

/* Silence energy threshold — below this, emit low-energy frame */
#define SILENCE_THRESHOLD 50.0f

/* Lag search range: periods 20..148 samples
 * At 8kHz: period 20 = 400Hz, period 148 ~ 54Hz
 */
#define LAG_MIN 20
#define LAG_MAX 148

/* D-STAR pitch formula constants */
#define PITCH_CONST  (-4.311767578125f)
#define PITCH_SLOPE  0.021336f

/* Compute f0 from b0 using the D-STAR formula */
static float f0_from_b0(int b0)
{
    return powf(2.0f, PITCH_CONST - PITCH_SLOPE * ((float)b0 + 0.5f));
}

/* Compute b0 from f0 (inverse of the D-STAR formula) */
static int b0_from_f0(float f0)
{
    if (f0 < 1e-10f) return 125;
    float log2f0 = logf(f0) / logf(2.0f);
    float b0_float = (PITCH_CONST - log2f0) / PITCH_SLOPE - 0.5f;
    int b0 = (int)(b0_float + 0.5f);  /* round to nearest */
    if (b0 < 0) b0 = 0;
    if (b0 > 125) b0 = 125;
    return b0;
}

int
pitch_estimate(const float *pcm_windowed, int num_samples,
               float *w0, int *L)
{
    int i, lag;
    float energy = 0.0f;

    /* Compute frame energy to detect silence */
    for (i = 0; i < num_samples; i++) {
        energy += pcm_windowed[i] * pcm_windowed[i];
    }
    energy /= (float)num_samples;

    if (energy < SILENCE_THRESHOLD) {
        /* Very low energy — use a mid-range pitch with low L */
        int b0 = 60;  /* ~mid-range pitch */
        float f0 = f0_from_b0(b0);
        *w0 = f0 * 2.0f * (float)M_PI;
        *L = (int)AmbePlusLtable[b0];
        return b0;
    }

    /* Autocorrelation at lag 0 */
    float r0 = 0.0f;
    for (i = 0; i < num_samples; i++) {
        r0 += pcm_windowed[i] * pcm_windowed[i];
    }

    if (r0 < 1e-10f) {
        int b0 = 60;
        float f0 = f0_from_b0(b0);
        *w0 = f0 * 2.0f * (float)M_PI;
        *L = (int)AmbePlusLtable[b0];
        return b0;
    }

    /* Compute normalized autocorrelation for each lag */
    float best_corr = -1.0f;
    int best_lag = LAG_MIN;

    for (lag = LAG_MIN; lag <= LAG_MAX && lag < num_samples; lag++) {
        float sum = 0.0f;
        float energy_lag = 0.0f;
        for (i = 0; i < num_samples - lag; i++) {
            sum += pcm_windowed[i] * pcm_windowed[i + lag];
            energy_lag += pcm_windowed[i + lag] * pcm_windowed[i + lag];
        }
        float denom = sqrtf(r0 * energy_lag);
        float corr = (denom > 1e-10f) ? (sum / denom) : 0.0f;

        if (corr > best_corr) {
            best_corr = corr;
            best_lag = lag;
        }
    }

    /* Parabolic interpolation for sub-sample accuracy */
    float refined_lag = (float)best_lag;
    if (best_lag > LAG_MIN && best_lag < LAG_MAX && best_lag < num_samples - 1) {
        float rm1 = 0.0f, rp1 = 0.0f;
        for (i = 0; i < num_samples - best_lag - 1; i++) {
            rm1 += pcm_windowed[i] * pcm_windowed[i + best_lag - 1];
            rp1 += pcm_windowed[i] * pcm_windowed[i + best_lag + 1];
        }
        rm1 += pcm_windowed[num_samples - best_lag - 1] * pcm_windowed[num_samples - 2];

        float denom = rm1 - 2.0f * best_corr * sqrtf(r0) + rp1;
        if (fabsf(denom) > 1e-10f) {
            float delta = 0.5f * (rm1 - rp1) / denom;
            if (delta > -1.0f && delta < 1.0f) {
                refined_lag = (float)best_lag + delta;
            }
        }
    }

    /* Convert lag to f0 (cycles per sample) */
    float f0_est = 1.0f / refined_lag;

    /* Quantize to nearest b0 using the D-STAR formula */
    int b0 = b0_from_f0(f0_est);

    /* Look up L from AmbePlusLtable */
    float f0 = f0_from_b0(b0);
    *w0 = f0 * 2.0f * (float)M_PI;
    *L = (int)AmbePlusLtable[b0];

    return b0;
}
