/*
 * Bit packing, FEC encoding, and interleaving for AMBE 3600x2400 encoder (D-STAR).
 *
 * This is the exact inverse of the decoder pipeline:
 *   mbe_decodeAmbe2400Parms (bit extraction) <- we pack bits
 *   mbe_eccAmbe3600x2400Data (Golay/Hamming decode) <- we encode FEC
 *   mbe_demodulateAmbe3600x2400Data (PRNG XOR) <- we modulate
 *   deinterleaveAmbe3600x2450 (dW/dX unpack) <- we interleave
 *
 * Bit positions extracted from mbe_decodeAmbe2400Parms():
 *
 *   b0 (7 bits): d[0]<<6 | d[1]<<5 | d[2]<<4 | d[3]<<3 | d[4]<<2 | d[5]<<1 | d[48]
 *   b1 (4 bits): d[38]<<3 | d[39]<<2 | d[40]<<1 | d[41]
 *   b2 (6 bits): d[6]<<5 | d[7]<<4 | d[8]<<3 | d[9]<<2 | d[42]<<1 | d[43]
 *   b3 (9 bits): d[10]<<8 | d[11]<<7 | d[12]<<6 | d[13]<<5 | d[14]<<4 | d[15]<<3 | d[16]<<2 | d[44]<<1 | d[45]
 *   b4 (7 bits): d[17]<<6 | d[18]<<5 | d[19]<<4 | d[20]<<3 | d[21]<<2 | d[46]<<1 | d[47]
 *   b5 (4 bits): d[22]<<3 | d[23]<<2 | d[25]<<1 | d[26]    (note: d[24] unused!)
 *   b6 (4 bits): d[27]<<3 | d[28]<<2 | d[29]<<1 | d[30]
 *   b7 (4 bits): d[31]<<3 | d[32]<<2 | d[33]<<1 | d[34]
 *   b8 (3 bits): d[35]<<3 | d[36]<<2 | d[37]<<1            (LSB forced to 0)
 *
 * Total: 7+4+6+9+7+4+4+4+3 = 48 data bits + 1 unused (d[24]) = 49 bit positions
 *
 * Note: b8 from quantizer is an even index (0,2,4,...,14). Pack as b8>>1 into 3 bits.
 *
 * The FEC structure (C0 Golay(24,12), C1 Golay(23,12), PRNG modulation)
 * and the dW/dX interleave tables are identical between 2400 and 2450.
 */

#include <string.h>
#include "bitpack.h"
#include "ambe_tables_extern.h"

/*
 * dW and dX interleave tables from DSD / AMBECodec.swift.
 * These are the SAME for both 2400 and 2450.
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

/*
 * Pack parameter indices into 49-bit ambe_d array (D-STAR 2400 layout).
 * Each element is a single bit (0 or 1).
 */
