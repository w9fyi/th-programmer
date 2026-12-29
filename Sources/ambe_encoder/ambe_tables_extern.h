/*
 * Extern declarations for the mbelib codebook tables, which are in
 * ambe_tables.c, and the Golay table, which is in mbelib-neo's ecc_const.c.
 *
 * D-STAR uses AMBE 3600x2400 ("AMBE+" / "AmbePlus"), NOT 3600x2450 (DMR).
 */

#ifndef AMBE_TABLES_EXTERN_H
#define AMBE_TABLES_EXTERN_H

/* From ambe_tables.c (D-STAR) */
extern const float AmbePlusLtable[126];
extern const int   AmbePlusVuv[16][8];
extern const int   AmbePlusLmprbl[57][4];
extern const float AmbePlusDg[64];
extern const float AmbePlusPRBA24[512][3];
extern const float AmbePlusPRBA58[128][4];
extern const float AmbePlusHOCb5[16][4];
extern const float AmbePlusHOCb6[16][4];
extern const float AmbePlusHOCb7[16][4];
extern const float AmbePlusHOCb8[16][4];

/* From ecc_const.c */
extern const int golayGenerator[12];

#endif /* AMBE_TABLES_EXTERN_H */
