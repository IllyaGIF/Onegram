#include "TGWalletGiftPalette.h"

#include <math.h>

#define TGWalletGiftPi 3.14159265358979323846

static const uint32_t TGWalletGiftStockFaceColors[9] = {0x006edb, 0x0072df, 0x0076e3, 0x007ae6, 0x007ee8, 0x0081ed, 0x0084f1, 0x0087f4, 0x008af5};

typedef struct {
    double l;
    double c;
    double h;
} TGWalletGiftLch;

static double TGWalletGiftClamp01(double value)
{
    return value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
}

static double TGWalletGiftMin(double a, double b)
{
    return a < b ? a : b;
}

static double TGWalletGiftMax(double a, double b)
{
    return a > b ? a : b;
}

static double TGWalletGiftMix(double a, double b, double t)
{
    return a + (b - a) * t;
}

static double TGWalletGiftSmooth(double a, double b, double x)
{
    double t = TGWalletGiftClamp01((x - a) / (b - a));
    return t * t * (3.0 - 2.0 * t);
}

static int TGWalletGiftRed(uint32_t color)
{
    return (int)((color >> 16) & 0xff);
}

static int TGWalletGiftGreen(uint32_t color)
{
    return (int)((color >> 8) & 0xff);
}

static int TGWalletGiftBlue(uint32_t color)
{
    return (int)(color & 0xff);
}

static uint32_t TGWalletGiftRgb(int red, int green, int blue)
{
    return ((uint32_t)red << 16) | ((uint32_t)green << 8) | (uint32_t)blue;
}

static uint32_t TGWalletGiftBlend(uint32_t from, uint32_t to, double ratio)
{
    double inverse = 1.0 - ratio;
    int red = (int)(TGWalletGiftRed(from) * inverse + TGWalletGiftRed(to) * ratio);
    int green = (int)(TGWalletGiftGreen(from) * inverse + TGWalletGiftGreen(to) * ratio);
    int blue = (int)(TGWalletGiftBlue(from) * inverse + TGWalletGiftBlue(to) * ratio);
    return TGWalletGiftRgb(red, green, blue);
}

static double TGWalletGiftLinear(double value)
{
    return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4);
}

static double TGWalletGiftLinearChannel(int channel)
{
    return TGWalletGiftLinear(channel / 255.0);
}

static double TGWalletGiftEncode(double value)
{
    return value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1.0 / 2.4) - 0.055;
}

static TGWalletGiftLch TGWalletGiftOklch(uint32_t color)
{
    double r = TGWalletGiftLinearChannel(TGWalletGiftRed(color));
    double g = TGWalletGiftLinearChannel(TGWalletGiftGreen(color));
    double b = TGWalletGiftLinearChannel(TGWalletGiftBlue(color));
    double l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    double m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    double s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    double lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s;
    double a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
    double bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
    TGWalletGiftLch result = {lightness, hypot(a, bb), atan2(bb, a)};
    return result;
}

static void TGWalletGiftOklchRgb(double l, double c, double h, double *rgb)
{
    double a = c * cos(h);
    double b = c * sin(h);
    double l1 = l + 0.3963377774 * a + 0.2158037573 * b;
    double m1 = l - 0.1055613458 * a - 0.0638541728 * b;
    double s1 = l - 0.0894841775 * a - 1.2914855480 * b;
    double l3 = l1 * l1 * l1;
    double m3 = m1 * m1 * m1;
    double s3 = s1 * s1 * s1;
    rgb[0] = 4.0767416621 * l3 - 3.3077115913 * m3 + 0.2309699292 * s3;
    rgb[1] = -1.2684380046 * l3 + 2.6097574011 * m3 - 0.3413193965 * s3;
    rgb[2] = -0.0041960863 * l3 - 0.7034186147 * m3 + 1.7076147010 * s3;
}

static bool TGWalletGiftOutOfGamut(const double *rgb)
{
    for (int index = 0; index < 3; index++)
    {
        if (rgb[index] < -0.001 || rgb[index] > 1.001)
            return true;
    }
    return false;
}