static void pack_params(int b0, int b1, int b2, int b3, int b4,
                         int b5, int b6, int b7, int b8,
                         char ambe_d[49])
{
    memset(ambe_d, 0, 49);

    /* b0: 7 bits — d[0..5] + d[48] */
    ambe_d[0]  = (b0 >> 6) & 1;
    ambe_d[1]  = (b0 >> 5) & 1;
    ambe_d[2]  = (b0 >> 4) & 1;
    ambe_d[3]  = (b0 >> 3) & 1;
    ambe_d[4]  = (b0 >> 2) & 1;
    ambe_d[5]  = (b0 >> 1) & 1;
    ambe_d[48] = (b0 >> 0) & 1;

    /* b1: 4 bits — d[38..41] */
    ambe_d[38] = (b1 >> 3) & 1;
    ambe_d[39] = (b1 >> 2) & 1;
    ambe_d[40] = (b1 >> 1) & 1;
    ambe_d[41] = (b1 >> 0) & 1;

    /* b2: 6 bits — d[6..9] + d[42..43] */
    ambe_d[6]  = (b2 >> 5) & 1;
    ambe_d[7]  = (b2 >> 4) & 1;
    ambe_d[8]  = (b2 >> 3) & 1;
    ambe_d[9]  = (b2 >> 2) & 1;
    ambe_d[42] = (b2 >> 1) & 1;
    ambe_d[43] = (b2 >> 0) & 1;

    /* b3: 9 bits — d[10..16] + d[44..45] */
    ambe_d[10] = (b3 >> 8) & 1;
    ambe_d[11] = (b3 >> 7) & 1;
    ambe_d[12] = (b3 >> 6) & 1;
    ambe_d[13] = (b3 >> 5) & 1;
    ambe_d[14] = (b3 >> 4) & 1;
    ambe_d[15] = (b3 >> 3) & 1;
    ambe_d[16] = (b3 >> 2) & 1;
    ambe_d[44] = (b3 >> 1) & 1;
    ambe_d[45] = (b3 >> 0) & 1;

    /* b4: 7 bits — d[17..21] + d[46..47] */
    ambe_d[17] = (b4 >> 6) & 1;
    ambe_d[18] = (b4 >> 5) & 1;
    ambe_d[19] = (b4 >> 4) & 1;
    ambe_d[20] = (b4 >> 3) & 1;
    ambe_d[21] = (b4 >> 2) & 1;
    ambe_d[46] = (b4 >> 1) & 1;
    ambe_d[47] = (b4 >> 0) & 1;

    /* b5: 4 bits — d[22], d[23], d[25], d[26]  (d[24] is unused/spare) */
    ambe_d[22] = (b5 >> 3) & 1;
    ambe_d[23] = (b5 >> 2) & 1;
    ambe_d[25] = (b5 >> 1) & 1;
    ambe_d[26] = (b5 >> 0) & 1;
    /* d[24] = 0 (spare bit, not decoded) */

    /* b6: 4 bits — d[27..30] */
    ambe_d[27] = (b6 >> 3) & 1;
    ambe_d[28] = (b6 >> 2) & 1;
    ambe_d[29] = (b6 >> 1) & 1;
    ambe_d[30] = (b6 >> 0) & 1;

    /* b7: 4 bits — d[31..34] */
    ambe_d[31] = (b7 >> 3) & 1;
    ambe_d[32] = (b7 >> 2) & 1;
    ambe_d[33] = (b7 >> 1) & 1;
    ambe_d[34] = (b7 >> 0) & 1;

    /* b8: 3 data bits — d[35], d[36], d[37] (LSB always 0 on decode)
     * b8 from quantizer is an even index (0,2,4,...,14).
     * Shift right by 1 to get the 3 data bits. */
    {
        int b8_packed = b8 >> 1;  /* 0..7 */
        ambe_d[35] = (b8_packed >> 2) & 1;
        ambe_d[36] = (b8_packed >> 1) & 1;
        ambe_d[37] = (b8_packed >> 0) & 1;
    }
}

/*
 * Distribute 49 data bits into the ambe_fr[4][24] frame matrix.
 * This is the exact reverse of mbe_eccAmbe3600x2400Data().
 * (Identical structure to 2450 — same C0/C1/C2/C3 layout.)
 */
static void distribute_to_fr(const char ambe_d[49], char ambe_fr[4][24])
{
    int pos, j;

    memset(ambe_fr, 0, 4 * 24);

    /* C0: ambe_d[0..11] -> ambe_fr[0][23..12] */
    pos = 0;
    for (j = 23; j >= 12; j--) {
        ambe_fr[0][j] = ambe_d[pos++];
    }

    /* C1: ambe_d[12..23] -> ambe_fr[1][22..11] */
    for (j = 22; j >= 11; j--) {
        ambe_fr[1][j] = ambe_d[pos++];
    }

    /* C2: ambe_d[24..34] -> ambe_fr[2][10..0] */
    for (j = 10; j >= 0; j--) {
        ambe_fr[2][j] = ambe_d[pos++];
    }

    /* C3: ambe_d[35..48] -> ambe_fr[3][13..0] */
    for (j = 13; j >= 0; j--) {
        ambe_fr[3][j] = ambe_d[pos++];
    }
}

/*
 * Golay(23,12) encode for C0 block.
 *
 * The decoder (mbe_checkGolayBlock) applies golayGenerator[i] to bit (22-i)
 * of the 23-bit block, i.e. MSB first:
 *   golayGenerator[0]  -> block bit 22 -> ambe_fr[0][23]  (data MSB)
 *   golayGenerator[11] -> block bit 11 -> ambe_fr[0][12]  (data LSB)
 *
 * We must iterate data bits in the same MSB-first order.
 */
