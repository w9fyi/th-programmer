// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * Copyright (C) 2026 by arancormonk <180709949+arancormonk@users.noreply.github.com>
 */

/*
  Compile-time switches of the pass schedule (pffft_passes_impl.h), each 0
  or 1. They apply to every backend built in a translation unit, including
  the 8-lane AVX2 one.

  PFFFT_TERMINAL_RADIX8
    No stand-alone radix-2 pass: where a plan has a radix-2 and a radix-4
    pass, the pair is replaced by one twiddle-free radix-8 pass, the one
    with one element per leg (complex factors 2, ..., 4 become ..., 8, or,
    with a 3, 2, ..., 3, ... become ..., 6, a twiddle-free radix-6 pass of
    the 2 and a 3; real factors 2, 4, ..., 3..., 5... become 4..., 3...,
    5..., 8, the 3s and 5s then with an even ido, or, up to
    PFFFT_REAL_RADIX6_MAX_BYTES (..._WIDE with 8 lanes), end with a
    radix-6 pass of the 2 and a 3). One pass fewer over the data; results
    differ in the last bits at the sizes whose plan changes.

  PFFFT_INPLACE_FIRST_PASS
    Complex transforms on the backends with fused layout passes: the first
    pass, which reads and writes the same positions, runs in place when the
    parity of the pass count would otherwise need an extra sweep over the
    data to (de)interleave an in-place transform. Real transforms are not
    changed.

  PFFFT_DEPTH_FIRST
    Complex transforms on the backends with fused layout passes, from
    PFFFT_DEPTH_FIRST_MIN_BYTES (4 lanes; ..._INTEL and ..._AMD on those
    CPUs) or PFFFT_DEPTH_FIRST_MIN_BYTES_WIDE (8 lanes) bytes per buffer
    on, whose plan starts with radix-4 passes:
    those passes run in place and depth first, so that a sub-transform is
    finished while it is in the cache, where the other schedule sweeps the
    whole buffer once per pass. The last passes, on sub-transforms of at
    most PFFFT_DEPTH_FIRST_LEAF_BYTES bytes, still alternate between two
    buffers (pffft_passes_impl.h has the details). Spectra keep their
    layout, real transforms are not changed. Forward results keep their
    bits, backward ones differ in the last bits.

  PFFFT_SPLIT
    Real transforms, and complex ones whose plan the depth-first schedule
    does not take (4 lanes), on the four-lane and eight-lane backends
    (complex: four lanes only), larger than PFFFT_SPLIT_MAX_BYTES_REAL or
    ..._COMPLEX (by CPU vendor, below): the transform is split at its
    first factor p into p transforms of contiguous blocks, each finished
    while it is in the cache, and the pass of that factor over the whole
    buffer (pffft_passes_impl.h has the details). Spectra keep their
    layout, results keep their bits.

  Defaults: all 1 on every target and backend, except the terminal
  radix-8 pass on the single-lane scalar build (SIMD_SZ == 1), where it is
  0: complex transforms measured slower with it there, while real
  transforms gained. Define PFFFT_TERMINAL_RADIX8=1 to enable it there.
  The in-place first pass, the depth-first passes and the split apply to
  the four-lane and eight-lane backends.

  The compiler may define any switch to an integer constant expression
  evaluating to 0 or 1. This header normalizes it to that literal value.

  Included by pffft_passes_impl.h, after the simd/pf_*.h backend selection,
  which defines SIMD_SZ, and read once per translation unit: the 8-lane
  backend, built only with the 4-lane SSE float one, gets the same values.
*/

#ifndef PFFFT_PASS_CONFIG_H
#define PFFFT_PASS_CONFIG_H

/* a definition of the build may use the limits and the constant macros
   of these (ULLONG_MAX, UINT64_C(...)), and the checks below evaluate the
   definitions */
#include <limits.h>
#include <stdint.h>

/* The defaults: all 1, except the terminal radix-8 pass on the
   single-lane scalar build (complex transforms measured slower with it
   there; see above); the build may define any of them beforehand. */
#ifndef SIMD_SZ
#error "pffft_pass_config.h needs SIMD_SZ: include the simd/pf_*.h backend first"
#endif
#ifndef PFFFT_TERMINAL_RADIX8
#if SIMD_SZ == 1
#define PFFFT_TERMINAL_RADIX8 0
#else
#define PFFFT_TERMINAL_RADIX8 1
#endif
#endif
#ifndef PFFFT_INPLACE_FIRST_PASS
#define PFFFT_INPLACE_FIRST_PASS 1
#endif
#ifndef PFFFT_DEPTH_FIRST
#define PFFFT_DEPTH_FIRST 1
#endif
#ifndef PFFFT_SPLIT
#define PFFFT_SPLIT 1
#endif

