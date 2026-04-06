/*
 * Extern declarations for mbelib codebook tables.
 * The actual definitions live in mbelib's ambe3600x2400_const.h and ecc_const.h.
 * We declare them extern here to avoid duplicate symbol errors.
 *
 * D-STAR uses AMBE 3600x2400 ("AMBE+" / "AmbePlus"), NOT 3600x2450 (DMR).
 */

#ifndef AMBE_TABLES_EXTERN_H
#define AMBE_TABLES_EXTERN_H

/* From ambe3600x2400_const.h (D-STAR) */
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

/* From ecc_const.h */
extern const int golayGenerator[12];
extern const int golayMatrix[2048];
extern const int hammingGenerator[4];
extern const int hammingMatrix[16];

#endif /* AMBE_TABLES_EXTERN_H */
