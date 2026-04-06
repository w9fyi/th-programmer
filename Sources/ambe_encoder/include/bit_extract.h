/*
 * Bit extraction diagnostic for AMBE 3600x2400 (D-STAR).
 *
 * Takes 9 raw AMBE bytes from the wire, runs them through the full
 * decoder front-end (deinterleave -> Golay C0 -> PRNG demodulate -> Golay C1 ->
 * copy into ambe_d[49]), and extracts the b0..b8 parameter indices using the
 * exact bit layout of mbe_decodeAmbe2400Parms.
 *
 * This is the parameter-level counterpart to ambe_encode_frame_with_snapshot —
 * together they let us compare what a real hardware encoder produced for a
 * recorded frame versus what our open-source encoder would produce for the
 * same acoustic content.
 */

#ifndef AMBE_BIT_EXTRACT_H
#define AMBE_BIT_EXTRACT_H

#include <stdint.h>

typedef struct {
    int b0;   /* pitch index (0..125) */
    int b1;   /* V/UV pattern index (0..15) */
    int b2;   /* gain delta index (0..63) */
    int b3;   /* PRBA24 VQ index (0..511) */
    int b4;   /* PRBA58 VQ index (0..127) */
    int b5;   /* HOC5 VQ index (0..15) */
    int b6;   /* HOC6 VQ index (0..15) */
    int b7;   /* HOC7 VQ index (0..15) */
    int b8;   /* HOC8 index (even 0..14; LSB forced to 0 per patent) */
    int golay_errs_c0;  /* Golay(23,12) corrected errors on C0 */
    int golay_errs_c1;  /* Golay(23,12) corrected errors on C1 */
    int is_tone;        /* non-zero if frame is a tone frame (b0 & 0x7E == 0x7E) */
} ambe_extracted_params;

/* Extract parameters from a 9-byte AMBE frame.
 * Returns 0 on success, nonzero on error. */
int ambe_extract_params(const uint8_t ambe[9], ambe_extracted_params *out);

#endif /* AMBE_BIT_EXTRACT_H */
