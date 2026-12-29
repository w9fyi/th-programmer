// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * Copyright (C) 2026 by arancormonk <180709949+arancormonk@users.noreply.github.com>
 */

/*
  Runtime detection for the 8-lane AVX2 float backend (pffft_wide_impl.h)
  and for the output prefetching of the 4-lane passes.

  The CPUID and XGETBV instructions are reached through a small table of
  function pointers so that tests can replace them with fakes and check
  both the decoding and the order of the probes: XGETBV may only run once
  CPUID reports OSXSAVE, and a leaf may only be queried when CPUID leaf 0
  (or 8000_0000h for the extended leaves) reports it. Everything is static;
  pffft.c and tests include this file. The probe keeps no state:
  pffft_new_setup() runs it on every call.
*/

#ifndef PFFFT_CPU_X86_H
#define PFFFT_CPU_X86_H

/* for thresholds a build may give with ULLONG_MAX or UINT64_C(), as
   pffft_pass_config.h's (PFFFT_X86_V3_MIN_BYTES, PFFFT_X86_V3_MAX_BYTES) */
#include <limits.h>
#include <stdint.h>

/* MSVC with the 8-lane backend in pffft_wide_tu.c (see pffft.c) */
#if defined(PFFFT_WIDE_TU) && defined(_MSC_VER) && !defined(__clang__) && !defined(PFFFT_WIDE_SEPARATE)
#define PFFFT_WIDE_SEPARATE 1
#endif

#define PFFFT_X86_VENDOR_OTHER                      0
#define PFFFT_X86_VENDOR_INTEL                      1
#define PFFFT_X86_VENDOR_AMD                        2

#define PFFFT_X86_ECX1_SSE3                         (1u << 0)
#define PFFFT_X86_ECX1_SSSE3                        (1u << 9)
#define PFFFT_X86_ECX1_FMA                          (1u << 12)
#define PFFFT_X86_ECX1_SSE41                        (1u << 19)
#define PFFFT_X86_ECX1_SSE42                        (1u << 20)
#define PFFFT_X86_ECX1_POPCNT                       (1u << 23)
#define PFFFT_X86_ECX1_XSAVE                        (1u << 26)
#define PFFFT_X86_ECX1_OSXSAVE                      (1u << 27)
#define PFFFT_X86_ECX1_AVX                          (1u << 28)
#define PFFFT_X86_ECX1_MOVBE                        (1u << 22)
#define PFFFT_X86_ECX1_F16C                         (1u << 29)
#define PFFFT_X86_EBX7_BMI1                         (1u << 3)
#define PFFFT_X86_EBX7_AVX2                         (1u << 5)
#define PFFFT_X86_EBX7_BMI2                         (1u << 8)
#define PFFFT_X86_ECX81_LZCNT                       (1u << 5) /* leaf 8000_0001h */
#define PFFFT_X86_EDX7_HYBRID                       (1u << 15)
#define PFFFT_X86_ECX81_TOPOEXT                     (1u << 22) /* leaf 8000_0001h: AMD leaf 8000_001Dh exists */
#define PFFFT_X86_XCR0_SSE_AVX                      0x6u       /* XMM and YMM state enabled by the OS */

/*
  The instruction set extensions the 8-lane code may use: everything the
  compilers' avx2,fma target implies (GCC and Clang also enable SSE3 to
  SSE4.2, POPCNT and XSAVE with it), and when MSVC compiles it with
  /arch:AVX2 (PFFFT_WIDE_SEPARATE) the rest of x86-64-v3, since /arch:AVX2
  may also use BMI and related instructions. pffft_x86_decode_wide()
  requires every entry (fma only when the build uses FMA), and
  tests/check_isa_baseline.py reads this table for the instructions it
  allows in pffft_w8_* functions (the _TU entries with --wide-tu).
  Entries: name, CPUID register (1: leaf 1 ecx, 7: leaf 7 ebx, 0x81: leaf
  8000_0001h ecx), bit.
*/
#define PFFFT_X86_WIDE_ISA_ENTRY(name, reg, bit)    {name, reg, bit}
#define PFFFT_X86_WIDE_ISA_TU_ENTRY(name, reg, bit) {name, reg, bit}

typedef struct {
    const char* name;
    int reg;
    unsigned bit;
} pffft_x86_isa_entry;