/* PFFFT_REAL_RADIX6_MAX_BYTES, PFFFT_REAL_RADIX6_MAX_BYTES_WIDE: with
   PFFFT_TERMINAL_RADIX8, the largest real transform, in bytes of an array
   (4 N), whose plan merges its lone factor 2 with a 3 into a radix-6 last
   pass instead of with a 4 into a radix-8 one, where it has a 3; the
   first for 4 lanes and the scalar backends, the second for 8 lanes. 0:
   never. Against the radix-8 merge (real forward and backward, every
   such N up to 393216), with 4 lanes the radix-6 one took up to 5% less
   time up to N = 3456 (13.5 KiB) on Haswell (Xeon E5-2697 v3) and, in
   the forward transform, up to 10% more from N = 4320 (17 KiB) on; on
   Zen 3, in cache, 2 to 9% less forward and from 2% more to 10% less
   backward, and out of cache 0 to 3% less. The limit
   is Haswell's crossover. With 8 lanes (Zen 3) it was -2 to +3% forward
   and 0 to 5% less backward in cache: not a clear win, so off. (Both
   lane counts on Zen 3 also ran the backward transform up to 10% faster
   where N/2 bytes is a multiple of 4096: there the 8 output streams of
   radb8_ps, l1 vectors apart, fall into one cache set; radb8_ps now
   writes four of them at a time there, and these measurements predate
   that.) */
#ifndef PFFFT_REAL_RADIX6_MAX_BYTES
#define PFFFT_REAL_RADIX6_MAX_BYTES 16384
#endif
#ifndef PFFFT_REAL_RADIX6_MAX_BYTES_WIDE
#define PFFFT_REAL_RADIX6_MAX_BYTES_WIDE 0
#endif

/* PFFFT_V3_RI_MIN_BYTES: the 256-bit [re | im] kernels of the last complex
   pass (setups with PFFFT_SETUP_RI, pffft_passes_impl.h) take a pass whose
   ip * l1 elements have more than this many bytes, 32 each: the pass of a
   whole transform, of a split block or of a depth-first leaf, each by its
   own size. In smaller ones their 32-byte loads read what the pass before
   stored in 16-byte halves just before, which the store buffer cannot
   forward: forced on every pass, they made complex transforms of 32 and 48
   points (256 and 384 bytes) 2 to 11% slower on Zen 3 (Ryzen 9 5950X); at
   512 bytes the difference was within the noise (whole transforms), or a
   gain of 3 to 11% (split blocks, which only research split limits make
   that small). An integer constant expression; at least 8 * PFFFT_MAX_N
   (the largest local pass) turns them off. */
#ifndef PFFFT_V3_RI_MIN_BYTES
#define PFFFT_V3_RI_MIN_BYTES 512
#endif
/* the two conditions of a last pass (one element per leg) of radix ip with
   l1 groups for those kernels: a radix that has one, and the size; one
   expression for the passes (pffft_passes_impl.h) and the report of a
   setup (pffft_internal_v3_ri_kernels()) */
#define PFFFT_V3_RI_RADIX(ip) ((ip) == 4 || (PFFFT_TERMINAL_RADIX8 && ((ip) == 8 || (ip) == 6)))
#define PFFFT_V3_RI_SIZE(ip, l1)                                                                                       \
    ((unsigned long long)(ip) * (unsigned long long)(l1) * 32u > (unsigned long long)(PFFFT_V3_RI_MIN_BYTES))

