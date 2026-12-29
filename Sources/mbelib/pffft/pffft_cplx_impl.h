// SPDX-License-Identifier: GPL-2.0-or-later AND LicenseRef-PFFFT
/* Modifications: Copyright (C) 2026 by arancormonk <180709949+arancormonk@users.noreply.github.com> */
/* Copyright (c) 2013  Julien Pommier ( pommier@modartt.com )
   Copyright (c) 2020  Hayati Ayguen ( h_ayguen@web.de )
   Copyright (c) 2020  Dario Mambro ( dario.mambro@gmail.com )

   Based on original fortran 77 code from FFTPACKv4 from NETLIB
   (http://www.netlib.org/fftpack), authored by Dr Paul Swarztrauber
   of NCAR, in 1985.

   As confirmed by the NCAR fftpack software curators, the following
   FFTPACKv5 license applies to FFTPACKv4 sources. My changes are
   released under the same terms.

   FFTPACK license:

   http://www.cisl.ucar.edu/css/software/fftpack5/ftpk.html

   Copyright (c) 2004 the University Corporation for Atmospheric
   Research ("UCAR"). All rights reserved. Developed by NCAR's
   Computational and Information Systems Laboratory, UCAR,
   www.cisl.ucar.edu.

   Redistribution and use of the Software in source and binary forms,
   with or without modification, is permitted provided that the
   following conditions are met:

   - Neither the names of NCAR's Computational and Information Systems
   Laboratory, the University Corporation for Atmospheric Research,
   nor the names of its sponsors or contributors may be used to
   endorse or promote products derived from this Software without
   specific prior written permission.

   - Redistributions of source code must retain the above copyright
   notices, this list of conditions, and the disclaimer below.

   - Redistributions in binary form must reproduce the above copyright
   notice, this list of conditions, and the disclaimer below in the
   documentation and/or other materials provided with the
   distribution.

   THIS SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
   EXPRESS OR IMPLIED, INCLUDING, BUT NOT LIMITED TO THE WARRANTIES OF
   MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
   NONINFRINGEMENT. IN NO EVENT SHALL THE CONTRIBUTORS OR COPYRIGHT
   HOLDERS BE LIABLE FOR ANY CLAIM, INDIRECT, INCIDENTAL, SPECIAL,
   EXEMPLARY, OR CONSEQUENTIAL DAMAGES OR OTHER LIABILITY, WHETHER IN AN
   ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
   CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS WITH THE
   SOFTWARE.


   PFFFT : a Pretty Fast FFT.

   This file is largerly based on the original FFTPACK implementation, modified in
   order to take advantage of SIMD instructions of modern CPUs.
*/

/* Intentionally included several times, with PFFFT_CPLX_ORDERED set to 0
   and 1 and, for the depth-first transforms, with PFFFT_CPLX_STREAMS set
   to 1 (otherwise 0). Share the butterfly arithmetic while specializing
   only the input/output layout. Keeping the unordered body intact avoids
   compiler scheduling regressions in a loop that was already vectorized.

   The unordered variants read each block of 8 vectors before writing the
   same block, so they may run in place (in == out); the ordered ones
   scatter their output and may not.

   PFFFT_CPLX_STREAMS: the lanes' transforms are in the layout of the
   depth-first passes (pffft_passes_impl.h), four slices in natural
   order: the four element pairs of block k are at k in each quarter of
   the buffer, four streams, where they otherwise follow each other. The
   spectrum is the same. Not in place.

   PFFFT_CPLX_GATHER, if defined (with PFFFT_CPLX_STREAMS 0): only the
   finalize, of a split transform (pffft_passes_impl.h), with an argument
   p: the lanes' transforms are in p blocks of Ncvec / p element pairs,
   and pair K of the natural order is pair K / p of block K % p. Not in
   place. */

/* PFFFT_CPLX_LINES: the ordered finalize of the line-store transforms
   (PF_LINE_STORES, pffft_lines_tu.c) stores two blocks at a time when
   there is an even number of them and the array has at least
   PFFFT_LINES_FINALIZE_MIN_BYTES (pffft_pass_config.h), so that each
   quarter of the output gets four consecutive vectors, a whole 64-byte
   line, at a time; the blocks are computed as the others, one at a time */
#if PFFFT_CPLX_ORDERED && defined(PF_LINE_STORES) && PF_LINE_STORES
#define PFFFT_CPLX_LINES 1
#else
#define PFFFT_CPLX_LINES 0
#endif

#if defined(PFFFT_CPLX_GATHER)
/* the next pair of the natural order: r, i from x, then x moves on */
#define PFFFT_CPLX_GATHER_LOAD(r, i)                                                                                   \
    {                                                                                                                  \
        (r) = x[0];                                                                                                    \
        (i) = x[1];                                                                                                    \
        if (++j == p) {                                                                                                \
            j = 0;                                                                                                     \
            ++t;                                                                                                       \
            x = in + 2 * t;                                                                                            \
        } else {                                                                                                       \
            x += 2 * (size_t)m;                                                                                        \
        }                                                                                                              \
    }