static const pffft_x86_isa_entry pffft_x86_wide_isa[] = {
    PFFFT_X86_WIDE_ISA_ENTRY("sse3", 1, PFFFT_X86_ECX1_SSE3),
    PFFFT_X86_WIDE_ISA_ENTRY("ssse3", 1, PFFFT_X86_ECX1_SSSE3),
    PFFFT_X86_WIDE_ISA_ENTRY("sse4.1", 1, PFFFT_X86_ECX1_SSE41),
    PFFFT_X86_WIDE_ISA_ENTRY("sse4.2", 1, PFFFT_X86_ECX1_SSE42),
    PFFFT_X86_WIDE_ISA_ENTRY("popcnt", 1, PFFFT_X86_ECX1_POPCNT),
    PFFFT_X86_WIDE_ISA_ENTRY("xsave", 1, PFFFT_X86_ECX1_XSAVE),
    PFFFT_X86_WIDE_ISA_ENTRY("avx", 1, PFFFT_X86_ECX1_AVX),
    PFFFT_X86_WIDE_ISA_ENTRY("avx2", 7, PFFFT_X86_EBX7_AVX2),
    PFFFT_X86_WIDE_ISA_ENTRY("fma", 1, PFFFT_X86_ECX1_FMA)
#if defined(PFFFT_WIDE_SEPARATE)
        ,
    PFFFT_X86_WIDE_ISA_TU_ENTRY("bmi1", 7, PFFFT_X86_EBX7_BMI1),
    PFFFT_X86_WIDE_ISA_TU_ENTRY("bmi2", 7, PFFFT_X86_EBX7_BMI2),
    PFFFT_X86_WIDE_ISA_TU_ENTRY("lzcnt", 0x81, PFFFT_X86_ECX81_LZCNT),
    PFFFT_X86_WIDE_ISA_TU_ENTRY("movbe", 1, PFFFT_X86_ECX1_MOVBE),
    PFFFT_X86_WIDE_ISA_TU_ENTRY("f16c", 1, PFFFT_X86_ECX1_F16C)
#endif
};
#define PFFFT_X86_WIDE_ISA_COUNT ((int)(sizeof(pffft_x86_wide_isa) / sizeof(pffft_x86_wide_isa[0])))

typedef struct {
    /* regs[0..3] = eax, ebx, ecx, edx of CPUID(leaf, subleaf) */
    void (*cpuid)(void* ctx, unsigned leaf, unsigned subleaf, unsigned* regs);
    /* XCR register 'index' */
    unsigned long long (*xgetbv)(void* ctx, unsigned index);
    void* ctx;
} pffft_x86_cpu_ops;

typedef struct {
    int vendor;
    unsigned family, model;
    int hybrid; /* CPUID.(EAX=7,ECX=0):EDX[15] */
    unsigned max_leaf;
} pffft_x86_cpu_id;

/* pure decision from the register values */
static int
pffft_x86_decode_wide(unsigned max_leaf, unsigned ecx1, unsigned ebx7, unsigned ecx81, unsigned long long xcr0,
                      int need_fma) {
    int k;
    if (max_leaf < 7) {
        return 0;
    }
    if (!(ecx1 & PFFFT_X86_ECX1_OSXSAVE)) {
        return 0;
    }
    if ((xcr0 & PFFFT_X86_XCR0_SSE_AVX) != PFFFT_X86_XCR0_SSE_AVX) {
        return 0;
    }
    for (k = 0; k < PFFFT_X86_WIDE_ISA_COUNT; ++k) {
        const pffft_x86_isa_entry* e = &pffft_x86_wide_isa[k];
        if (!need_fma && e->bit == PFFFT_X86_ECX1_FMA && e->reg == 1) {
            continue;
        }
        if (!((e->reg == 7 ? ebx7 : e->reg == 0x81 ? ecx81 : ecx1) & e->bit)) {
            return 0;
        }
    }
    return 1;
}

/* nonzero when the CPU and OS can run AVX2 (and FMA, if need_fma) code;
   fills *id with the vendor and display family/model when non-NULL */
static int
pffft_x86_probe_wide(const pffft_x86_cpu_ops* ops, int need_fma, pffft_x86_cpu_id* id) {
    unsigned r[4], max_leaf, ecx1, ebx7, ecx81 = 0;
    unsigned long long xcr0;
    if (id) {
        id->vendor = PFFFT_X86_VENDOR_OTHER;
        id->family = id->model = 0;
        id->hybrid = 0;
        id->max_leaf = 0;
    }

    ops->cpuid(ops->ctx, 0, 0, r);
    max_leaf = r[0];
    if (id) {
        id->max_leaf = max_leaf;
    }
    if (max_leaf < 7) {
        return 0;
    }
    if (id) {
        /* vendor string in ebx, edx, ecx */
        if (r[1] == 0x756e6547u && r[3] == 0x49656e69u && r[2] == 0x6c65746eu) {
            id->vendor = PFFFT_X86_VENDOR_INTEL; /* "GenuineIntel" */
        } else if (r[1] == 0x68747541u && r[3] == 0x69746e65u && r[2] == 0x444d4163u) {
            id->vendor = PFFFT_X86_VENDOR_AMD; /* "AuthenticAMD" */
        }
    }

    ops->cpuid(ops->ctx, 1, 0, r);
    ecx1 = r[2];
    if (id) {
        unsigned family = (r[0] >> 8) & 0xFu, model = (r[0] >> 4) & 0xFu;
        if (family == 0xFu) {
            family += (r[0] >> 20) & 0xFFu;
        }
        if (family == 0x6u || family >= 0xFu) {
            model += ((r[0] >> 16) & 0xFu) << 4;
        }
        id->family = family;
        id->model = model;
    }
    if (!(ecx1 & PFFFT_X86_ECX1_OSXSAVE) || !(ecx1 & PFFFT_X86_ECX1_AVX)) {
        return 0;
    }
    if (need_fma && !(ecx1 & PFFFT_X86_ECX1_FMA)) {
        return 0;
    }

    xcr0 = ops->xgetbv(ops->ctx, 0);
    ops->cpuid(ops->ctx, 7, 0, r);
    ebx7 = r[1];
    if (id) {
        id->hybrid = (r[3] & PFFFT_X86_EDX7_HYBRID) != 0;
    }
    ops->cpuid(ops->ctx, 0x80000000u, 0, r);
    if (r[0] >= 0x80000001u && r[0] <= 0x8000FFFFu) {
        ops->cpuid(ops->ctx, 0x80000001u, 0, r);
        ecx81 = r[2];
    }
    return pffft_x86_decode_wide(max_leaf, ecx1, ebx7, ecx81, xcr0, need_fma);
}