/* Tuning of PFFFT_DEPTH_FIRST, integer constant expressions too. Measured
   on a Zen 3 core (Ryzen 9 5950X: 32 KiB, 512 KiB and 32 MiB of cache per
   eight cores) and a Haswell one (Xeon E5-2697 v3: 32 KiB, 256 KiB and 35
   MiB), with GCC (on Haswell also Clang), at the powers of two from 2^11
   to 2^22 points and at 3 * 2^k, whose plans end with a radix-6 pass, in
   every complex transform mode: forward and backward, ordered and not, in
   place and not, and a convolution. "Less time" below is the median over
   the modes against the other schedule.

   PFFFT_DEPTH_FIRST_MIN_BYTES, ..._INTEL, ..._AMD: the smallest buffer, 8
   N bytes of a complex transform, for the depth-first schedule with 4
   lanes. pffft_new_setup() takes ..._INTEL on Intel CPUs and ..._AMD on
   AMD ones (CPUID vendor, pffft_cpu_x86.h), ..._ARM_A53 (below) on the
   Arm systems of that class, PFFFT_DEPTH_FIRST_MIN_BYTES on other CPUs,
   on x86 CPUs whose CPUID stops below leaf 7, and in builds without a CPU
   probe (x86 ones without the 8-lane backend, other Arm builds). A build that
   defines PFFFT_DEPTH_FIRST_MIN_BYTES sets it for every vendor and class
   that it does not define a value of its own for: PFFFT_DEPTH_FIRST_MIN_BYTES=0
   makes every complex 4-lane setup depth first where its plan allows. With
   4 lanes a slice is a quarter of the buffer (with 8 a sixteenth), and
   bringing the slices back into natural order costs more than the passes
   gain until the other schedule runs out of a cache level.
   - Haswell: depth first took 4 to 14% less time from 512 KiB to 16 MiB,
     each mode at least 2% less, and a third less at 32 MiB; 3% less at
     256 KiB (one mode 1% more), 2 and 8% more at 64 and 128 KiB, and
     about the same below. The other
     schedule there prefetches its output (PFFFT_PREFETCH,
     pffft_cpu_x86.h); against it without the prefetches, depth first took
     12 to 19% less from 32 KiB on.
   - Zen 3, which does not prefetch: depth first took 2 to 11% more time
     from 128 KiB to 4 MiB, at 8 MiB about the same (backward 6 to 9%
     more), 6% less at 16 MiB and 28% less at 32 MiB; at 3 * 2^k, from
     1.5% less at 48 KiB to 7% more, and the same at 12 MiB.
   - Other CPUs: 8 MiB, the value first measured on Zen 3.

   PFFFT_DEPTH_FIRST_MIN_BYTES_ARM_A53: the same for Linux and Android
   AArch64 systems whose CPUs are all Cortex-A53 or Cortex-A55
   (pffft_cpu_arm.h); other Arm systems take PFFFT_DEPTH_FIRST_MIN_BYTES.
   Measured on a Cortex-A53 (Raspberry Pi 3B: 32 KiB of L1d per core, 512
   KiB of L2 for the four), in user-space cycles, against the other
   schedule in the eight complex modes (forward and backward, ordered and
   not, in place and not): from 512 KiB to 2 MiB depth first took 28 to
   40% fewer cycles in every mode; at 256 KiB 4 to 25% fewer in six modes,
   about the same in place ordered backward and 15% more in place ordered
   forward; at 128 and 192 KiB up to 12% fewer in some modes out of place
   and up to 9% more in others, and up to 25% more in place and ordered;
   at 32 and 64 KiB up to 9% fewer in most modes, below that more. 512 KiB,
   the L2 size of that system, is the smallest size from which every mode
   gains. The L2 of the A53 is configurable (128 KiB to 2 MiB), and the
   A55, grouped with it as an in-order core of the same family, has a
   private L2 and a shared L3 instead; neither is measured,
   so the value is an extrapolation for them.

   PFFFT_DEPTH_FIRST_MIN_BYTES_WIDE: the same with 8 lanes, on every CPU
   that runs them (by default the measured AMD and Haswell-X ones,
   pffft_wide_select.h); measured on Zen 3 only.
   On Zen 3 depth first took 7 to 10% less time from 32 KiB to 2 MiB, every
   mode less, 0.5 to 3% less at 4 and 8 MiB, and 14% more at
   16 KiB; at 3 * 2^k 4 to 7% less from 96 KiB to 1.5 MiB, 1% more at 6
   MiB.

   PFFFT_DEPTH_FIRST_LEAF_BYTES: a leaf is the sub-transform that the last
   passes finish between its part of the buffer and scratch of the same
   size, at least two passes. The depth-first passes go on until the leaf
   is not larger than this, so that leaf and scratch stay in the
   first-level cache. Of leaves from 0.5 to 128 KiB, those of 4 to 16 KiB
   were fastest on Zen 3: smaller ones spend more on calls, larger ones
   leave the cache. On Haswell 16 KiB was fastest too, 8 KiB the same, 4
   KiB 1 to 2% slower, 32 and 64 KiB 5 to 11% slower.

   PFFFT_DEPTH_FIRST_TILE: regions of a slice that are brought into
   natural order together, a power of two. The elements of a region are
   read in sequence and stored 4^deep elements apart (forward; backward
   the reverse), so a tile makes short runs on the one side and bounds the
   streams on the other. Tiles of 4 were fastest; of 16 and 64, up to 20%
   slower with 8 lanes at 2^20 points and several times slower with 4. */
