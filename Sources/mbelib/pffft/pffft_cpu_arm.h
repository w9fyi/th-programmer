// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * Copyright (C) 2026 by arancormonk <180709949+arancormonk@users.noreply.github.com>
 */

/*
  Identification of Arm CPUs for the per-CPU tuning of the 4-lane NEON
  backend on Linux and Android.

  A system is of class PFFFT_ARM_CLASS_A53 when every CPU that
  /sys/devices/system/cpu/possible lists has a MIDR_EL1
  (cpuN/regs/identification/midr_el1, which Linux 4.8 and later provide
  for every online CPU) of an Arm Cortex-A53 or Cortex-A55, any variant or
  revision; otherwise it is PFFFT_ARM_CLASS_OTHER, which keeps the
  generic values. Anything unexpected also gives OTHER: a file that is
  missing (an offline CPU, an old kernel, a container or an Android policy
  that hides sysfs), unreadable, empty, longer than expected or not of the
  kernel's format, a CPU of another part, a mix of classes (big.LITTLE:
  a setup made on one core runs on any), or no CPU at all. Reading files
  executes no instruction that could trap, unlike reading MIDR_EL1 with
  MRS, which reports only the core the thread runs on.

  The files are read through a small table of function pointers, so that
  tests can replace them with fakes, or point the sysfs readers at
  fixture directories. The sysfs readers read with system calls into the
  caller's bounded buffers (see PFFFT_ARM_READ_SYSCALL), so a scan
  allocates nothing.
  pffft_arm_cached_class() keeps the result of the first scan in an
  integer of the caller (one per library), published with a
  compare-and-swap: concurrent first callers may each scan, and all of
  them use the result that was published first. A CPU brought online
  later does not change it.

  The scan also tells whether every CPU is a Cortex-A53
  (PFFFT_ARM_ONLY_A53, pffft_arm_scan_info()): the whole-line stores of
  the radix-4 passes (pffft_passes_impl.h, PFFFT_LINES) were measured on
  the A53 only, and an A55 among the cores leaves them out.

  The class decides the values of pffft_arm_row(): the depth-first
  threshold (PFFFT_DEPTH_FIRST_MIN_BYTES_ARM_A53, pffft_pass_config.h),
  and the split limits (PFFFT_SPLIT_MAX_BYTES_*_ARM_A53, through
  pffft_split_select.h).
  The Cortex-A55 is not measured: it is grouped with the A53, its
  predecessor in the same family of in-order, dual-issue cores, on which
  the threshold was measured (a Raspberry Pi 3B). Its caches differ (a
  private L2 of up to 256 KiB and a shared L3 of 256 KiB to 4 MiB, or
  none, where the A53 has a shared L2), so the value is an extrapolation
  there.

  Everything is static and plain C99 with system calls (stdio where there
  are none), except pffft_arm_cached_class(), which needs the GCC/Clang
  __atomic builtins; pffft.c uses it only on Linux AArch64 with the NEON
  backend (see PFFFT_ARM_CPU_PROBE in pffft_impl.h), and asks for the
  class only for setups whose schedule it decides; tests include it
  everywhere.
*/

#ifndef PFFFT_CPU_ARM_H
#define PFFFT_CPU_ARM_H

#include <stdio.h>
#include <string.h>
/* How the files are read: PFFFT_ARM_READ_SYSCALL on Linux, with the
   system calls themselves (syscall(2), which glibc and musl declare with
   _GNU_SOURCE, defined by pffft.c before any system header): openat with
   O_CLOEXEC, so that a program another thread starts meanwhile does not
   inherit the descriptor, and no thread cancellation point between open
   and close (the libc wrappers of open and read are such points). Other
   POSIX systems, which only run the tests, use open/read/close, and the
   rest stdio. */
