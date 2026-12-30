/*
 * Bit extraction diagnostic for AMBE 3600x2400 (D-STAR).
 * See bit_extract.h for the rationale.
 */

#include <string.h>
#include "include/bit_extract.h"
#include "mbelib-neo/mbelib.h"

/*
 * dW and dX interleave tables (same as the decoder's deinterleave in
 * AMBECodec.swift / bitpack.c). dW[i] = row in ambe_fr, dX[i] = col.
 * LSB-first bit ordering — D-STAR convention.
 */
static const int dW[72] = {
    0, 0, 3, 2, 1, 1, 0, 0, 1, 1, 0, 0,
    3, 2, 1, 1, 3, 2, 1, 1, 0, 0, 3, 2,
    0, 0, 3, 2, 1, 1, 0, 0, 1, 1, 0, 0,
    3, 2, 1, 1, 3, 2, 1, 1, 0, 0, 3, 2,
    0, 0, 3, 2, 1, 1, 0, 0, 1, 1, 0, 0,
    3, 2, 1, 1, 3, 3, 2, 1, 0, 0, 3, 3
};

static const int dX[72] = {
    10, 22, 11,  9, 10, 22, 11, 23,  8, 20,  9, 21,
    10,  8,  9, 21,  8,  6,  7, 19,  8, 20,  9,  7,
     6, 18,  7,  5,  6, 18,  7, 19,  4, 16,  5, 17,
     6,  4,  5, 17,  4,  2,  3, 15,  4, 16,  5,  3,
     2, 14,  3,  1,  2, 14,  3, 15,  0, 12,  1, 13,
     2,  0,  1, 13,  0, 12, 10, 11,  0, 12,  1, 13
};

int
ambe_extract_params(const uint8_t ambe[9], ambe_extracted_params *out)
{
    if (out == NULL || ambe == NULL) return -1;

    char ambe_fr[4][24];
    char ambe_d[49];
    int i;

    memset(ambe_fr, 0, sizeof(ambe_fr));
    memset(ambe_d, 0, sizeof(ambe_d));
    memset(out, 0, sizeof(*out));

    /* Step 1: Deinterleave 72 bits -> ambe_fr[4][24] (LSB-first) */
    for (i = 0; i < 72; i++) {
        int byteIdx = i / 8;
        int bitIdx  = i % 8;
        int bit = (ambe[byteIdx] >> bitIdx) & 1;
        ambe_fr[dW[i]][dX[i]] = (char)bit;
    }

    /* Step 2: Golay(23,12) on C0 */
    out->golay_errs_c0 = mbe_eccAmbe3600x2400C0(ambe_fr);

    /* Step 3: PRNG demodulate C1 (XOR is self-inverse) */
    mbe_demodulateAmbe3600x2400Data(ambe_fr);

    /* Step 4: Golay(23,12) on C1 + copy into ambe_d[49] */
    out->golay_errs_c1 = mbe_eccAmbe3600x2400Data(ambe_fr, ambe_d);

    /* Step 5: Extract b0..b8 using the exact bit layout of
     * mbe_decodeAmbe2400Parms (see mbelib ambe3600x2400.c). */

    int b0 = 0;
    b0 |= ambe_d[0] << 6;
    b0 |= ambe_d[1] << 5;
    b0 |= ambe_d[2] << 4;
    b0 |= ambe_d[3] << 3;
    b0 |= ambe_d[4] << 2;
    b0 |= ambe_d[5] << 1;
    b0 |= ambe_d[48];
    out->b0 = b0;

    /* Tone-frame detection (per mbelib) */
    out->is_tone = ((b0 & 0x7E) == 0x7E) ? 1 : 0;

    int b1 = 0;
    b1 |= ambe_d[38] << 3;
    b1 |= ambe_d[39] << 2;
    b1 |= ambe_d[40] << 1;
    b1 |= ambe_d[41];
    out->b1 = b1;

    int b2 = 0;
    b2 |= ambe_d[6] << 5;
    b2 |= ambe_d[7] << 4;
    b2 |= ambe_d[8] << 3;
    b2 |= ambe_d[9] << 2;
    b2 |= ambe_d[42] << 1;
    b2 |= ambe_d[43];
    out->b2 = b2;

    int b3 = 0;
    b3 |= ambe_d[10] << 8;
    b3 |= ambe_d[11] << 7;
    b3 |= ambe_d[12] << 6;
    b3 |= ambe_d[13] << 5;
    b3 |= ambe_d[14] << 4;
    b3 |= ambe_d[15] << 3;
    b3 |= ambe_d[16] << 2;
    b3 |= ambe_d[44] << 1;
    b3 |= ambe_d[45];
    out->b3 = b3;

    int b4 = 0;
    b4 |= ambe_d[17] << 6;
    b4 |= ambe_d[18] << 5;
    b4 |= ambe_d[19] << 4;
    b4 |= ambe_d[20] << 3;
    b4 |= ambe_d[21] << 2;
    b4 |= ambe_d[46] << 1;
    b4 |= ambe_d[47];
    out->b4 = b4;

    int b5 = 0;
    b5 |= ambe_d[22] << 3;
    b5 |= ambe_d[23] << 2;
    b5 |= ambe_d[25] << 1;
    b5 |= ambe_d[26];
    out->b5 = b5;
    /* NOTE: ambe_d[24] is a spare bit — not used in any parameter. */

    int b6 = 0;
    b6 |= ambe_d[27] << 3;
    b6 |= ambe_d[28] << 2;
    b6 |= ambe_d[29] << 1;
    b6 |= ambe_d[30];
    out->b6 = b6;

    int b7 = 0;
    b7 |= ambe_d[31] << 3;
    b7 |= ambe_d[32] << 2;
    b7 |= ambe_d[33] << 1;
    b7 |= ambe_d[34];
    out->b7 = b7;

    int b8 = 0;
    b8 |= ambe_d[35] << 3;
    b8 |= ambe_d[36] << 2;
    b8 |= ambe_d[37] << 1;
    /* LSB of b8 forced to 0 per patent — real values are 0,2,4,...,14 */
    out->b8 = b8;

    return 0;
}