#if defined(PFFFT_DEPTH_FIRST_MIN_BYTES)
/* the build's value, for every vendor and class that has none of its own */
#ifndef PFFFT_DEPTH_FIRST_MIN_BYTES_INTEL
#define PFFFT_DEPTH_FIRST_MIN_BYTES_INTEL (PFFFT_DEPTH_FIRST_MIN_BYTES)
#endif
#ifndef PFFFT_DEPTH_FIRST_MIN_BYTES_AMD
#define PFFFT_DEPTH_FIRST_MIN_BYTES_AMD (PFFFT_DEPTH_FIRST_MIN_BYTES)
#endif
#ifndef PFFFT_DEPTH_FIRST_MIN_BYTES_ARM_A53
#define PFFFT_DEPTH_FIRST_MIN_BYTES_ARM_A53 (PFFFT_DEPTH_FIRST_MIN_BYTES)
#endif
#else
#define PFFFT_DEPTH_FIRST_MIN_BYTES (8 * 1024 * 1024)
#ifndef PFFFT_DEPTH_FIRST_MIN_BYTES_INTEL
#define PFFFT_DEPTH_FIRST_MIN_BYTES_INTEL (512 * 1024)
#endif
#ifndef PFFFT_DEPTH_FIRST_MIN_BYTES_AMD
#define PFFFT_DEPTH_FIRST_MIN_BYTES_AMD (16 * 1024 * 1024)
#endif
#ifndef PFFFT_DEPTH_FIRST_MIN_BYTES_ARM_A53
#define PFFFT_DEPTH_FIRST_MIN_BYTES_ARM_A53 (512 * 1024)
#endif
#endif
#ifndef PFFFT_DEPTH_FIRST_MIN_BYTES_WIDE
#define PFFFT_DEPTH_FIRST_MIN_BYTES_WIDE (32 * 1024)
#endif
#ifndef PFFFT_DEPTH_FIRST_LEAF_BYTES
#define PFFFT_DEPTH_FIRST_LEAF_BYTES 16384
#endif
#ifndef PFFFT_DEPTH_FIRST_TILE
#define PFFFT_DEPTH_FIRST_TILE 4
#endif

