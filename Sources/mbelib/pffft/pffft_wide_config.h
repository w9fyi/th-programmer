// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * Copyright (C) 2026 by arancormonk <180709949+arancormonk@users.noreply.github.com>
 */

/*
  PFFFT_WIDE: 1 when pffft.c builds the 8-lane AVX2 float backend, and
  PFFFT_PREFETCH (below). Include after simd/pf_float.h, which defines
  PFFFT_SSE_FLOAT_BACKEND.
*/

#ifndef PFFFT_WIDE_CONFIG_H
#define PFFFT_WIDE_CONFIG_H

/*
  On x86-64 the 4-lane SSE implementation can be complemented by the 8-lane
  AVX2 backend of pffft_wide_impl.h, chosen per setup at runtime. GCC and
  Clang compile it with function target pragmas. MSVC, which has no
  per-function targets, compiles it with /arch:AVX2 as its own translation
  unit, pffft_wide_tu.c (PFFFT_WIDE_TU defined for both files), or as part
  of a library built for AVX2 throughout; otherwise it is left out (MSVC
  generates markedly slower AVX2 code without /arch:AVX2). The minimum
  compiler versions on Windows are the oldest ones tested there.
*/
#if defined(PFFFT_WIDE_TU) && defined(_MSC_VER) && !defined(__clang__)
#define PFFFT_WIDE_SEPARATE 1 /* the backend is in pffft_wide_tu.c */
#endif
#if defined(__clang__) && (defined(_WIN32) || defined(__CYGWIN__))
#define PFFFT_WIDE_COMPILER (__clang_major__ >= 19)
#elif defined(__clang__)
#define PFFFT_WIDE_COMPILER (__clang_major__ >= 10)
#elif defined(__GNUC__) && (defined(_WIN32) || defined(__CYGWIN__))
/* Tested with MinGW-w64 GCC 13 and 15. GCC cannot align 32-byte
   stack slots on Windows (GCC bug 54412), which -O0 spills of 256-bit values
   need; GCC 16 stops there with an internal compiler error */
#if defined(__OPTIMIZE__)
#define PFFFT_WIDE_COMPILER (__GNUC__ >= 13)
#else
#define PFFFT_WIDE_COMPILER 0
#endif
#elif defined(__GNUC__)
#define PFFFT_WIDE_COMPILER (__GNUC__ >= 5)
#elif defined(_MSC_VER) && (defined(PFFFT_WIDE_SEPARATE) || defined(__AVX2__))
#define PFFFT_WIDE_COMPILER (_MSC_VER >= 1944) /* Visual Studio 2022 17.14 in CI */
#else
#define PFFFT_WIDE_COMPILER 0
#endif
/* _M_ARM64EC: the MSVC ARM64EC target also defines _M_X64 */
#if !defined(PFFFT_DISABLE_WIDE) && defined(PFFFT_SSE_FLOAT_BACKEND) && PFFFT_WIDE_COMPILER                            \
    && (defined(__x86_64__) || defined(_M_X64)) && !defined(_M_ARM64EC)
#define PFFFT_WIDE 1
#else
#define PFFFT_WIDE 0
#endif

/*
  PFFFT_PREFETCH: 1 when the library has the 4-lane SSE transforms whose
  passes prefetch the lines they write (pffft_passes_impl.h), in a
  translation unit of their own, pffft_prefetch_tu.c, which
  pffft_new_setup() picks on Intel CPUs for transforms out of the level-1
  data cache (pffft_cpu_x86.h). Only in builds with the 8-lane backend,
  whose CPU probe it shares, and that compile pffft_prefetch_tu.c and
  define PFFFT_PREFETCH_TU for it and pffft.c (CMakeLists.txt does both,
  unless PFFFT_DISABLE_PREFETCH); a build of pffft.c alone has none.
*/
#if PFFFT_WIDE && defined(PFFFT_PREFETCH_TU) && !defined(PFFFT_DISABLE_PREFETCH)
#define PFFFT_PREFETCH 1
#else
#define PFFFT_PREFETCH 0
#endif

/*
  PFFFT_V3_BUILT: 1 when pffft_v3_tu.c compiles the 4-lane transforms again
  for AVX2 and FMA (the VEX encoding of the SSE code, with fused
  multiply-adds). Only in builds with the 8-lane backend, without
  PFFFT_DISABLE_FMA or PFFFT_DISABLE_V3, that compile pffft_v3_tu.c and
  define PFFFT_V3_TU for it and pffft.c (CMakeLists.txt does both). The
  unit decides from these alone, never from its own flags (MSVC compiles it
  with /arch:AVX2), so both units agree whatever flags reach either.

  PFFFT_V3: 1 when pffft.c uses a copy, which pffft_new_setup() picks per
  setup after the CPU check of the 8-lane backend (pffft_cpu_x86.h). The one
  in pffft_v3_tu.c where that is built. Else, PFFFT_V3_INCLUDED, one that
  pffft.c compiles itself (pffft_v3_impl.h), where its own baseline has AVX2
  and FMA and neither PFFFT_DISABLE_V3 nor PFFFT_DISABLE_FMA says no: a
  project that compiles pffft.c for such a baseline without the other units
  then has the 256-bit kernels of the last complex pass too. Not where the
  unit is built: more code in pffft.c changes what GCC specializes in the
  native code (GCC 16 at -O3: complex 16 forward took 4% longer on a Xeon
  E5-2697 v3). Meaningful in pffft.c only.

  PFFFT_V3_FUSED: 1 when the native code has the arithmetic of the copy
  already, as pffft.c's baseline has FMA (PFFFT_X86_HAVE_FMA, from pffft.c's
  predefined macros: -mfma and the -march levels that have it with GCC and
  Clang, /arch:AVX2 and later with MSVC). The kernels are then all that the
  copy adds, so pffft_new_setup() picks it only for setups that run one.
  Meaningful in pffft.c only.

  PFFFT_V3_ON_HASWELL_X: whether Haswell-X gets the copy by default
  (pffft_cpu_x86.h): with PFFFT_V3_HASWELL_EP=1, and with PFFFT_V3_FUSED,
  where the native code has packed FMA in any case.
*/
#if PFFFT_WIDE && defined(PFFFT_V3_TU) && !defined(PFFFT_DISABLE_V3) && !defined(PFFFT_DISABLE_FMA)
#define PFFFT_V3_BUILT 1
#else
#define PFFFT_V3_BUILT 0
#endif
#if PFFFT_WIDE && !PFFFT_V3_BUILT && defined(PFFFT_X86_HAVE_FMA) && defined(__AVX2__) && !defined(PFFFT_DISABLE_V3)    \
    && !defined(PFFFT_DISABLE_FMA)
#define PFFFT_V3_INCLUDED 1
#else
#define PFFFT_V3_INCLUDED 0
#endif
#define PFFFT_V3 (PFFFT_V3_BUILT || PFFFT_V3_INCLUDED)
#if PFFFT_V3 && defined(PFFFT_X86_HAVE_FMA)
#define PFFFT_V3_FUSED 1
#else
#define PFFFT_V3_FUSED 0
#endif
#if PFFFT_V3_FUSED || (defined(PFFFT_V3_HASWELL_EP) && PFFFT_V3_HASWELL_EP)
#define PFFFT_V3_ON_HASWELL_X 1
#else
#define PFFFT_V3_ON_HASWELL_X 0
#endif

#endif /* PFFFT_WIDE_CONFIG_H */
