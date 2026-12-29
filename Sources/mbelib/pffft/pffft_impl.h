// SPDX-License-Identifier: GPL-2.0-or-later AND LicenseRef-PFFFT
/* Modifications: Copyright (C) 2026 by arancormonk <180709949+arancormonk@users.noreply.github.com> */
/* Copyright (c) 2013  Julien Pommier ( pommier@modartt.com )
   Copyright (c) 2020  Hayati Ayguen ( h_ayguen@web.de )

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

/*
  ChangeLog:
  - 2011/10/02, version 1: This is the very first release of this file.
*/

#ifndef PFFFT_IMPL_H
#define PFFFT_IMPL_H

#include "pffft.h"

/* detect compiler flavour */
#if defined(_MSC_VER)
#define COMPILER_MSVC
#elif defined(__GNUC__)
#define COMPILER_GCC
#endif

#include <stdlib.h>
#include <stdint.h>
#include <stdio.h>
#include <math.h>
#include <assert.h>

/* the alignment the API promises for every float buffer (pffft.h: 16
   bytes), whatever a backend itself needs; the public entries assert it
   first, before any conversion to a vector pointer */
#define PFFFT_API_ALIGNED(p) ((((uintptr_t)(p)) & 0xF) == 0)

#if defined(COMPILER_GCC)
/* no_instrument_function: the hooks of -finstrument-functions take the
   address of the function they are in, for which GCC and Clang keep a copy
   of an inlined one that nothing calls (tools/quality.sh audits such a
   build) */
#define ALWAYS_INLINE(return_type) inline return_type __attribute__((always_inline, no_instrument_function))
#define NEVER_INLINE(return_type)  return_type __attribute__((noinline))
#define RESTRICT                   __restrict
/* The public API uses stack scratch when the caller passes a null work
   buffer. It is aligned as the API asks of a caller's work buffer (16
   bytes), which a stack aligned to 8 bytes (32-bit Arm) would not give an
   array of four-lane vectors by itself; the internal zreorder calls assert
   it. */
#define VLA_ARRAY_ON_STACK(type__, varname__, size__)                                                                  \
    _Pragma("GCC diagnostic push") _Pragma("GCC diagnostic ignored \"-Wvla\"") type__ varname__[(size__)]              \
        __attribute__((aligned(16)));                                                                                  \
    _Pragma("GCC diagnostic pop") assert(PFFFT_API_ALIGNED(varname__))
#elif defined(COMPILER_MSVC)
#define ALWAYS_INLINE(return_type) __forceinline return_type
#define NEVER_INLINE(return_type)  __declspec(noinline) return_type
#define RESTRICT                   __restrict
/* the alignment of the stack scratch: the API's 16 bytes, or the type's
   if that is more (__m256 in the 8-lane code); _alloca promises 16 on x64
   and ARM64, not more, so the size is padded and the pointer rounded up */
#define PF_STACK_ALIGN(type__)     (__alignof(type__) > 16 ? __alignof(type__) : 16)
#define VLA_ARRAY_ON_STACK(type__, varname__, size__)                                                                  \
    type__* varname__ = (type__*)(((uintptr_t)_alloca((size_t)(size__) * sizeof(type__) + PF_STACK_ALIGN(type__) - 1)  \
                                   + PF_STACK_ALIGN(type__) - 1)                                                       \
                                  & ~(uintptr_t)(PF_STACK_ALIGN(type__) - 1));                                         \
    assert(PFFFT_API_ALIGNED(varname__))
#endif

#ifdef COMPILER_MSVC
#pragma warning(disable : 4244 4305 4204 4456)
#endif

/* SIMD operations used by the shared transform code. */
#include "simd/pf_float.h"
#include "pffft_internal.h"
#include "pffft_wide_config.h"
#include "pffft_pass_config.h"

/* PFFFT_LINES_FINALIZE_MIN_BYTES (pffft_pass_config.h) as the C code
   compares it, the one place it is evaluated: as unsigned long long (the
   preprocessor would evaluate an expression such as (~0U + 1ULL) at
   another width), and in a variable, so that no comparison with a
   threshold of 0 or of the largest value is a constant one, which
   -Wtype-limits reports */
static const unsigned long long pffft_lines_finalize_min = (unsigned long long)(PFFFT_LINES_FINALIZE_MIN_BYTES);

/*
  PFFFT_LINES: 1 when the library has the 4-lane NEON transforms whose
  radix-4 passes and ordered complex finalize store each output stream in
  whole 64-byte lines (pffft_passes_impl.h, PF_LINE_STORES), in a
  translation unit of their own, pffft_lines_tu.c, which pffft_new_setup()
  picks by the Arm CPU class and the size (PFFFT_LINES_MIN_BYTES_*,
  pffft_pass_config.h) and the transforms take when the output and work
  buffers are 64-byte aligned. Only where the Arm CPU probe is
  (PFFFT_LINES_TARGET, pffft_pass_config.h), and only in builds that
  compile pffft_lines_tu.c and define PFFFT_LINES_TU for it and pffft.c
  (CMakeLists.txt does both there).
*/
#if PFFFT_LINES_TARGET && defined(PFFFT_LINES_TU)
#define PFFFT_LINES 1
#else
#define PFFFT_LINES 0
#endif

/* PFFFT_LINES_HOOKS: the counters of the line-store transforms for the
   tests (PFFFT_TEST_HOOKS, defined only for the instrumented library that
   tests/CMakeLists.txt builds); PF_LINES_COUNT(c) counts c there and is
   nothing elsewhere */
#if PFFFT_LINES && defined(PFFFT_TEST_HOOKS)
#define PFFFT_LINES_HOOKS 1
#define PF_LINES_COUNT(c) pffft_lines_count(c)
#else
#define PFFFT_LINES_HOOKS 0
#define PF_LINES_COUNT(c) ((void)0)
#endif

/* PFFFT_V3_RI_HOOKS: the counters of the [re | im] kernels of the 4-lane
   FMA transforms for the tests (defined only for the instrumented copies
   that tests/CMakeLists.txt builds); PF_V3_RI_COUNT(c) counts c there
   (pffft_ri_count(), in pffft.c's part) and is nothing elsewhere */
#if defined(PFFFT_V3_RI_HOOKS)
#define PF_V3_RI_COUNT(c) pffft_ri_count(c)
void pffft_ri_count(int counter);
#else
#define PF_V3_RI_COUNT(c) ((void)0)
#endif

/* the translation units that compile the transforms again, with other
   passes or another instruction set, under their own names:
   pffft_prefetch_tu.c, pffft_lines_tu.c and pffft_v3_tu.c */
#if defined(PFFFT_PREFETCH_TU_PART) || defined(PFFFT_LINES_TU_PART) || defined(PFFFT_V3_TU_PART)
#define PFFFT_VARIANT_TU_PART 1
#endif

#if defined(PFFFT_WIDE_TU_PART)
/*
  pffft_wide_tu.c: only the 8-lane backend (and nothing that runs before the
  CPU check), compiled with /arch:AVX2. pffft.c's own translation unit has
  everything else.
*/
#if PFFFT_WIDE
#ifndef M_SQRT1_2
#define M_SQRT1_2 0.707106781186547524400844362104849039 /* 1/sqrt(2) */
#endif
/* MSVC's <math.h> defines cosl() and sinl() as inline functions. Copies
   compiled here with /arch:AVX2 could be the ones the linker keeps for
   pffft.c too (it merges identical inline functions), so this file calls
   the out-of-line cos() and sin(): long double is double on MSVC. */
#define cosl(x) cos(x)
#define sinl(x) sin(x)
#include "pffft_setup.h"

struct PFFFT_Setup {
    PFFFT_SETUP_FIELDS(v4sf, float)
};

#include "pffft_wide_impl.h"
#endif /* PFFFT_WIDE */

#elif defined(PFFFT_PREFETCH_TU_PART)
/*
  pffft_prefetch_tu.c: the transforms of the native 4-lane implementation
  again, with passes that prefetch the lines they write (PFFFT_PREFETCH,
  pffft_passes_impl.h), under their own names; the public functions of
  pffft.c call pffft_native_transform_pf and
  pffft_native_transform_ordered_pf for a setup with PFFFT_SETUP_PF. In a
  translation unit of its own, so that pffft.c compiles the code of a build
  without them. Setup, convolution and validation are not compiled here;
  zreorder and the unordered complex finalize and preprocess are pffft.c's.
  Baseline instruction set, as pffft.c.
*/
#if PFFFT_PREFETCH
#define SETUP_STRUCT             PFFFT_Setup
#define FUNC_TRANSFORM_UNORDRD   pffft_native_transform_pf
#define FUNC_TRANSFORM_ORDERED   pffft_native_transform_ordered_pf
#define FUNC_TRANSFORM_INTERNAL  pffft_pf_transform_internal
#define FUNC_ZREORDER            pffft_native_zreorder
#define FUNC_CPLX_FINALIZE       pffft_cplx_finalize
#define FUNC_CPLX_PREPROCESS     pffft_cplx_preprocess
#define FUNC_REAL_PREPROCESS_4X4 pffft_real_preprocess_4x4
#define FUNC_REAL_PREPROCESS     pffft_real_preprocess
#define FUNC_REAL_FINALIZE_4X4   pffft_real_finalize_4x4
#define FUNC_REAL_FINALIZE       pffft_real_finalize
#define FUNC_ALIGNED_MALLOC      pffft_aligned_malloc
#define FUNC_ALIGNED_FREE        pffft_aligned_free
void pffft_native_transform_pf(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                               pffft_direction_t direction);
void pffft_native_transform_ordered_pf(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                                       pffft_direction_t direction);
void pffft_pf_transform_internal(const PFFFT_Setup* setup, const float* in, float* out, v4sf* work,
                                 pffft_direction_t direction, int ordered);