/* Tuning of PFFFT_SPLIT, integer constant expressions too.
   PFFFT_SPLIT_MAX_BYTES_REAL and ..._COMPLEX: the largest array, 4 N
   bytes of a real transform and 8 N of a complex one, that
   pffft_new_setup() leaves unsplit; a larger one is split where its plan
   allows (more than two passes; complex plans also not depth first, see
   PFFFT_DEPTH_FIRST). PFFFT_SPLIT_NEVER: none; 0: every one. With ..._INTEL
   and ..._AMD, the values for those CPU vendors, chosen as the depth-first
   thresholds are, with ..._ARM_A53 those of Cortex-A53 and A55 systems
   (pffft_cpu_arm.h; none, see below); the ones without a suffix apply
   to other CPUs and to builds without a CPU probe, and a build that
   defines one sets it for every kind of CPU that it does not define a
   value of its own for. The same values apply to 4 and 8 lanes.

   A split adds a sweep over the buffer (forward: the blocks are gathered
   first; backward: their results are put back in place), which costs more
   than it saves while the breadth-first schedule's two buffers still fit
   in the last-level cache. A split in-place transform also copies its
   result once when the plan's pass count is odd (with one level), which
   the breadth-first one does not. Where an array is larger than the
   limit by a whole first factor, so that a block is too, the blocks are
   split once more. Measured against the breadth-first schedule of the
   same setup, in every mode (forward and backward, ordered or not, in
   place or not), at real arrays of 8 to 32 MiB and complex ones of 10 to
   30 MiB, with 4 and 8 lanes:
   - Haswell (Xeon E5-2697 v3, 35 MiB of L3), with the prefetching passes
     on both sides: with an even pass count real arrays took 2% to 8% less
     time (geometric mean over the modes) at 13.5 to 16 MiB, forward up to
     4% more at 13.5 MiB, and 11% to 26% less from 16.9 to 32 MiB in every
     mode; below 12.5 MiB up to 15% more in place. With an odd pass count
     the in-place modes took up to 7.5% more until 17.2 MiB and up to 2.7%
     until 19.5 MiB. Complex arrays lose up to 13% in place up to 15 MiB
     and up to 5.9% at 16.5 and 17.6 MiB (odd pass counts), and gain 8% to
     23% (geometric mean over the modes) from 16.9 MiB on. The limits are
     those above which every measured size gained in every mode, up to
     2%: 20000 KiB real, 18000 KiB complex.
   - Zen 3 (Ryzen 9 5950X, 32 MiB of L3 per eight cores, with other work
     on the machine): real arrays lose up to 17% (geometric mean) to 12.5
     MiB, gain from 14 MiB, except at 17.2 MiB (4500000 points, a radix-3
     first pass and an odd pass count: 1 to 10% more); complex arrays lose
     up to 4% to 11.25 MiB and gain 7% to 46% from 13.5 MiB. Limits: real
     the 17.2 MiB of 4500000 points, complex 12800 KiB.
   - Cortex-A53 (Raspberry Pi 3B: 32 KiB of L1d per core, 512 KiB of L2 for
     the four, no L3), in user-space cycles, one setup timed with and
     without the split in turn: with one level, real arrays took 5% to 33%
     fewer cycles (geometric mean over the modes) from 320 KiB to 2 MiB and
     complex ones (plans that do not start with radix 4) 4% to 30% fewer
     from 288 KiB to 2 MiB, but real ones 2% to 7% more from 3 MiB and
     complex ones 1% to 12% more from 2.25 MiB; with two levels, real
     arrays took 13% to 35% fewer from 320 KiB to 5.9 MiB and complex ones
     2% to 32% fewer from 288 KiB to 5.9 MiB (sizes with complete results
     in every mode; complex 1 MiB has incomplete repeat coverage in three
     modes), about the same at 6 and 7.8 MiB, and 4% to 13% more from 8 MiB
     on (single modes up to 17%), where the second level's blocks come
     close to the size of the L2 or exceed it, depending on the plan's
     factors (complex 11.7 MiB, with blocks of 480 KiB, took 5.5% more).
     Below 320 and 288 KiB single modes lost up to 18%. As no limit has
     every larger size gaining, none, for the A53 and the A55, which shares
     its class.
   - Other CPUs: none, until measured.
   The second level, against one: real arrays of 128 MiB took 21% to 30%
   less time on both CPUs (one level alone 0 to 7% more than none), 256
   MiB 11% to 24% less (Haswell with 4 lanes and its prefetches: the same,
   both levels together about 2% more than none), complex ones of 96 and
   120 MiB 16% to 26% less. Below, where the blocks are under the limits,
   two levels would take 7% (Haswell) to 14% (Zen 3) less than one at 64
   MiB real, 10% more at 32 MiB real, and 1% to 3% less (Zen 3) or 6% more
   (Haswell) at 36 and 60 MiB complex. */
#define PFFFT_SPLIT_NEVER (-1)
#if defined(PFFFT_SPLIT_MAX_BYTES_REAL)
/* the build's value, for every vendor that has none of its own */
#ifndef PFFFT_SPLIT_MAX_BYTES_REAL_INTEL
#define PFFFT_SPLIT_MAX_BYTES_REAL_INTEL (PFFFT_SPLIT_MAX_BYTES_REAL)
#endif
#ifndef PFFFT_SPLIT_MAX_BYTES_REAL_AMD
#define PFFFT_SPLIT_MAX_BYTES_REAL_AMD (PFFFT_SPLIT_MAX_BYTES_REAL)
#endif
#ifndef PFFFT_SPLIT_MAX_BYTES_REAL_ARM_A53
#define PFFFT_SPLIT_MAX_BYTES_REAL_ARM_A53 (PFFFT_SPLIT_MAX_BYTES_REAL)
#endif
#else
#define PFFFT_SPLIT_MAX_BYTES_REAL PFFFT_SPLIT_NEVER
#ifndef PFFFT_SPLIT_MAX_BYTES_REAL_INTEL
#define PFFFT_SPLIT_MAX_BYTES_REAL_INTEL (20000 * 1024)
#endif
#ifndef PFFFT_SPLIT_MAX_BYTES_REAL_AMD
#define PFFFT_SPLIT_MAX_BYTES_REAL_AMD (4500000 * 4)
#endif
#ifndef PFFFT_SPLIT_MAX_BYTES_REAL_ARM_A53
#define PFFFT_SPLIT_MAX_BYTES_REAL_ARM_A53 PFFFT_SPLIT_NEVER
#endif
#endif
#if defined(PFFFT_SPLIT_MAX_BYTES_COMPLEX)
#ifndef PFFFT_SPLIT_MAX_BYTES_COMPLEX_INTEL
#define PFFFT_SPLIT_MAX_BYTES_COMPLEX_INTEL (PFFFT_SPLIT_MAX_BYTES_COMPLEX)
#endif
#ifndef PFFFT_SPLIT_MAX_BYTES_COMPLEX_AMD
#define PFFFT_SPLIT_MAX_BYTES_COMPLEX_AMD (PFFFT_SPLIT_MAX_BYTES_COMPLEX)
#endif
#ifndef PFFFT_SPLIT_MAX_BYTES_COMPLEX_ARM_A53
#define PFFFT_SPLIT_MAX_BYTES_COMPLEX_ARM_A53 (PFFFT_SPLIT_MAX_BYTES_COMPLEX)
#endif
#else
#define PFFFT_SPLIT_MAX_BYTES_COMPLEX PFFFT_SPLIT_NEVER
#ifndef PFFFT_SPLIT_MAX_BYTES_COMPLEX_INTEL
#define PFFFT_SPLIT_MAX_BYTES_COMPLEX_INTEL (18000 * 1024)
#endif
#ifndef PFFFT_SPLIT_MAX_BYTES_COMPLEX_AMD
#define PFFFT_SPLIT_MAX_BYTES_COMPLEX_AMD (12800 * 1024)
#endif
#ifndef PFFFT_SPLIT_MAX_BYTES_COMPLEX_ARM_A53
#define PFFFT_SPLIT_MAX_BYTES_COMPLEX_ARM_A53 PFFFT_SPLIT_NEVER
#endif
#endif

