// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * Copyright (C) 2026 by arancormonk <180709949+arancormonk@users.noreply.github.com>
 */

/*
  Library-internal entry points of pffft.c, for the tests. Not installed and
  not part of the stable API.
*/

#ifndef PFFFT_INTERNAL_H
#define PFFFT_INTERNAL_H

#include <stdio.h>
#include "pffft.h"

#ifdef __cplusplus
extern "C" {
#endif

PFFFT_EXPORT void validate_pffft_simd(void);
PFFFT_EXPORT int validate_pffft_simd_ex(FILE* out);

#define PFFFT_BACKEND_AUTO          0 /* what pffft_new_setup() picks */
#define PFFFT_BACKEND_NATIVE        1 /* the pffft_simd_size()-lane implementation */
#define PFFFT_BACKEND_W8            2 /* the 8-lane AVX2 backend; NULL when unavailable */

/* added to a backend: the pass schedule of a complex setup, which
   pffft_new_setup() picks from the transform size (PFFFT_DEPTH_FIRST in
   pffft_pass_config.h). PFFFT_BACKEND_DEPTH_FIRST applies it wherever the
   plan allows it, at any size and with the smallest leaves, so that small
   transforms run every step of it; PFFFT_BACKEND_BREADTH_FIRST never does.
   The two schedules give the same forward results, bit for bit. */
#define PFFFT_BACKEND_DEPTH_FIRST   0x100
#define PFFFT_BACKEND_BREADTH_FIRST 0x200

/* added to a backend: whether the passes of a native setup prefetch the
   lines they write, which pffft_new_setup() picks from the CPU and the
   transform size where the build has the prefetching passes (x86-64, SSE).
   PFFFT_BACKEND_PREFETCH makes the passes prefetch, at any size and on any
   CPU; PFFFT_BACKEND_NO_PREFETCH never. No effect on the results, nor on
   8-lane setups, depth-first ones, setups of the 4-lane FMA transforms
   (PFFFT_BACKEND_V3), nor in builds without them: tests of the prefetching
   passes add PFFFT_BACKEND_NO_V3. */
#define PFFFT_BACKEND_PREFETCH      0x400
#define PFFFT_BACKEND_NO_PREFETCH   0x800

/* added to a backend: whether a setup is split (PFFFT_SPLIT in
   pffft_pass_config.h), which pffft_new_setup() picks from the CPU and the
   transform size. PFFFT_BACKEND_SPLIT splits wherever the plan allows it
   (more than two passes; real transforms on 4 and 8 lanes, complex ones
   on 4), at any size, one level, also plans that the depth-first schedule
   would take at another size or at this one: only an explicit
   PFFFT_BACKEND_DEPTH_FIRST keeps those depth first. PFFFT_BACKEND_NO_SPLIT
   never splits, nor does PFFFT_BACKEND_BREADTH_FIRST without
   PFFFT_BACKEND_SPLIT. A setup that is depth first is not split.
   The split gives the results of the breadth-first schedule, bit for bit. */
#define PFFFT_BACKEND_SPLIT         0x1000
#define PFFFT_BACKEND_NO_SPLIT      0x2000

/* added to a backend: whether the transforms of a native setup store each
   output stream of the radix-4 passes and of the ordered complex finalize
   in whole 64-byte lines (PFFFT_LINES, pffft_impl.h), which
   pffft_new_setup() picks from the Arm CPU class and the transform size
   where the build has those passes (Linux AArch64, NEON).
   PFFFT_BACKEND_LINES gives a setup them at any size and on any CPU,
   PFFFT_BACKEND_NO_LINES never. A transform takes them only when its
   output and work buffers are 64-byte aligned (or work is NULL). No effect
   on the results, nor in builds without them. */
#define PFFFT_BACKEND_LINES         0x10000
#define PFFFT_BACKEND_NO_LINES      0x20000
/* added to a backend: whether a 4-lane setup runs the transforms compiled
   for AVX2 and FMA (pffft_v3_tu.c), which pffft_new_setup() picks from the
   CPU and the array size where the build has them (x86-64, SSE, with the
   8-lane backend, not PFFFT_DISABLE_FMA). PFFFT_BACKEND_V3 makes a 4-lane
   setup use them at any size, and with PFFFT_BACKEND_AUTO leaves out the
   8-lane backend; NULL where the CPU or the build lacks them.
   PFFFT_BACKEND_NO_V3 never uses them (the native code, which a build for
   x86-64-v3 compiles with FMA itself). Both together, or PFFFT_BACKEND_V3
   with PFFFT_BACKEND_W8: NULL. They change the last bits of the results,
   not their layout; every schedule of such a setup runs them. */
#define PFFFT_BACKEND_V3            0x4000
#define PFFFT_BACKEND_NO_V3         0x8000
/* added to a backend: whether a setup of the 4-lane FMA transforms runs
   their last complex pass with the 256-bit [re | im] kernels (above
   PFFFT_V3_RI_MIN_BYTES, pffft_pass_config.h), which pffft_new_setup()
   picks from the CPU (pffft_x86_ri_cpu(), pffft_cpu_x86.h).
   PFFFT_BACKEND_RI gives a setup the kernels on any CPU that runs the
   4-lane FMA transforms, and asks for those as PFFFT_BACKEND_V3 does (so
   NULL where they are not available, and with PFFFT_BACKEND_NO_V3 or
   PFFFT_BACKEND_W8); PFFFT_BACKEND_NO_RI leaves the choice of the backend
   as it is and never takes the kernels, so that in a build whose native
   code is fused (PFFFT_V3_FUSED) a setup that only has those transforms
   for their kernels runs the native code, with the same results. Both
   together: NULL. Toggling
   them on a setup of the 4-lane FMA transforms with the same schedule
   gives the same results (but for the sign and payload of a NaN); a
   request whose arithmetic or lanes they change (PFFFT_BACKEND_RI forces
   the 4-lane FMA transforms where pffft_new_setup() would take 8 lanes or
   the native code) gives that arithmetic's results.
   PFFFT_INTERNAL_HAS_V3_RI tells a tool built against several revisions
   that these and the functions below are there. */
#define PFFFT_BACKEND_RI            0x40000
#define PFFFT_BACKEND_NO_RI         0x80000
#define PFFFT_INTERNAL_HAS_V3_RI    1

/*
  pffft_new_setup() with a forced backend. PFFFT_BACKEND_W8 ignores the
  CPU-model and size tables (but not the instruction-set checks) so tests
  can run the 8-lane backend on any CPU that supports it. Returns NULL
  where pffft_new_setup() would, or when the requested backend is not
  built in, not supported by the CPU, or does not support N.
*/
PFFFT_EXPORT PFFFT_Setup* pffft_internal_new_setup(int N, pffft_transform_t transform, int backend);

/* pffft_internal_new_setup() with max_bytes for the split limit of the
   CPU (pffft_pass_config.h): without PFFFT_BACKEND_SPLIT or _NO_SPLIT (or
   _BREADTH_FIRST), an array larger than max_bytes is split where the plan
   allows it, twice where a block is larger too and its plan allows it;
   all ones: none. For measurements of the limit. */
PFFFT_EXPORT PFFFT_Setup* pffft_internal_new_setup_split(int N, pffft_transform_t transform, int backend,
                                                         unsigned long long max_bytes);

/* pffft_internal_new_setup() reading the CPU through cpu, a
   pffft_x86_cpu_ops (pffft_cpu_x86.h), in builds with the 8-lane backend's
   CPU probe: tests count the reads of a setup and give it other CPUs.
   Other builds ignore cpu. */
PFFFT_EXPORT PFFFT_Setup* pffft_internal_new_setup_cpu(int N, pffft_transform_t transform, int backend,
                                                       const void* cpu);
/* 1 if the build reads an x86 CPU through such operations (the 8-lane
   backend's CPU probe, PFFFT_WIDE), else 0 */
PFFFT_EXPORT int pffft_internal_x86_probe(void);

/* 0 for a setup whose passes all sweep the buffer (real setups, small
   ones, plans without leading radix-4 passes, PFFFT_DEPTH_FIRST off), else
   1 + the number of depth-first passes within a slice */
PFFFT_EXPORT int pffft_internal_depth_first_levels(const PFFFT_Setup* setup);

/* the number of split levels of a setup (PFFFT_SPLIT): 0 for a setup that
   is not split, else 1 or 2 */
PFFFT_EXPORT int pffft_internal_split_levels(const PFFFT_Setup* setup);

/* The pass schedule's switches and limits (pffft_pass_config.h) as the
   library was compiled with them. Tests that check the library's choices
   take them from here, not from their own view of the macros: a parent's
   options (target_compile_options) reach the library but not the tests.
   pffft_internal_pass_config(): 1 or 0 for a switch, -1 for another
   number. pffft_internal_pass_limit(): a limit in bytes, unsigned, as the
   library compares it (all ones for a split limit of PFFFT_SPLIT_NEVER or
   any other negative value, as pffft_split_max_bytes() has it); 0 for
   another number. The split limits of a transform are
   indexed by the PFFFT_SPLIT_CPU_* kinds of pffft_split_select.h, from
   _SPLIT_MAX_BYTES_REAL and _SPLIT_MAX_BYTES_COMPLEX on. */
#define PFFFT_PASS_CONFIG_TERMINAL_RADIX8              0
#define PFFFT_PASS_CONFIG_INPLACE_FIRST_PASS           1
#define PFFFT_PASS_CONFIG_DEPTH_FIRST                  2
#define PFFFT_PASS_CONFIG_SPLIT                        3
#define PFFFT_PASS_CONFIG_COUNT                        4
#define PFFFT_PASS_LIMIT_DEPTH_FIRST_MIN_BYTES         0
#define PFFFT_PASS_LIMIT_DEPTH_FIRST_MIN_BYTES_INTEL   1
#define PFFFT_PASS_LIMIT_DEPTH_FIRST_MIN_BYTES_AMD     2
#define PFFFT_PASS_LIMIT_DEPTH_FIRST_MIN_BYTES_ARM_A53 3
#define PFFFT_PASS_LIMIT_DEPTH_FIRST_MIN_BYTES_WIDE    4
#define PFFFT_PASS_LIMIT_DEPTH_FIRST_LEAF_BYTES        5
#define PFFFT_PASS_LIMIT_SPLIT_MAX_BYTES_REAL          6  /* + PFFFT_SPLIT_CPU_* */
#define PFFFT_PASS_LIMIT_SPLIT_MAX_BYTES_COMPLEX       10 /* + PFFFT_SPLIT_CPU_* */
#define PFFFT_PASS_LIMIT_REAL_RADIX6_MAX_BYTES         14
#define PFFFT_PASS_LIMIT_REAL_RADIX6_MAX_BYTES_WIDE    15
#define PFFFT_PASS_LIMIT_COUNT                         16
PFFFT_EXPORT int pffft_internal_pass_config(int which);
PFFFT_EXPORT unsigned long long pffft_internal_pass_limit(int which);

/* 1 if the transforms of the setup run the passes that prefetch the lines
   they write, else 0 (also for 8-lane setups and in builds without them) */
PFFFT_EXPORT int pffft_internal_prefetch_passes(const PFFFT_Setup* setup);
/* 1 if the build has the prefetching passes (PFFFT_PREFETCH): a 4-lane
   native setup with PFFFT_BACKEND_PREFETCH (not depth first) runs them on
   any CPU */
PFFFT_EXPORT int pffft_internal_has_prefetch(void);

/* 1 if the transforms of the setup are the 4-lane ones compiled for AVX2
   and FMA (PFFFT_BACKEND_V3), else 0. pffft_internal_v3_available() says
   whether this build and CPU have them (the CPU check of the first call is
   not kept: each call checks). PFFFT_INTERNAL_HAS_V3 tells a tool built
   against several revisions that these and the two backend flags are
   there. */
#define PFFFT_INTERNAL_HAS_V3 1
PFFFT_EXPORT int pffft_internal_v3_passes(const PFFFT_Setup* setup);
PFFFT_EXPORT int pffft_internal_v3_available(void);
/* 1 if pffft_v3_tu.c compiled the 4-lane FMA transforms (PFFFT_V3_BUILT),
   as its data says, else 0: in builds that compile the file (PFFFT_V3_TU) */
PFFFT_EXPORT int pffft_internal_v3_unit_built(void);
/* the thresholds of the rule that picks the 4-lane FMA transforms
   (PFFFT_X86_V3_MIN_BYTES, PFFFT_X86_V3_MAX_BYTES: pffft_cpu_x86.h), as
   pffft.c was compiled with them, and 1, where pffft.c uses the copy;
   else 0, and 0 for both */
PFFFT_EXPORT int pffft_internal_v3_limits(unsigned long long* min_bytes, unsigned long long* max_bytes);
/* 1 if Haswell-X (Intel family 6 model 3Fh) gets the 4-lane FMA copy by the
   rule for other CPUs, else 0 (PFFFT_V3_ON_HASWELL_X): where pffft.c was
   compiled with PFFFT_V3_HASWELL_EP=1, or its own baseline has FMA
   (PFFFT_V3_FUSED). The policy pffft_x86_v3_select() applies there, in
   every build, whether or not it has the copy */
PFFFT_EXPORT int pffft_internal_v3_haswell_ep(void);
/* 1 if pffft.c's own flags enable FMA on x86, as its compiler predefines it
   (PFFFT_X86_HAVE_FMA), else 0. Its native code is then fused, with the
   arithmetic of the 4-lane FMA transforms, and a setup gets those without a
   request only where it runs a kernel of the last complex pass
   (PFFFT_V3_FUSED, pffft_wide_config.h) */
PFFFT_EXPORT int pffft_internal_baseline_fma(void);
/* 1 if the setup runs the [re | im] kernels (PFFFT_BACKEND_RI), else 0 */
PFFFT_EXPORT int pffft_internal_v3_ri(const PFFFT_Setup* setup);
/* PFFFT_V3_RI_MIN_BYTES as the library was compiled with it (tests take
   it from here, as the other limits, pffft_internal_pass_limit()) */
PFFFT_EXPORT unsigned long long pffft_internal_v3_ri_min_bytes(void);
/* the [re | im] kernel calls one transform of the setup in that direction
   makes (one per sub-transform of its schedule whose last pass takes a
   kernel), by the conditions of the dispatch: 0 where none runs, also
   for a setup with PFFFT_BACKEND_RI (a real transform, a last radix
   without a kernel, local passes at or below PFFFT_V3_RI_MIN_BYTES) */
PFFFT_EXPORT int pffft_internal_v3_ri_kernels(const PFFFT_Setup* setup, pffft_direction_t direction);
/* Counters of the [re | im] kernels, in builds with PFFFT_V3_RI_HOOKS (the
   instrumented copies of the tests; never in the library itself), counted
   in all threads; 0 elsewhere: calls of each kernel and direction, F
   forward, B backward, OL backward interleaving, by radix.
   pffft_internal_v3_ri_hooks(): 1 in builds that count. */
#define PFFFT_V3_RI_COUNT_F4  0
#define PFFFT_V3_RI_COUNT_B4  1
#define PFFFT_V3_RI_COUNT_OL4 2
#define PFFFT_V3_RI_COUNT_F8  3
#define PFFFT_V3_RI_COUNT_B8  4
#define PFFFT_V3_RI_COUNT_OL8 5
#define PFFFT_V3_RI_COUNT_F6  6
#define PFFFT_V3_RI_COUNT_B6  7
#define PFFFT_V3_RI_COUNT_OL6 8
#define PFFFT_V3_RI_COUNTERS  9
PFFFT_EXPORT unsigned long pffft_internal_v3_ri_calls(int counter);
PFFFT_EXPORT int pffft_internal_v3_ri_hooks(void);
/* Only in the instrumented copies (PFFFT_V3_RI_HOOKS; tests/CMakeLists.txt
   gives their test T_V3_RI_HOOKS), where the CPU runs the 4-lane FMA
   transforms: one last complex pass (one element per leg, no twiddles) of radix ip with l1
   groups on in (8 * ip * l1 floats, 16-byte aligned), form 0 forward, 1
   backward, 2 backward interleaving, by the [re | im] kernel into ri and
   by the 4-lane loop the transforms run without it into loop (both 8 * ip
   * l1 floats, 16-byte aligned). Returns 1, 0 for a radix without a
   kernel in this build, -1 where there is no such pass to run. */
PFFFT_EXPORT int pffft_internal_v3_ri_pass(int ip, int l1, int form, const float* in, float* ri, float* loop);

/* the radices of the setup's passes in the order the plan stores them
   (ifac), which is not always the order they run in (real forward
   transforms run them in reverse, depth-first ones by slice). *count gets
   their number. PFFFT_INTERNAL_HAS_PLAN tells a tool built against several
   revisions of the library that it is there. */
#define PFFFT_INTERNAL_HAS_PLAN 1
PFFFT_EXPORT const int* pffft_internal_plan(const PFFFT_Setup* setup, int* count);

/* the PFFFT_ARM_CLASS_* (pffft_cpu_arm.h) that the setups of this build
   take their thresholds from, scanning the system if no setup has; -1 in
   builds without the Arm CPU probe (all but Linux and Android AArch64
   with the NEON backend, GCC or Clang). PFFFT_INTERNAL_HAS_ARM_CLASS
   tells a tool built against several revisions that it is there. */
#define PFFFT_INTERNAL_HAS_ARM_CLASS 1
PFFFT_EXPORT int pffft_internal_arm_class(void);

/* 1 if every CPU of this system is a Cortex-A53 (PFFFT_ARM_ONLY_A53,
   pffft_cpu_arm.h), else 0, scanning as pffft_internal_arm_class() does;
   -1 in builds without the Arm CPU probe */
PFFFT_EXPORT int pffft_internal_arm_only_a53(void);

/* 1 if the transforms of setup take the line-store passes
   (PFFFT_BACKEND_LINES) for 64-byte-aligned buffers, else 0 */
PFFFT_EXPORT int pffft_internal_line_stores(const PFFFT_Setup* setup);

/* 1 if the build has the line-store passes (PFFFT_LINES), else 0 */
PFFFT_EXPORT int pffft_internal_has_line_stores(void);

/* 1 if a transform of setup, a native setup, runs in some mode a pass or
   a finalize that has a line-store form, on its schedule: the condition
   of the line stores besides the thresholds (pffft_lines_eligible() in
   pffft_impl.h); else 0, and -1 in builds without the line-store passes */
PFFFT_EXPORT int pffft_internal_lines_eligible(const PFFFT_Setup* setup);

/* The line-store thresholds the library was built with
   (pffft_pass_config.h), for tests that mirror its choice: the smallest
   array (bytes) whose setups take the line stores, for a transform on
   systems of only Cortex-A53 cores (only_a53) or on others, all ones for
   none (PFFFT_LINES_NEVER, and builds without them); and the smallest
   complex array whose ordered finalize stores whole lines. */
PFFFT_EXPORT unsigned long long pffft_internal_lines_min_bytes(pffft_transform_t transform, int only_a53);
PFFFT_EXPORT unsigned long long pffft_internal_lines_finalize_min_bytes(void);

/* Counters of the line-store transforms, in builds with PFFFT_TEST_HOOKS
   (the instrumented library of the tests; never in the library itself),
   counted in all threads; 0 elsewhere. PFFFT_LINES_COUNT_CALLS: the
   transforms that took the line-store passes with a 64-byte-aligned
   scratch buffer (given or their own), ..._MISALIGNED: with another one
   (must stay 0); ..._RADF4, _RADB4, _PASSF4: calls of the line-store forms
   of those passes; ..._FINALIZE: ordered complex finalizes that stored
   two blocks at a time. pffft_internal_line_store_hooks(): 1 in builds
   that count. */
#define PFFFT_LINES_COUNT_CALLS      0
#define PFFFT_LINES_COUNT_MISALIGNED 1
#define PFFFT_LINES_COUNT_RADF4      2
#define PFFFT_LINES_COUNT_RADB4      3
#define PFFFT_LINES_COUNT_PASSF4     4
#define PFFFT_LINES_COUNT_FINALIZE   5
#define PFFFT_LINES_COUNTERS         6
PFFFT_EXPORT unsigned long pffft_internal_line_store_calls(int counter);
PFFFT_EXPORT int pffft_internal_line_store_hooks(void);

#ifdef __cplusplus
}
#endif

#endif /* PFFFT_INTERNAL_H */