/* size in bytes of a deterministic cache parameter leaf's cache (Intel leaf
   4, AMD leaf 8000_001Dh: same layout, all four counts stored minus one) */
static unsigned long long
pffft_x86_cache_bytes(const unsigned* r) {
    const unsigned long long ways = ((r[1] >> 22) & 0x3FFu) + 1;
    const unsigned long long partitions = ((r[1] >> 12) & 0x3FFu) + 1;
    const unsigned long long line = (r[1] & 0xFFFu) + 1;
    const unsigned long long sets = (unsigned long long)r[2] + 1;
    return ways * partitions * line * sets; /* at most 2^52: no overflow */
}

/* the data or unified cache of that level in a deterministic cache leaf,
   0 if none */
static unsigned long long
pffft_x86_cache_from_leaf(const pffft_x86_cpu_ops* ops, unsigned leaf, unsigned want_level) {
    unsigned r[4], k;
    for (k = 0; k < 32; ++k) {
        unsigned type, level;
        ops->cpuid(ops->ctx, leaf, k, r);
        type = r[0] & 0x1Fu;
        level = (r[0] >> 5) & 0x7u;
        if (type == 0) {
            break; /* no more caches */
        }
        if (level == want_level && (type == 1 || type == 3)) {
            return pffft_x86_cache_bytes(r);
        }
    }
    return 0;
}

/* the level-2 data or unified cache in a deterministic cache leaf, 0 if none */
static unsigned long long
pffft_x86_l2_from_leaf(const pffft_x86_cpu_ops* ops, unsigned leaf) {
    return pffft_x86_cache_from_leaf(ops, leaf, 2);
}

/*
  Per-core L2 size in bytes from the deterministic cache leaves (Intel leaf
  4; AMD leaf 8000_001Dh when TOPOEXT is set), else AMD's legacy leaf
  8000_0006h ECX[31:16] in KiB; 0 when unknown. Intel's legacy leaf is not
  used: it can disagree with leaf 4 (e.g. 256 KiB vs 512 KiB on Ice Lake).
  Needs the vendor and max_leaf from pffft_x86_probe_wide().
*/
static unsigned long long
pffft_x86_l2_bytes(const pffft_x86_cpu_ops* ops, const pffft_x86_cpu_id* id) {
    unsigned r[4], max_ext;
    if (id->vendor == PFFFT_X86_VENDOR_INTEL) {
        return id->max_leaf >= 4 ? pffft_x86_l2_from_leaf(ops, 4) : 0;
    }
    if (id->vendor != PFFFT_X86_VENDOR_AMD) {
        return 0;
    }
    ops->cpuid(ops->ctx, 0x80000000u, 0, r);
    max_ext = r[0];
    if (max_ext < 0x80000001u || max_ext > 0x8000FFFFu) {
        return 0;
    }
    ops->cpuid(ops->ctx, 0x80000001u, 0, r);
    if ((r[2] & PFFFT_X86_ECX81_TOPOEXT) && max_ext >= 0x8000001Du) {
        unsigned long long l2 = pffft_x86_l2_from_leaf(ops, 0x8000001Du);
        if (l2) {
            return l2;
        }
    }
    if (max_ext >= 0x80000006u) {
        ops->cpuid(ops->ctx, 0x80000006u, 0, r);
        return (unsigned long long)(r[2] >> 16) * 1024u;
    }
    return 0;
}

