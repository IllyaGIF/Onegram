#ifndef TGWalletGiftPalette_h
#define TGWalletGiftPalette_h

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    bool gift;
    uint32_t rimDark;
    uint32_t rimLight;
    uint32_t faceColors[9];
    uint32_t reflectionTint;
    double reflectionStrength;
    uint32_t grooveTint;
    uint32_t textColor;
    uint32_t numberInk;
    uint32_t patternColor;
    double diamondTint[3];
} TGWalletGiftPalette;

TGWalletGiftPalette TGWalletGiftPaletteMake(bool hasBackdrop, uint32_t centerColor, uint32_t edgeColor, uint32_t patternColor, uint32_t textColor);
uint32_t TGWalletGiftScreenColor(uint32_t base, uint32_t color);

#ifdef __cplusplus
}
#endif

#endif