PFFFT_CPLX_SCOPE void
PFFFT_CPLX_FINALIZE(int Ncvec, int p, const v4sf* in, v4sf* out, const v4sf* e) {
    const int m = Ncvec / p; /* pairs per block */
    const v4sf* x = in;      /* pair t of block j */
    int j = 0;
    size_t t = 0;
#else
PFFFT_CPLX_SCOPE void
PFFFT_CPLX_FINALIZE(int Ncvec, const v4sf* in, v4sf* out, const v4sf* e) {
#endif
    int k, dk = Ncvec / SIMD_SZ; /* number of 4x4 matrix blocks */
    v4sf r0, i0, r1, i1, r2, i2, r3, i3;
    v4sf sr0, dr0, sr1, dr1, si0, di0, si1, di1;
#if PFFFT_CPLX_LINES
    /* (bytes of the array: 32 per vector pair; the threshold as
       pffft_impl.h evaluates it, pffft_lines_finalize_min) */
    const int pairs = dk % 2 == 0 && 32ull * (unsigned)Ncvec >= pffft_lines_finalize_min;
    v4sf w[8]; /* the even block of a pair, interleaved */
    for (k = 0; k < 8; ++k) {
        w[k] = VZERO(); /* (set before it is read; compilers cannot tell) */
    }
#endif
#if PFFFT_CPLX_ORDERED || PFFFT_CPLX_STREAMS || defined(PFFFT_CPLX_GATHER)
    assert(in != out);
#endif
    for (k = 0; k < dk; ++k) {
#if defined(PFFFT_CPLX_GATHER)
        PFFFT_CPLX_GATHER_LOAD(r0, i0);
        PFFFT_CPLX_GATHER_LOAD(r1, i1);
        PFFFT_CPLX_GATHER_LOAD(r2, i2);
        PFFFT_CPLX_GATHER_LOAD(r3, i3);
#elif PFFFT_CPLX_STREAMS
        r0 = in[2 * k];
        i0 = in[2 * k + 1];
        r1 = in[2 * (dk + k)];
        i1 = in[2 * (dk + k) + 1];
        r2 = in[2 * (2 * dk + k)];
        i2 = in[2 * (2 * dk + k) + 1];
        r3 = in[2 * (3 * dk + k)];
        i3 = in[2 * (3 * dk + k) + 1];
#else
    r0 = in[8 * k + 0];
    i0 = in[8 * k + 1];
    r1 = in[8 * k + 2];
    i1 = in[8 * k + 3];
    r2 = in[8 * k + 4];
    i2 = in[8 * k + 5];
    r3 = in[8 * k + 6];
    i3 = in[8 * k + 7];
#endif
        VTRANSPOSE4(r0, r1, r2, r3);
        VTRANSPOSE4(i0, i1, i2, i3);
        VCPLXMUL(r1, i1, e[k * 6 + 0], e[k * 6 + 1]);
        VCPLXMUL(r2, i2, e[k * 6 + 2], e[k * 6 + 3]);
        VCPLXMUL(r3, i3, e[k * 6 + 4], e[k * 6 + 5]);

        sr0 = VADD(r0, r2);
        dr0 = VSUB(r0, r2);
        sr1 = VADD(r1, r3);
        dr1 = VSUB(r1, r3);
        si0 = VADD(i0, i2);
        di0 = VSUB(i0, i2);
        si1 = VADD(i1, i3);
        di1 = VSUB(i1, i3);

        /*
      transformation for each column is:

      [1   1   1   1   0   0   0   0]   [r0]
      [1   0  -1   0   0  -1   0   1]   [r1]
      [1  -1   1  -1   0   0   0   0]   [r2]
      [1   0  -1   0   0   1   0  -1]   [r3]
      [0   0   0   0   1   1   1   1] * [i0]
      [0   1   0  -1   1   0  -1   0]   [i1]
      [0   0   0   0   1  -1   1  -1]   [i2]
      [0  -1   0   1   1   0  -1   0]   [i3]
    */

        r0 = VADD(sr0, sr1);
        i0 = VADD(si0, si1);
        r1 = VADD(dr0, di1);
        i1 = VSUB(di0, dr1);
        r2 = VSUB(sr0, sr1);
        i2 = VSUB(si0, si1);
        r3 = VSUB(dr0, di1);
        i3 = VADD(di0, dr1);

#if PFFFT_CPLX_LINES
        if (pairs) {
            if (!(k & 1)) {
                INTERLEAVE2(r0, i0, w[0], w[1]);
                INTERLEAVE2(r1, i1, w[2], w[3]);
                INTERLEAVE2(r2, i2, w[4], w[5]);
                INTERLEAVE2(r3, i3, w[6], w[7]);
                continue;
            }
            /* blocks k - 1 and k: a line of each quarter (counted once
               a call, at the first pair, in the tests' instrumented copy) */
            if (k == 1) {
                PF_LINES_COUNT(PFFFT_LINES_COUNT_FINALIZE);
            }
            out[2 * (k - 1)] = w[0];
            out[2 * (k - 1) + 1] = w[1];
            INTERLEAVE2(r0, i0, out[2 * k], out[2 * k + 1]);
            out[2 * (dk + k - 1)] = w[2];
            out[2 * (dk + k - 1) + 1] = w[3];
            INTERLEAVE2(r1, i1, out[2 * (dk + k)], out[2 * (dk + k) + 1]);
            out[2 * (2 * dk + k - 1)] = w[4];
            out[2 * (2 * dk + k - 1) + 1] = w[5];
            INTERLEAVE2(r2, i2, out[2 * (2 * dk + k)], out[2 * (2 * dk + k) + 1]);
            out[2 * (3 * dk + k - 1)] = w[6];
            out[2 * (3 * dk + k - 1) + 1] = w[7];
            INTERLEAVE2(r3, i3, out[2 * (3 * dk + k)], out[2 * (3 * dk + k) + 1]);
            continue;
        }
#endif
#if PFFFT_CPLX_ORDERED
        INTERLEAVE2(r0, i0, out[2 * k], out[2 * k + 1]);
        INTERLEAVE2(r1, i1, out[2 * (dk + k)], out[2 * (dk + k) + 1]);
        INTERLEAVE2(r2, i2, out[2 * (2 * dk + k)], out[2 * (2 * dk + k) + 1]);
        INTERLEAVE2(r3, i3, out[2 * (3 * dk + k)], out[2 * (3 * dk + k) + 1]);
#else
        *out++ = r0;
        *out++ = i0;
        *out++ = r1;
        *out++ = i1;
        *out++ = r2;
        *out++ = i2;
        *out++ = r3;
        *out++ = i3;
#endif
    }
}

#if defined(PFFFT_CPLX_GATHER)
#undef PFFFT_CPLX_GATHER_LOAD
#else
PFFFT_CPLX_SCOPE void
PFFFT_CPLX_PREPROCESS(int Ncvec, const v4sf* in, v4sf* out, const v4sf* e) {
    int k, dk = Ncvec / SIMD_SZ; /* number of 4x4 matrix blocks */
    v4sf r0, i0, r1, i1, r2, i2, r3, i3;
    v4sf sr0, dr0, sr1, dr1, si0, di0, si1, di1;
#if PFFFT_CPLX_ORDERED || PFFFT_CPLX_STREAMS
    assert(in != out);
#endif
    for (k = 0; k < dk; ++k) {
#if PFFFT_CPLX_ORDERED
        UNINTERLEAVE2(in[2 * k], in[2 * k + 1], r0, i0);
        UNINTERLEAVE2(in[2 * (dk + k)], in[2 * (dk + k) + 1], r1, i1);
        UNINTERLEAVE2(in[2 * (2 * dk + k)], in[2 * (2 * dk + k) + 1], r2, i2);
        UNINTERLEAVE2(in[2 * (3 * dk + k)], in[2 * (3 * dk + k) + 1], r3, i3);
#else
        r0 = in[8 * k + 0];
        i0 = in[8 * k + 1];
        r1 = in[8 * k + 2];
        i1 = in[8 * k + 3];
        r2 = in[8 * k + 4];
        i2 = in[8 * k + 5];
        r3 = in[8 * k + 6];
        i3 = in[8 * k + 7];
#endif

        sr0 = VADD(r0, r2);
        dr0 = VSUB(r0, r2);
        sr1 = VADD(r1, r3);
        dr1 = VSUB(r1, r3);
        si0 = VADD(i0, i2);
        di0 = VSUB(i0, i2);
        si1 = VADD(i1, i3);
        di1 = VSUB(i1, i3);

        r0 = VADD(sr0, sr1);
        i0 = VADD(si0, si1);
        r1 = VSUB(dr0, di1);
        i1 = VADD(di0, dr1);
        r2 = VSUB(sr0, sr1);
        i2 = VSUB(si0, si1);
        r3 = VADD(dr0, di1);
        i3 = VSUB(di0, dr1);

        VCPLXMULCONJ(r1, i1, e[k * 6 + 0], e[k * 6 + 1]);
        VCPLXMULCONJ(r2, i2, e[k * 6 + 2], e[k * 6 + 3]);
        VCPLXMULCONJ(r3, i3, e[k * 6 + 4], e[k * 6 + 5]);

        VTRANSPOSE4(r0, r1, r2, r3);
        VTRANSPOSE4(i0, i1, i2, i3);

#if PFFFT_CPLX_STREAMS
        out[2 * k] = r0;
        out[2 * k + 1] = i0;
        out[2 * (dk + k)] = r1;
        out[2 * (dk + k) + 1] = i1;
        out[2 * (2 * dk + k)] = r2;
        out[2 * (2 * dk + k) + 1] = i2;
        out[2 * (3 * dk + k)] = r3;
        out[2 * (3 * dk + k) + 1] = i3;
#else
        *out++ = r0;
        *out++ = i0;
        *out++ = r1;
        *out++ = i1;
        *out++ = r2;
        *out++ = i2;
        *out++ = r3;
        *out++ = i3;
#endif
    }
}
#endif /* PFFFT_CPLX_GATHER */
#undef PFFFT_CPLX_LINES