static int TGWalletGiftEncodeChannel(double value)
{
    double encoded = TGWalletGiftEncode(TGWalletGiftClamp01(value));
    int channel = (int)(encoded * 255.0 + 0.5);
    return channel < 0 ? 0 : (channel > 255 ? 255 : channel);
}

static uint32_t TGWalletGiftOklchToRgb(double l, double c, double h)
{
    double rgb[3];
    TGWalletGiftOklchRgb(l, c, h, rgb);
    for (int guard = 0; guard < 40 && TGWalletGiftOutOfGamut(rgb); guard++)
    {
        c *= 0.95;
        TGWalletGiftOklchRgb(l, c, h, rgb);
    }
    return TGWalletGiftRgb(TGWalletGiftEncodeChannel(rgb[0]), TGWalletGiftEncodeChannel(rgb[1]), TGWalletGiftEncodeChannel(rgb[2]));
}

static double TGWalletGiftDegrees(double radians)
{
    return radians * 180.0 / TGWalletGiftPi;
}

static double TGWalletGiftHueDegrees(double radians)
{
    return fmod(fmod(TGWalletGiftDegrees(radians), 360.0) + 360.0, 360.0);
}

static uint32_t TGWalletGiftSurface(uint32_t stock, uint32_t center, uint32_t edge)
{
    TGWalletGiftLch gift = TGWalletGiftOklch(TGWalletGiftBlend(center, edge, 0.5));
    double hue = TGWalletGiftHueDegrees(gift.h);
    double violet = exp(-pow((hue - 300.0) / 38.0, 2.0));
    double chroma = TGWalletGiftMax(0.15, TGWalletGiftMin(1.0, gift.c * 1.5 / 0.155)) * (1.0 + 0.18 * violet);
    double lightnessShift = -0.025 * violet;
    TGWalletGiftLch giftCenter = TGWalletGiftOklch(center);
    TGWalletGiftLch giftEdge = TGWalletGiftOklch(edge);
    double darkness = TGWalletGiftClamp01((0.6 - (giftCenter.l + giftEdge.l) / 2.0) / 0.15);
    double stockDark = TGWalletGiftOklch(0x088fee).l;
    double stockLight = TGWalletGiftOklch(0x16abf9).l;
    TGWalletGiftLch reference = TGWalletGiftOklch(stock);
    double position = TGWalletGiftMax(-2.0, TGWalletGiftMin(3.0, (reference.l - stockDark) / (stockLight - stockDark)));
    double own = giftEdge.l - 0.02 + position * (giftCenter.l - giftEdge.l);
    double lightness = reference.l + (own - reference.l) * darkness + lightnessShift;
    double cap = giftCenter.c * 1.2 * (reference.c / 0.173);
    double c = TGWalletGiftMin(reference.c * chroma, cap) * (1.0 - darkness) + giftCenter.c * 1.1 * darkness;
    return TGWalletGiftOklchToRgb(TGWalletGiftMax(0.05, TGWalletGiftMin(0.97, lightness)), c, gift.h);
}