void pffft_native_zreorder(const PFFFT_Setup* setup, const float* input, float* output, pffft_direction_t direction);
void pffft_cplx_finalize(int n, const v4sf* in, v4sf* out, const v4sf* e);
void pffft_cplx_preprocess(int n, const v4sf* in, v4sf* out, const v4sf* e);
/* the setup code, the convolutions and the twiddle tables compile here
   too, unused: static functions of the shared headers */
#if defined(__GNUC__) || defined(__clang__) /* clang-cl too */
#pragma GCC diagnostic ignored "-Wunused-function"
#endif
#if defined(_MSC_VER) && !defined(__clang__)
#pragma warning(disable : 4505) /* unreferenced function with internal linkage */
#endif
#include "pffft_priv_impl.h"
#endif /* PFFFT_PREFETCH */

#elif defined(PFFFT_LINES_TU_PART)
/*
  pffft_lines_tu.c: the transforms of the native 4-lane NEON implementation
  again, with the passes that store whole lines (PF_LINE_STORES,
  pffft_passes_impl.h), under their own names; pffft.c's transform
  functions call pffft_native_transform_ln and
  pffft_native_transform_ordered_ln for a setup with PFFFT_SETUP_LN when
  the buffers allow (pffft_priv_impl.h). As pffft_prefetch_tu.c, so that
  pffft.c compiles the code of a build without them.
*/
#if PFFFT_LINES
#define SETUP_STRUCT             PFFFT_Setup
#define FUNC_TRANSFORM_UNORDRD   pffft_native_transform_ln
#define FUNC_TRANSFORM_ORDERED   pffft_native_transform_ordered_ln
#define FUNC_TRANSFORM_INTERNAL  pffft_ln_transform_internal
#define FUNC_ZREORDER            pffft_zreorder
#define FUNC_CPLX_FINALIZE       pffft_cplx_finalize
#define FUNC_CPLX_PREPROCESS     pffft_cplx_preprocess
#define FUNC_REAL_PREPROCESS_4X4 pffft_real_preprocess_4x4
#define FUNC_REAL_PREPROCESS     pffft_real_preprocess
#define FUNC_REAL_FINALIZE_4X4   pffft_real_finalize_4x4
#define FUNC_REAL_FINALIZE       pffft_real_finalize
#define FUNC_ALIGNED_MALLOC      pffft_aligned_malloc
#define FUNC_ALIGNED_FREE        pffft_aligned_free
void pffft_native_transform_ln(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                               pffft_direction_t direction);
void pffft_native_transform_ordered_ln(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                                       pffft_direction_t direction);
void pffft_ln_transform_internal(const PFFFT_Setup* setup, const float* in, float* out, v4sf* work,
                                 pffft_direction_t direction, int ordered);
void pffft_zreorder(const PFFFT_Setup* setup, const float* input, float* output, pffft_direction_t direction);
void pffft_cplx_finalize(int n, const v4sf* in, v4sf* out, const v4sf* e);
void pffft_cplx_preprocess(int n, const v4sf* in, v4sf* out, const v4sf* e);
#if PFFFT_LINES_HOOKS
void pffft_lines_count(int counter);
#endif
#include "pffft_priv_impl.h"
#endif /* PFFFT_LINES */

#elif defined(PFFFT_V3_TU_PART)
/*
  pffft_v3_tu.c: the transforms of the native 4-lane implementation again,
  compiled for AVX2 and FMA (PFFFT_V3_BUILT, pffft_wide_config.h): the SSE
  code VEX-encoded, with fused multiply-adds, which pffft.c's public
  functions run for a setup with PFFFT_SETUP_V3. Every schedule (breadth
  first, depth first, split) and the complex finalize and preprocess are
  compiled here, so that a setup's results do not depend on its schedule
  more than the native code's do, and zreorder, so that this code calls
  none of pffft.c's. Setup, convolutions and validation are pffft.c's.
  Every function gets the prefix pffft_v3_,
  which tests/check_isa_baseline.py admits only after the CPU check;
  pffft.c calls these only after pffft_x86_probe_wide() found AVX2 and FMA.
*/
#if PFFFT_V3_BUILT
#if defined(_MSC_VER) && !defined(__clang__)
#if !defined(__AVX2__)
#error "pffft_v3_tu.c must be compiled with /arch:AVX2"
#endif
/* as in pffft_wide_tu.c: MSVC's inline cosl() and sinl() compiled here
   could be the copies the linker keeps for pffft.c (no setup code is
   compiled here; this keeps it so) */
#define cosl(x) cos(x)
#define sinl(x) sin(x)
#endif
#define SETUP_STRUCT        PFFFT_Setup
#define FUNC_ALIGNED_MALLOC pffft_aligned_malloc
#define FUNC_ALIGNED_FREE   pffft_aligned_free
#if defined(_MSC_VER) && !defined(__clang__)
/* wrapped below: MSVC leaves the upper halves of the ymm registers as its
   code (auto-vectorized loops) left them */
#define PF_V3_WRAPPED 1
#endif
#define PF_PASS_PREFIX pffft_v3_

/* everything below is compiled for AVX2 and FMA, as the 8-lane backend
   (pffft_wide_impl.h); MSVC compiles the whole file so (/arch:AVX2) */
#include <immintrin.h>
#if defined(_MSC_VER) && !defined(__clang__)
#elif defined(__clang__)
#pragma clang attribute push(__attribute__((target("avx2,fma"))), apply_to = function)
#else
#pragma GCC push_options
#pragma GCC target("avx2,fma")
#endif
/* the multiply-adds of pf_sse1_float.h, fused: simd/pf_float.h was
   included before the target was set, so it chose the unfused ones (and a
   target pragma does not define __FMA__ for Clang). The other operations
   are built on these (VCPLXMUL, SVCPLXMUL_NEGI, SVMADD). */
#undef VMADD
#undef VMSUB
#undef VMSUBR
#define VMADD(a, b, c)  _mm_fmadd_ps(a, b, c)
#define VMSUB(a, b, c)  _mm_fnmadd_ps(a, b, c)
#define VMSUBR(a, b, c) _mm_fmsub_ps(a, b, c)
#include "pffft_v3_impl.h"
#if defined(_MSC_VER) && !defined(__clang__)
void pffft_v3_transform(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                        pffft_direction_t direction);
void pffft_v3_transform_ordered(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                                pffft_direction_t direction);

void
pffft_v3_transform(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                   pffft_direction_t direction) {
    pffft_v3_transform_body(setup, input, output, work, direction);
    _mm256_zeroupper();
}

void
pffft_v3_transform_ordered(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                           pffft_direction_t direction) {
    pffft_v3_transform_ordered_body(setup, input, output, work, direction);
    _mm256_zeroupper();
}
#elif defined(__clang__)
#pragma clang attribute pop
#else
#pragma GCC pop_options
#endif
#endif /* PFFFT_V3_BUILT */

#else /* PFFFT_WIDE_TU_PART, PFFFT_PREFETCH_TU_PART, PFFFT_LINES_TU_PART, PFFFT_V3_TU_PART */

/* have code comparable with this definition */
#define SETUP_STRUCT PFFFT_Setup
#if PFFFT_WIDE
/* the public functions below dispatch to these or to the 8-lane backend */
#define FUNC_NEW_SETUP            pffft_native_new_setup
#define FUNC_DESTROY              pffft_native_destroy_setup
#define FUNC_TRANSFORM_UNORDRD    pffft_native_transform
#define FUNC_TRANSFORM_ORDERED    pffft_native_transform_ordered
#define FUNC_ZREORDER             pffft_native_zreorder
#define FUNC_ZCONVOLVE_ACCUMULATE pffft_native_zconvolve_accumulate
#define FUNC_ZCONVOLVE            pffft_native_zconvolve
#define FUNC_ZCONVERT_ZP          pffft_native_zconvert_zp
#define FUNC_ZCONVOLVE_ZP         pffft_native_zconvolve_zp
#define FUNC_ZCONVOLVE_SCALE      pffft_native_zconvolve_scale
PFFFT_Setup* pffft_native_new_setup(int N, pffft_transform_t transform, int depth_first, int split,
                                    unsigned long long split_max_bytes);
void pffft_native_destroy_setup(PFFFT_Setup* setup);
void pffft_native_transform(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                            pffft_direction_t direction);
void pffft_native_transform_ordered(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                                    pffft_direction_t direction);
void pffft_native_zreorder(const PFFFT_Setup* setup, const float* input, float* output, pffft_direction_t direction);
void pffft_native_zconvolve_accumulate(const PFFFT_Setup* setup, const float* dft_a, const float* dft_b, float* dft_ab,
                                       float scaling);
void pffft_native_zconvolve_scale(const PFFFT_Setup* setup, const float* dft_a, const float* dft_b, float* dft_ab,
                                  float scaling);
void pffft_native_zconvolve(const PFFFT_Setup* setup, const float* dft_a, const float* dft_b, float* dft_ab);
int pffft_native_zconvert_zp(const PFFFT_Setup* setup, const float* in, float* out, float scaling);
int pffft_native_zconvolve_zp(const PFFFT_Setup* setup, const float* dft_x, const float* dft_hzp, float* dft_ab);
#if PFFFT_V3_BUILT
/* pffft_v3_tu.c */
void pffft_v3_transform(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                        pffft_direction_t direction);
void pffft_v3_transform_ordered(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                                pffft_direction_t direction);
#endif
#if PFFFT_PREFETCH
/* pffft_prefetch_tu.c */
void pffft_native_transform_pf(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                               pffft_direction_t direction);
void pffft_native_transform_ordered_pf(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                                       pffft_direction_t direction);
#endif
#else
PFFFT_Setup* pffft_native_new_setup(int N, pffft_transform_t transform, int depth_first, int split,
                                    unsigned long long split_max_bytes);