#if defined(__linux__) && (defined(_GNU_SOURCE) || defined(__BIONIC__))
#include <errno.h>
#include <fcntl.h>
#include <sys/syscall.h>
#include <unistd.h>
#define PFFFT_ARM_READ_SYSCALL 1
#define PFFFT_ARM_READ_POSIX   0
#elif defined(__unix__) || defined(__APPLE__)
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#define PFFFT_ARM_READ_SYSCALL 0
#define PFFFT_ARM_READ_POSIX   1
#ifdef O_CLOEXEC
#define PFFFT_ARM_O_CLOEXEC O_CLOEXEC
#else
#define PFFFT_ARM_O_CLOEXEC 0
#endif
#else
#define PFFFT_ARM_READ_SYSCALL 0
#define PFFFT_ARM_READ_POSIX   0
#endif

/* for the policy functions, which builds without PFFFT_DEPTH_FIRST do not
   call */
#if defined(_MSC_VER) && !defined(__clang__)
#define PFFFT_ARM_INLINE __inline
#else
#define PFFFT_ARM_INLINE inline
#endif

#include "pffft.h"
#include "pffft_setup.h"

#define PFFFT_ARM_CLASS_UNKNOWN (-1) /* the cache before the first scan */
#define PFFFT_ARM_CLASS_OTHER   0
#define PFFFT_ARM_CLASS_A53     1 /* Cortex-A53 and Cortex-A55 */
#define PFFFT_ARM_CLASS_MASK    0xff
/* a flag beside the class in what pffft_arm_scan_info() returns and the
   cache of pffft_arm_cached_info() holds: every CPU is a Cortex-A53 */
#define PFFFT_ARM_ONLY_A53      0x100

#define PFFFT_ARM_MIDR_ARM      0x41u  /* implementer: Arm */
#define PFFFT_ARM_PART_A53      0xd03u /* part numbers */
#define PFFFT_ARM_PART_A55      0xd05u

#define PFFFT_ARM_MAX_CPUS      4096 /* larger CPU numbers fail the scan */
#define PFFFT_ARM_LIST_BYTES    512  /* buffer for the 'possible' list */
#define PFFFT_ARM_MIDR_BYTES    32   /* buffer for one midr_el1 file: "0x" + 16 digits + newline */
#define PFFFT_ARM_PATH_BYTES    512

/* where the sysfs readers look when ctx is NULL */
#define PFFFT_ARM_SYSFS_CPU     "/sys/devices/system/cpu"

typedef struct {
    /* the text of the 'possible' CPU list into buf, NUL-terminated;
       returns its length, or -1 if it could not be read whole */
    int (*read_cpu_list)(void* ctx, char* buf, int size);
    /* the text of the midr_el1 file of CPU cpu, likewise */
    int (*read_cpu_midr)(void* ctx, int cpu, char* buf, int size);
    void* ctx;
} pffft_arm_cpu_ops;

/* the whole file at path into buf, NUL-terminated: its length, or -1 if
   it cannot be opened or read, is not shorter than size, or contains a
   NUL */
