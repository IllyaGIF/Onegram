#include "TGWalletStickerOutline.h"

#include <math.h>
#include <stdlib.h>

enum {
    TGWalletStickerOutlineCap = TGWalletStickerOutlineRadius + 1,
    TGWalletStickerOutlineRimCount = 2 * TGWalletStickerOutlineCap * TGWalletStickerOutlineCap + 1
};

static const int *TGWalletStickerOutlineRim(void)
{
    static int rim[TGWalletStickerOutlineRimCount];
    static bool ready = false;
    if (!ready)
    {
        for (int d2 = 0; d2 < TGWalletStickerOutlineRimCount; d2++)
        {
            double value = TGWalletStickerOutlineRadius + 0.5 - sqrt((double)d2);
            value = value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
            rim[d2] = (int)(255.0 * value);
        }
        ready = true;
    }
    return rim;
}

static uint32_t TGWalletStickerOutlineOver(uint32_t color, int alpha)
{
    int sa = (int)(color >> 24);
    if (sa == 255)
        return color;
    if (sa == 0)
        return ((uint32_t)alpha << 24) | 0xffffff;
    int da = alpha * (255 - sa) / 255;
    int ra = sa + da;
    int r = ((int)((color >> 16) & 0xff) * sa + 255 * da) / ra;
    int g = ((int)((color >> 8) & 0xff) * sa + 255 * da) / ra;
    int b = ((int)(color & 0xff) * sa + 255 * da) / ra;
    return ((uint32_t)ra << 24) | ((uint32_t)r << 16) | ((uint32_t)g << 8) | (uint32_t)b;
}

bool TGWalletStickerOutlineCompose(const uint32_t *source, uint32_t *output)
{
    const int n = TGWalletStickerOutlineSize;
    const int cap = TGWalletStickerOutlineCap;
    int *alpha = (int *)malloc(sizeof(int) * n * n);
    int *line = (int *)malloc(sizeof(int) * n);
    if (alpha == NULL || line == NULL)
    {
        free(alpha);
        free(line);
        return false;
    }
    const int *rim = TGWalletStickerOutlineRim();
    for (int y = 0; y < n; y++)
    {
        int row = y * n;
        int d = cap;
        for (int x = 0; x < n; x++)
        {
            int next = d + 1 < cap ? d + 1 : cap;
            d = (int)(source[row + x] >> 24) >= 128 ? 0 : next;
            alpha[row + x] = d;
        }
        d = cap;
        for (int x = n - 1; x >= 0; x--)
        {
            int next = d + 1 < cap ? d + 1 : cap;
            d = alpha[row + x] == 0 ? 0 : next;
            if (d < alpha[row + x])
                alpha[row + x] = d;
        }
    }
    for (int x = 0; x < n; x++)
    {
        for (int y = 0; y < n; y++)
            line[y] = alpha[y * n + x];
        for (int y = 0; y < n; y++)
        {
            int best = TGWalletStickerOutlineRimCount - 1;
            int from = y - cap > 0 ? y - cap : 0;
            int to = y + cap < n - 1 ? y + cap : n - 1;
            for (int yy = from; yy <= to; yy++)
            {
                int dx = line[yy];
                if (dx >= cap)
                    continue;
                int dy = yy - y;
                int d2 = dx * dx + dy * dy;
                if (d2 < best)
                    best = d2;
            }
            alpha[y * n + x] = rim[best];
        }
    }
    for (int index = 0; index < n * n; index++)
    {
        int sourceAlpha = (int)(source[index] >> 24);
        output[index] = TGWalletStickerOutlineOver(source[index], alpha[index] > sourceAlpha ? alpha[index] : sourceAlpha);
    }
    free(alpha);
    free(line);
    return true;
}