#if PFFFT_LINES
/* pffft_lines_tu.c */
void pffft_native_transform_ln(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                               pffft_direction_t direction);
void pffft_native_transform_ordered_ln(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                                       pffft_direction_t direction);
#if PFFFT_LINES_HOOKS
void pffft_lines_count(int counter);
#endif
#endif
#define FUNC_NEW_SETUP            pffft_native_new_setup
#define FUNC_DESTROY              pffft_destroy_setup
#define FUNC_TRANSFORM_UNORDRD    pffft_transform
#define FUNC_TRANSFORM_ORDERED    pffft_transform_ordered
#define FUNC_ZREORDER             pffft_zreorder
#define FUNC_ZCONVOLVE_ACCUMULATE pffft_zconvolve_accumulate
#define FUNC_ZCONVOLVE            pffft_zconvolve
#define FUNC_ZCONVERT_ZP          pffft_zconvert_zp
#define FUNC_ZCONVOLVE_ZP         pffft_zconvolve_zp
#define FUNC_ZCONVOLVE_SCALE      pffft_zconvolve_scale
#endif

#define FUNC_ALIGNED_MALLOC      pffft_aligned_malloc
#define FUNC_ALIGNED_FREE        pffft_aligned_free
#define FUNC_SIMD_SIZE           pffft_simd_size
#define FUNC_MIN_FFT_SIZE        pffft_min_fft_size
#define FUNC_IS_VALID_SIZE       pffft_is_valid_size
#define FUNC_NEAREST_SIZE        pffft_nearest_transform_size
#define FUNC_SIMD_ARCH           pffft_simd_arch
#define FUNC_VALIDATE_SIMD_A     validate_pffft_simd
#define FUNC_VALIDATE_SIMD_EX    validate_pffft_simd_ex

#define FUNC_CPLX_FINALIZE       pffft_cplx_finalize
#define FUNC_CPLX_PREPROCESS     pffft_cplx_preprocess
#define FUNC_REAL_PREPROCESS_4X4 pffft_real_preprocess_4x4
#define FUNC_REAL_PREPROCESS     pffft_real_preprocess
#define FUNC_REAL_FINALIZE_4X4   pffft_real_finalize_4x4
#define FUNC_REAL_FINALIZE       pffft_real_finalize
#define FUNC_TRANSFORM_INTERNAL  pffft_transform_internal

/* Internal symbols retained by the original single-precision implementation. */
void pffft_transform_internal(const PFFFT_Setup* setup, const float* in, float* out, v4sf* work,
                              pffft_direction_t direction, int ordered);
#if SIMD_SZ == 4
void pffft_cplx_finalize(int n, const v4sf* in, v4sf* out, const v4sf* e);
void pffft_cplx_preprocess(int n, const v4sf* in, v4sf* out, const v4sf* e);
#endif
#include "pffft_priv_impl.h"
#if PFFFT_V3_INCLUDED
/* the copy of pffft_v3_tu.c in this file, whose baseline has AVX2 and FMA:
   the native transforms again, with the 256-bit kernels of the last complex
   pass, for the setups that run one. The native code, which the other
   setups run, has no test for them */
#include <immintrin.h>
#define PF_SECOND_COPY        1
#define PFFFT_VARIANT_TU_PART 1
#define PFFFT_V3_TU_PART      1
#define PF_PASS_PREFIX        pffft_v3n_
#include "pffft_v3_impl.h"
#undef PFFFT_VARIANT_TU_PART
#undef PFFFT_V3_TU_PART
#undef PF_SECOND_COPY
#endif

int
pffft_setup_simd_size(const PFFFT_Setup* setup) {
    return setup->kind == PFFFT_SETUP_KIND_W8 ? 8 : SIMD_SZ;
}

int
pffft_internal_depth_first_levels(const PFFFT_Setup* setup) {
    return setup->df_levels > 0 ? setup->df_levels : 0;
}

int
pffft_internal_split_levels(const PFFFT_Setup* setup) {
    return setup->df_levels < 0 ? -setup->df_levels : 0;
}

int
pffft_internal_pass_config(int which) {
    /* in the order of the PFFFT_PASS_CONFIG_* numbers */
    static const int config[PFFFT_PASS_CONFIG_COUNT] = {PFFFT_TERMINAL_RADIX8 ? 1 : 0, PFFFT_INPLACE_FIRST_PASS ? 1 : 0,
                                                        PFFFT_DEPTH_FIRST ? 1 : 0, PFFFT_SPLIT ? 1 : 0};
    return which >= 0 && which < PFFFT_PASS_CONFIG_COUNT ? config[which] : -1;
}

unsigned long long
pffft_internal_pass_limit(int which) {
    /* in the order of the PFFFT_PASS_LIMIT_* numbers; the split limits in
       that of the PFFFT_SPLIT_CPU_* kinds, read as pffft_split_max_bytes()
       reads them (a signed limit, negative: never), the others as their
       users compare them (unsigned) */
#define PFFFT_SPLIT_LIMIT(x) ((long long)(x) < 0 ? ~0ull : (unsigned long long)(long long)(x))
    static const unsigned long long limits[PFFFT_PASS_LIMIT_COUNT] = {
        (unsigned long long)(PFFFT_DEPTH_FIRST_MIN_BYTES),
        (unsigned long long)(PFFFT_DEPTH_FIRST_MIN_BYTES_INTEL),
        (unsigned long long)(PFFFT_DEPTH_FIRST_MIN_BYTES_AMD),
        (unsigned long long)(PFFFT_DEPTH_FIRST_MIN_BYTES_ARM_A53),
        (unsigned long long)(PFFFT_DEPTH_FIRST_MIN_BYTES_WIDE),
        (unsigned long long)(PFFFT_DEPTH_FIRST_LEAF_BYTES),
        PFFFT_SPLIT_LIMIT(PFFFT_SPLIT_MAX_BYTES_REAL),
        PFFFT_SPLIT_LIMIT(PFFFT_SPLIT_MAX_BYTES_REAL_INTEL),
        PFFFT_SPLIT_LIMIT(PFFFT_SPLIT_MAX_BYTES_REAL_AMD),
        PFFFT_SPLIT_LIMIT(PFFFT_SPLIT_MAX_BYTES_REAL_ARM_A53),
        PFFFT_SPLIT_LIMIT(PFFFT_SPLIT_MAX_BYTES_COMPLEX),
        PFFFT_SPLIT_LIMIT(PFFFT_SPLIT_MAX_BYTES_COMPLEX_INTEL),
        PFFFT_SPLIT_LIMIT(PFFFT_SPLIT_MAX_BYTES_COMPLEX_AMD),
        PFFFT_SPLIT_LIMIT(PFFFT_SPLIT_MAX_BYTES_COMPLEX_ARM_A53),
        (unsigned long long)(PFFFT_REAL_RADIX6_MAX_BYTES),
        (unsigned long long)(PFFFT_REAL_RADIX6_MAX_BYTES_WIDE),
    };
#undef PFFFT_SPLIT_LIMIT
    return which >= 0 && which < PFFFT_PASS_LIMIT_COUNT ? limits[which] : 0;
}

const int*
pffft_internal_plan(const PFFFT_Setup* setup, int* count) {
    /* ifac: N, the number of passes, their radices */
    *count = setup->ifac[1];
    return setup->ifac + 2;
}

/* the PFFFT_DF_* value of the PFFFT_BACKEND_* flags */
static int
pffft_backend_depth_first(int backend) {
    return (backend & PFFFT_BACKEND_DEPTH_FIRST)     ? PFFFT_DF_ON
           : (backend & PFFFT_BACKEND_BREADTH_FIRST) ? PFFFT_DF_OFF
                                                     : PFFFT_DF_AUTO;
}

/* the PFFFT_SPLIT_* value of the PFFFT_BACKEND_* flags: PFFFT_BACKEND_SPLIT
   wins over PFFFT_BACKEND_NO_SPLIT and PFFFT_BACKEND_BREADTH_FIRST, which
   leave a setup unsplit */
static int
pffft_backend_split(int backend) {
    return (backend & PFFFT_BACKEND_SPLIT)                                      ? PFFFT_SPLIT_ON
           : (backend & (PFFFT_BACKEND_NO_SPLIT | PFFFT_BACKEND_BREADTH_FIRST)) ? PFFFT_SPLIT_OFF
                                                                                : PFFFT_SPLIT_AUTO;
}

/* the PFFFT_DF_* value of the flags in their order (pffft_internal.h): an
   explicit PFFFT_BACKEND_DEPTH_FIRST first, then a forced split, which
   leaves out the depth-first choice by size, then the others */
static int
pffft_backend_schedule(int backend) {
    const int depth_first = pffft_backend_depth_first(backend);
    return depth_first == PFFFT_DF_AUTO && pffft_backend_split(backend) == PFFFT_SPLIT_ON ? PFFFT_DF_OFF : depth_first;
}

/* the flags added to a PFFFT_BACKEND_* backend */
#define PFFFT_BACKEND_MODIFIERS                                                                                        \
    (PFFFT_BACKEND_DEPTH_FIRST | PFFFT_BACKEND_BREADTH_FIRST | PFFFT_BACKEND_PREFETCH | PFFFT_BACKEND_NO_PREFETCH      \
     | PFFFT_BACKEND_SPLIT | PFFFT_BACKEND_NO_SPLIT | PFFFT_BACKEND_LINES | PFFFT_BACKEND_NO_LINES | PFFFT_BACKEND_V3  \
     | PFFFT_BACKEND_NO_V3 | PFFFT_BACKEND_RI | PFFFT_BACKEND_NO_RI)

/* the request of the PFFFT_BACKEND_RI flags: 1 forced on, -1 off, 0 as
   pffft_new_setup() picks it; -2 for both (NULL). PFFFT_BACKEND_RI asks for
   the 4-lane FMA transforms as well (pffft_backend_with_ri()). */