/* Tuning of the whole-line stores (PFFFT_LINES, pffft_impl.h), integer
   constant expressions too. PFFFT_LINES_MIN_BYTES_REAL and ..._COMPLEX:
   the smallest array, 4 N bytes of a real transform and 8 N of a complex
   one, whose setup takes the passes that store whole lines;
   PFFFT_LINES_NEVER: none; 0: every one. With ..._A53 the values for
   systems whose CPUs are all Cortex-A53 (pffft_cpu_arm.h,
   PFFFT_ARM_ONLY_A53); the ones without a suffix apply to other CPUs, and
   a build that defines one sets it for the A53 too unless it defines that
   one as well. PFFFT_LINES_FINALIZE_MIN_BYTES: in those transforms, the
   smallest complex array whose ordered finalize stores whole lines too.

   A radix-4 pass writes four output streams, two vectors (half a 64-byte
   line) into each per step, and the ordered complex finalize two into each
   quarter per block; the Cortex-A53 reads a line before a partial write of
   it, and not before a line written whole by consecutive stores. Measured
   on a Raspberry Pi 3B (four A53, 32 KiB of L1d per core, 512 KiB of L2,
   GCC 14), one setup timed with the passes of pffft.c and with these in
   turn, 64-byte-aligned buffers, the geometric mean over the eight modes
   (forward and backward, ordered or not, in place or not): real
   transforms 2% to 5% faster from 2 KiB to 24 KiB, 9% to 13% at 32 to 80
   KiB, 19% to 30% at 192 to 320 KiB and 33% to 37% from 768 KiB to 16
   MiB; at 1 KiB and below 1.6% to 13% slower. Complex ones 3% to 7% at 4
   KiB to 24 KiB, 12% to 31% at 32 to 256 KiB (breadth first) and 9% to
   10.5% from 512 KiB to 4 MiB (depth first, whose backward passes are
   other codelets: 2% to 4% there); at 3 KiB one mode 0.6% slower, at 1 KiB
   and below 3.7% to 7% slower. The
   ordered complex finalize alone (plans without a radix-4 pass that can
   use them) cost ordered forward transforms up to 1.2% at 32 KiB, did not
   change them at 156 KiB and took 4.3% and 3.7% off at 781 KiB and 3.9
   MiB, so it starts at 512 KiB, the A53's depth-first threshold. With
   buffers 16 to 48 bytes off the lines the passes gain nothing and lose
   up to 8%, so the transforms take them only for output and work buffers
   that start on a line (pffft_priv_impl.h). Plans with no pass that can
   use them were not changed (within 0.3%). On x86 they lose (Zen 3 10% to
   20% with 4 lanes; Haswell 3% to 10% against its prefetching passes);
   other Arm CPUs are not measured: none. */