/*
  Output prefetching of the 4-lane SSE passes (PFFFT_PREFETCH,
  pffft_passes_impl.h): 1 if a transform whose arrays have 'bytes' bytes
  each should run them (PFFFT_SETUP_PF, pffft_setup.h), else 0.

  Out of the level-1 data cache the passes are bound by their stores. On
  an Intel core prefetching the lines they write made real transforms 20
  to 38% and complex ones 9 to 18% faster (Haswell, Xeon E5-2697 v3, 32
  KiB, from 24 and 32 KiB per array on), as upstream PFFFT found on later
  ones (Coffee Lake, Ice Lake, Emerald and Granite Rapids Xeons). On AMD
  Zen cores the prefetches cost 1.5 to 7.5% at every size (Zen 3, Ryzen 9
  5950X; upstream: up to 6% with gcc, 14% with MSVC). So: Intel family 6
  big cores only. Not Atom cores, nor hybrid parts, whose E-cores and the
  core a setup runs on were not measured; not later families either.

  The passes prefetch from half the level-1 data cache on: below it they
  cost up to 3% on Haswell (from 10 KiB on, the first pass of a backward
  real transform alone gained 3 to 5%, which a single setting for all the
  passes gives up), and half the cache is also what upstream PFFFT
  measured best on Intel cores with 48 KiB (24 KiB) and 32 KiB (16 KiB).
  The exception, also from upstream: complex transforms on Ice Lake server
  cores (models 6Ah, 6Ch) ran up to 6% slower with prefetches below 1 MiB.
  The size comes from the deterministic cache leaf 4; without it (a
  virtual machine may hide it) nothing prefetches. No CPUID below 8 KiB,
  the threshold of the smallest level-1 cache considered (16 KiB).
*/
#if !defined(PFFFT_PREFETCH) || PFFFT_PREFETCH /* the tests include this file without it */
static const unsigned char pffft_x86_intel_atom[] = {
    0x1C, 0x26, 0x27, 0x35, 0x36,             /* Bonnell, Saltwell */
    0x37, 0x4A, 0x4C, 0x4D, 0x5A, 0x5D, 0x75, /* Silvermont, Airmont */
    0x57, 0x85,                               /* Knights Landing, Knights Mill */
    0x5C, 0x5F, 0x7A,                         /* Goldmont, Goldmont Plus */
    0x86, 0x96, 0x9C,                         /* Tremont */
    0xBE,                                     /* Gracemont (Alder Lake-N) */
    0xAF, 0xB6, 0xDD,                         /* Crestmont, Darkmont */
};

static int
pffft_x86_prefetch_passes(const pffft_x86_cpu_ops* ops, unsigned long long bytes, int real) {
    unsigned r[4], max_leaf, family, model, k;
    unsigned long long l1d, min;
    if (bytes < 8192u) {
        return 0;
    }
    ops->cpuid(ops->ctx, 0, 0, r);
    max_leaf = r[0];
    if (!(r[1] == 0x756e6547u && r[3] == 0x49656e69u && r[2] == 0x6c65746eu) || max_leaf < 4) {
        return 0; /* not "GenuineIntel", or no leaf 4 */
    }
    ops->cpuid(ops->ctx, 1, 0, r);
    family = (r[0] >> 8) & 0xFu;
    model = ((r[0] >> 4) & 0xFu) | (((r[0] >> 16) & 0xFu) << 4);
    if (family != 6) {
        return 0;
    }
    for (k = 0; k < sizeof(pffft_x86_intel_atom); ++k) {
        if (model == pffft_x86_intel_atom[k]) {
            return 0;
        }
    }
    if (max_leaf >= 7) {
        ops->cpuid(ops->ctx, 7, 0, r);
        if (r[3] & PFFFT_X86_EDX7_HYBRID) {
            return 0;
        }
    }
    l1d = pffft_x86_cache_from_leaf(ops, 4, 1);
    if (l1d < 16384u || l1d > 1048576u) {
        return 0; /* none, or not a level-1 size */
    }
    min = l1d / 2;
    if (!real && (model == 0x6A || model == 0x6C)) {
        min = 1048576u; /* Ice Lake server */
    }
    return bytes >= min;
}
#endif