static int
pffft_backend_ri(int backend) {
    const int ri = (backend & PFFFT_BACKEND_RI) != 0, no_ri = (backend & PFFFT_BACKEND_NO_RI) != 0;
    return ri && no_ri ? -2 : ri ? 1 : no_ri ? -1 : 0;
}

/* the backend with PFFFT_BACKEND_V3 added where it asks for the [re | im]
   kernels, which only the 4-lane FMA transforms have */
static int
pffft_backend_with_ri(int backend) {
    return (backend & PFFFT_BACKEND_RI) ? backend | PFFFT_BACKEND_V3 : backend;
}

/* the request of the PFFFT_BACKEND_V3 flags: 1 forced on, -1 off, 0 as
   pffft_new_setup() picks it; -2 for a contradictory request (NULL) */
static int
pffft_backend_v3(int backend) {
    const int v3 = (backend & PFFFT_BACKEND_V3) != 0, no_v3 = (backend & PFFFT_BACKEND_NO_V3) != 0;
    if (v3 && (no_v3 || (backend & ~PFFFT_BACKEND_MODIFIERS) == PFFFT_BACKEND_W8)) {
        return -2;
    }
    return v3 ? 1 : no_v3 ? -1 : 0;
}

/* the prefetch mode of the PFFFT_BACKEND_* flags: 1 forced on, -1 off, 0
   as pffft_new_setup() picks it */
static int
pffft_backend_prefetch(int backend) {
    return (backend & PFFFT_BACKEND_PREFETCH) ? 1 : (backend & PFFFT_BACKEND_NO_PREFETCH) ? -1 : 0;
}

int
pffft_internal_prefetch_passes(const PFFFT_Setup* setup) {
    return (setup->kind & PFFFT_SETUP_PF) != 0;
}

int
pffft_internal_has_prefetch(void) {
    return PFFFT_PREFETCH;
}

#if defined(PFFFT_V3_TU)
/* what pffft_v3_tu.c compiled, as its data says (it has no function where
   it compiles no copy); without the 8-lane backend's configuration nothing
   (the tests' scalar copies of pffft.c are not linked with it) */
#if PFFFT_V3_BUILT
extern const int pffft_v3_tu_built;
#endif
int
pffft_internal_v3_unit_built(void) {
#if PFFFT_V3_BUILT
    return pffft_v3_tu_built;
#else
    return 0;
#endif
}
#endif

#if PFFFT_V3_BUILT && defined(_MSC_VER)
/* pffft.c uses the 4-lane FMA copy: the instruction audit of MSVC images
   requires the copy's entries where the image holds this marker
   (tests/isa_audit.cmake, --require-if-v3), kept by the linker as
   pffft_common.c's ISA marker is */
extern const char pffft_v3_used_marker[];
const char pffft_v3_used_marker[] = "pffft-v3-copy:used";
#pragma comment(linker, "/include:pffft_v3_used_marker")
#endif

int
pffft_internal_baseline_fma(void) {
#if defined(PFFFT_X86_HAVE_FMA)
    return 1;
#else
    return 0;
#endif
}

int
pffft_internal_v3_haswell_ep(void) {
    return PFFFT_V3_ON_HASWELL_X;
}

int
pffft_internal_x86_probe(void) {
    return PFFFT_WIDE;
}

#if !PFFFT_WIDE
/* the line-store mode of the PFFFT_BACKEND_* flags: 1 forced on, -1 off, 0
   as pffft_new_setup() picks it (only builds without the 8-lane backend
   can have them) */
static int
pffft_backend_lines(int backend) {
    return (backend & PFFFT_BACKEND_LINES) ? 1 : (backend & PFFFT_BACKEND_NO_LINES) ? -1 : 0;
}
#endif

int
pffft_internal_line_stores(const PFFFT_Setup* setup) {
    return (setup->kind & PFFFT_SETUP_LN) != 0;
}

int
pffft_internal_has_line_stores(void) {
    return PFFFT_LINES;
}

#if PFFFT_LINES_HOOKS
/* the counters of the line-store transforms (pffft_internal.h), in the
   instrumented library of the tests only */
static unsigned long pffft_lines_counters[PFFFT_LINES_COUNTERS];

void
pffft_lines_count(int counter) {
    (void)__atomic_fetch_add(&pffft_lines_counters[counter], 1ul, __ATOMIC_RELAXED);
}
#endif

unsigned long
pffft_internal_line_store_calls(int counter) {
#if PFFFT_LINES_HOOKS
    return counter >= 0 && counter < PFFFT_LINES_COUNTERS
               ? __atomic_load_n(&pffft_lines_counters[counter], __ATOMIC_RELAXED)
               : 0;
#else
    (void)counter;
    return 0;
#endif
}

int
pffft_internal_line_store_hooks(void) {
    return PFFFT_LINES_HOOKS;
}

int
pffft_internal_v3_passes(const PFFFT_Setup* setup) {
    return (setup->kind & PFFFT_SETUP_V3) != 0;
}

int
pffft_internal_v3_ri(const PFFFT_Setup* setup) {
    return (setup->kind & PFFFT_SETUP_RI) != 0;
}

unsigned long long
pffft_internal_v3_ri_min_bytes(void) {
    return (unsigned long long)(PFFFT_V3_RI_MIN_BYTES);
}

/* the [re | im] kernel calls of one transform with the setup's plan, in a
   setup that has them */
static int
pffft_ri_plan_kernels(const PFFFT_Setup* setup, pffft_direction_t direction) {
    /* the dispatch's conditions (cfftf1_passes_ps()) for
       the last pass of the plan, run once per sub-transform of the
       schedule: a depth-first leaf (4^df_levels of them), a split block
       (the product of the first one or two factors) or the whole one */
    const int nf = setup->ifac[1], ip = nf > 0 ? setup->ifac[nf + 1] : 0;
    int blocks = 1, k;
    if (setup->transform != PFFFT_COMPLEX || !PFFFT_V3_RI_RADIX(ip)) {
        return 0;
    }
    if (setup->df_levels > 0) {
        blocks = 1 << (2 * setup->df_levels);
    } else {
        for (k = 0; k < -setup->df_levels; ++k) {
            blocks *= setup->ifac[2 + k];
        }
    }
    /* a forward plan of one radix-4 pass deinterleaves in it
       (cfftf1_il_ps()) */
    if (direction == PFFFT_FORWARD && nf == 1 && ip == 4) {
        return 0;
    }
    return PFFFT_V3_RI_SIZE(ip, setup->Ncvec / blocks / ip) ? blocks : 0;
}

int
pffft_internal_v3_ri_kernels(const PFFFT_Setup* setup, pffft_direction_t direction) {
    return (setup->kind & PFFFT_SETUP_RI) ? pffft_ri_plan_kernels(setup, direction) : 0;
}

#if defined(PFFFT_V3_RI_HOOKS)
/* the counters of the [re | im] kernels (pffft_internal.h), in the
   instrumented copies of the tests only */
#if defined(_MSC_VER) && !defined(__clang__)
#include <intrin.h>
static volatile long pffft_ri_counters[PFFFT_V3_RI_COUNTERS];

void
pffft_ri_count(int counter) {
    (void)_InterlockedIncrement(&pffft_ri_counters[counter]);
}

static unsigned long
pffft_ri_counter(int counter) {
    return (unsigned long)_InterlockedCompareExchange(&pffft_ri_counters[counter], 0, 0);
}
#else
static unsigned long pffft_ri_counters[PFFFT_V3_RI_COUNTERS];

void
pffft_ri_count(int counter) {
    (void)__atomic_fetch_add(&pffft_ri_counters[counter], 1ul, __ATOMIC_RELAXED);
}

static unsigned long
pffft_ri_counter(int counter) {
    return __atomic_load_n(&pffft_ri_counters[counter], __ATOMIC_RELAXED);
}
#endif
#endif

unsigned long
pffft_internal_v3_ri_calls(int counter) {
#if defined(PFFFT_V3_RI_HOOKS)
    return counter >= 0 && counter < PFFFT_V3_RI_COUNTERS ? pffft_ri_counter(counter) : 0;
#else
    (void)counter;
    return 0;
#endif
}

int
pffft_internal_v3_ri_hooks(void) {
#if defined(PFFFT_V3_RI_HOOKS)
    return 1;
#else
    return 0;
#endif
}

#if defined(PFFFT_V3_RI_HOOKS)
#if PFFFT_V3_BUILT
int pffft_v3_ri_pass_check(int ip, int l1, int form, const float* in, float* ri, float* loop);
#endif

int
pffft_internal_v3_ri_pass(int ip, int l1, int form, const float* in, float* ri, float* loop) {
#if PFFFT_V3
    /* the copy runs only where the CPU has AVX2 and FMA */
    if (l1 < 1 || form < 0 || form > 2 || !pffft_internal_v3_available()) {
        return -1;
    }
#if PFFFT_V3_INCLUDED
    return pffft_v3n_ri_pass_check(ip, l1, form, in, ri, loop);
#else
    return pffft_v3_ri_pass_check(ip, l1, form, in, ri, loop);
#endif
#else
    /* no copy compiled: no pass to run, the outputs untouched */
    (void)ip;
    (void)l1;
    (void)form;
    (void)in;
    (void)ri;
    (void)loop;
    return -1;
#endif
}
#endif

#if defined(__GNUC__)
#define PFFFT_UNLIKELY(c) __builtin_expect((c) != 0, 0)
#else
#define PFFFT_UNLIKELY(c) (c)
#endif

/* depth_first for a setup of N whose depth-first schedule starts at
   buffers of min_bytes (pffft_pass_config.h): PFFFT_DF_AUTO becomes
   PFFFT_DF_OFF for a smaller complex buffer, 8 N bytes */