#define PFFFT_LINES_NEVER (-1)
#if defined(PFFFT_LINES_MIN_BYTES_REAL) && !defined(PFFFT_LINES_MIN_BYTES_REAL_A53)
#define PFFFT_LINES_MIN_BYTES_REAL_A53 (PFFFT_LINES_MIN_BYTES_REAL)
#endif
#if defined(PFFFT_LINES_MIN_BYTES_COMPLEX) && !defined(PFFFT_LINES_MIN_BYTES_COMPLEX_A53)
#define PFFFT_LINES_MIN_BYTES_COMPLEX_A53 (PFFFT_LINES_MIN_BYTES_COMPLEX)
#endif
#ifndef PFFFT_LINES_MIN_BYTES_REAL
#define PFFFT_LINES_MIN_BYTES_REAL PFFFT_LINES_NEVER
#endif
#ifndef PFFFT_LINES_MIN_BYTES_COMPLEX
#define PFFFT_LINES_MIN_BYTES_COMPLEX PFFFT_LINES_NEVER
#endif
#ifndef PFFFT_LINES_MIN_BYTES_REAL_A53
#define PFFFT_LINES_MIN_BYTES_REAL_A53 (2 * 1024)
#endif
#ifndef PFFFT_LINES_MIN_BYTES_COMPLEX_A53
#define PFFFT_LINES_MIN_BYTES_COMPLEX_A53 (4 * 1024)
#endif
#ifndef PFFFT_LINES_FINALIZE_MIN_BYTES
#define PFFFT_LINES_FINALIZE_MIN_BYTES (512 * 1024)
#endif
/* PFFFT_LINES_TARGET: 1 where the line-store transforms can be built:
   where the Arm CPU probe is (Linux and Android AArch64 with the NEON
   backend of simd/pf_float.h, GCC or Clang, no PFFFT_DISABLE_ARM_CPU_PROBE)
   and the build does not define PFFFT_DISABLE_LINE_STORES. PFFFT_LINES
   (pffft_impl.h) needs PFFFT_LINES_TU too, which CMakeLists.txt defines
   wherever it compiles pffft_lines_tu.c (GCC and Clang builds with SIMD
   whose target may be Linux or Android AArch64): this macro decides where
   that unit has the transforms. */
#if defined(__aarch64__) && defined(__linux__) && defined(__GNUC__) && defined(PFFFT_SIMD_NEON)                        \
    && !defined(PFFFT_DISABLE_ARM_CPU_PROBE) && !defined(PFFFT_DISABLE_LINE_STORES)
#define PFFFT_LINES_TARGET 1
#else
#define PFFFT_LINES_TARGET 0
#endif

/* A definition of the build may be any expression, without parentheses
   (-DPFFFT_TERMINAL_RADIX8=0?0:1): checked in parentheses, then redefined
   as the literal 0 or 1, so that every later use (#if X && ..., and the
   tests) sees one token and needs no parentheses of its own. */
#if (PFFFT_TERMINAL_RADIX8) != 0 && (PFFFT_TERMINAL_RADIX8) != 1
#error "PFFFT_TERMINAL_RADIX8 must be 0 or 1"
#endif
#if (PFFFT_TERMINAL_RADIX8)
#undef PFFFT_TERMINAL_RADIX8
#define PFFFT_TERMINAL_RADIX8 1
#else
#undef PFFFT_TERMINAL_RADIX8
#define PFFFT_TERMINAL_RADIX8 0
#endif
#if (PFFFT_INPLACE_FIRST_PASS) != 0 && (PFFFT_INPLACE_FIRST_PASS) != 1
#error "PFFFT_INPLACE_FIRST_PASS must be 0 or 1"
#endif
#if (PFFFT_INPLACE_FIRST_PASS)
#undef PFFFT_INPLACE_FIRST_PASS
#define PFFFT_INPLACE_FIRST_PASS 1
#else
#undef PFFFT_INPLACE_FIRST_PASS
#define PFFFT_INPLACE_FIRST_PASS 0
#endif
#if (PFFFT_DEPTH_FIRST) != 0 && (PFFFT_DEPTH_FIRST) != 1
#error "PFFFT_DEPTH_FIRST must be 0 or 1"
#endif
#if (PFFFT_DEPTH_FIRST)
#undef PFFFT_DEPTH_FIRST
#define PFFFT_DEPTH_FIRST 1
#else
#undef PFFFT_DEPTH_FIRST
#define PFFFT_DEPTH_FIRST 0
#endif
#if (PFFFT_SPLIT) != 0 && (PFFFT_SPLIT) != 1
#error "PFFFT_SPLIT must be 0 or 1"
#endif
#if (PFFFT_SPLIT)
#undef PFFFT_SPLIT
#define PFFFT_SPLIT 1
#else
#undef PFFFT_SPLIT
#define PFFFT_SPLIT 0
#endif
/* negative, other than PFFFT_SPLIT_NEVER (an unsigned value never is) */
#if ((PFFFT_SPLIT_MAX_BYTES_REAL) < 0 && (PFFFT_SPLIT_MAX_BYTES_REAL) != -1)                                           \
    || ((PFFFT_SPLIT_MAX_BYTES_REAL_INTEL) < 0 && (PFFFT_SPLIT_MAX_BYTES_REAL_INTEL) != -1)                            \
    || ((PFFFT_SPLIT_MAX_BYTES_REAL_AMD) < 0 && (PFFFT_SPLIT_MAX_BYTES_REAL_AMD) != -1)                                \
    || ((PFFFT_SPLIT_MAX_BYTES_REAL_ARM_A53) < 0 && (PFFFT_SPLIT_MAX_BYTES_REAL_ARM_A53) != -1)                        \
    || ((PFFFT_SPLIT_MAX_BYTES_COMPLEX) < 0 && (PFFFT_SPLIT_MAX_BYTES_COMPLEX) != -1)                                  \
    || ((PFFFT_SPLIT_MAX_BYTES_COMPLEX_INTEL) < 0 && (PFFFT_SPLIT_MAX_BYTES_COMPLEX_INTEL) != -1)                      \
    || ((PFFFT_SPLIT_MAX_BYTES_COMPLEX_AMD) < 0 && (PFFFT_SPLIT_MAX_BYTES_COMPLEX_AMD) != -1)                          \
    || ((PFFFT_SPLIT_MAX_BYTES_COMPLEX_ARM_A53) < 0 && (PFFFT_SPLIT_MAX_BYTES_COMPLEX_ARM_A53) != -1)
