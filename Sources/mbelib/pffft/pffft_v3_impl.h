// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * Copyright (C) 2026 by arancormonk <180709949+arancormonk@users.noreply.github.com>
 */

/*
  The transforms of the native 4-lane implementation (pffft_priv_impl.h)
  once more, with the 256-bit [re | im] kernels of the last complex pass
  (PF_V3_RI, pffft_passes_impl.h), for the setups with PFFFT_SETUP_V3.
  Every schedule (breadth first, depth first, split), the complex finalize
  and preprocess and zreorder are compiled here, so that a setup's results
  do not depend on its schedule more than the native code's do, and this
  code calls none of the native one. Setup, convolutions and validation are
  pffft.c's. Included by

    pffft_v3_tu.c  for AVX2 and FMA, PF_PASS_PREFIX pffft_v3_, which
                   tests/check_isa_baseline.py admits only after the CPU
                   check
    pffft.c        compiled without that unit, where its own baseline has
                   AVX2 and FMA (PFFFT_V3_INCLUDED), after the native code
                   and under pffft_v3n_

  Every function gets the prefix: one that is missing below keeps the name
  of the native code and does not compile in pffft.c. No include guard; the
  names end with this file.
*/

#include "pffft_pass_names.h"
#undef FUNC_TRANSFORM_UNORDRD
#undef FUNC_TRANSFORM_ORDERED
#undef FUNC_TRANSFORM_INTERNAL
#undef FUNC_ZREORDER
#undef FUNC_CPLX_FINALIZE
#undef FUNC_CPLX_PREPROCESS
#undef FUNC_REAL_PREPROCESS_4X4
#undef FUNC_REAL_PREPROCESS
#undef FUNC_REAL_FINALIZE_4X4
#undef FUNC_REAL_FINALIZE
#if defined(PF_V3_WRAPPED)
#define FUNC_TRANSFORM_UNORDRD PF_PASS_NAME(transform_body)
#define FUNC_TRANSFORM_ORDERED PF_PASS_NAME(transform_ordered_body)
#else
#define FUNC_TRANSFORM_UNORDRD PF_PASS_NAME(transform)
#define FUNC_TRANSFORM_ORDERED PF_PASS_NAME(transform_ordered)
#endif
#define FUNC_TRANSFORM_INTERNAL           PF_PASS_NAME(transform_internal)
#define FUNC_ZREORDER                     PF_PASS_NAME(zreorder)
#define FUNC_CPLX_FINALIZE                PF_PASS_NAME(cplx_finalize)
#define FUNC_CPLX_PREPROCESS              PF_PASS_NAME(cplx_preprocess)
#define FUNC_REAL_PREPROCESS_4X4          PF_PASS_NAME(real_preprocess_4x4)
#define FUNC_REAL_PREPROCESS              PF_PASS_NAME(real_preprocess)
#define FUNC_REAL_FINALIZE_4X4            PF_PASS_NAME(real_finalize_4x4)
#define FUNC_REAL_FINALIZE                PF_PASS_NAME(real_finalize)
/* the other functions of pffft_priv_impl.h that this compiles */
#define pffft_cplx_finalize_ordered       PF_PASS_NAME(cplx_finalize_ordered)
#define pffft_cplx_preprocess_ordered     PF_PASS_NAME(cplx_preprocess_ordered)
#define pffft_cplx_finalize_df            PF_PASS_NAME(cplx_finalize_df)
#define pffft_cplx_preprocess_df          PF_PASS_NAME(cplx_preprocess_df)
#define pffft_cplx_finalize_df_ordered    PF_PASS_NAME(cplx_finalize_df_ordered)
#define pffft_cplx_preprocess_df_ordered  PF_PASS_NAME(cplx_preprocess_df_ordered)
#define pffft_cplx_finalize_split         PF_PASS_NAME(cplx_finalize_split)
#define pffft_cplx_finalize_split_ordered PF_PASS_NAME(cplx_finalize_split_ordered)
#define pffft_cplx_split_first_fwd        PF_PASS_NAME(cplx_split_first_fwd)
#define pffft_cplx_split_first_fwd_ip     PF_PASS_NAME(cplx_split_first_fwd_ip)
#define pffft_cplx_split_gather           PF_PASS_NAME(cplx_split_gather)
#define pffft_cplx_split_interleave       PF_PASS_NAME(cplx_split_interleave)
#define pffft_real_finalize_ordered       PF_PASS_NAME(real_finalize_ordered)
#define pffft_real_preprocess_ordered     PF_PASS_NAME(real_preprocess_ordered)
#define pffft_real_store_reverse          PF_PASS_NAME(real_store_reverse)
#define pffft_real_load_ordered           PF_PASS_NAME(real_load_ordered)
#define pffft_df_rev                      PF_PASS_NAME(df_rev)
#define pffft_split_store                 PF_PASS_NAME(split_store)
#define pffft_transform_real_ordered      PF_PASS_NAME(transform_real_ordered)
#define pffft_transform_complex_ordered   PF_PASS_NAME(transform_complex_ordered)
#define pffft_transform_complex_inplace   PF_PASS_NAME(transform_complex_inplace)
#define pffft_transform_complex_df        PF_PASS_NAME(transform_complex_df)
#define pffft_transform_real_split        PF_PASS_NAME(transform_real_split)
#define pffft_transform_complex_split     PF_PASS_NAME(transform_complex_split)
#define pffft_transform_scheduled         PF_PASS_NAME(transform_scheduled)
#define pffft_real_store_ordered          PF_PASS_NAME(real_store_ordered)
#define pffft_cplx_split_blocks           PF_PASS_NAME(cplx_split_blocks)
#define pffft_transform_unordered_body    PF_PASS_NAME(unordered_body)
#define pffft_transform_ordered_body      PF_PASS_NAME(ordered_body)
#define reversed_copy                     PF_PASS_NAME(reversed_copy)
#define unreversed_copy                   PF_PASS_NAME(unreversed_copy)