static uint32_t TGWalletGiftSurfaceEdge(uint32_t stock, uint32_t center, uint32_t edge)
{
    TGWalletGiftLch gift = TGWalletGiftOklch(TGWalletGiftBlend(center, edge, 0.7));
    TGWalletGiftLch giftCenter = TGWalletGiftOklch(center);
    TGWalletGiftLch giftEdge = TGWalletGiftOklch(edge);
    TGWalletGiftLch reference = TGWalletGiftOklch(stock);
    double hue = TGWalletGiftHueDegrees(gift.h);
    double violet = exp(-pow((hue - 300.0) / 38.0, 2.0));
    double chroma = TGWalletGiftMax(0.15, TGWalletGiftMin(1.0, gift.c * 1.5 / 0.155)) * (1.0 + 0.18 * violet);
    double darkness = TGWalletGiftClamp01((0.6 - (giftCenter.l + giftEdge.l) / 2.0) / 0.15);
    double stockDark = TGWalletGiftOklch(0x088fee).l;
    double stockLight = TGWalletGiftOklch(0x16abf9).l;
    double position = TGWalletGiftMax(-2.0, TGWalletGiftMin(3.0, (reference.l - stockDark) / (stockLight - stockDark)));
    double own = giftEdge.l - 0.02 + position * (giftCenter.l - giftEdge.l);
    double lightness = reference.l + (own - reference.l) * darkness - 0.025 * violet;
    double c = TGWalletGiftMin(reference.c * chroma, giftCenter.c * 1.2 * (reference.c / 0.173)) * (1.0 - darkness) + giftCenter.c * 1.1 * darkness;
    TGWalletGiftLch mine = stock == 0x16abf9 ? TGWalletGiftOklch(TGWalletGiftBlend(center, edge, 0.5)) : giftEdge;
    lightness += (mine.l - lightness) * 0.399;
    c += (mine.c - c) * 0.399;
    double h = gift.h + atan2(sin(mine.h - gift.h), cos(mine.h - gift.h)) * 0.399;
    double pure = TGWalletGiftClamp01((gift.c - 0.06) / 0.055) * (1.0 - TGWalletGiftClamp01((gift.c - 0.125) / 0.015));
    double warm = exp(-pow((TGWalletGiftHueDegrees(h) - 70.0) / 35.0, 2.0));
    c *= 1.0 + 0.35 * pure * (1.0 - 0.75 * warm);
    double cap = TGWalletGiftMax(giftCenter.c, giftEdge.c) * 1.3 * (1.0 - 0.15 * warm);
    if (c > cap && cap > 0.0)
        c += (cap - c) * 0.8;
    return TGWalletGiftOklchToRgb(TGWalletGiftMax(0.05, TGWalletGiftMin(0.97, lightness - 0.025 * warm)), c, h);
}

static void TGWalletGiftFaceStops(uint32_t dark, uint32_t light, uint32_t *colors)
{
    double darkChannels[3];
    double lightChannels[3];
    for (int k = 0; k < 3; k++)
    {
        darkChannels[k] = TGWalletGiftEncode(TGWalletGiftLinearChannel((int)((dark >> (16 - k * 8)) & 0xff)) * 0.73);
        lightChannels[k] = TGWalletGiftEncode(TGWalletGiftLinearChannel((int)((light >> (16 - k * 8)) & 0xff)) * 0.73);
    }
    double roughness = 0.1066;
    double environment = TGWalletGiftMix(0.061, 0.356, TGWalletGiftSmooth(-0.45, 0.72, 0.0))
        + 0.2556 * pow(0.9757, TGWalletGiftMix(3.6, 1.25, roughness))
        + 0.1133 * pow(0.571, TGWalletGiftMix(5.0, 1.5, roughness))
        + 2.5191 * pow(0.72, TGWalletGiftMix(18.0, 3.5, roughness))
        + 0.7832 * pow(0.68, TGWalletGiftMix(34.0, 5.5, roughness));
    double indirect = environment * 0.82 * TGWalletGiftMix(0.92, 0.60, roughness) * (0.8 * 1.375) * 1.45;
    double diffuse = 0.055 * (1.7 * 0.72) * 1.4 + 0.055 * (0.8 * 1.375) * 0.7;
    double lighting = 0.30 / 0.2788 * (TGWalletGiftMix(0.91, 1.06, 0.825) * indirect + diffuse) * 1.02925;
    for (int j = 0; j <= 8; j++)
    {
        double t = j / 8.0;
        uint32_t color = 0;
        for (int k = 0; k < 3; k++)
        {
            double encoded = TGWalletGiftMix(darkChannels[k], lightChannels[k], t) * (0.8 + 0.2 * t);
            double value = TGWalletGiftLinear(encoded);
            value *= lighting * 1.3 * 1.765;
            double aces = TGWalletGiftClamp01(value * (2.51 * value + 0.03) / (value * (2.43 * value + 0.59) + 0.14));
            int channel = (int)lround(255.0 * pow(TGWalletGiftMix(aces, TGWalletGiftClamp01(value), 0.65), 1.0 / 2.2));
            color |= (uint32_t)channel << (16 - k * 8);
        }
        colors[j] = color;
    }
}

