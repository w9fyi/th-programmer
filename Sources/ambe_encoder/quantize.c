/*
 * Quantization for AMBE 3600x2400 encoder (D-STAR)
 *
 * Performs the inverse of the decoder's parameter reconstruction:
 * - Compute log2 spectral amplitudes
 * - Compute gain (gamma) with delta coding from previous frame
 * - Forward DCT to get PRBA coefficients
 * - Vector quantize PRBA and higher-order coefficients
 *
 * D-STAR 2400 differences from DMR 2450:
 * - b2: 6 bits (0..63) into AmbePlusDg[64]  (not 5 bits/AmbeDg[32])
 * - b5: 4 bits (0..15) into AmbePlusHOCb5[16]  (not 5 bits/32)
 * - b8: 3 bits → even indices 0..14 into AmbePlusHOCb8[16]  (not 3 bits/8)
 * - Uses AmbePlusLmprbl, AmbePlusPRBA24, AmbePlusPRBA58
 *
 * The decoder (mbe_decodeAmbe2400Parms) reconstructs amplitudes via:
 *   1. Inverse DCT of Cik -> Tl (residual)
 *   2. log2Ml[l] = Tl[l] + 0.65*(interp prev) - Sum43 + BigGamma
 *   3. BigGamma = gamma - 0.5*log2(L) - mean(Tl)
 *   4. gamma = deltaGamma + 0.5*prev_gamma
 */

#include <math.h>
#include <float.h>
#include <string.h>
#include "quantize.h"
#include "ambe_tables_extern.h"

/* log2(x) = log(x) / log(2) */
static float log2f_safe(float x)
{
    if (x < 1e-10f) x = 1e-10f;
    return logf(x) / logf(2.0f);
}

/*
 * Forward DCT (Type-II, same basis as decoder's inverse)
 * The decoder uses inverse DCT:
 *   Tl[j] = sum_{k=1}^{Ji} ak * Cik[k] * cos(pi*(k-1)*(j-0.5)/Ji)
 * where ak = 1 for k=1, 2 for k>1.
 *
 * The forward DCT to recover Cik from Tl:
 *   Cik[k] = (2/Ji) * sum_{j=1}^{Ji} Tl[j] * cos(pi*(k-1)*(j-0.5)/Ji)
 * with Cik[1] *= 0.5 (DC normalization).
 */
static void forward_dct(const float *Tl, int Ji, float *Cik)
{
    for (int k = 1; k <= Ji && k <= 6; k++) {
        float sum = 0.0f;
        for (int j = 1; j <= Ji; j++) {
            sum += Tl[j] * cosf((float)M_PI * (float)(k - 1) *
                                ((float)j - 0.5f) / (float)Ji);
        }
        Cik[k] = (2.0f / (float)Ji) * sum;
        if (k == 1) {
            Cik[k] *= 0.5f;  /* DC term normalization */
        }
    }
}

/*
 * Euclidean distance between two float vectors.
 */
static float vq_dist(const float *a, const float *b, int len)
{
    float sum = 0.0f;
    for (int i = 0; i < len; i++) {
        float d = a[i] - b[i];
        sum += d * d;
    }
    return sum;
}