/*
  CPU classes for the default 8-lane backend selection

  measured  the backend was measured faster than the 4-lane one for every
            mode at the sizes of the class's own table, in each sweep
            behind it: Zen 3 desktop (Vermeer: Ryzen 9 5950X), Zen 3 server
            (Genesis, Chagall: EPYC 7763 on GitHub-hosted runners), Zen 4
            (EPYC 9V74 on GitHub-hosted runners), Haswell-X (Intel family
            6 model 3Fh, measured on a Xeon E5-2697 v3; the model also
            covers the other Xeon E5 and E7 v3 parts and the Core i7-58xx
            and 59xx, with 10 to 45 MiB of L3 instead of 35, which use the
            same table unmeasured). The Zen 3 models that were not
            measured (the Cezanne and Rembrandt APUs) use the sizes that
            passed on both measured Zen 3 models. Haswell-X takes only
            the complex sizes of its sweeps from 16384 points and no real
            ones: a transform run alone after other work pays the CPU's
            AVX clock transition, which made such a transform slower
            than the 4-lane code below that size, although back to back
            8 lanes won from complex 128 points. On the Xeon any packed
            FMA (at 128 bits as well) or 256-bit packed multiply, after a
            stretch without one, stalled every core of the package for
            about 10 us, then ran them at 2.90 instead of 3.10 GHz (6.5%
            less work per unit of time) until 1.1 to 1.2 ms after the
            last such instruction, then stalled them for about 10 us
            again: one transform followed by 11.6 ms of scalar work took
            about 100 us longer in all than with the 4-lane code.
  inferred  not measured; cores whose documented 256-bit FP datapaths are
            full width and that have no AVX frequency licences, so the
            per-element instruction saving should carry over: the sizes of
            the stricter inferred table, within an L2 working-set limit.
  off       everything else: 4 lanes. ISA support alone does not tell how
            fast 256-bit arithmetic, lane-crossing permutes or the caches
            are; this includes 128-bit datapaths (Zen, Zen+, Hygon,
            Excavator, Atom cores), hybrid parts (a thread may run on its
            E-cores), the other Intel server parts, unknown models and
            future families.

  Family/model ranges from LLVM llvm/lib/TargetParser/Host.cpp (main, 2026),
  cross-checked with AMD's family/model table and Linux intel-family.h.
*/
#define PFFFT_X86_WIDE_OFF            0
#define PFFFT_X86_WIDE_INFERRED       1
#define PFFFT_X86_WIDE_ZEN3           2 /* measured microarchitecture: both Zen 3 models' sizes */
#define PFFFT_X86_WIDE_ZEN4           3 /* measured */
#define PFFFT_X86_WIDE_ZEN3_DESKTOP   4 /* measured */
#define PFFFT_X86_WIDE_ZEN3_SERVER    5 /* measured */
#define PFFFT_X86_WIDE_HASWELL_X      6 /* measured */
#define PFFFT_X86_WIDE_IS_MEASURED(c) ((c) >= PFFFT_X86_WIDE_ZEN3)

typedef struct {
    unsigned family, lo, hi;
} pffft_x86_model_range;

static const pffft_x86_model_range pffft_x86_amd_zen3_server[] = {
    {0x19, 0x00, 0x0F}, /* Zen 3: Genesis, Chagall */
};
static const pffft_x86_model_range pffft_x86_amd_zen3_desktop[] = {
    {0x19, 0x20, 0x2F}, /* Zen 3: Vermeer */
};
static const pffft_x86_model_range pffft_x86_amd_zen3[] = {
    {0x19, 0x40, 0x5F}, /* Zen 3+: Rembrandt; Zen 3: Cezanne */
};
static const pffft_x86_model_range pffft_x86_amd_zen4[] = {
    {0x19, 0x10, 0x1F}, /* Zen 4: Stones, Storm Peak */
    {0x19, 0x60, 0x7F}, /* Zen 4: Raphael, Phoenix, Phoenix 2, Hawk Point */
    {0x19, 0xA0, 0xAF}, /* Zen 4: Stones-Dense */
};
static const pffft_x86_model_range pffft_x86_amd_inferred[] = {
    {0x17, 0x30, 0x3F}, /* Zen 2: Starship (Rome) */
    {0x17, 0x47, 0x47}, /* Zen 2: Cardinal */
    {0x17, 0x60, 0x7F}, /* Zen 2: Renoir, Lucienne, Matisse */
    {0x17, 0x84, 0x87}, /* Zen 2: ProjectX */
    {0x17, 0x90, 0xAF}, /* Zen 2: VanGogh, Mero, Mendocino */
    {0x19, 0x30, 0x3F}, /* Zen 3: Badami */
    {0x1A, 0x00, 0x4F}, /* Zen 5: Breithorn(-Dense), Strix 1-3, Granite Ridge */
    {0x1A, 0x60, 0x77}, /* Zen 5: Krackan 1, Sarlak */
    {0x1A, 0xD0, 0xD7}, /* Zen 5: Annapurna */
};
/* family 6 client big cores, not hybrid */
static const unsigned char pffft_x86_intel_inferred[] = {
    0x3C, 0x45, 0x46,                   /* Haswell */
    0x3D, 0x47,                         /* Broadwell */
    0x4E, 0x5E, 0x8E, 0x9E, 0xA5, 0xA6, /* Skylake, Kaby/Coffee/Comet Lake */
    0x66,                               /* Cannon Lake */
    0x7D, 0x7E,                         /* Ice Lake client */
    0x8C, 0x8D,                         /* Tiger Lake */
    0xA7,                               /* Rocket Lake */
};
/* family 6 hybrid-generation models with P-core-only parts: inferred when
   the Hybrid bit is clear (e.g. i5-12400, i3-13100); off otherwise */
static const unsigned char pffft_x86_intel_pcore_only[] = {
    0x97, /* Alder Lake-S */
    0xB7,
    0xBF, /* Raptor Lake-S */
};

static int
pffft_x86_in_ranges(const pffft_x86_model_range* r, int n, const pffft_x86_cpu_id* id) {
    int k;
    for (k = 0; k < n; ++k) {
        if (id->family == r[k].family && id->model >= r[k].lo && id->model <= r[k].hi) {
            return 1;
        }
    }
    return 0;
}

static int
pffft_x86_in_models(const unsigned char* m, int n, unsigned model) {
    int k;
    for (k = 0; k < n; ++k) {
        if (model == m[k]) {
            return 1;
        }
    }
    return 0;
}