static uint32_t TGWalletGiftReflectionTint(uint32_t dark, uint32_t light)
{
    double r = (TGWalletGiftLinearChannel(TGWalletGiftRed(dark)) + TGWalletGiftLinearChannel(TGWalletGiftRed(light))) * 0.5;
    double g = (TGWalletGiftLinearChannel(TGWalletGiftGreen(dark)) + TGWalletGiftLinearChannel(TGWalletGiftGreen(light))) * 0.5;
    double b = (TGWalletGiftLinearChannel(TGWalletGiftBlue(dark)) + TGWalletGiftLinearChannel(TGWalletGiftBlue(light))) * 0.5;
    double peak = TGWalletGiftMax(0.000001, TGWalletGiftMax(r, TGWalletGiftMax(g, b)));
    return TGWalletGiftRgb((int)lround(255.0 * sqrt(r / peak)), (int)lround(255.0 * sqrt(g / peak)), (int)lround(255.0 * sqrt(b / peak)));
}

static double TGWalletGiftInkLuminance(uint32_t color)
{
    return 0.2126 * TGWalletGiftLinearChannel(TGWalletGiftRed(color)) + 0.7152 * TGWalletGiftLinearChannel(TGWalletGiftGreen(color)) + 0.0722 * TGWalletGiftLinearChannel(TGWalletGiftBlue(color));
}

static double TGWalletGiftInkMaxChroma(double lightness, double hue)
{
    double low = 0.0;
    double high = 0.5;
    for (int index = 0; index < 18; index++)
    {
        double c = (low + high) / 2.0;
        double rgb[3];
        TGWalletGiftOklchRgb(lightness, c, hue, rgb);
        if (rgb[0] < 0.0 || rgb[1] < 0.0 || rgb[2] < 0.0 || rgb[0] > 1.0 || rgb[1] > 1.0 || rgb[2] > 1.0)
            high = c;
        else
            low = c;
    }
    return low;
}

static uint32_t TGWalletGiftStockInk(void)
{
    TGWalletGiftLch base = TGWalletGiftOklch(0x0071cc);
    double lightness = base.l * (1.0 + (0.443 - 1.0) * 0.221);
    double hue = base.h;
    double chroma = TGWalletGiftInkMaxChroma(lightness, hue);
    double bestHue = hue;
    for (int degrees = -15; degrees <= 15; degrees++)
    {
        double h = hue + degrees * TGWalletGiftPi / 180.0;
        double c = TGWalletGiftInkMaxChroma(lightness, h);
        if (c > chroma + 0.002)
        {
            chroma = c;
            bestHue = h;
        }
    }
    hue += (bestHue - hue) * 0.723;
    return TGWalletGiftOklchToRgb(lightness, TGWalletGiftInkMaxChroma(lightness, hue), hue);
}

static uint32_t TGWalletGiftNumberInk(uint32_t center, uint32_t edge)
{
    uint32_t face = TGWalletGiftSurface(0x088fee, center, edge);
    TGWalletGiftLch faceLch = TGWalletGiftOklch(face);
    double ratio = (TGWalletGiftInkLuminance(0x088fee) + 0.05) / (TGWalletGiftInkLuminance(TGWalletGiftStockInk()) + 0.05);
    double faceLuminance = TGWalletGiftInkLuminance(face);
    double target = (faceLuminance + 0.05) / ratio - 0.05;
    if (target < 0.004)
        target = faceLuminance * 0.3;
    double vivid = TGWalletGiftClamp01(faceLch.c / 0.10);
    double low = 0.0;
    double high = 1.0;
    for (int index = 0; index < 18; index++)
    {
        double lightness = (low + high) / 2.0;
        uint32_t color = TGWalletGiftOklchToRgb(lightness, TGWalletGiftInkMaxChroma(lightness, faceLch.h) * vivid, faceLch.h);
        if (TGWalletGiftInkLuminance(color) < target)
            low = lightness;
        else
            high = lightness;
    }
    double lightness = (low + high) / 2.0;
    return TGWalletGiftOklchToRgb(lightness, TGWalletGiftInkMaxChroma(lightness, faceLch.h) * vivid, faceLch.h);
}