static int
pffft_arm_read_file(const char* path, char* buf, int size) {
    size_t got = 0;
    int complete = 1;
    if (size < 2) {
        return -1;
    }
#if PFFFT_ARM_READ_SYSCALL || PFFFT_ARM_READ_POSIX
    {
        long fd;
        do {
#if PFFFT_ARM_READ_SYSCALL
            fd = syscall(SYS_openat, (long)AT_FDCWD, path, (long)(O_RDONLY | O_CLOEXEC));
#else
            fd = open(path, O_RDONLY | PFFFT_ARM_O_CLOEXEC);
#endif
        } while (fd < 0 && errno == EINTR);
        if (fd < 0) {
            return -1;
        }
        /* to the end of the file, which must come before the buffer is full */
        for (;;) {
#if PFFFT_ARM_READ_SYSCALL
            const long n = syscall(SYS_read, fd, buf + got, (unsigned long)((size_t)size - got));
#else
            const long n = (long)read((int)fd, buf + got, (size_t)size - got);
#endif
            if (n < 0 && errno == EINTR) {
                continue;
            }
            if (n <= 0) {
                complete = n == 0;
                break;
            }
            got += (size_t)n;
            if (got == (size_t)size) {
                complete = 0;
                break;
            }
        }
#if PFFFT_ARM_READ_SYSCALL
        if (syscall(SYS_close, fd) != 0) {
#else
        if (close((int)fd) != 0) {
#endif
            complete = 0;
        }
    }
#else
    {
        FILE* f = fopen(path, "rb");
        if (!f) {
            return -1;
        }
        got = fread(buf, 1, (size_t)size, f);
        complete = got < (size_t)size && !ferror(f) && feof(f);
        if (fclose(f) != 0) {
            complete = 0;
        }
    }
#endif
    if (!complete) {
        return -1;
    }
    /* no NUL in the text (a loop: newer glibc headers make memchr a C11
       type-generic macro with _GNU_SOURCE) */
    {
        size_t k;
        for (k = 0; k < got; ++k) {
            if (buf[k] == '\0') {
                return -1;
            }
        }
    }
    buf[got] = '\0';
    return (int)got;
}

/* ctx: the directory of the cpuN entries (char*), PFFFT_ARM_SYSFS_CPU
   if NULL */
static const char*
pffft_arm_sysfs_root(void* ctx) {
    return ctx ? (const char*)ctx : PFFFT_ARM_SYSFS_CPU;
}

static int
pffft_arm_sysfs_cpu_list(void* ctx, char* buf, int size) {
    char path[PFFFT_ARM_PATH_BYTES];
    const int len = snprintf(path, sizeof(path), "%s/possible", pffft_arm_sysfs_root(ctx));
    if (len < 0 || len >= (int)sizeof(path)) {
        return -1;
    }
    return pffft_arm_read_file(path, buf, size);
}

static int
pffft_arm_sysfs_midr(void* ctx, int cpu, char* buf, int size) {
    char path[PFFFT_ARM_PATH_BYTES];
    const int len =
        snprintf(path, sizeof(path), "%s/cpu%d/regs/identification/midr_el1", pffft_arm_sysfs_root(ctx), cpu);
    if (len < 0 || len >= (int)sizeof(path)) {
        return -1;
    }
    return pffft_arm_read_file(path, buf, size);
}

/* a decimal CPU number below PFFFT_ARM_MAX_CPUS at *p, which then points
   past it: 1, or 0 if there is none or it is too large */
static int
pffft_arm_parse_cpu(const char** p, int* cpu) {
    const char* s = *p;
    int v = 0;
    if (*s < '0' || *s > '9') {
        return 0;
    }
    while (*s >= '0' && *s <= '9') {
        v = 10 * v + (*s - '0');
        if (v >= PFFFT_ARM_MAX_CPUS) {
            return 0;
        }
        ++s;
    }
    *cpu = v;
    *p = s;
    return 1;
}

/* the next range of a CPU list ("0-3,8", one newline at most at the end)
   at *p: 1 and the range in *lo..*hi, 0 at the end of a valid list, -1
   if the text is not a valid list */
static int
pffft_arm_next_range(const char** p, int* lo, int* hi) {
    const char* s = *p;
    if (*s == '\0' || (s[0] == '\n' && s[1] == '\0')) {
        return 0;
    }
    if (!pffft_arm_parse_cpu(&s, lo)) {
        return -1;
    }
    *hi = *lo;
    if (*s == '-') {
        ++s;
        if (!pffft_arm_parse_cpu(&s, hi) || *hi < *lo) {
            return -1;
        }
    }
    /* a range ends the list, or a comma and another range follow */
    if (s[0] == ',' && s[1] >= '0' && s[1] <= '9') {
        ++s;
    } else if (!(*s == '\0' || (s[0] == '\n' && s[1] == '\0'))) {
        return -1;
    }
    *p = s;
    return 1;
}

/* the MIDR in text as the kernel writes it ("0x" and 1 to 16 hex digits,
   one newline at most): 1 and *midr, or 0 */
static int
pffft_arm_parse_midr(const char* text, unsigned long long* midr) {
    const char* s = text;
    unsigned long long v = 0;
    int digits = 0;
    if (s[0] != '0' || s[1] != 'x') {
        return 0;
    }
    for (s += 2;; ++s) {
        unsigned d;
        if (*s >= '0' && *s <= '9') {
            d = (unsigned)(*s - '0');
        } else if (*s >= 'a' && *s <= 'f') {
            d = (unsigned)(*s - 'a') + 10u;
        } else if (*s >= 'A' && *s <= 'F') {
            d = (unsigned)(*s - 'A') + 10u;
        } else {
            break;
        }
        if (++digits > 16) {
            return 0;
        }
        v = (v << 4) | d;
    }
    if (digits == 0 || !(*s == '\0' || (s[0] == '\n' && s[1] == '\0'))) {
        return 0;
    }
    *midr = v;
    return 1;
}

/* the class of one CPU by its MIDR_EL1: implementer and part number;
   variant and revision do not matter, the reserved upper half must be 0 */
static int
pffft_arm_midr_class(unsigned long long midr) {
    const unsigned implementer = (unsigned)(midr >> 24) & 0xffu, part = (unsigned)(midr >> 4) & 0xfffu;
    if ((midr >> 32) != 0 || implementer != PFFFT_ARM_MIDR_ARM) {
        return PFFFT_ARM_CLASS_OTHER;
    }
    return part == PFFFT_ARM_PART_A53 || part == PFFFT_ARM_PART_A55 ? PFFFT_ARM_CLASS_A53 : PFFFT_ARM_CLASS_OTHER;
}

/* the class of the system: every CPU of the list of the same class, else
   PFFFT_ARM_CLASS_OTHER, with PFFFT_ARM_ONLY_A53 added when every CPU is a
   Cortex-A53. Stops at the first CPU that decides the class. */
static int
pffft_arm_scan_info(const pffft_arm_cpu_ops* ops) {
    char list[PFFFT_ARM_LIST_BYTES];
    const char* p = list;
    int cls = PFFFT_ARM_CLASS_UNKNOWN, lo, hi, more, only_a53 = 1;
    if (ops->read_cpu_list(ops->ctx, list, (int)sizeof(list)) < 0) {
        return PFFFT_ARM_CLASS_OTHER;
    }
    while ((more = pffft_arm_next_range(&p, &lo, &hi)) > 0) {
        int cpu;
        for (cpu = lo; cpu <= hi; ++cpu) {
            char text[PFFFT_ARM_MIDR_BYTES];
            unsigned long long midr;
            int c;
            if (ops->read_cpu_midr(ops->ctx, cpu, text, (int)sizeof(text)) < 0 || !pffft_arm_parse_midr(text, &midr)) {
                return PFFFT_ARM_CLASS_OTHER;
            }
            c = pffft_arm_midr_class(midr);
            if (c == PFFFT_ARM_CLASS_OTHER || (cls != PFFFT_ARM_CLASS_UNKNOWN && c != cls)) {
                return PFFFT_ARM_CLASS_OTHER;
            }
            cls = c;
            only_a53 = only_a53 && ((unsigned)(midr >> 4) & 0xfffu) == PFFFT_ARM_PART_A53;
        }
    }
    if (more != 0 || cls == PFFFT_ARM_CLASS_UNKNOWN) {
        return PFFFT_ARM_CLASS_OTHER;
    }
    return cls | (cls == PFFFT_ARM_CLASS_A53 && only_a53 ? PFFFT_ARM_ONLY_A53 : 0);
}

/* the class alone */
static PFFFT_ARM_INLINE int
pffft_arm_scan(const pffft_arm_cpu_ops* ops) {
    return pffft_arm_scan_info(ops) & PFFFT_ARM_CLASS_MASK;
}

#ifdef __GNUC__
/* what pffft_arm_scan_info() finds on the system, scanned once: *cache
   holds PFFFT_ARM_CLASS_UNKNOWN until the first caller publishes its
   result; a caller that loses the race takes the published one */
static int
pffft_arm_cached_info(int* cache, const pffft_arm_cpu_ops* ops) {
    int* const published = cache; /* written by the exchange */
    int info = __atomic_load_n(published, __ATOMIC_RELAXED);
    if (info == PFFFT_ARM_CLASS_UNKNOWN) {
        int expected = PFFFT_ARM_CLASS_UNKNOWN;
        info = pffft_arm_scan_info(ops);
        if (!__atomic_compare_exchange_n(published, &expected, info, 0, __ATOMIC_RELAXED, __ATOMIC_RELAXED)) {
            info = expected;
        }
    }
    return info;
}

/* the class alone, from the same cache */
static PFFFT_ARM_INLINE int
pffft_arm_cached_class(int* cache, const pffft_arm_cpu_ops* ops) {
    return pffft_arm_cached_info(cache, ops) & PFFFT_ARM_CLASS_MASK;
}
#endif

/*
  The values of a class, one row per PFFFT_ARM_CLASS_*. Measured values
  for a class are columns of this row: the depth-first threshold. The
  limits of the split transforms are a column of the CPU kinds of
  pffft_split_select.h instead (PFFFT_SPLIT_CPU_ARM_A53, with the macros
  ..._ARM_A53 of pffft_pass_config.h), which the x86 vendors share;
  PFFFT_ARM_CLASS_OTHER keeps the generic values of both.
*/
typedef struct {
    /* the smallest buffer, 8 N bytes, of a 4-lane complex setup for the
       depth-first schedule */
    unsigned long long df_min_bytes;
} pffft_arm_class_row;

#ifndef PFFFT_PASS_CONFIG_H
#error "pffft_cpu_arm.h needs pffft_pass_config.h"
#endif

static const pffft_arm_class_row pffft_arm_rows[] = {
    /* PFFFT_ARM_CLASS_OTHER */
    {(unsigned long long)(PFFFT_DEPTH_FIRST_MIN_BYTES)},
    /* PFFFT_ARM_CLASS_A53 */
    {(unsigned long long)(PFFFT_DEPTH_FIRST_MIN_BYTES_ARM_A53)},
};
#define PFFFT_ARM_CLASS_COUNT ((int)(sizeof(pffft_arm_rows) / sizeof(pffft_arm_rows[0])))

/* the row of class cls; that of PFFFT_ARM_CLASS_OTHER for any other value */
static PFFFT_ARM_INLINE const pffft_arm_class_row*
pffft_arm_row(int cls) {
    return &pffft_arm_rows[cls > 0 && cls < PFFFT_ARM_CLASS_COUNT ? cls : PFFFT_ARM_CLASS_OTHER];
}

/* nonzero when the schedule of a setup may depend on the class: the
   default schedule (depth_first PFFFT_DF_AUTO) of a complex setup whose
   buffer, 8 N bytes, is at least the smallest class threshold and below
   the largest. pffft.c also requires a valid size whose plan can run depth
   first (pffft_df_levels()) before it asks for the class; the other setups
   need no scan. */
static PFFFT_ARM_INLINE int
pffft_arm_class_needed(int N, pffft_transform_t transform, int depth_first) {
    unsigned long long bytes, lo, hi;
    int k;
    if (!PFFFT_DEPTH_FIRST || depth_first != PFFFT_DF_AUTO || transform != PFFFT_COMPLEX || N <= 0) {
        return 0;
    }
    bytes = (unsigned long long)N * 8;
    lo = hi = pffft_arm_rows[0].df_min_bytes;
    for (k = 1; k < PFFFT_ARM_CLASS_COUNT; ++k) {
        const unsigned long long v = pffft_arm_rows[k].df_min_bytes;
        lo = v < lo ? v : lo;
        hi = v > hi ? v : hi;
    }
    return bytes >= lo && bytes < hi;
}

#endif /* PFFFT_CPU_ARM_H */