static int
pffft_x86_wide_class(const pffft_x86_cpu_id* id) {
#define PFFFT_X86_COUNT(a) ((int)(sizeof(a) / sizeof((a)[0])))
    if (id->vendor == PFFFT_X86_VENDOR_AMD) {
        if (pffft_x86_in_ranges(pffft_x86_amd_zen3_desktop, PFFFT_X86_COUNT(pffft_x86_amd_zen3_desktop), id)) {
            return PFFFT_X86_WIDE_ZEN3_DESKTOP;
        }
        if (pffft_x86_in_ranges(pffft_x86_amd_zen3_server, PFFFT_X86_COUNT(pffft_x86_amd_zen3_server), id)) {
            return PFFFT_X86_WIDE_ZEN3_SERVER;
        }
        if (pffft_x86_in_ranges(pffft_x86_amd_zen3, PFFFT_X86_COUNT(pffft_x86_amd_zen3), id)) {
            return PFFFT_X86_WIDE_ZEN3;
        }
        if (pffft_x86_in_ranges(pffft_x86_amd_zen4, PFFFT_X86_COUNT(pffft_x86_amd_zen4), id)) {
            return PFFFT_X86_WIDE_ZEN4;
        }
        if (pffft_x86_in_ranges(pffft_x86_amd_inferred, PFFFT_X86_COUNT(pffft_x86_amd_inferred), id)) {
            return PFFFT_X86_WIDE_INFERRED;
        }
    } else if (id->vendor == PFFFT_X86_VENDOR_INTEL && id->family == 6 && !id->hybrid) {
        if (id->model == 0x3F) {
            return PFFFT_X86_WIDE_HASWELL_X;
        }
        if (pffft_x86_in_models(pffft_x86_intel_inferred, PFFFT_X86_COUNT(pffft_x86_intel_inferred), id->model)
            || pffft_x86_in_models(pffft_x86_intel_pcore_only, PFFFT_X86_COUNT(pffft_x86_intel_pcore_only),
                                   id->model)) {
            return PFFFT_X86_WIDE_INFERRED;
        }
    }
#undef PFFFT_X86_COUNT
    return PFFFT_X86_WIDE_OFF;
}

/*
  The 4-lane transforms compiled for AVX2 and FMA (PFFFT_V3, pffft_v3_tu.c)
  for a 4-lane setup whose arrays have 'bytes' bytes each: 1 if
  pffft_new_setup() uses them, 0 if not, -1 if they were asked for and the
  CPU cannot run them. request: 1 forced on, -1 off, 0 by the rule below;
  prefetch: whether the build has the prefetching passes (PFFFT_PREFETCH).
  Decided apart from the schedule (depth first, split, prefetching), so
  that no schedule changes a setup's arithmetic: a setup that runs them
  does not prefetch, and one that does not is as before.

  Measured against the SSE code on a Ryzen 9 5950X (Zen 3, Vermeer) and a
  Xeon E5-2697 v3 (Haswell-EP): 3 to 20% faster back to back from 512
  bytes per array on; below, the call into pffft_v3_tu.c costs about what FMA saves (with
  GCC on the Xeon, unordered transforms of 96 real points took 0.7 to 2.5%
  longer, of 48 complex points up to 0.5%, and of 32 real or 16 and 32
  complex points up to 13%); on Haswell without prefetching they were 3 to
  5% slower out of the caches. So, where the CPU passes the check of the
  8-lane backend with FMA: from PFFFT_X86_V3_MIN_BYTES on; at every larger
  size on the measured Zen 3 desktop class; elsewhere, the unmeasured CPUs
  included, below PFFFT_X86_V3_MAX_BYTES and where the SSE code would not
  prefetch by default (pffft_x86_prefetch_passes(), in builds that have the
  prefetching passes: 'prefetch'). Not on Haswell-X (Intel family 6 model
  3Fh) unless the build defines PFFFT_V3_HASWELL_EP=1 ('haswell_ep'):
  there one packed FMA, at 128 bits as well, switches the whole package
  to its AVX clock (see the Haswell-X class above), so a transform run
  alone after other work, with the 11.6 ms of scalar work after it, took
  about 100 us longer in all than with the SSE code on the Xeon (complex
  80 to 2000 points), mostly in that work, while back to back the copy
  saved only 1 to 12% of the transform's time. A build whose native code has
  packed FMA itself (PFFFT_V3_FUSED) has nothing to avoid there. Both tests
  read the CPU's own numbers (Zen 3 desktop by pffft_x86_wide_class(),
  Haswell-X by vendor, family and model, whatever the hybrid bit), never the
  class the 8-lane research builds substitute (PFFFT_WIDE_UNKNOWN_CPUS,
  PFFFT_WIDE_INFERRED). Below the minimum the CPU is not read at all.
*/
#if !defined(PFFFT_V3) || PFFFT_V3 /* the tests include this file without it */
#ifndef PFFFT_X86_V3_MIN_BYTES
#define PFFFT_X86_V3_MIN_BYTES 512u /* real 128, complex 64 points */
#endif
#ifndef PFFFT_X86_V3_MAX_BYTES
#define PFFFT_X86_V3_MAX_BYTES 16384u /* real 4096, complex 2048 points: not those */
#endif
/* the thresholds as variables, so that any value a build gives them (0
   included) compiles without a warning about a comparison that is always
   true or false */