static void TGWalletGiftDiamondTint(uint32_t color, double *tint)
{
    static const double stock[3] = {0.0, 0.47809, 1.0};
    double r = TGWalletGiftRed(color) / 255.0;
    double g = TGWalletGiftGreen(color) / 255.0;
    double b = TGWalletGiftBlue(color) / 255.0;
    double minimum = TGWalletGiftMin(r, TGWalletGiftMin(g, b));
    double chroma = TGWalletGiftMax(r, TGWalletGiftMax(g, b)) - minimum;
    double gray = 0.2126 * stock[0] + 0.7152 * stock[1] + 0.0722 * stock[2];
    double k = TGWalletGiftMin(1.0, chroma / 0.15);
    tint[0] = gray + ((chroma > 0.0 ? (r - minimum) / chroma : 0.0) - gray) * k;
    tint[1] = gray + ((chroma > 0.0 ? (g - minimum) / chroma : 0.0) - gray) * k;
    tint[2] = gray + ((chroma > 0.0 ? (b - minimum) / chroma : 0.0) - gray) * k;
}

TGWalletGiftPalette TGWalletGiftPaletteMake(bool hasBackdrop, uint32_t centerColor, uint32_t edgeColor, uint32_t patternColor, uint32_t textColor)
{
    TGWalletGiftPalette palette;
    palette.gift = hasBackdrop;
    centerColor &= 0xffffff;
    edgeColor &= 0xffffff;
    patternColor &= 0xffffff;
    textColor &= 0xffffff;
    if (!hasBackdrop)
    {
        palette.rimDark = 0x2368d5;
        palette.rimLight = 0x278ff7;
        for (int index = 0; index < 9; index++)
            palette.faceColors[index] = TGWalletGiftStockFaceColors[index];
        palette.reflectionTint = 0x54acff;
        palette.reflectionStrength = 0.25;
        palette.grooveTint = 0x3995ff;
        palette.textColor = 0x6ddcff;
        palette.numberInk = TGWalletGiftStockInk();
        palette.patternColor = 0;
        palette.diamondTint[0] = 0.0;
        palette.diamondTint[1] = 0.47809;
        palette.diamondTint[2] = 1.0;
        return palette;
    }
    palette.rimDark = TGWalletGiftSurfaceEdge(0x088fee, centerColor, edgeColor);
    palette.rimLight = TGWalletGiftSurfaceEdge(0x16abf9, centerColor, edgeColor);
    TGWalletGiftFaceStops(palette.rimDark, palette.rimLight, palette.faceColors);
    palette.reflectionTint = TGWalletGiftReflectionTint(palette.rimDark, palette.rimLight);
    palette.reflectionStrength = 0.18;
    palette.grooveTint = TGWalletGiftRgb((int)TGWalletGiftMin(255.0, (double)lround(TGWalletGiftRed(palette.rimLight) * 1.12)), (int)TGWalletGiftMin(255.0, (double)lround(TGWalletGiftGreen(palette.rimLight) * 1.12)), (int)TGWalletGiftMin(255.0, (double)lround(TGWalletGiftBlue(palette.rimLight) * 1.12)));
    palette.textColor = textColor;
    palette.numberInk = TGWalletGiftNumberInk(centerColor, edgeColor);
    palette.patternColor = patternColor;
    TGWalletGiftDiamondTint(centerColor, palette.diamondTint);
    return palette;
}

uint32_t TGWalletGiftScreenColor(uint32_t base, uint32_t color)
{
    int channels[3];
    for (int k = 0; k < 3; k++)
    {
        double b = ((base >> (16 - k * 8)) & 0xff) / 255.0;
        double c = ((color >> (16 - k * 8)) & 0xff) / 255.0;
        channels[k] = (int)lround(255.0 * (1.0 - (1.0 - b) * (1.0 - c)));
    }
    return TGWalletGiftRgb(channels[0], channels[1], channels[2]);
}
