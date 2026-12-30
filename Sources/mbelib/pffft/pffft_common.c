// SPDX-License-Identifier: GPL-2.0-or-later AND LicenseRef-PFFFT
/* Modifications: Copyright (C) 2026 by arancormonk <180709949+arancormonk@users.noreply.github.com> */
#include "pffft.h"

#include <stdint.h>
#include <stdlib.h>

#include "pffft_isa_marker.h" /* the ISA record of the instruction audit */

/* SSE and co like 16-bytes aligned pointers
 * with a 64-byte alignment, we are even aligned on L2 cache lines... */
#define MALLOC_V4SF_ALIGNMENT                   64
#define EXTRA_BYTES_FOR_ALIGNMENT_AND_A_POINTER (MALLOC_V4SF_ALIGNMENT - 1 + sizeof(void*))

static void*
Valigned_malloc(size_t nb_bytes) {
    void *p, *p0;
    if (nb_bytes > SIZE_MAX - EXTRA_BYTES_FOR_ALIGNMENT_AND_A_POINTER) {
        return (void*)0;
    }
    p0 = malloc(nb_bytes + EXTRA_BYTES_FOR_ALIGNMENT_AND_A_POINTER);
    if (!p0) {
        return (void*)0;
    }
    /* Take the padding from the low address bits, retaining the malloc pointer. */
    unsigned char* base = (unsigned char*)p0 + sizeof(void*);
    uintptr_t misalignment = (uintptr_t)base & (MALLOC_V4SF_ALIGNMENT - 1);
    p = base + ((MALLOC_V4SF_ALIGNMENT - misalignment) & (MALLOC_V4SF_ALIGNMENT - 1));
    *((void**)p - 1) = p0;
    return p;
}

static void
Valigned_free(void* p) {
    if (p) {
        free(*((void**)p - 1));
    }
}

static int
next_power_of_two(int N) {
    /* https://graphics.stanford.edu/~seander/bithacks.html#RoundUpPowerOf2 */
    /* compute the next highest power of 2 of 32-bit v */
    unsigned v = N;
    v--;
    v |= v >> 1;
    v |= v >> 2;
    v |= v >> 4;
    v |= v >> 8;
    v |= v >> 16;
    v++;
    return v;
}

static int
is_power_of_two(int N) {
    /* https://graphics.stanford.edu/~seander/bithacks.html#DetermineIfPowerOf2 */
    return N > 0 && !(N & (N - 1));
}

PFFFT_EXPORT void*
pffft_aligned_malloc(size_t nb_bytes) {
    return Valigned_malloc(nb_bytes);
}

PFFFT_EXPORT void
pffft_aligned_free(void* p) {
    Valigned_free(p);
}

PFFFT_EXPORT int
pffft_next_power_of_two(int N) {
    return next_power_of_two(N);
}

PFFFT_EXPORT int
pffft_is_power_of_two(int N) {
    return is_power_of_two(N);
}