static const unsigned long long pffft_x86_v3_min_bytes = (unsigned long long)(PFFFT_X86_V3_MIN_BYTES);
static const unsigned long long pffft_x86_v3_max_bytes = (unsigned long long)(PFFFT_X86_V3_MAX_BYTES);
/* the policy for Haswell-X (pffft_wide_config.h): 1 as on the other CPUs */
#if defined(PFFFT_V3_ON_HASWELL_X) && PFFFT_V3_ON_HASWELL_X
static const int pffft_x86_v3_haswell_ep = 1;
#else
static const int pffft_x86_v3_haswell_ep = 0;
#endif

/* the rule with the thresholds and the Haswell-X policy given (the tests
   pass the library's: pffft_internal_v3_limits(),
   pffft_internal_v3_haswell_ep()); *id (where not NULL) receives the CPU
   the probe decoded wherever the result is 1, forced or not, for the
   decisions that follow it (pffft_x86_ri_cpu()) */
static int
pffft_x86_v3_select_within(const pffft_x86_cpu_ops* ops, unsigned long long bytes, int real, int request, int prefetch,
                           unsigned long long min_bytes, unsigned long long max_bytes, int haswell_ep,
                           pffft_x86_cpu_id* id) {
    pffft_x86_cpu_id own;
    if (!id) {
        id = &own;
    }
    if (request < 0 || (request == 0 && bytes < min_bytes)) {
        return 0;
    }
    if (!pffft_x86_probe_wide(ops, 1, id)) {
        return request > 0 ? -1 : 0;
    }
    if (request > 0 || pffft_x86_wide_class(id) == PFFFT_X86_WIDE_ZEN3_DESKTOP) {
        return 1;
    }
    /* Haswell-X by its numbers alone, whatever the hybrid bit says (the
       8-lane classes also check that bit) */
    if (!haswell_ep && id->vendor == PFFFT_X86_VENDOR_INTEL && id->family == 6 && id->model == 0x3F) {
        return 0;
    }
    if (bytes >= max_bytes) {
        return 0;
    }
#if !defined(PFFFT_PREFETCH) || PFFFT_PREFETCH
    return !prefetch || !pffft_x86_prefetch_passes(ops, bytes, real);
#else
    (void)real; /* without the prefetching passes (prefetch is 0) */
    (void)prefetch;
    return 1;
#endif
}

/* the rule with the library's thresholds; *id as there */
static int
pffft_x86_v3_select(const pffft_x86_cpu_ops* ops, unsigned long long bytes, int real, int request, int prefetch,
                    pffft_x86_cpu_id* id) {
    return pffft_x86_v3_select_within(ops, bytes, real, request, prefetch, pffft_x86_v3_min_bytes,
                                      pffft_x86_v3_max_bytes, pffft_x86_v3_haswell_ep, id);
}

/*
  Whether a setup of the 4-lane FMA transforms runs their last complex pass
  with 256-bit [re | im] kernels (PFFFT_SETUP_RI; pffft_passes_impl.h): 1 on
  the CPUs listed here, whose cores execute a 256-bit operation at full
  width, else 0. The kernels do half the instructions of the SSE loop plus
  some lane-crossing permutes (vperm2f128, vpermps), which cores that split
  256-bit operations into two halves (Zen and Zen+, Hygon, Excavator, the
  Atom-class E-cores) run as several micro-ops each, so the kernels would
  likely cost time there; nothing measured them on such a core. Measured
  faster (complex transforms, median over sizes): 3.5 to 5% on a Ryzen 9
  5950X (Zen 3, Vermeer; 640 B to 125 KiB per array), 6.7 to 7.5% on a Xeon
  E5-2697 v3 (Haswell-EP; 640 B to 16 KiB). The other CPUs below are not
  measured; they are listed for their full-width 256-bit units: AMD Zen 2
  to Zen 5 (the families and models of the 8-lane classes, which are those
  of identified Zen 2 to Zen 5 parts), and every Intel big core with AVX2,
  client and server (Haswell to Granite Rapids, Diamond Rapids) and the
  hybrid parts (Alder Lake to Panther Lake, Nova Lake), whose threads may
  also run on their E-cores. Anything else is off: other vendors, unknown
  models, the E-core-only parts (Gracemont, Crestmont, Darkmont: 0xBE,
  0xAF, 0xB6, 0xDD) and Xeon Phi. Models from Linux
  arch/x86/include/asm/intel-family.h (7.3). Haswell-X (0x3F) stays
  listed although the copy does not run there by default
  (pffft_x86_v3_select_within()): a setup forced to the copy, or one of a
  build with PFFFT_V3_HASWELL_EP=1, gets the kernels as on other big cores.
*/
static const unsigned char pffft_x86_intel_big_cores[] = {
    0x3C, 0x3F, 0x45, 0x46,       /* Haswell */
    0x3D, 0x47, 0x4F, 0x56,       /* Broadwell */
    0x4E, 0x5E, 0x55,             /* Skylake, Skylake-SP */
    0x8E, 0x9E, 0xA5, 0xA6,       /* Kaby, Coffee, Comet Lake */
    0x66,                         /* Cannon Lake */
    0x6A, 0x6C, 0x7D, 0x7E, 0x9D, /* Ice Lake */
    0x8C, 0x8D,                   /* Tiger Lake */
    0xA7,                         /* Rocket Lake */
    0x8F, 0xCF, 0xAD, 0xAE,       /* Sapphire, Emerald, Granite Rapids */
    0xD7,                         /* Bartlett Lake */
    0x97, 0x9A, 0xB7, 0xBA, 0xBF, /* Alder Lake, Raptor Lake (hybrid) */
    0xAA, 0xAC, 0xB5, 0xC5, 0xC6, /* Meteor Lake, Arrow Lake (hybrid) */
    0xBD, 0xCC, 0xE5, 0xD5,       /* Lunar, Panther, Wildcat Lake (hybrid) */
};