static int
pffft_df_by_size(int N, pffft_transform_t transform, int depth_first, unsigned long long min_bytes) {
    if (depth_first == PFFFT_DF_AUTO && transform == PFFFT_COMPLEX && N > 0
        && (unsigned long long)N * 2 * sizeof(float) < min_bytes) {
        return PFFFT_DF_OFF;
    }
    return depth_first;
}

/* The Arm CPU probe (pffft_cpu_arm.h): Linux and Android AArch64 with the
   NEON backend, GCC or Clang; -DPFFFT_DISABLE_ARM_CPU_PROBE leaves it
   out, and the setups take the thresholds of other CPUs. */
#if defined(__aarch64__) && defined(__linux__) && defined(__GNUC__) && defined(PFFFT_SIMD_NEON)                        \
    && !defined(PFFFT_DISABLE_ARM_CPU_PROBE)
#define PFFFT_ARM_CPU_PROBE 1
#include "pffft_cpu_arm.h"

/* the class of this system and PFFFT_ARM_ONLY_A53, scanned at the first
   call */
static int pffft_arm_class_cache = PFFFT_ARM_CLASS_UNKNOWN;

static int
pffft_arm_this_info(void) {
    pffft_arm_cpu_ops ops;
    ops.read_cpu_list = pffft_arm_sysfs_cpu_list;
    ops.read_cpu_midr = pffft_arm_sysfs_midr;
    ops.ctx = NULL; /* PFFFT_ARM_SYSFS_CPU */
    return pffft_arm_cached_info(&pffft_arm_class_cache, &ops);
}

static int
pffft_arm_this_class(void) {
    return pffft_arm_this_info() & PFFFT_ARM_CLASS_MASK;
}
#else
#define PFFFT_ARM_CPU_PROBE 0
#endif

int
pffft_internal_arm_class(void) {
#if PFFFT_ARM_CPU_PROBE
    return pffft_arm_this_class();
#else
    return -1;
#endif
}

int
pffft_internal_arm_only_a53(void) {
#if PFFFT_ARM_CPU_PROBE
    return (pffft_arm_this_info() & PFFFT_ARM_ONLY_A53) != 0;
#else
    return -1;
#endif
}

#include "pffft_split_select.h"

#if PFFFT_ARM_CPU_PROBE
/* the split limits' kind of an Arm class (PFFFT_ARM_CLASS_*) */
static int
pffft_arm_split_kind(int cls) {
    return cls == PFFFT_ARM_CLASS_A53 ? PFFFT_SPLIT_CPU_ARM_A53 : PFFFT_SPLIT_CPU_OTHER;
}

/* the split limits' kind of this system (pffft_arm_this_class()); ctx is
   not used */
static int
pffft_arm_split_probe(const void* ctx) {
    (void)ctx;
    return pffft_arm_split_kind(pffft_arm_this_class());
}
#endif

#if PFFFT_LINES
/* the line-store threshold (pffft_pass_config.h) of a transform on
   systems of only Cortex-A53 cores (only_a53) or on others; all ones for
   PFFFT_LINES_NEVER */
static unsigned long long
pffft_lines_min_bytes(pffft_transform_t transform, int only_a53) {
    const long long v =
        transform == PFFFT_REAL
            ? (only_a53 ? (long long)(PFFFT_LINES_MIN_BYTES_REAL_A53) : (long long)(PFFFT_LINES_MIN_BYTES_REAL))
            : (only_a53 ? (long long)(PFFFT_LINES_MIN_BYTES_COMPLEX_A53) : (long long)(PFFFT_LINES_MIN_BYTES_COMPLEX));
    return v < 0 ? ~0ull : (unsigned long long)v;
}

/* whether a transform of the 4-lane setup s runs, in some mode, a pass or
   a finalize that has a line-store form (pffft_passes_impl.h,
   PF_LINE_STORES), on the schedule s has. The ordered complex finalize:
   with an even number of 4x4 blocks and an array of at least
   PFFFT_LINES_FINALIZE_MIN_BYTES, on every schedule. A radix-4 pass, at
   factor k of the plan, with ido = n / (factors 0 .. k) (in vectors for
   real plans, vector pairs for complex ones) and l1 the product of the
   factors before it in its block: real, with ido a multiple of 4 and at
   least 8, on every schedule (the passes of a split block have the ido of
   the breadth-first ones); complex, with ido even, or 1 with l1 even, if
   the schedule runs it through passf4_ps:
     breadth first   every pass (the first one backward); l1 from factor 0
     split, L levels every pass (the first one backward); a block of level
                     j (j <= L) starts at factor j, so l1 runs from factor
                     min(k, L)
     depth first     not the leading pass (deinterleaving forward,
                     decimation in time backward), nor the 'deep' ones
                     after it that run in place, nor the first pass of a
                     leaf of an odd number of passes, which does too; the
                     first 'deep' one (forward, l1 == 1) and the others of
                     the leaf, whose l1 runs from the leaf's first factor
   tests/test_pffft_accuracy.c checks against the passes that run, size by
   size and schedule by schedule (pffft_internal_lines_eligible()). */
static int
pffft_lines_eligible(const PFFFT_Setup* s) {
    const int* ifac = s->ifac;
    const int nf = ifac[1], n = s->Ncvec * (s->transform == PFFFT_REAL ? 2 : 1);
    /* the first factor of a depth-first leaf: after the leading pass and
       the 'deep' ones */
    const int leaf = s->df_levels > 0 ? s->df_levels : 0;
    /* l1 starts again at 1 up to this factor: a block of each split level,
       or the depth-first passes and the leaf */
    const int restart = s->df_levels > 0 ? leaf : -s->df_levels;
    int k, prefix = 1, l1 = 1;
    if (s->transform == PFFFT_COMPLEX && (s->Ncvec / 4) % 2 == 0
        && pffft_array_bytes(s->N, s->transform) >= pffft_lines_finalize_min) {
        return 1;
    }
    for (k = 0; k < nf; ++k) {
        const int ip = ifac[2 + k];
        int ido;
        if (k <= restart) {
            l1 = 1;
        }
        prefix *= ip;
        ido = n / prefix;
        if (ip == 4) {
            if (s->transform == PFFFT_REAL) {
                if (ido % 4 == 0 && ido >= 8) {
                    return 1;
                }
            } else if (!(leaf && (k == 0 || (k < leaf && k != 1) || (k == leaf && (nf - leaf) % 2 != 0)))
                       && (ido % 2 == 0 || (ido == 1 && l1 % 2 == 0))) {
                return 1;
            }
        }
        l1 *= ip;
    }
    return 0;
}

/* whether the new setup s takes the line-store passes: 'mode' as
   pffft_backend_lines() gives it; for 0, by the size and, where the
   thresholds of the systems differ for it and a pass of its schedule can
   use them, by the system (only then scanned) */
static int
pffft_lines_wanted(const PFFFT_Setup* s, int mode) {
    const int N = s->N;
    const pffft_transform_t transform = s->transform;
    const unsigned long long bytes = pffft_array_bytes(N, transform);
    const unsigned long long other = pffft_lines_min_bytes(transform, 0), a53 = pffft_lines_min_bytes(transform, 1);
    if (mode) {
        return mode > 0;
    }
    if ((bytes < other && bytes < a53) || !pffft_lines_eligible(s)) {
        return 0;
    }
    if (bytes >= other && bytes >= a53) {
        return 1;
    }
    return bytes >= pffft_lines_min_bytes(transform, (pffft_arm_this_info() & PFFFT_ARM_ONLY_A53) != 0);
}
#endif

int
pffft_internal_lines_eligible(const PFFFT_Setup* setup) {
#if PFFFT_LINES
    return pffft_lines_eligible(setup); /* (every setup is native here) */
#else
    (void)setup;
    return -1;
#endif
}

unsigned long long
pffft_internal_lines_min_bytes(pffft_transform_t transform, int only_a53) {
#if PFFFT_LINES
    return pffft_lines_min_bytes(transform, only_a53);
#else
    (void)transform;
    (void)only_a53;
    return ~0ull;
#endif
}

unsigned long long
pffft_internal_lines_finalize_min_bytes(void) {
    return pffft_lines_finalize_min;
}

/* whether a setup of N for 'transform' can exist: a known transform and a
   valid size. pffft_new_setup_with() checks it first, so that the split
   and depth-first lookups never factor a size without a plan, nor probe
   the CPU for a setup that fails */
static int
pffft_setup_valid(int N, pffft_transform_t transform) {
    return (transform == PFFFT_REAL || transform == PFFFT_COMPLEX) && pffft_is_valid_size(N, transform);
}

/* the split limit that pffft_internal_new_setup_split() replaces the CPU's
   with, if 'given' */
typedef struct {
    int given;
    unsigned long long max_bytes;
} pffft_split_limit;

#if PFFFT_SPLIT && (SIMD_SZ == 4)
/* the plan of a setup of N on 'lanes' lanes (4, or 8 for the 8-lane
   backend, whose plans the factor functions here compute the same way):
   its number of passes, 0 without a plan, its first factor and whether
   the split may take it under PFFFT_SPLIT_AUTO (real plans; complex ones
   on 4 lanes that the depth-first schedule does not take) */
static int
pffft_split_plan(int N, pffft_transform_t transform, int lanes, int* first, int* eligible) {
    int ifac[IFAC_MAX_SIZE], k, m, nf;
    const int n = N / lanes;
    if (n <= 0) {
        return 0;
    }
    nf = transform == PFFFT_REAL ? rffti1_factors(n, lanes, ifac) : cffti1_factors(n, ifac);
    for (k = 0, m = 1; k < nf; ++k) {
        m *= ifac[2 + k];
    }
    if (m != n) {
        return 0;
    }
    *first = ifac[2];
    *eligible = transform == PFFFT_REAL || lanes == 4;
#if PFFFT_DEPTH_FIRST
    if (transform == PFFFT_COMPLEX && cfft_df_top(ifac, PFFFT_DF_TOP)) {
        *eligible = 0;
    }
#endif
    return nf;
}
#endif

