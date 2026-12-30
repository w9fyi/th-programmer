// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * Copyright (C) 2026 by arancormonk <180709949+arancormonk@users.noreply.github.com>
 */

/*
  Whether pffft_new_setup() splits a setup (PFFFT_SPLIT, pffft_pass_config.h):
  the limits by kind of CPU. Static; pffft.c and the tests include this
  file, after pffft_pass_config.h.

  The kinds: other CPUs, which a build without a CPU probe assumes, the
  x86 vendors, with the values of PFFFT_X86_VENDOR_* (pffft_cpu_x86.h), and
  the Arm class of the Arm CPU probe (pffft_cpu_arm.h) that has limits of
  its own. A probe for other CPUs adds its kinds after them, a column of
  limits to the table of pffft_split_max_bytes() (with their macros in
  pffft_pass_config.h), and passes its kinds and its probe where the
  setup of its build chooses the limit (pffft_split_limit_for() in
  pffft_impl.h), which probes only when the kinds can give the setup
  different split levels.
*/

#ifndef PFFFT_SPLIT_SELECT_H
#define PFFFT_SPLIT_SELECT_H

#include "pffft.h"
#include "pffft_setup.h"

#ifndef PFFFT_PASS_CONFIG_H
#error "pffft_split_select.h needs pffft_pass_config.h"
#endif

/* the kinds of CPU with split limits of their own */
#define PFFFT_SPLIT_CPU_OTHER   0
#define PFFFT_SPLIT_CPU_INTEL   1
#define PFFFT_SPLIT_CPU_AMD     2
#define PFFFT_SPLIT_CPU_ARM_A53 3 /* PFFFT_ARM_CLASS_A53 (pffft_cpu_arm.h) */
#define PFFFT_SPLIT_CPU_KINDS   4

#if defined(_MSC_VER) && !defined(__clang__)
#define PFFFT_SPLIT_INLINE __inline
#else
#define PFFFT_SPLIT_INLINE inline
#endif

/* the largest array, in bytes, that a setup of 'transform' leaves unsplit
   on a CPU of kind 'cpu' (PFFFT_SPLIT_CPU_*); all ones for
   PFFFT_SPLIT_NEVER */
static PFFFT_SPLIT_INLINE unsigned long long
pffft_split_max_bytes(pffft_transform_t transform, int cpu) {
    /* by transform (real, complex) and kind */
    static const long long limits[2][PFFFT_SPLIT_CPU_KINDS] = {
        {(PFFFT_SPLIT_MAX_BYTES_REAL), (PFFFT_SPLIT_MAX_BYTES_REAL_INTEL), (PFFFT_SPLIT_MAX_BYTES_REAL_AMD),
         (PFFFT_SPLIT_MAX_BYTES_REAL_ARM_A53)},
        {(PFFFT_SPLIT_MAX_BYTES_COMPLEX), (PFFFT_SPLIT_MAX_BYTES_COMPLEX_INTEL), (PFFFT_SPLIT_MAX_BYTES_COMPLEX_AMD),
         (PFFFT_SPLIT_MAX_BYTES_COMPLEX_ARM_A53)},
    };
    const long long limit =
        limits[transform == PFFFT_REAL ? 0 : 1][cpu >= 0 && cpu < PFFFT_SPLIT_CPU_KINDS ? cpu : PFFFT_SPLIT_CPU_OTHER];
    return limit < 0 ? ~0ull : (unsigned long long)limit;
}

/* the bytes of an array of a setup of N: 4 N (real), 8 N (complex) */
static PFFFT_SPLIT_INLINE unsigned long long
pffft_array_bytes(int N, pffft_transform_t transform) {
    return (unsigned long long)N * (transform == PFFFT_REAL ? 1u : 2u) * sizeof(float);
}

/* split for a setup of N on a CPU that leaves arrays of up to max_bytes
   unsplit: PFFFT_SPLIT_AUTO becomes PFFFT_SPLIT_OFF for an array that is
   not larger */
static PFFFT_SPLIT_INLINE int
pffft_split_by_size(int N, pffft_transform_t transform, int split, unsigned long long max_bytes) {
    if (split == PFFFT_SPLIT_AUTO && pffft_array_bytes(N, transform) <= max_bytes) {
        return PFFFT_SPLIT_OFF;
    }
    return split;
}

/* the split levels of PFFFT_SPLIT_AUTO for an array of 'bytes' on a CPU
   with the limit max_bytes, whose plan has nf passes and the first factor
   p, where the split may take the plan ('eligible'), as the setups count
   them: one level above the limit and a second where a block is larger
   too (and a block's plan has more than two passes) */
static PFFFT_SPLIT_INLINE int
pffft_split_depth(unsigned long long bytes, int nf, int p, int eligible, unsigned long long max_bytes) {
    if (!eligible || nf <= 2 || bytes <= max_bytes) {
        return 0;
    }
    return nf > 3 && bytes / (unsigned)p > max_bytes ? 2 : 1;
}

/* what max_bytes decides for an array of 'bytes' with any plan: bit 0 the
   first level, bits 1 to 4 a second one after a first factor of 2 to 5.
   Two limits with the same signature give every plan the same split. */
static PFFFT_SPLIT_INLINE unsigned
pffft_split_signature(unsigned long long bytes, unsigned long long max_bytes) {
    return (unsigned)(bytes > max_bytes) | (unsigned)(bytes / 2 > max_bytes) << 1
           | (unsigned)(bytes / 3 > max_bytes) << 2 | (unsigned)(bytes / 4 > max_bytes) << 3
           | (unsigned)(bytes / 5 > max_bytes) << 4;
}

#endif /* PFFFT_SPLIT_SELECT_H */