static void golay_encode_c0(char ambe_fr[4][24])
{
    int i, j;
    unsigned int parity = 0;

    /* MSB first: golayGenerator[0] for ambe_fr[0][23], [1] for [22], etc. */
    for (i = 0; i < 12; i++) {
        if (ambe_fr[0][23 - i]) {
            parity ^= (unsigned int)golayGenerator[i];
        }
    }

    /* Place 11 parity bits in ambe_fr[0][1..11] */
    for (j = 0; j < 11; j++) {
        ambe_fr[0][j + 1] = (parity >> j) & 1;
    }

    /* Compute overall parity bit (ambe_fr[0][0]) */
    int total = 0;
    for (j = 1; j <= 23; j++) {
        total ^= ambe_fr[0][j];
    }
    ambe_fr[0][0] = total;
}

/*
 * Golay(23,12) encode for C1 block.
 *
 * Same MSB-first order as C0:
 *   golayGenerator[0]  -> ambe_fr[1][22]  (data MSB)
 *   golayGenerator[11] -> ambe_fr[1][11]  (data LSB)
 */
static void golay_encode_c1(char ambe_fr[4][24])
{
    int i, j;
    unsigned int parity = 0;

    /* MSB first: golayGenerator[0] for ambe_fr[1][22], [1] for [21], etc. */
    for (i = 0; i < 12; i++) {
        if (ambe_fr[1][22 - i]) {
            parity ^= (unsigned int)golayGenerator[i];
        }
    }

    /* Place 11 parity bits in ambe_fr[1][0..10] */
    for (j = 0; j < 11; j++) {
        ambe_fr[1][j] = (parity >> j) & 1;
    }
}

/*
 * PRNG modulation — identical for 2400 and 2450.
 * Seed from C0 data bits, XOR onto C1.
 */
static void prng_modulate(char ambe_fr[4][24])
{
    int i, j, k;
    unsigned short pr[25];
    unsigned short foo = 0;

    for (i = 23; i >= 12; i--) {
        foo <<= 1;
        foo |= (unsigned short)ambe_fr[0][i];
    }
    pr[0] = (unsigned short)(16 * foo);
    for (i = 1; i < 24; i++) {
        pr[i] = (unsigned short)((173 * pr[i - 1]) + 13849 -
                (65536 * (((173 * pr[i - 1]) + 13849) / 65536)));
    }
    for (i = 1; i < 24; i++) {
        pr[i] = (unsigned short)(pr[i] / 32768);
    }

    k = 1;
    for (j = 22; j >= 0; j--) {
        ambe_fr[1][j] = (char)((ambe_fr[1][j]) ^ pr[k]);
        k++;
    }
}

/*
 * Interleave ambe_fr[4][24] into 9 bytes (72 bits).
 * Uses LSB-first bit packing (D-STAR convention).
 */
static void interleave_to_bytes(const char ambe_fr[4][24], unsigned char ambe_out[9])
{
    int i;
    memset(ambe_out, 0, 9);

    for (i = 0; i < 72; i++) {
        int row = dW[i];
        int col = dX[i];
        if (ambe_fr[row][col]) {
            int byteIdx = i / 8;
            int bitIdx  = i % 8;  /* LSB-first */
            ambe_out[byteIdx] |= (unsigned char)(1 << bitIdx);
        }
    }
}

void
bitpack_encode(int b0, int b1, int b2, int b3, int b4,
               int b5, int b6, int b7, int b8,
               uint8_t ambe_out[9])
{
    char ambe_d[49];
    char ambe_fr[4][24];

    /* Step 1: Pack parameter indices into 49 data bits (2400 layout) */
    pack_params(b0, b1, b2, b3, b4, b5, b6, b7, b8, ambe_d);

    /* Step 2: Distribute data bits into ambe_fr[4][24] */
    distribute_to_fr(ambe_d, ambe_fr);

    /* Step 3: Golay encode C0 (24,12) */
    golay_encode_c0(ambe_fr);

    /* Step 4: Golay encode C1 (23,12) */
    golay_encode_c1(ambe_fr);

    /* Step 5: PRNG modulation of C1 */
    prng_modulate(ambe_fr);

    /* Step 6: Interleave and serialize to 9 bytes */
    interleave_to_bytes(ambe_fr, ambe_out);
}
