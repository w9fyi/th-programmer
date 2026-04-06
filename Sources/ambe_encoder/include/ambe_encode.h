/*
 * AMBE 3600x2450 Encoder — First open-source D-STAR AMBE encoder
 *
 * Transforms 160 samples of 8kHz 16-bit PCM into 9 bytes (72 bits) of AMBE.
 *
 * Permission to use, copy, modify, and/or distribute this software for any
 * purpose with or without fee is hereby granted.
 *
 * THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES.
 */

#ifndef AMBE_ENCODE_H
#define AMBE_ENCODE_H

#include <stdint.h>

typedef struct {
    float prev_w0;           /* previous frame pitch (w0) */
    float prev_Ml[57];       /* previous frame log2 spectral amplitudes */
    float prev_gamma;        /* previous frame gamma (gain accumulator) */
    int   prev_L;            /* previous frame harmonic count */
    int   frame_count;       /* frame counter */
} ambe_encoder_state;

/* Diagnostic snapshot of all parameters produced while encoding one frame. */
typedef struct {
    int b0;          /* pitch index (0..125) */
    int b1;          /* V/UV pattern index (0..15) */
    int b2;          /* gain delta index (0..63) */
    int b3;          /* PRBA24 VQ index (0..511) */
    int b4;          /* PRBA58 VQ index (0..127) */
    int b5;          /* HOC5 VQ index (0..15) */
    int b6;          /* HOC6 VQ index (0..15) */
    int b7;          /* HOC7 VQ index (0..15) */
    int b8;          /* HOC8 VQ index (even 0..14) */
    float w0;        /* pitch (radians/sample) */
    int L;           /* number of harmonics */
    float f0;        /* fundamental (cycles/sample) */
    float gamma;     /* gain */
    float Ml[57];    /* spectral amplitudes */
    float log2Ml[57];/* log2 spectral amplitudes */
    int Vl[57];      /* voicing decisions per harmonic (0/1) */
} ambe_encoder_snapshot;

/* Initialize encoder state. Must be called before first encode. */
void ambe_encoder_init(ambe_encoder_state *state);

/* Encode one 20ms frame: 160 PCM samples (8kHz, 16-bit) -> 9 bytes AMBE. */
void ambe_encode_frame(ambe_encoder_state *state, const int16_t pcm[160], uint8_t ambe[9]);

/* Encode one frame AND capture all intermediate parameters for diagnostics.
 * Writes both the 9-byte output (same as ambe_encode_frame) AND a snapshot
 * of every b0..b8 index plus the floating-point pitch/gain/Ml values that
 * were produced en route. snap may be NULL to skip diagnostics. */
void ambe_encode_frame_with_snapshot(ambe_encoder_state *state,
                                     const int16_t pcm[160],
                                     uint8_t ambe[9],
                                     ambe_encoder_snapshot *snap);

#endif /* AMBE_ENCODE_H */
