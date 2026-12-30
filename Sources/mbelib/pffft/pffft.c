// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * Copyright (C) 2026 by arancormonk <180709949+arancormonk@users.noreply.github.com>
 */

/* The Arm CPU probe (pffft_cpu_arm.h) of Linux AArch64 builds calls
   syscall(2) with O_CLOEXEC, which glibc and musl declare only with this,
   defined before the first system header. Other targets compile as
   before. */
#if defined(__linux__) && defined(__aarch64__) && !defined(_GNU_SOURCE)
#define _GNU_SOURCE 1
#endif

#include "pffft_impl.h"