/* the split limit of a setup of N on 'lanes' lanes: 'limit' if given, else
   that of the CPU's kind among kinds[0] .. kinds[count - 1] (count 2 or
   3). *kind is that kind if known (>= 0); else probe(ctx) finds it, but only
   where the kinds can give the setup different split levels: not with
   PFFFT_SPLIT 0, nor for another mode than PFFFT_SPLIT_AUTO, nor where the
   limits agree, nor where they decide the same for the array and for a
   block of it with any first factor, nor (the plan factored last) where
   they give its plan the same levels. N and transform are valid
   (pffft_setup_valid()). */
static unsigned long long
pffft_split_limit_for(int N, pffft_transform_t transform, int lanes, int split, const pffft_split_limit* limit,
                      const int* kinds, int count, int* kind, int (*probe)(const void*), const void* ctx) {
    const unsigned long long l0 = pffft_split_max_bytes(transform, kinds[0]);
    const unsigned long long l1 = pffft_split_max_bytes(transform, kinds[1]);
    const unsigned long long l2 = count > 2 ? pffft_split_max_bytes(transform, kinds[2]) : l1;
    if (limit->given) {
        return limit->max_bytes;
    }
    if (*kind >= 0) {
        return pffft_split_max_bytes(transform, *kind);
    }
    if (!PFFFT_SPLIT || split != PFFFT_SPLIT_AUTO || (l0 == l1 && l1 == l2)) {
        return l0;
    }
#if PFFFT_SPLIT && (SIMD_SZ == 4)
    {
        const unsigned long long bytes = pffft_array_bytes(N, transform);
        const unsigned s0 = pffft_split_signature(bytes, l0);
        int nf, first = 0, eligible = 0, d0;
        if (s0 == pffft_split_signature(bytes, l1) && s0 == pffft_split_signature(bytes, l2)) {
            return l0;
        }
        nf = pffft_split_plan(N, transform, lanes, &first, &eligible);
        d0 = pffft_split_depth(bytes, nf, first, eligible, l0);
        if (d0 == pffft_split_depth(bytes, nf, first, eligible, l1)
            && d0 == pffft_split_depth(bytes, nf, first, eligible, l2)) {
            return l0;
        }
    }
    *kind = probe(ctx);
    return pffft_split_max_bytes(transform, *kind);
#else
    (void)N;
    (void)lanes;
    (void)probe;
    (void)ctx;
    return l0;
#endif
}

#if PFFFT_WIDE

#include "pffft_wide_select.h"
#if defined(PFFFT_WIDE_SEPARATE)
#include "pffft_wide_api.h"
#else
#include "pffft_wide_impl.h"
#endif
/* <intrin.h> for MSVC and clang-cl, whose <cpuid.h> __cpuid macro clashes with it */
#if defined(_MSC_VER)
#include <intrin.h>
#else
#include <cpuid.h>
#endif

static void
pffft_x86_cpuid(void* ctx, unsigned leaf, unsigned subleaf, unsigned* r) {
    (void)ctx;
#if defined(_MSC_VER)
    {
        int v[4];
        __cpuidex(v, (int)leaf, (int)subleaf);
        r[0] = (unsigned)v[0];
        r[1] = (unsigned)v[1];
        r[2] = (unsigned)v[2];
        r[3] = (unsigned)v[3];
    }
#else
    unsigned a, b, c, d;
    __cpuid_count(leaf, subleaf, a, b, c, d);
    r[0] = a;
    r[1] = b;
    r[2] = c;
    r[3] = d;
#endif
}

/* a setup of the native implementation, with PFFFT_SETUP_V3 if 'v3'
   (pffft_x86_v3_select()) and then PFFFT_SETUP_RI if 'ri', else with
   PFFFT_SETUP_PF as 'prefetch' (pffft_backend_prefetch()) asks; ops reads
   the CPU */
static PFFFT_Setup*
pffft_native_setup(int N, pffft_transform_t transform, int depth_first, int split, unsigned long long split_max_bytes,
                   int prefetch, int v3, int ri, const pffft_x86_cpu_ops* ops) {
    PFFFT_Setup* s = pffft_native_new_setup(N, transform, depth_first, split, split_max_bytes);
#if PFFFT_V3
    if (s && v3) {
        s->kind |= PFFFT_SETUP_V3 | (ri ? PFFFT_SETUP_RI : 0); /* without prefetches */
        if (pffft_internal_v3_ri_kernels(s, PFFFT_FORWARD) || pffft_internal_v3_ri_kernels(s, PFFFT_BACKWARD)) {
            s->kind |= PFFFT_SETUP_RI_LAST;
        }
        return s;
    }
#else
    (void)v3;
#endif
    (void)ri;
#if PFFFT_PREFETCH
    /* depth-first setups run other passes (pffft_passes_impl.h); split
       ones prefetch as the others do */
    if (s && prefetch >= 0 && s->df_levels <= 0
        && (prefetch > 0
            || pffft_x86_prefetch_passes(ops, 2 * (unsigned long long)s->Ncvec * sizeof(v4sf),
                                         transform == PFFFT_REAL))) {
        s->kind |= PFFFT_SETUP_PF;
    }
#else
    (void)prefetch;
    (void)ops;
#endif
    return s;
}

static unsigned long long
pffft_x86_xgetbv(void* ctx, unsigned index) {
    (void)ctx;
#if defined(_MSC_VER) && !defined(__clang__)
    return _xgetbv(index);
#else
    {
        unsigned lo, hi;
        /* xgetbv, spelled out for assemblers that do not know it */
        // NOLINTNEXTLINE(portability-no-assembler) -- baseline dispatch reads XCR0 without enabling AVX.
        __asm__ __volatile__(".byte 0x0f, 0x01, 0xd0" : "=a"(lo), "=d"(hi) : "c"(index));
        return ((unsigned long long)hi << 32) | lo;
    }
#endif
}

#if defined(PFFFT_DISABLE_FMA)
#define PFFFT_W8_NEED_FMA 0
#else
#define PFFFT_W8_NEED_FMA 1
#endif

/* the CPU itself; pffft_new_setup_with() reads it through a cache
   (pffft_x86_cache_ops()) */
static void
pffft_x86_this_cpu(pffft_x86_cpu_ops* ops) {
    ops->cpuid = pffft_x86_cpuid;
    ops->xgetbv = pffft_x86_xgetbv;
    ops->ctx = NULL;
}

/* -1 if the CPU that ops reads cannot run the 8-lane backend, else its
   PFFFT_X86_WIDE_* class with the build options applied; *l2 receives the
   L2 size the inferred class needs (0 otherwise or when unknown), *vendor
   the PFFFT_X86_VENDOR_* of the CPU in either case */
static int
pffft_wide_cpu_class_of(const pffft_x86_cpu_ops* ops, unsigned long long* l2, int* vendor) {
    pffft_x86_cpu_id id;
    int cls;
    *l2 = 0;
    cls = pffft_x86_probe_wide(ops, PFFFT_W8_NEED_FMA, &id);
    *vendor = id.vendor;
    if (!cls) {
        return -1;
    }
    cls = pffft_x86_wide_class(&id);
#if defined(PFFFT_WIDE_UNKNOWN_CPUS)
    /* research: the Zen 3 table for every AVX2 CPU, whatever its class */
    if (cls != PFFFT_X86_WIDE_ZEN3) {
        cls = PFFFT_X86_WIDE_ZEN3;
    }
#elif !defined(PFFFT_WIDE_INFERRED)
    /* not measured: 4 lanes unless the build opts in */
    if (cls == PFFFT_X86_WIDE_INFERRED) {
        cls = PFFFT_X86_WIDE_OFF;
    }
#endif
    if (cls == PFFFT_X86_WIDE_INFERRED) {
        *l2 = pffft_x86_l2_bytes(ops, &id);
    }
    return cls;
}

/* the PFFFT_X86_VENDOR_* of the CPU that ops reads */
static int
pffft_x86_vendor_of(const pffft_x86_cpu_ops* ops) {
    pffft_x86_cpu_id id;
    (void)pffft_x86_probe_wide(ops, PFFFT_W8_NEED_FMA, &id);
    return id.vendor;
}

/* the PFFFT_X86_VENDOR_* of the CPU that ops (a pffft_x86_cpu_ops) reads,
   as pffft_split_limit_for() probes it */
static int
pffft_x86_split_probe(const void* ops) {
    return pffft_x86_vendor_of((const pffft_x86_cpu_ops*)ops);
}

int
pffft_internal_v3_available(void) {
#if PFFFT_V3
    pffft_x86_cpu_ops ops;
    pffft_x86_this_cpu(&ops);
    return pffft_x86_probe_wide(&ops, 1, NULL);
#else
    return 0;
#endif
}

int
pffft_internal_v3_limits(unsigned long long* min_bytes, unsigned long long* max_bytes) {
#if PFFFT_V3
    *min_bytes = pffft_x86_v3_min_bytes;
    *max_bytes = pffft_x86_v3_max_bytes;
    return 1;
#else
    *min_bytes = 0;
    *max_bytes = 0;
    return 0;
#endif
}

/* depth_first for a 4-lane setup of N, by the threshold of the CPU's
   vendor (pffft_df_min_bytes_native()). vendor: PFFFT_X86_VENDOR_*, or -1
   if the CPU has not been probed yet; then it is, if the decision depends
   on it: the default schedule of a complex setup between the smallest and
   the largest threshold, at a size that the 8-lane backend supports.
   pffft_wide_cpu_class_of() has probed those already, unless the 4-lane
   backend was forced. The other sizes keep the other schedule: with N not
   a multiple of 64, N / 4 has two or three factors 2, so the plan has one
   radix-4 pass at most, and where that comes first, the plan is 4 or 4,
   6, too short for the depth-first schedule (cfft_df_top()). */