#error "PFFFT_SPLIT_MAX_BYTES_* must be PFFFT_SPLIT_NEVER (-1) or not negative"
#endif
#if ((PFFFT_LINES_MIN_BYTES_REAL) < 0 && (PFFFT_LINES_MIN_BYTES_REAL) != -1)                                           \
    || ((PFFFT_LINES_MIN_BYTES_COMPLEX) < 0 && (PFFFT_LINES_MIN_BYTES_COMPLEX) != -1)                                  \
    || ((PFFFT_LINES_MIN_BYTES_REAL_A53) < 0 && (PFFFT_LINES_MIN_BYTES_REAL_A53) != -1)                                \
    || ((PFFFT_LINES_MIN_BYTES_COMPLEX_A53) < 0 && (PFFFT_LINES_MIN_BYTES_COMPLEX_A53) != -1)
#error "PFFFT_LINES_MIN_BYTES_* must be PFFFT_LINES_NEVER (-1) or not negative"
#endif
#if (PFFFT_LINES_FINALIZE_MIN_BYTES) < 0
#error "PFFFT_LINES_FINALIZE_MIN_BYTES must not be negative"
#endif
#if (PFFFT_DEPTH_FIRST_MIN_BYTES) < 0 || (PFFFT_DEPTH_FIRST_MIN_BYTES_WIDE) < 0 || (PFFFT_DEPTH_FIRST_LEAF_BYTES) < 0
#error "PFFFT_DEPTH_FIRST_MIN_BYTES, ..._MIN_BYTES_WIDE and ..._LEAF_BYTES must not be negative"
#endif
#if (PFFFT_DEPTH_FIRST_MIN_BYTES_INTEL) < 0 || (PFFFT_DEPTH_FIRST_MIN_BYTES_AMD) < 0                                   \
    || (PFFFT_DEPTH_FIRST_MIN_BYTES_ARM_A53) < 0
#error "PFFFT_DEPTH_FIRST_MIN_BYTES_INTEL, ..._MIN_BYTES_AMD and ..._MIN_BYTES_ARM_A53 must not be negative"
#endif
#if (PFFFT_V3_RI_MIN_BYTES) < 0
#error "PFFFT_V3_RI_MIN_BYTES must not be negative"
#endif
#if (PFFFT_REAL_RADIX6_MAX_BYTES) < 0 || (PFFFT_REAL_RADIX6_MAX_BYTES_WIDE) < 0
#error "PFFFT_REAL_RADIX6_MAX_BYTES and ..._MAX_BYTES_WIDE must not be negative"
#endif
#if (PFFFT_DEPTH_FIRST_TILE) < 1 || (PFFFT_DEPTH_FIRST_TILE) > 256                                                     \
    || ((PFFFT_DEPTH_FIRST_TILE) & ((PFFFT_DEPTH_FIRST_TILE) - 1)) != 0
#error "PFFFT_DEPTH_FIRST_TILE must be a power of two up to 256"
#endif

#endif /* PFFFT_PASS_CONFIG_H */
