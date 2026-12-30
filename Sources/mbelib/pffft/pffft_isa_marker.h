// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * Copyright (C) 2026 by arancormonk <180709949+arancormonk@users.noreply.github.com>
 */

/*
  The library's ISA record, defined in the unit that includes this header:
  pffft_common.c, and the tests' probes of its FMA part
  (tests/isa_marker/fma_on.c and fma_off.c), which set PFFFT_DISABLE_FMA
  themselves before they include it.
*/

#ifndef PFFFT_ISA_MARKER_H
#define PFFFT_ISA_MARKER_H

/* Whether the library's baseline code, everything but the 8-lane
   functions, was compiled for more than baseline x86-64 (SSE2), as the
   predefined macros of the build's flags say: any extension that
   tests/check_isa_baseline.py classifies as beyond SSE2. The audit reads
   this marker from the built library: it skips where the marker says so,
   and fails where the marker is missing. Data only, kept in the linked
   image (used, and retain against the linker's garbage collection where
   the compiler has it; /include for MSVC's linker). A GNU PE/COFF link
   (MinGW) with --gc-sections drops it: the audit then fails with "no ISA
   marker", on the safe side. The same record says whether the library may
   use FMA (",fma=off" where PFFFT_DISABLE_FMA is defined, whatever the
   channel that defined it): the audit then rejects FMA instructions in
   the 8-lane functions too. One string, so that its parts are kept or lost
   together. */
#if (defined(__x86_64__) || defined(_M_X64)) && !defined(_M_ARM64EC)
#if defined(__SSE3__) || defined(__SSSE3__) || defined(__SSE4_1__) || defined(__SSE4_2__) || defined(__SSE4A__)        \
    || defined(__CRC32__) || defined(__POPCNT__) || defined(__LZCNT__) || defined(__ABM__) || defined(__MOVBE__)       \
    || defined(__BMI__) || defined(__BMI2__) || defined(__TBM__) || defined(__ADX__) || defined(__AES__)               \
    || defined(__PCLMUL__) || defined(__SHA__) || defined(__XSAVE__) || defined(__XSAVEOPT__) || defined(__XSAVEC__)   \
    || defined(__XSAVES__) || defined(__GCC_HAVE_SYNC_COMPARE_AND_SWAP_16) || defined(__PRFCHW__)                      \
    || defined(__RDRND__) || defined(__RDSEED__) || defined(__F16C__) || defined(__FMA__) || defined(__FMA4__)         \
    || defined(__XOP__) || defined(__AVX__) || defined(__AVX2__) || defined(__AVX512F__) || defined(__AVX10_1__)       \
    || defined(__VAES__) || defined(__VPCLMULQDQ__) || defined(__GFNI__) || defined(__AVXVNNI__)                       \
    || defined(__AVXIFMA__) || defined(__AVXNECONVERT__) || defined(__AVXVNNIINT8__) || defined(__AVXVNNIINT16__)      \
    || defined(__SHA512__) || defined(__SM3__) || defined(__SM4__) || defined(__AMX_TILE__) || defined(__APX_F__)      \
    || defined(__CMPCCXADD__) || defined(__USER_MSR__) || defined(__USERMSR__) || defined(__EGPR__)                    \
    || defined(__PUSH2POP2__) || defined(__PPX__) || defined(__NDD__) || defined(__CCMP__) || defined(__NF__)          \
    || defined(__CF__) || defined(__ZU__)
/* the record's prefix written as two literals: debug information with the
   macros' definitions (GCC -g3, Clang -fdebug-macro) keeps their text,
   which must not hold the whole prefix, as the audit reads every
   "pffft-isa-x86-64:" in a file as a record */
#define PFFFT_ISA_CLASS                                                                                                \
    "pffft-isa-"                                                                                                       \
    "x86-64:above-baseline"
#else
#define PFFFT_ISA_CLASS                                                                                                \
    "pffft-isa-"                                                                                                       \
    "x86-64:baseline"
#endif
#if defined(PFFFT_DISABLE_FMA)
#define PFFFT_ISA_MARKER PFFFT_ISA_CLASS ",fma=off"
#else
#define PFFFT_ISA_MARKER PFFFT_ISA_CLASS ",fma=on"
#endif
#if defined(_MSC_VER)
extern const char pffft_isa_marker[];
const char pffft_isa_marker[] = PFFFT_ISA_MARKER;
#pragma comment(linker, "/include:pffft_isa_marker")
#elif defined(__GNUC__)
#if defined(__ELF__) && defined(__has_attribute)
#if __has_attribute(retain)
#define PFFFT_ISA_RETAIN __attribute__((retain))
#endif
#endif
#if !defined(PFFFT_ISA_RETAIN)
#define PFFFT_ISA_RETAIN
#endif
static const char pffft_isa_marker[] __attribute__((used)) PFFFT_ISA_RETAIN = PFFFT_ISA_MARKER;
#endif
#endif

#endif /* PFFFT_ISA_MARKER_H */