static int
pffft_x86_ri_cpu(const pffft_x86_cpu_id* id) {
    int k;
    if (id->vendor == PFFFT_X86_VENDOR_AMD) {
        return pffft_x86_wide_class(id) != PFFFT_X86_WIDE_OFF;
    }
    if (id->vendor != PFFFT_X86_VENDOR_INTEL) {
        return 0;
    }
    if (id->family == 6) {
        for (k = 0; k < (int)sizeof pffft_x86_intel_big_cores; ++k) {
            if (id->model == pffft_x86_intel_big_cores[k]) {
                return 1;
            }
        }
        return 0;
    }
    /* Nova Lake (family 18: 0x01, 0x03), Diamond Rapids (family 19: 0x01) */
    return (id->family == 18 && (id->model == 0x01 || id->model == 0x03)) || (id->family == 19 && id->model == 0x01);
}
#endif

/* A pffft_x86_cpu_ops whose CPUID and XGETBV keep the values they read, so
   that the decisions of one setup (8 lanes, the 4-lane FMA transforms,
   prefetching, the vendor's thresholds) read each leaf once. The values
   are kept for one pffft_new_setup() call only. */
#define PFFFT_X86_CPUID_CACHE 48 /* the leaves a setup reads, leaf 4's subleaves included */

typedef struct {
    const pffft_x86_cpu_ops* ops; /* the instructions themselves */
    int count, have_xcr0;
    unsigned leaf[PFFFT_X86_CPUID_CACHE], subleaf[PFFFT_X86_CPUID_CACHE], regs[PFFFT_X86_CPUID_CACHE][4];
    unsigned long long xcr0;
} pffft_x86_cpuid_cache;

static void
pffft_x86_cached_cpuid(void* ctx, unsigned leaf, unsigned subleaf, unsigned* r) {
    pffft_x86_cpuid_cache* c = (pffft_x86_cpuid_cache*)ctx;
    int k;
    for (k = 0; k < c->count; ++k) {
        if (c->leaf[k] == leaf && c->subleaf[k] == subleaf) {
            r[0] = c->regs[k][0];
            r[1] = c->regs[k][1];
            r[2] = c->regs[k][2];
            r[3] = c->regs[k][3];
            return;
        }
    }
    c->ops->cpuid(c->ops->ctx, leaf, subleaf, r);
    if (c->count < PFFFT_X86_CPUID_CACHE) {
        k = c->count++;
        c->leaf[k] = leaf;
        c->subleaf[k] = subleaf;
        c->regs[k][0] = r[0];
        c->regs[k][1] = r[1];
        c->regs[k][2] = r[2];
        c->regs[k][3] = r[3];
    }
}

static unsigned long long
pffft_x86_cached_xgetbv(void* ctx, unsigned index) {
    pffft_x86_cpuid_cache* c = (pffft_x86_cpuid_cache*)ctx;
    if (index != 0) {
        return c->ops->xgetbv(c->ops->ctx, index);
    }
    if (!c->have_xcr0) {
        c->xcr0 = c->ops->xgetbv(c->ops->ctx, 0);
        c->have_xcr0 = 1;
    }
    return c->xcr0;
}

/* *cached: ops that keep what 'ops' read, in *cache */
static void
pffft_x86_cache_ops(const pffft_x86_cpu_ops* ops, pffft_x86_cpuid_cache* cache, pffft_x86_cpu_ops* cached) {
    cache->ops = ops;
    cache->count = 0;
    cache->have_xcr0 = 0;
    cache->xcr0 = 0;
    cached->cpuid = pffft_x86_cached_cpuid;
    cached->xgetbv = pffft_x86_cached_xgetbv;
    cached->ctx = cache;
}

#endif /* PFFFT_CPU_X86_H */