/* (out of line: in pffft.c, GCC would take them into the public functions,
   which then save registers for them ahead of the native path) */
NEVER_INLINE(void)
FUNC_TRANSFORM_UNORDRD(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                       pffft_direction_t direction);
NEVER_INLINE(void)
FUNC_TRANSFORM_ORDERED(const PFFFT_Setup* setup, const float* input, float* output, float* work,
                       pffft_direction_t direction);
void FUNC_TRANSFORM_INTERNAL(const PFFFT_Setup* setup, const float* in, float* out, v4sf* work,
                             pffft_direction_t direction, int ordered);
void FUNC_ZREORDER(const PFFFT_Setup* setup, const float* input, float* output, pffft_direction_t direction);
void FUNC_CPLX_FINALIZE(int n, const v4sf* in, v4sf* out, const v4sf* e);
void FUNC_CPLX_PREPROCESS(int n, const v4sf* in, v4sf* out, const v4sf* e);

#define PF_V3_RI 1
#undef PFFFT_PRIV_IMPL_H /* pffft.c has included it for the native code */
#include "pffft_priv_impl.h"
#undef PF_V3_RI

#undef pffft_cplx_finalize_ordered
#undef pffft_cplx_preprocess_ordered
#undef pffft_cplx_finalize_df
#undef pffft_cplx_preprocess_df
#undef pffft_cplx_finalize_df_ordered
#undef pffft_cplx_preprocess_df_ordered
#undef pffft_cplx_finalize_split
#undef pffft_cplx_finalize_split_ordered
#undef pffft_cplx_split_first_fwd
#undef pffft_cplx_split_first_fwd_ip
#undef pffft_cplx_split_gather
#undef pffft_cplx_split_interleave
#undef pffft_real_finalize_ordered
#undef pffft_real_preprocess_ordered
#undef pffft_real_store_reverse
#undef pffft_real_load_ordered
#undef pffft_df_rev
#undef pffft_split_store
#undef pffft_transform_real_ordered
#undef pffft_transform_complex_ordered
#undef pffft_transform_complex_inplace
#undef pffft_transform_complex_df
#undef pffft_transform_real_split
#undef pffft_transform_complex_split
#undef pffft_transform_scheduled
#undef pffft_real_store_ordered
#undef pffft_cplx_split_blocks
#undef pffft_transform_unordered_body
#undef pffft_transform_ordered_body
#undef reversed_copy
#undef unreversed_copy
#include "pffft_pass_names_end.h"