static int
pffft_native_df(int N, pffft_transform_t transform, int depth_first, int* vendor, const pffft_x86_cpu_ops* ops) {
    if (!PFFFT_DEPTH_FIRST || depth_first != PFFFT_DF_AUTO || transform != PFFFT_COMPLEX || N <= 0) {
        return depth_first;
    }
    if (*vendor < 0) {
        if (!pffft_wide_supports(N, transform)) {
            return PFFFT_DF_OFF;
        }
        const unsigned long long bytes = (unsigned long long)N * 2 * sizeof(float);
        const unsigned long long intel = pffft_df_min_bytes_native(PFFFT_X86_VENDOR_INTEL);
        const unsigned long long amd = pffft_df_min_bytes_native(PFFFT_X86_VENDOR_AMD);
        const unsigned long long other = pffft_df_min_bytes_native(PFFFT_X86_VENDOR_OTHER);
        if (bytes < intel && bytes < amd && bytes < other) {
            return PFFFT_DF_OFF;
        }
        if (bytes >= intel && bytes >= amd && bytes >= other) {
            return depth_first;
        }
        *vendor = pffft_x86_vendor_of(ops);
    }
    return pffft_df_by_size(N, transform, depth_first, pffft_df_min_bytes_native(*vendor));
}

#if PFFFT_X86_VENDOR_OTHER != PFFFT_SPLIT_CPU_OTHER || PFFFT_X86_VENDOR_INTEL != PFFFT_SPLIT_CPU_INTEL                 \
    || PFFFT_X86_VENDOR_AMD != PFFFT_SPLIT_CPU_AMD
#error "the split limits' CPU kinds must be the x86 vendors"
#endif

/* split for a setup of N on 'lanes' lanes (pffft_split_by_size()) by
   'limit' if given, else by the limit of the CPU's vendor
   (pffft_split_limit_for()), which *max_bytes receives (for a second
   level). *vendor: PFFFT_X86_VENDOR_*, or -1 if the CPU has not been
   probed yet; then ops reads it, if the vendor can change the split. */
static int
pffft_x86_split(int N, pffft_transform_t transform, int lanes, int split, const pffft_split_limit* limit, int* vendor,
                const pffft_x86_cpu_ops* ops, unsigned long long* max_bytes) {
    static const int kinds[3] = {PFFFT_SPLIT_CPU_OTHER, PFFFT_SPLIT_CPU_INTEL, PFFFT_SPLIT_CPU_AMD};
    *max_bytes = pffft_split_limit_for(N, transform, lanes, split, limit, kinds, 3, vendor, pffft_x86_split_probe, ops);
    return pffft_split_by_size(N, transform, split, *max_bytes);
}

/* cpu: the pffft_x86_cpu_ops that read the CPU, or NULL for this one */
static PFFFT_Setup*
pffft_new_setup_with(int N, pffft_transform_t transform, int backend, const pffft_split_limit* limit, const void* cpu) {
    const int depth_first = pffft_backend_schedule(backend), prefetch = pffft_backend_prefetch(backend);
    const int ri_request = pffft_backend_ri(backend);
    const int v3_request = pffft_backend_v3(pffft_backend_with_ri(backend));
    int split = pffft_backend_split(backend);
    int vendor = -1; /* PFFFT_X86_VENDOR_* once the CPU is probed */
    unsigned long long max_bytes;
    int df, v3 = 0, ri = 0;
    /* the CPU, each value read once for all the decisions of this setup */
    pffft_x86_cpu_ops this_cpu, ops;
    pffft_x86_cpuid_cache cache;
    if (!pffft_setup_valid(N, transform) || v3_request == -2 || ri_request == -2 || (!PFFFT_V3 && v3_request > 0)) {
        return NULL; /* before the CPU probes */
    }
    if (!cpu) {
        pffft_x86_this_cpu(&this_cpu);
        cpu = &this_cpu;
    }
    pffft_x86_cache_ops((const pffft_x86_cpu_ops*)cpu, &cache, &ops);
    backend &= ~PFFFT_BACKEND_MODIFIERS;
    if (v3_request > 0) {
        backend = PFFFT_BACKEND_NATIVE; /* PFFFT_BACKEND_AUTO too */
    }
    if (backend != PFFFT_BACKEND_NATIVE) {
        unsigned long long l2 = 0;
        const int cls = pffft_wide_supports(N, transform) ? pffft_wide_cpu_class_of(&ops, &l2, &vendor) : -1;
        const int w8_df = pffft_df_by_size(N, transform, depth_first, PFFFT_DEPTH_FIRST_MIN_BYTES_WIDE);
        int w8 = cls >= 0 && backend == PFFFT_BACKEND_W8;
#if defined(PFFFT_WIDE_ALL_SIZES)
        /* benchmarking: every supported size on every capable CPU */
        w8 = cls >= 0;
#endif
        if (backend == PFFFT_BACKEND_W8 && cls < 0) {
            return NULL;
        }
        if (w8 || (cls >= 0 && pffft_wide_default(N, transform, cls, l2))) {
            /* an allocation failure is reported, not retried with the other backend */
            split = pffft_x86_split(N, transform, 8, split, limit, &vendor, &ops, &max_bytes);
            return pffft_w8_new_setup(N, transform, w8_df, split, max_bytes);
        }
    }
#if PFFFT_V3_FUSED
    if (v3_request == 0) {
        /* the native code has the copy's arithmetic, so the copy gives a
           setup nothing but the kernels: by the copy's rule, and only where
           the plan runs one (the others do not read the CPU for it) */
        PFFFT_Setup* s;
        pffft_x86_cpu_id id;
        df = pffft_native_df(N, transform, depth_first, &vendor, &ops);
        split = pffft_x86_split(N, transform, 4, split, limit, &vendor, &ops, &max_bytes);
        s = pffft_native_setup(N, transform, df, split, max_bytes, prefetch, 0, 0, &ops);
        if (s && ri_request == 0
            && (pffft_ri_plan_kernels(s, PFFFT_FORWARD) || pffft_ri_plan_kernels(s, PFFFT_BACKWARD))
            && pffft_x86_v3_select(&ops, pffft_array_bytes(N, transform), 0, 0, PFFFT_PREFETCH, &id) > 0
            && pffft_x86_ri_cpu(&id)) {
            /* (the copy does not prefetch: without PFFFT_SETUP_PF) */
            s->kind = PFFFT_SETUP_KIND_NATIVE | PFFFT_SETUP_V3 | PFFFT_SETUP_RI | PFFFT_SETUP_RI_LAST;
        }
        return s;
    }
#endif
#if PFFFT_V3
    /* the arithmetic first, whatever the schedule */
    {
        pffft_x86_cpu_id id;
        v3 = pffft_x86_v3_select(&ops, pffft_array_bytes(N, transform), transform == PFFFT_REAL, v3_request,
                                 PFFFT_PREFETCH, &id);
        if (v3 < 0) {
            return NULL;
        }
        /* the [re | im] kernels of the last complex pass, where the CPU the
           rule decoded (also for a forced request) is one of
           pffft_x86_ri_cpu()'s */
        ri = v3 > 0 && ri_request >= 0 && (ri_request > 0 || pffft_x86_ri_cpu(&id));
    }
#endif
    df = pffft_native_df(N, transform, depth_first, &vendor, &ops);
    split = pffft_x86_split(N, transform, 4, split, limit, &vendor, &ops, &max_bytes);
    return pffft_native_setup(N, transform, df, split, max_bytes, prefetch, v3, ri, &ops);
}

void
pffft_destroy_setup(PFFFT_Setup* setup) {
    /* both kinds hold the same two allocations */
    pffft_native_destroy_setup(setup);
}

/* the functions of the 4-lane FMA copy that this build uses */
#if PFFFT_V3_INCLUDED
#define PFFFT_V3_TRANSFORM         pffft_v3n_transform
#define PFFFT_V3_TRANSFORM_ORDERED pffft_v3n_transform_ordered
#else
#define PFFFT_V3_TRANSFORM         pffft_v3_transform
#define PFFFT_V3_TRANSFORM_ORDERED pffft_v3_transform_ordered
#endif

void
pffft_transform(const PFFFT_Setup* setup, const float* input, float* output, float* work, pffft_direction_t direction) {
#if PFFFT_PREFETCH
    /* one comparison for a native setup without prefetches, as without
       PFFFT_PREFETCH; with the other setups out of the way (without the
       hint, GCC compiled the native path with another prologue, and
       transforms of 16 to 64 points took 2 to 7% longer on Zen 3) */
    if (PFFFT_UNLIKELY(setup->kind != PFFFT_SETUP_KIND_NATIVE)) {
        if (setup->kind == PFFFT_SETUP_KIND_W8) {
            pffft_w8_transform(setup, input, output, work, direction);
#if PFFFT_V3
        } else if (setup->kind & PFFFT_SETUP_V3) {
            PFFFT_V3_TRANSFORM(setup, input, output, work, direction);
#endif
        } else {
            pffft_native_transform_pf(setup, input, output, work, direction); /* PFFFT_SETUP_PF */
        }
    } else {
        pffft_native_transform(setup, input, output, work, direction);
    }
#elif PFFFT_V3
    if (PFFFT_UNLIKELY(setup->kind != PFFFT_SETUP_KIND_NATIVE)) {
        if (setup->kind == PFFFT_SETUP_KIND_W8) {
            pffft_w8_transform(setup, input, output, work, direction);
        } else {
            PFFFT_V3_TRANSFORM(setup, input, output, work, direction); /* PFFFT_SETUP_V3 */
        }
    } else {
        pffft_native_transform(setup, input, output, work, direction);
    }
#else
    if (setup->kind == PFFFT_SETUP_KIND_W8) {
        pffft_w8_transform(setup, input, output, work, direction);
    } else {
        pffft_native_transform(setup, input, output, work, direction);
    }
#endif
}

