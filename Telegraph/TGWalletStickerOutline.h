#ifndef TGWalletStickerOutline_h
#define TGWalletStickerOutline_h

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum {
    TGWalletStickerOutlineSize = 288,
    TGWalletStickerOutlinePadding = 10,
    TGWalletStickerOutlineRadius = 7
};

bool TGWalletStickerOutlineCompose(const uint32_t *source, uint32_t *output);

#ifdef __cplusplus
}
#endif

#endif