void
quantize_spectral(const float *Ml, int L,
                  float prev_gamma, const float *prev_log2Ml, int prev_L,
                  int *b2, int *b3, int *b4,
                  int *b5, int *b6, int *b7, int *b8,
                  float *cur_gamma,
                  float *cur_log2Ml)
{
    int l, i, m;
    float log2Ml_local[57];
    float Tl[57];
    float Sum43, Sum42, BigGamma;
    float flokl[57], deltal[57];
    int intkl[57];

    /* Step 1: Compute log2 of spectral amplitudes */
    for (l = 1; l <= L; l++) {
        log2Ml_local[l] = log2f_safe(Ml[l]);
        cur_log2Ml[l] = log2Ml_local[l];
    }
    /* Copy endpoint for interpolation. Also propagate the last computed
     * harmonic forward for any l > L so prev_log2Ml on the next frame has
     * a consistent value at l=L+1..56 (matches decoder L-extension behavior). */
    cur_log2Ml[0] = cur_log2Ml[1];
    for (l = L + 1; l <= 56; l++) {
        cur_log2Ml[l] = cur_log2Ml[L];
    }

    /*
     * Step 2: Compute the prediction from previous frame (same as decoder)
     */

    /* Handle L change: extend previous frame if needed.
     * Mirror the decoder exactly (mbelib ambe3600x2400.c lines 549-558) —
     * no extra `prev_L > 0` guard, and the [0]=[1] propagation happens
     * regardless of L change. */
    float prev_log2Ml_ext[58];
    memset(prev_log2Ml_ext, 0, sizeof(prev_log2Ml_ext));
    for (l = 0; l <= 56; l++) {
        prev_log2Ml_ext[l] = prev_log2Ml[l];
    }
    if (L > prev_L) {
        for (l = prev_L + 1; l <= L; l++) {
            prev_log2Ml_ext[l] = prev_log2Ml_ext[prev_L];
        }
    }
    prev_log2Ml_ext[0] = prev_log2Ml_ext[1];

    /* Compute interpolation indices (eq. 40-41 from decoder) */
    int prev_L_safe = (prev_L > 0) ? prev_L : 1;
    for (l = 1; l <= L; l++) {
        flokl[l] = ((float)prev_L_safe / (float)L) * (float)l;
        intkl[l] = (int)flokl[l];
        if (intkl[l] < 0) intkl[l] = 0;
        if (intkl[l] > 56) intkl[l] = 56;
        deltal[l] = flokl[l] - (float)intkl[l];
    }

    /* Compute Sum43 (eq. 43) */
    Sum43 = 0.0f;
    for (l = 1; l <= L; l++) {
        int idx = intkl[l];
        int idx1 = idx + 1;
        if (idx1 > 56) idx1 = 56;
        Sum43 += ((1.0f - deltal[l]) * prev_log2Ml_ext[idx]) +
                 (deltal[l] * prev_log2Ml_ext[idx1]);
    }
    Sum43 = (0.65f / (float)L) * Sum43;

    /*
     * Step 3: Compute Tl (residual)
     * raw_residual[l] = log2Ml - c1 - c2 + Sum43 = Tl + BigGamma
     * mean(raw_residual) = gamma - 0.5*log2(L)
     * gamma = mean(raw_residual) + 0.5*log2(L)
     */

    float raw_residual[57];
    for (l = 1; l <= L; l++) {
        int idx = intkl[l];
        int idx1 = idx + 1;
        if (idx1 > 56) idx1 = 56;
        float c1 = 0.65f * (1.0f - deltal[l]) * prev_log2Ml_ext[idx];
        float c2 = 0.65f * deltal[l] * prev_log2Ml_ext[idx1];
        raw_residual[l] = log2Ml_local[l] - c1 - c2 + Sum43;
    }

    float mean_raw = 0.0f;
    for (l = 1; l <= L; l++) {
        mean_raw += raw_residual[l];
    }
    mean_raw /= (float)L;

    float gamma_cur = mean_raw + 0.5f * (logf((float)L) / logf(2.0f));
    *cur_gamma = gamma_cur;

    /* deltaGamma = gamma - 0.5*prev_gamma */
    float deltaGamma = gamma_cur - 0.5f * prev_gamma;

    /* Quantize deltaGamma -> b2
     * D-STAR 2400: AmbePlusDg[64], b2 is 6 bits (0..63)
     */
    {
        float best_dist_val = FLT_MAX;
        *b2 = 0;
        for (i = 0; i < 64; i++) {
            float d = fabsf(AmbePlusDg[i] - deltaGamma);
            if (d < best_dist_val) {
                best_dist_val = d;
                *b2 = i;
            }
        }
        /* Use quantized deltaGamma for consistency */
        deltaGamma = AmbePlusDg[*b2];
        gamma_cur = deltaGamma + 0.5f * prev_gamma;
        *cur_gamma = gamma_cur;
    }

    /* Recompute BigGamma and Tl with quantized gamma */
    BigGamma = gamma_cur - 0.5f * (logf((float)L) / logf(2.0f));

    for (l = 1; l <= L; l++) {
        Tl[l] = raw_residual[l] - BigGamma;
    }

    Sum42 = 0.0f;
    for (l = 1; l <= L; l++) {
        Sum42 += Tl[l];
    }
    Sum42 /= (float)L;
    BigGamma = gamma_cur - 0.5f * (logf((float)L) / logf(2.0f)) - Sum42;
    for (l = 1; l <= L; l++) {
        Tl[l] = raw_residual[l] - BigGamma;
    }

    /*
     * Step 4: Forward DCT on each block to get Cik coefficients.
     * Uses AmbePlusLmprbl[L] for block sizes.
     */
    int Ji[5];
    Ji[1] = AmbePlusLmprbl[L][0];
    Ji[2] = AmbePlusLmprbl[L][1];
    Ji[3] = AmbePlusLmprbl[L][2];
    Ji[4] = AmbePlusLmprbl[L][3];

    float Cik[5][18];
    memset(Cik, 0, sizeof(Cik));

    float Tl_block[5][18];
    memset(Tl_block, 0, sizeof(Tl_block));

    int idx_l = 1;
    for (i = 1; i <= 4; i++) {
        for (int j = 1; j <= Ji[i]; j++) {
            if (idx_l <= L) {
                Tl_block[i][j] = Tl[idx_l];
            }
            idx_l++;
        }
        forward_dct(Tl_block[i], Ji[i], Cik[i]);
    }

    /*
     * Step 5: Reconstruct PRBA vector Ri[1..8] from Cik[i][1..2]
     */
    float Ri[9];
    float sqrt2 = sqrtf(2.0f);
    Ri[1] = Cik[1][1] + Cik[1][2] * sqrt2;
    Ri[2] = Cik[1][1] - Cik[1][2] * sqrt2;
    Ri[3] = Cik[2][1] + Cik[2][2] * sqrt2;
    Ri[4] = Cik[2][1] - Cik[2][2] * sqrt2;
    Ri[5] = Cik[3][1] + Cik[3][2] * sqrt2;
    Ri[6] = Cik[3][1] - Cik[3][2] * sqrt2;
    Ri[7] = Cik[4][1] + Cik[4][2] * sqrt2;
    Ri[8] = Cik[4][1] - Cik[4][2] * sqrt2;

    /*
     * Step 6: Forward DCT from Ri to Gm, then VQ.
     */
    float Gm[9];
    Gm[1] = 0.0f;  /* Gm[1] is always 0 in the AMBE codec */
    for (m = 2; m <= 8; m++) {
        float sum = 0.0f;
        for (i = 1; i <= 8; i++) {
            sum += Ri[i] * cosf((float)M_PI * (float)(m - 1) *
                                ((float)i - 0.5f) / 8.0f);
        }
        Gm[m] = (2.0f / 8.0f) * sum;
    }

    /*
     * Step 7: VQ search for b3 (AmbePlusPRBA24), b4 (AmbePlusPRBA58)
     */
    /* b3: Gm[2..4] -> AmbePlusPRBA24[512][3] */
    {
        float target[3] = { Gm[2], Gm[3], Gm[4] };
        float best = FLT_MAX;
        *b3 = 0;
        for (i = 0; i < 512; i++) {
            float d = vq_dist(target, AmbePlusPRBA24[i], 3);
            if (d < best) {
                best = d;
                *b3 = i;
            }
        }
    }

    /* b4: Gm[5..8] -> AmbePlusPRBA58[128][4] */
    {
        float target[4] = { Gm[5], Gm[6], Gm[7], Gm[8] };
        float best = FLT_MAX;
        *b4 = 0;
        for (i = 0; i < 128; i++) {
            float d = vq_dist(target, AmbePlusPRBA58[i], 4);
            if (d < best) {
                best = d;
                *b4 = i;
            }
        }
    }

    /*
     * Step 8: VQ search for higher-order coefficients b5..b8
     * D-STAR 2400 table sizes:
     *   b5: AmbePlusHOCb5[16][4]  (4 bits, 0..15)
     *   b6: AmbePlusHOCb6[16][4]  (4 bits, 0..15)
     *   b7: AmbePlusHOCb7[16][4]  (4 bits, 0..15)
     *   b8: AmbePlusHOCb8[16][4]  (3 data bits → even indices 0,2,4,...,14)
     */

    /* b5: Cik[1][3..6] -> AmbePlusHOCb5[16][4] */
    {
        float target[4] = {0, 0, 0, 0};
        for (int k = 3; k <= Ji[1] && k <= 6; k++) {
            target[k - 3] = Cik[1][k];
        }
        float best = FLT_MAX;
        *b5 = 0;
        for (i = 0; i < 16; i++) {
            float d = vq_dist(target, AmbePlusHOCb5[i], 4);
            if (d < best) {
                best = d;
                *b5 = i;
            }
        }
    }

    /* b6: Cik[2][3..6] -> AmbePlusHOCb6[16][4] */
    {
        float target[4] = {0, 0, 0, 0};
        for (int k = 3; k <= Ji[2] && k <= 6; k++) {
            target[k - 3] = Cik[2][k];
        }
        float best = FLT_MAX;
        *b6 = 0;
        for (i = 0; i < 16; i++) {
            float d = vq_dist(target, AmbePlusHOCb6[i], 4);
            if (d < best) {
                best = d;
                *b6 = i;
            }
        }
    }

    /* b7: Cik[3][3..6] -> AmbePlusHOCb7[16][4] */
    {
        float target[4] = {0, 0, 0, 0};
        for (int k = 3; k <= Ji[3] && k <= 6; k++) {
            target[k - 3] = Cik[3][k];
        }
        float best = FLT_MAX;
        *b7 = 0;
        for (i = 0; i < 16; i++) {
            float d = vq_dist(target, AmbePlusHOCb7[i], 4);
            if (d < best) {
                best = d;
                *b7 = i;
            }
        }
    }

    /* b8: Cik[4][3..6] -> AmbePlusHOCb8[16][4]
     * Only even indices are usable (3 data bits → 8 values → indices 0,2,4,...,14).
     * The decoder reconstructs: b8 = d[35]*8 + d[36]*4 + d[37]*2 + 0 (LSB forced to 0).
     */
    {
        float target[4] = {0, 0, 0, 0};
        for (int k = 3; k <= Ji[4] && k <= 6; k++) {
            target[k - 3] = Cik[4][k];
        }
        float best = FLT_MAX;
        *b8 = 0;
        for (i = 0; i < 8; i++) {
            int idx = i * 2;  /* even indices only */
            float d = vq_dist(target, AmbePlusHOCb8[idx], 4);
            if (d < best) {
                best = d;
                *b8 = idx;  /* store the actual table index (even) */
            }
        }
    }
}