void
pffft_transform_ordered(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                        pffft_direction_t direction) {
#if PFFFT_PREFETCH
    /* one comparison for a native setup without prefetches, as without
       PFFFT_PREFETCH; with the other setups out of the way (without the
       hint, GCC compiled the native path with another prologue, and
       transforms of 16 to 64 points took 2 to 7% longer on Zen 3) */
    if (PFFFT_UNLIKELY(setup->kind != PFFFT_SETUP_KIND_NATIVE)) {
        if (setup->kind == PFFFT_SETUP_KIND_W8) {
            pffft_w8_transform_ordered(setup, input, output, work, direction);
#if PFFFT_V3
        } else if (setup->kind & PFFFT_SETUP_V3) {
            PFFFT_V3_TRANSFORM_ORDERED(setup, input, output, work, direction);
#endif
        } else {
            pffft_native_transform_ordered_pf(setup, input, output, work, direction); /* PFFFT_SETUP_PF */
        }
    } else {
        pffft_native_transform_ordered(setup, input, output, work, direction);
    }
#elif PFFFT_V3
    if (PFFFT_UNLIKELY(setup->kind != PFFFT_SETUP_KIND_NATIVE)) {
        if (setup->kind == PFFFT_SETUP_KIND_W8) {
            pffft_w8_transform_ordered(setup, input, output, work, direction);
        } else {
            PFFFT_V3_TRANSFORM_ORDERED(setup, input, output, work, direction); /* PFFFT_SETUP_V3 */
        }
    } else {
        pffft_native_transform_ordered(setup, input, output, work, direction);
    }
#else
    if (setup->kind == PFFFT_SETUP_KIND_W8) {
        pffft_w8_transform_ordered(setup, input, output, work, direction);
    } else {
        pffft_native_transform_ordered(setup, input, output, work, direction);
    }
#endif
}

void
pffft_zreorder(const PFFFT_Setup* setup, const float* input, float* output, pffft_direction_t direction) {
    if (setup->kind == PFFFT_SETUP_KIND_W8) {
        pffft_w8_zreorder(setup, input, output, direction);
    } else {
        pffft_native_zreorder(setup, input, output, direction);
    }
}

void
pffft_zconvolve_accumulate(const PFFFT_Setup* setup, const float* dft_a, const float* dft_b, float* dft_ab,
                           float scaling) {
    if (setup->kind == PFFFT_SETUP_KIND_W8) {
        pffft_w8_zconvolve_accumulate(setup, dft_a, dft_b, dft_ab, scaling);
    } else {
        pffft_native_zconvolve_accumulate(setup, dft_a, dft_b, dft_ab, scaling);
    }
}

void
pffft_zconvolve_scale(const PFFFT_Setup* setup, const float* dft_a, const float* dft_b, float* dft_ab, float scaling) {
    if (setup->kind == PFFFT_SETUP_KIND_W8) {
        pffft_w8_zconvolve_scale(setup, dft_a, dft_b, dft_ab, scaling);
    } else {
        pffft_native_zconvolve_scale(setup, dft_a, dft_b, dft_ab, scaling);
    }
}

void
pffft_zconvolve(const PFFFT_Setup* setup, const float* dft_a, const float* dft_b, float* dft_ab) {
    if (setup->kind == PFFFT_SETUP_KIND_W8) {
        pffft_w8_zconvolve(setup, dft_a, dft_b, dft_ab);
    } else {
        pffft_native_zconvolve(setup, dft_a, dft_b, dft_ab);
    }
}

int
pffft_zconvert_zp(const PFFFT_Setup* setup, const float* in, float* out, float scaling) {
    if (setup->kind == PFFFT_SETUP_KIND_W8) {
        return pffft_w8_zconvert_zp(setup, in, out, scaling);
    }
    return pffft_native_zconvert_zp(setup, in, out, scaling);
}

int
pffft_zconvolve_zp(const PFFFT_Setup* setup, const float* dft_x, const float* dft_hzp, float* dft_ab) {
    if (setup->kind == PFFFT_SETUP_KIND_W8) {
        return pffft_w8_zconvolve_zp(setup, dft_x, dft_hzp, dft_ab);
    }
    return pffft_native_zconvolve_zp(setup, dft_x, dft_hzp, dft_ab);
}

#else /* PFFFT_WIDE */

/* without the 8-lane backend's CPU probe no 4-lane FMA transforms
   (PFFFT_V3) */
int
pffft_internal_v3_available(void) {
    return 0;
}

int
pffft_internal_v3_limits(unsigned long long* min_bytes, unsigned long long* max_bytes) {
    *min_bytes = 0;
    *max_bytes = 0;
    return 0;
}

/* without the 8-lane backend's CPU probe no prefetching passes either
   (PFFFT_PREFETCH) */
static PFFFT_Setup*
pffft_native_setup(int N, pffft_transform_t transform, int depth_first, int split, unsigned long long split_max_bytes,
                   int prefetch) {
    (void)prefetch;
    return pffft_native_new_setup(N, transform, depth_first, split, split_max_bytes);
}

/* cpu: not used (no x86 CPU probe) */
static PFFFT_Setup*
pffft_new_setup_with(int N, pffft_transform_t transform, int backend, const pffft_split_limit* limit, const void* cpu) {
    const int depth_first = pffft_backend_schedule(backend), prefetch = pffft_backend_prefetch(backend);
    const int lines = pffft_backend_lines(backend);
    int split = pffft_backend_split(backend);
    /* the values of other CPUs, unless the probe finds a class */
    unsigned long long df_min_bytes = (unsigned long long)(PFFFT_DEPTH_FIRST_MIN_BYTES);
    unsigned long long max_bytes;
    (void)cpu;
    /* no 4-lane FMA transforms without the 8-lane backend (PFFFT_V3) */
    if ((backend & ~PFFFT_BACKEND_MODIFIERS) == PFFFT_BACKEND_W8 || pffft_backend_v3(backend) == -2
        || pffft_backend_ri(backend) == -2 || (pffft_backend_with_ri(backend) & PFFFT_BACKEND_V3)
        || !pffft_setup_valid(N, transform)) {
        return NULL; /* (a size without a plan, as 2^27, before the CPU probe) */
    }
#if PFFFT_ARM_CPU_PROBE
    {
        static const int kinds[2] = {PFFFT_SPLIT_CPU_OTHER, PFFFT_SPLIT_CPU_ARM_A53};
        int kind = -1; /* the split limits' kind, once the class is known */
#if PFFFT_DEPTH_FIRST
        /* the depth-first threshold of the system's class, where it
           decides the schedule: a size between the thresholds whose plan
           can run depth first (no scan for, say, 96000 points, whose plan
           starts with radix 5) */
        if (pffft_arm_class_needed(N, transform, depth_first) && pffft_df_levels(N, PFFFT_DF_AUTO) > 0) {
            const int cls = pffft_arm_this_class();
            df_min_bytes = pffft_arm_row(cls)->df_min_bytes;
            kind = pffft_arm_split_kind(cls);
        }
#endif
        /* the split limit of the class, where it changes the split */
        max_bytes = pffft_split_limit_for(N, transform, 4, split, limit, kinds, 2, &kind, pffft_arm_split_probe, NULL);
    }
#else
    {
        /* no CPU probe: the limit of other CPUs */
        static const int kinds[2] = {PFFFT_SPLIT_CPU_OTHER, PFFFT_SPLIT_CPU_OTHER};
        int kind = PFFFT_SPLIT_CPU_OTHER;
        max_bytes = pffft_split_limit_for(N, transform, 4, split, limit, kinds, 2, &kind, NULL, NULL);
    }
#endif
    split = pffft_split_by_size(N, transform, split, max_bytes);
#if PFFFT_LINES
    {
        PFFFT_Setup* s = pffft_native_setup(N, transform, pffft_df_by_size(N, transform, depth_first, df_min_bytes),
                                            split, max_bytes, prefetch);
        if (s && pffft_lines_wanted(s, lines)) {
            s->kind |= PFFFT_SETUP_LN;
        }
        if (s && ((s->kind & PFFFT_SETUP_LN) || s->df_levels)) {
            s->kind |= PFFFT_SETUP_OTHER;
        }
        return s;
    }
#else
    (void)lines;
    return pffft_native_setup(N, transform, pffft_df_by_size(N, transform, depth_first, df_min_bytes), split, max_bytes,
                              prefetch);
#endif
}

#endif /* PFFFT_WIDE */

PFFFT_Setup*
pffft_internal_new_setup(int N, pffft_transform_t transform, int backend) {
    const pffft_split_limit cpu = {0, 0};
    return pffft_new_setup_with(N, transform, backend, &cpu, NULL);
}

PFFFT_Setup*
pffft_internal_new_setup_cpu(int N, pffft_transform_t transform, int backend, const void* cpu) {
    const pffft_split_limit limit = {0, 0};
    return pffft_new_setup_with(N, transform, backend, &limit, cpu);
}

PFFFT_Setup*
pffft_internal_new_setup_split(int N, pffft_transform_t transform, int backend, unsigned long long max_bytes) {
    pffft_split_limit limit;
    limit.given = 1;
    limit.max_bytes = max_bytes;
    return pffft_new_setup_with(N, transform, backend, &limit, NULL);
}

PFFFT_Setup*
pffft_new_setup(int N, pffft_transform_t transform) {
    return pffft_internal_new_setup(N, transform, PFFFT_BACKEND_AUTO);
}

/* deprecated synonym for pffft_zconvolve_scale() -- kept for ABI compatibility */
void
pffft_zconvolve_no_accu(const PFFFT_Setup* setup, const float* dft_a, const float* dft_b, float* dft_ab,
                        float scaling) {
    pffft_zconvolve_scale(setup, dft_a, dft_b, dft_ab, scaling);
}

#endif /* PFFFT_WIDE_TU_PART */

#endif /* PFFFT_IMPL_H */
