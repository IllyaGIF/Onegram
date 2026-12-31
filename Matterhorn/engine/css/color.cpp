#include "css/color.h"

#include <math.h>
#include <string.h>

namespace mh::css {

namespace {

constexpr u8 kMissingAlpha = 8;
constexpr double kPi = 3.141592653589793;

struct Color {
    double channels[3];
    double alpha;
    ColorSpace space;
    u8 missing;
    bool legacy;
};

struct Matrix {
    double m[3][3];
};

constinit const Matrix kSrgbToXyz { {
    { 506752.0 / 1228815, 87881.0 / 245763, 12673.0 / 70218 },
    { 87098.0 / 409605, 175762.0 / 245763, 12673.0 / 175545 },
    { 7918.0 / 409605, 87881.0 / 737289, 1001167.0 / 1053270 },
} };

constinit const Matrix kXyzToSrgb { {
    { 12831.0 / 3959, -329.0 / 214, -1974.0 / 3959 },
    { -851781.0 / 878810, 1648619.0 / 878810, 36519.0 / 878810 },
    { 705.0 / 12673, -2585.0 / 12673, 705.0 / 667 },
} };

constinit const Matrix kP3ToXyz { {
    { 608311.0 / 1250200, 189793.0 / 714400, 198249.0 / 1000160 },
    { 35783.0 / 156275, 247089.0 / 357200, 198249.0 / 2500400 },
    { 0.0, 32229.0 / 714400, 5220557.0 / 5000800 },
} };

constinit const Matrix kXyzToP3 { {
    { 446124.0 / 178915, -333277.0 / 357830, -72051.0 / 178915 },
    { -14852.0 / 17905, 63121.0 / 35810, 423.0 / 17905 },
    { 11844.0 / 330415, -50337.0 / 660830, 316169.0 / 330415 },
} };

constinit const Matrix kA98ToXyz { {
    { 573536.0 / 994567, 263643.0 / 1420810, 187206.0 / 994567 },
    { 591459.0 / 1989134, 6239551.0 / 9945670, 374412.0 / 4972835 },
    { 53769.0 / 1989134, 351524.0 / 4972835, 4929758.0 / 4972835 },
} };

constinit const Matrix kXyzToA98 { {
    { 1829569.0 / 896150, -506331.0 / 896150, -308931.0 / 896150 },
    { -851781.0 / 878810, 1648619.0 / 878810, 36519.0 / 878810 },
    { 16779.0 / 1248040, -147721.0 / 1248040, 1266979.0 / 1248040 },
} };

constinit const Matrix kProphotoToXyzD50 { {
    { 0.79776664490064230, 0.13518129740053308, 0.03134773412839220 },
    { 0.28807482881940130, 0.71183523424187300, 0.00008993693872564 },
    { 0.0, 0.0, 0.82510460251046020 },
} };

constinit const Matrix kXyzD50ToProphoto { {
    { 1.34578688164715830, -0.25557208737979464, -0.05110186497554526 },
    { -0.54463070512490190, 1.50824774284514680, 0.02052744743642139 },
    { 0.0, 0.0, 1.21196754563894520 },
} };

constinit const Matrix kRec2020ToXyz { {
    { 63426534.0 / 99577255, 20160776.0 / 139408157, 47086771.0 / 278816314 },
    { 26158966.0 / 99577255, 472592308.0 / 697040785, 8267143.0 / 139408157 },
    { 0.0, 19567812.0 / 697040785, 295819943.0 / 278816314 },
} };

constinit const Matrix kXyzToRec2020 { {
    { 30757411.0 / 17917100, -6372589.0 / 17917100, -4539589.0 / 17917100 },
    { -19765991.0 / 29648200, 47925759.0 / 29648200, 467509.0 / 29648200 },
    { 792561.0 / 44930125, -1921689.0 / 44930125, 42328811.0 / 44930125 },
} };

constinit const Matrix kD65ToD50 { {
    { 1.0479297925449969, 0.022946870601609652, -0.05019226628920524 },
    { 0.02962780877005599, 0.9904344267538799, -0.017073799063418826 },
    { -0.009243040646204504, 0.015055191490298152, 0.7518742814281371 },
} };

constinit const Matrix kD50ToD65 { {
    { 0.955473421488075, -0.02309845494876471, 0.06325924320057072 },
    { -0.0283697093338637, 1.0099953980813041, 0.021041441191917323 },
    { 0.012314014864481998, -0.020507649298898964, 1.330365926242124 },
} };

constinit const Matrix kXyzToLms { {
    { 0.8190224379967030, 0.3619062600528904, -0.1288737815209879 },
    { 0.0329836539323885, 0.9292868615863434, 0.0361446663506424 },
    { 0.0481771893596242, 0.2642395317527308, 0.6335478284694309 },
} };

constinit const Matrix kLmsToOklab { {
    { 0.2104542683093140, 0.7936177747023054, -0.0040720430116193 },
    { 1.9779985324311684, -2.4285922420485799, 0.4505937096174110 },
    { 0.0259040424655478, 0.7827717124575296, -0.8086757549230774 },
} };

constinit const Matrix kLmsToXyz { {
    { 1.2268798758459243, -0.5578149944602171, 0.2813910456659647 },
    { -0.0405757452148008, 1.1122868032803170, -0.0717110580655164 },
    { -0.0763729366746601, -0.4214933324022432, 1.5869240198367816 },
} };

constinit const Matrix kOklabToLms { {
    { 1.0, 0.3963377773761749, 0.2158037573099136 },
    { 1.0, -0.1055613458156586, -0.0638541728258133 },
    { 1.0, -0.0894841775298119, -1.2914855480194092 },
} };

constexpr double kD50White[3] = { 0.3457 / 0.3585, 1.0, (1.0 - 0.3457 - 0.3585) / 0.3585 };
constexpr double kLabKappa = 24389.0 / 27;
constexpr double kLabEpsilon = 216.0 / 24389;
constexpr double kRec2020Alpha = 1.09929682680944;
constexpr double kRec2020Beta = 0.018053968510807;

void transform(const Matrix& matrix, const double in[3], double out[3])
{
    double x = in[0];
    double y = in[1];
    double z = in[2];
    for (u32 row = 0; row < 3; ++row)
        out[row] = matrix.m[row][0] * x + matrix.m[row][1] * y + matrix.m[row][2] * z;
}

double signedPow(double value, double exponent)
{
    return value < 0 ? -pow(-value, exponent) : pow(value, exponent);
}

double srgbToLinear(double value)
{
    return fabs(value) <= 0.04045 ? value / 12.92 : signedPow((fabs(value) + 0.055) / 1.055, 2.4) * (value < 0 ? -1 : 1);
}

double linearToSrgb(double value)
{
    return fabs(value) <= 0.0031308 ? value * 12.92 : (1.055 * pow(fabs(value), 1 / 2.4) - 0.055) * (value < 0 ? -1 : 1);
}

double prophotoToLinear(double value)
{
    return fabs(value) <= 16.0 / 512 ? value / 16 : signedPow(value, 1.8);
}

double linearToProphoto(double value)
{
    return fabs(value) >= 1.0 / 512 ? signedPow(value, 1 / 1.8) : value * 16;
}

double rec2020ToLinear(double value)
{
    if (fabs(value) < kRec2020Beta * 4.5)
        return value / 4.5;
    return signedPow((fabs(value) + kRec2020Alpha - 1) / kRec2020Alpha, 1 / 0.45) * (value < 0 ? -1 : 1);
}

double linearToRec2020(double value)
{
    if (fabs(value) <= kRec2020Beta)
        return value * 4.5;
    return (kRec2020Alpha * pow(fabs(value), 0.45) - (kRec2020Alpha - 1)) * (value < 0 ? -1 : 1);
}

double normalizeHue(double hue)
{
    double result = fmod(hue, 360.0);
    if (result < 0)
        result += 360.0;
    return result >= 360.0 ? 0.0 : result;
}

void rectangularToPolar(const double in[3], double out[3])
{
    double a = in[1];
    double b = in[2];
    out[0] = in[0];
    out[1] = hypot(a, b);
    out[2] = normalizeHue(atan2(b, a) * 180.0 / kPi);
}

void polarToRectangular(const double in[3], double out[3])
{
    double radians = in[2] * kPi / 180.0;
    double chroma = in[1];
    out[0] = in[0];
    out[1] = chroma * cos(radians);
    out[2] = chroma * sin(radians);
}

void labToXyzD50(const double lab[3], double xyz[3])
{
    double f1 = (lab[0] + 16) / 116;
    double f0 = lab[1] / 500 + f1;
    double f2 = f1 - lab[2] / 200;
    double x = f0 * f0 * f0 > kLabEpsilon ? f0 * f0 * f0 : (116 * f0 - 16) / kLabKappa;
    double y = lab[0] > kLabKappa * kLabEpsilon ? f1 * f1 * f1 : lab[0] / kLabKappa;
    double z = f2 * f2 * f2 > kLabEpsilon ? f2 * f2 * f2 : (116 * f2 - 16) / kLabKappa;
    xyz[0] = x * kD50White[0];
    xyz[1] = y * kD50White[1];
    xyz[2] = z * kD50White[2];
}

void xyzD50ToLab(const double xyz[3], double lab[3])
{
    double f[3];
    for (u32 index = 0; index < 3; ++index) {
        double value = xyz[index] / kD50White[index];
        f[index] = value > kLabEpsilon ? cbrt(value) : (kLabKappa * value + 16) / 116;
    }
    lab[0] = 116 * f[1] - 16;
    lab[1] = 500 * (f[0] - f[1]);
    lab[2] = 200 * (f[1] - f[2]);
}

void oklabToXyz(const double lab[3], double xyz[3])
{
    double lms[3];
    transform(kOklabToLms, lab, lms);
    for (u32 index = 0; index < 3; ++index)
        lms[index] = lms[index] * lms[index] * lms[index];
    transform(kLmsToXyz, lms, xyz);
}

void xyzToOklab(const double xyz[3], double lab[3])
{
    double lms[3];
    transform(kXyzToLms, xyz, lms);
    for (u32 index = 0; index < 3; ++index)
        lms[index] = cbrt(lms[index]);
    transform(kLmsToOklab, lms, lab);
}

void hslToSrgb(const double hsl[3], double rgb[3])
{
    double hue = normalizeHue(hsl[0]);
    double saturation = hsl[1] / 100;
    double lightness = hsl[2] / 100;
    double amount = saturation * (lightness < 1 - lightness ? lightness : 1 - lightness);
    constexpr double kOffsets[3] = { 0, 8, 4 };
    for (u32 index = 0; index < 3; ++index) {
        double k = fmod(kOffsets[index] + hue / 30, 12.0);
        double factor = k - 3;
        if (9 - k < factor)
            factor = 9 - k;
        if (factor > 1)
            factor = 1;
        if (factor < -1)
            factor = -1;
        rgb[index] = lightness - amount * factor;
    }
}

bool srgbToHsl(const double rgb[3], double hsl[3])
{
    double red = rgb[0];
    double green = rgb[1];
    double blue = rgb[2];
    double maximum = red > green ? (red > blue ? red : blue) : (green > blue ? green : blue);
    double minimum = red < green ? (red < blue ? red : blue) : (green < blue ? green : blue);
    double lightness = (minimum + maximum) / 2;
    double delta = maximum - minimum;
    double hue = 0;
    double saturation = 0;
    bool achromatic = fabs(delta) < 1e-12;
    if (!achromatic) {
        double limit = lightness < 1 - lightness ? lightness : 1 - lightness;
        saturation = limit == 0 ? 0 : (maximum - lightness) / limit;
        if (maximum == red)
            hue = (green - blue) / delta + (green < blue ? 6 : 0);
        else if (maximum == green)
            hue = (blue - red) / delta + 2;
        else
            hue = (red - green) / delta + 4;
        hue *= 60;
    }
    if (saturation < 0) {
        hue += 180;
        saturation = -saturation;
    }
    hsl[0] = normalizeHue(hue);
    hsl[1] = saturation * 100;
    hsl[2] = lightness * 100;
    return achromatic || saturation < 1e-12;
}

void hwbToSrgb(const double hwb[3], double rgb[3])
{
    double white = hwb[1] / 100;
    double black = hwb[2] / 100;
    if (white + black >= 1) {
        double gray = white / (white + black);
        rgb[0] = rgb[1] = rgb[2] = gray;
        return;
    }
    double hsl[3] = { hwb[0], 100, 50 };
    double base[3];
    hslToSrgb(hsl, base);
    for (u32 index = 0; index < 3; ++index)
        rgb[index] = base[index] * (1 - white - black) + white;
}

bool srgbToHwb(const double rgb[3], double hwb[3])
{
    double hsl[3];
    bool achromatic = srgbToHsl(rgb, hsl);
    double minimum = rgb[0] < rgb[1] ? (rgb[0] < rgb[2] ? rgb[0] : rgb[2]) : (rgb[1] < rgb[2] ? rgb[1] : rgb[2]);
    double maximum = rgb[0] > rgb[1] ? (rgb[0] > rgb[2] ? rgb[0] : rgb[2]) : (rgb[1] > rgb[2] ? rgb[1] : rgb[2]);
    hwb[0] = hsl[0];
    hwb[1] = minimum * 100;
    hwb[2] = (1 - maximum) * 100;
    return achromatic || hwb[1] + hwb[2] >= 100 - 1e-9;
}

bool isSrgbFamily(ColorSpace space)
{
    return space == ColorSpace::Srgb || space == ColorSpace::Hsl || space == ColorSpace::Hwb;
}

void toSrgb(ColorSpace space, const double in[3], double out[3])
{
    switch (space) {
    case ColorSpace::Hsl:
        hslToSrgb(in, out);
        return;
    case ColorSpace::Hwb:
        hwbToSrgb(in, out);
        return;
    default:
        out[0] = in[0];
        out[1] = in[1];
        out[2] = in[2];
        return;
    }
}

void toXyz(ColorSpace space, const double in[3], double xyz[3])
{
    double linear[3];
    double temporary[3];
    switch (space) {
    case ColorSpace::Srgb:
    case ColorSpace::Hsl:
    case ColorSpace::Hwb:
        toSrgb(space, in, temporary);
        for (u32 index = 0; index < 3; ++index)
            linear[index] = srgbToLinear(temporary[index]);
        transform(kSrgbToXyz, linear, xyz);
        return;
    case ColorSpace::SrgbLinear:
        transform(kSrgbToXyz, in, xyz);
        return;
    case ColorSpace::DisplayP3:
        for (u32 index = 0; index < 3; ++index)
            linear[index] = srgbToLinear(in[index]);
        transform(kP3ToXyz, linear, xyz);
        return;
    case ColorSpace::A98Rgb:
        for (u32 index = 0; index < 3; ++index)
            linear[index] = signedPow(in[index], 563.0 / 256);
        transform(kA98ToXyz, linear, xyz);
        return;
    case ColorSpace::ProphotoRgb:
        for (u32 index = 0; index < 3; ++index)
            linear[index] = prophotoToLinear(in[index]);
        transform(kProphotoToXyzD50, linear, temporary);
        transform(kD50ToD65, temporary, xyz);
        return;
    case ColorSpace::Rec2020:
        for (u32 index = 0; index < 3; ++index)
            linear[index] = rec2020ToLinear(in[index]);
        transform(kRec2020ToXyz, linear, xyz);
        return;
    case ColorSpace::XyzD50:
        transform(kD50ToD65, in, xyz);
        return;
    case ColorSpace::XyzD65:
        xyz[0] = in[0];
        xyz[1] = in[1];
        xyz[2] = in[2];
        return;
    case ColorSpace::Lab:
        labToXyzD50(in, temporary);
        transform(kD50ToD65, temporary, xyz);
        return;
    case ColorSpace::Lch:
        polarToRectangular(in, linear);
        labToXyzD50(linear, temporary);
        transform(kD50ToD65, temporary, xyz);
        return;
    case ColorSpace::Oklab:
        oklabToXyz(in, xyz);
        return;
    case ColorSpace::Oklch:
        polarToRectangular(in, linear);
        oklabToXyz(linear, xyz);
        return;
    }
}

bool fromXyz(ColorSpace space, const double xyz[3], double out[3])
{
    double linear[3];
    double temporary[3];
    switch (space) {
    case ColorSpace::Srgb:
    case ColorSpace::Hsl:
    case ColorSpace::Hwb:
        transform(kXyzToSrgb, xyz, linear);
        for (u32 index = 0; index < 3; ++index)
            temporary[index] = linearToSrgb(linear[index]);
        if (space == ColorSpace::Hsl)
            return srgbToHsl(temporary, out);
        if (space == ColorSpace::Hwb)
            return srgbToHwb(temporary, out);
        out[0] = temporary[0];
        out[1] = temporary[1];
        out[2] = temporary[2];
        return false;
    case ColorSpace::SrgbLinear:
        transform(kXyzToSrgb, xyz, out);
        return false;
    case ColorSpace::DisplayP3:
        transform(kXyzToP3, xyz, linear);
        for (u32 index = 0; index < 3; ++index)
            out[index] = linearToSrgb(linear[index]);
        return false;
    case ColorSpace::A98Rgb:
        transform(kXyzToA98, xyz, linear);
        for (u32 index = 0; index < 3; ++index)
            out[index] = signedPow(linear[index], 256.0 / 563);
        return false;
    case ColorSpace::ProphotoRgb:
        transform(kD65ToD50, xyz, temporary);
        transform(kXyzD50ToProphoto, temporary, linear);
        for (u32 index = 0; index < 3; ++index)
            out[index] = linearToProphoto(linear[index]);
        return false;
    case ColorSpace::Rec2020:
        transform(kXyzToRec2020, xyz, linear);
        for (u32 index = 0; index < 3; ++index)
            out[index] = linearToRec2020(linear[index]);
        return false;
    case ColorSpace::XyzD50:
        transform(kD65ToD50, xyz, out);
        return false;
    case ColorSpace::XyzD65:
        out[0] = xyz[0];
        out[1] = xyz[1];
        out[2] = xyz[2];
        return false;
    case ColorSpace::Lab:
        transform(kD65ToD50, xyz, temporary);
        xyzD50ToLab(temporary, out);
        return false;
    case ColorSpace::Lch:
        transform(kD65ToD50, xyz, temporary);
        xyzD50ToLab(temporary, linear);
        rectangularToPolar(linear, out);
        return out[1] < 0.0015;
    case ColorSpace::Oklab:
        xyzToOklab(xyz, out);
        return false;
    case ColorSpace::Oklch:
        xyzToOklab(xyz, linear);
        rectangularToPolar(linear, out);
        return out[1] < 0.000004;
    }
    return false;
}

enum class Analog : u8 {
    None,
    Red,
    Green,
    Blue,
    Lightness,
    Colorfulness,
    Hue,
    OpponentA,
    OpponentB,
};

void analogs(ColorSpace space, Analog out[3])
{
    switch (space) {
    case ColorSpace::Lab:
    case ColorSpace::Oklab:
        out[0] = Analog::Lightness;
        out[1] = Analog::OpponentA;
        out[2] = Analog::OpponentB;
        return;
    case ColorSpace::Lch:
    case ColorSpace::Oklch:
        out[0] = Analog::Lightness;
        out[1] = Analog::Colorfulness;
        out[2] = Analog::Hue;
        return;
    case ColorSpace::Hsl:
        out[0] = Analog::Hue;
        out[1] = Analog::Colorfulness;
        out[2] = Analog::Lightness;
        return;
    case ColorSpace::Hwb:
        out[0] = Analog::Hue;
        out[1] = Analog::None;
        out[2] = Analog::None;
        return;
    default:
        out[0] = Analog::Red;
        out[1] = Analog::Green;
        out[2] = Analog::Blue;
        return;
    }
}

u32 hueIndex(ColorSpace space)
{
    switch (space) {
    case ColorSpace::Lch:
    case ColorSpace::Oklch:
        return 2;
    case ColorSpace::Hsl:
    case ColorSpace::Hwb:
        return 0;
    default:
        return 3;
    }
}

Color convert(const Color& color, ColorSpace target, bool markPowerless)
{
    Color result;
    result.space = target;
    result.alpha = color.alpha;
    result.legacy = false;
    result.missing = color.missing & kMissingAlpha;
    if (color.space == target) {
        for (u32 index = 0; index < 3; ++index)
            result.channels[index] = color.channels[index];
        result.missing = color.missing;
        return result;
    }
    double source[3];
    for (u32 index = 0; index < 3; ++index)
        source[index] = (color.missing & (1u << index)) ? 0 : color.channels[index];
    bool powerless = false;
    if (isSrgbFamily(color.space) && isSrgbFamily(target)) {
        double rgb[3];
        toSrgb(color.space, source, rgb);
        if (target == ColorSpace::Hsl)
            powerless = srgbToHsl(rgb, result.channels);
        else if (target == ColorSpace::Hwb)
            powerless = srgbToHwb(rgb, result.channels);
        else
            toSrgb(ColorSpace::Srgb, rgb, result.channels);
    } else if ((color.space == ColorSpace::SrgbLinear && target == ColorSpace::Srgb)
        || (color.space == ColorSpace::Srgb && target == ColorSpace::SrgbLinear)) {
        for (u32 index = 0; index < 3; ++index)
            result.channels[index] = target == ColorSpace::Srgb ? linearToSrgb(source[index]) : srgbToLinear(source[index]);
    } else if ((color.space == ColorSpace::DisplayP3 && target == ColorSpace::Srgb)
        || (color.space == ColorSpace::Srgb && target == ColorSpace::DisplayP3)) {
        const Matrix& first = color.space == ColorSpace::DisplayP3 ? kP3ToXyz : kSrgbToXyz;
        const Matrix& second = target == ColorSpace::DisplayP3 ? kXyzToP3 : kXyzToSrgb;
        double linear[3];
        for (u32 index = 0; index < 3; ++index)
            linear[index] = srgbToLinear(source[index]);
        for (u32 row = 0; row < 3; ++row) {
            double green = 0, blue = 0;
            for (u32 index = 0; index < 3; ++index) {
                green += second.m[row][index] * first.m[index][1];
                blue += second.m[row][index] * first.m[index][2];
            }
            const double value = linear[0] + green * (linear[1] - linear[0]) + blue * (linear[2] - linear[0]);
            result.channels[row] = source[0] == source[1] && source[1] == source[2] ? source[0] : linearToSrgb(value);
        }
    } else if ((color.space == ColorSpace::Lab && target == ColorSpace::Lch) || (color.space == ColorSpace::Oklab && target == ColorSpace::Oklch)) {
        rectangularToPolar(source, result.channels);
        powerless = result.channels[1] < (target == ColorSpace::Lch ? 0.0015 : 0.000004);
    } else if ((color.space == ColorSpace::Lch && target == ColorSpace::Lab) || (color.space == ColorSpace::Oklch && target == ColorSpace::Oklab)) {
        polarToRectangular(source, result.channels);
    } else {
        double xyz[3];
        toXyz(color.space, source, xyz);
        powerless = fromXyz(target, xyz, result.channels);
    }
    Analog from[3];
    Analog to[3];
    analogs(color.space, from);
    analogs(target, to);
    for (u32 source = 0; source < 3; ++source) {
        if (!(color.missing & (1u << source)) || from[source] == Analog::None)
            continue;
        for (u32 destination = 0; destination < 3; ++destination) {
            if (to[destination] == from[source])
                result.missing |= static_cast<u8>(1u << destination);
        }
    }
    u32 hue = hueIndex(target);
    if (markPowerless && powerless && hue < 3)
        result.missing |= static_cast<u8>(1u << hue);
    return result;
}

u32 channelByte(double value)
{
    if (!(value > 0))
        return 0;
    if (value >= 1)
        return 255;
    return static_cast<u32>(value * 255 + 0.5);
}

u32 pack(const double rgb[3], double alpha)
{
    return rgba(channelByte(rgb[0]), channelByte(rgb[1]), channelByte(rgb[2]), channelByte(alpha));
}

bool inSrgbGamut(const double rgb[3])
{
    for (u32 index = 0; index < 3; ++index) {
        if (!(rgb[index] >= -0.000001 && rgb[index] <= 1.000001))
            return false;
    }
    return true;
}

void oklchToSrgb(const double oklch[3], double rgb[3])
{
    double lab[3];
    double xyz[3];
    polarToRectangular(oklch, lab);
    oklabToXyz(lab, xyz);
    fromXyz(ColorSpace::Srgb, xyz, rgb);
}

double deltaOk(const double rgb[3], const double oklch[3])
{
    double xyz[3];
    double first[3];
    double second[3];
    toXyz(ColorSpace::Srgb, rgb, xyz);
    xyzToOklab(xyz, first);
    polarToRectangular(oklch, second);
    double dl = first[0] - second[0];
    double da = first[1] - second[1];
    double db = first[2] - second[2];
    return sqrt(dl * dl + da * da + db * db);
}

void clip(const double in[3], double out[3])
{
    for (u32 index = 0; index < 3; ++index)
        out[index] = in[index] < 0 ? 0 : in[index] > 1 ? 1 : in[index];
}

void gamutMap(const Color& color, double rgb[3])
{
    Color srgb = convert(color, ColorSpace::Srgb, false);
    if (inSrgbGamut(srgb.channels)) {
        clip(srgb.channels, rgb);
        return;
    }
    Color polar = convert(color, ColorSpace::Oklch, false);
    double current[3] = { polar.channels[0], polar.channels[1], polar.channels[2] };
    if (current[0] >= 1) {
        rgb[0] = rgb[1] = rgb[2] = 1;
        return;
    }
    if (current[0] <= 0) {
        rgb[0] = rgb[1] = rgb[2] = 0;
        return;
    }
    constexpr double kJnd = 0.02;
    constexpr double kEpsilon = 0.0001;
    double candidate[3];
    double clipped[3];
    clip(srgb.channels, clipped);
    if (deltaOk(clipped, current) < kJnd) {
        clip(clipped, rgb);
        return;
    }
    double minimum = 0;
    double maximum = current[1];
    bool minimumInGamut = true;
    while (maximum - minimum > kEpsilon) {
        double chroma = (minimum + maximum) / 2;
        current[1] = chroma;
        oklchToSrgb(current, candidate);
        if (minimumInGamut && inSrgbGamut(candidate)) {
            minimum = chroma;
            continue;
        }
        clip(candidate, clipped);
        double error = deltaOk(clipped, current);
        if (error < kJnd) {
            if (kJnd - error < kEpsilon)
                break;
            minimumInGamut = false;
            minimum = chroma;
        } else {
            maximum = chroma;
        }
    }
    clip(clipped, rgb);
}

u32 toRgba(const Color& color)
{
    double alpha = (color.missing & kMissingAlpha) ? 0 : color.alpha;
    if (color.legacy || color.space == ColorSpace::Srgb) {
        double rgb[3];
        for (u32 index = 0; index < 3; ++index)
            rgb[index] = (color.missing & (1u << index)) ? 0 : color.channels[index];
        if (color.legacy || inSrgbGamut(rgb))
            return pack(rgb, alpha);
    }
    double rgb[3];
    gamutMap(color, rgb);
    return pack(rgb, alpha);
}

Color legacyColor(double red, double green, double blue, double alpha)
{
    Color color;
    color.channels[0] = red;
    color.channels[1] = green;
    color.channels[2] = blue;
    color.alpha = alpha;
    color.space = ColorSpace::Srgb;
    color.missing = 0;
    color.legacy = true;
    return color;
}

Color fromRgba(u32 value)
{
    return legacyColor((value >> 24) / 255.0, ((value >> 16) & 0xff) / 255.0, ((value >> 8) & 0xff) / 255.0, (value & 0xff) / 255.0);
}

Value emit(const Color& color, Arena& arena)
{
    if (color.legacy) {
        double rgb[3];
        for (u32 index = 0; index < 3; ++index)
            rgb[index] = (color.missing & (1u << index)) ? 0 : color.channels[index];
        return Value::colorValue(pack(rgb, (color.missing & kMissingAlpha) ? 0 : color.alpha));
    }
    ColorData* data = arena.make<ColorData>();
    for (u32 index = 0; index < 3; ++index)
        data->channels[index] = static_cast<float>(color.channels[index]);
    data->alpha = static_cast<float>(color.alpha);
    data->space = color.space;
    data->missing = color.missing;
    Value value;
    value.kind = ValueKind::Color;
    value.detail = static_cast<u16>(ColorForm::Extended);
    value.count = toRgba(color);
    value.pointer = data;
    return value;
}

struct NamedColor {
    char name[21];
    u32 rgb;
};

constinit const NamedColor kNamedColors[] = {
    { "aliceblue", 0xf0f8ff },
    { "antiquewhite", 0xfaebd7 },
    { "aqua", 0x00ffff },
    { "aquamarine", 0x7fffd4 },
    { "azure", 0xf0ffff },
    { "beige", 0xf5f5dc },
    { "bisque", 0xffe4c4 },
    { "black", 0x000000 },
    { "blanchedalmond", 0xffebcd },
    { "blue", 0x0000ff },
    { "blueviolet", 0x8a2be2 },
    { "brown", 0xa52a2a },
    { "burlywood", 0xdeb887 },
    { "cadetblue", 0x5f9ea0 },
    { "chartreuse", 0x7fff00 },
    { "chocolate", 0xd2691e },
    { "coral", 0xff7f50 },
    { "cornflowerblue", 0x6495ed },
    { "cornsilk", 0xfff8dc },
    { "crimson", 0xdc143c },
    { "cyan", 0x00ffff },
    { "darkblue", 0x00008b },
    { "darkcyan", 0x008b8b },
    { "darkgoldenrod", 0xb8860b },
    { "darkgray", 0xa9a9a9 },
    { "darkgreen", 0x006400 },
    { "darkgrey", 0xa9a9a9 },
    { "darkkhaki", 0xbdb76b },
    { "darkmagenta", 0x8b008b },
    { "darkolivegreen", 0x556b2f },
    { "darkorange", 0xff8c00 },
    { "darkorchid", 0x9932cc },
    { "darkred", 0x8b0000 },
    { "darksalmon", 0xe9967a },
    { "darkseagreen", 0x8fbc8f },
    { "darkslateblue", 0x483d8b },
    { "darkslategray", 0x2f4f4f },
    { "darkslategrey", 0x2f4f4f },
    { "darkturquoise", 0x00ced1 },
    { "darkviolet", 0x9400d3 },
    { "deeppink", 0xff1493 },
    { "deepskyblue", 0x00bfff },
    { "dimgray", 0x696969 },
    { "dimgrey", 0x696969 },
    { "dodgerblue", 0x1e90ff },
    { "firebrick", 0xb22222 },
    { "floralwhite", 0xfffaf0 },
    { "forestgreen", 0x228b22 },
    { "fuchsia", 0xff00ff },
    { "gainsboro", 0xdcdcdc },
    { "ghostwhite", 0xf8f8ff },
    { "gold", 0xffd700 },
    { "goldenrod", 0xdaa520 },
    { "gray", 0x808080 },
    { "green", 0x008000 },
    { "greenyellow", 0xadff2f },
    { "grey", 0x808080 },
    { "honeydew", 0xf0fff0 },
    { "hotpink", 0xff69b4 },
    { "indianred", 0xcd5c5c },
    { "indigo", 0x4b0082 },
    { "ivory", 0xfffff0 },
    { "khaki", 0xf0e68c },
    { "lavender", 0xe6e6fa },
    { "lavenderblush", 0xfff0f5 },
    { "lawngreen", 0x7cfc00 },
    { "lemonchiffon", 0xfffacd },
    { "lightblue", 0xadd8e6 },
    { "lightcoral", 0xf08080 },
    { "lightcyan", 0xe0ffff },
    { "lightgoldenrodyellow", 0xfafad2 },
    { "lightgray", 0xd3d3d3 },
    { "lightgreen", 0x90ee90 },
    { "lightgrey", 0xd3d3d3 },
    { "lightpink", 0xffb6c1 },
    { "lightsalmon", 0xffa07a },
    { "lightseagreen", 0x20b2aa },
    { "lightskyblue", 0x87cefa },
    { "lightslategray", 0x778899 },
    { "lightslategrey", 0x778899 },
    { "lightsteelblue", 0xb0c4de },
    { "lightyellow", 0xffffe0 },
    { "lime", 0x00ff00 },
    { "limegreen", 0x32cd32 },
    { "linen", 0xfaf0e6 },
    { "magenta", 0xff00ff },
    { "maroon", 0x800000 },
    { "mediumaquamarine", 0x66cdaa },
    { "mediumblue", 0x0000cd },
    { "mediumorchid", 0xba55d3 },
    { "mediumpurple", 0x9370db },
    { "mediumseagreen", 0x3cb371 },
    { "mediumslateblue", 0x7b68ee },
    { "mediumspringgreen", 0x00fa9a },
    { "mediumturquoise", 0x48d1cc },
    { "mediumvioletred", 0xc71585 },
    { "midnightblue", 0x191970 },
    { "mintcream", 0xf5fffa },
    { "mistyrose", 0xffe4e1 },
    { "moccasin", 0xffe4b5 },
    { "navajowhite", 0xffdead },
    { "navy", 0x000080 },
    { "oldlace", 0xfdf5e6 },
    { "olive", 0x808000 },
    { "olivedrab", 0x6b8e23 },
    { "orange", 0xffa500 },
    { "orangered", 0xff4500 },
    { "orchid", 0xda70d6 },
    { "palegoldenrod", 0xeee8aa },
    { "palegreen", 0x98fb98 },
    { "paleturquoise", 0xafeeee },
    { "palevioletred", 0xdb7093 },
    { "papayawhip", 0xffefd5 },
    { "peachpuff", 0xffdab9 },
    { "peru", 0xcd853f },
    { "pink", 0xffc0cb },
    { "plum", 0xdda0dd },
    { "powderblue", 0xb0e0e6 },
    { "purple", 0x800080 },
    { "rebeccapurple", 0x663399 },
    { "red", 0xff0000 },
    { "rosybrown", 0xbc8f8f },
    { "royalblue", 0x4169e1 },
    { "saddlebrown", 0x8b4513 },
    { "salmon", 0xfa8072 },
    { "sandybrown", 0xf4a460 },
    { "seagreen", 0x2e8b57 },
    { "seashell", 0xfff5ee },
    { "sienna", 0xa0522d },
    { "silver", 0xc0c0c0 },
    { "skyblue", 0x87ceeb },
    { "slateblue", 0x6a5acd },
    { "slategray", 0x708090 },
    { "slategrey", 0x708090 },
    { "snow", 0xfffafa },
    { "springgreen", 0x00ff7f },
    { "steelblue", 0x4682b4 },
    { "tan", 0xd2b48c },
    { "teal", 0x008080 },
    { "thistle", 0xd8bfd8 },
    { "tomato", 0xff6347 },
    { "turquoise", 0x40e0d0 },
    { "violet", 0xee82ee },
    { "wheat", 0xf5deb3 },
    { "white", 0xffffff },
    { "whitesmoke", 0xf5f5f5 },
    { "yellow", 0xffff00 },
    { "yellowgreen", 0x9acd32 },
};

struct SystemColorEntry {
    Keyword keyword;
    u32 light;
    u32 dark;
};

constinit const SystemColorEntry kSystemColors[] = {
    { Keyword::Canvas, 0xffffffff, 0x121212ff },
    { Keyword::Canvastext, 0x000000ff, 0xffffffff },
    { Keyword::Linktext, 0x0000eeff, 0x9e9effff },
    { Keyword::Visitedtext, 0x551a8bff, 0xd0adf0ff },
    { Keyword::Activetext, 0xff0000ff, 0xff9e9eff },
    { Keyword::Buttonface, 0xefefefff, 0x6b6b6bff },
    { Keyword::Buttontext, 0x000000ff, 0xffffffff },
    { Keyword::Buttonborder, 0x767676ff, 0x6b6b6bff },
    { Keyword::Field, 0xffffffff, 0x3b3b3bff },
    { Keyword::Fieldtext, 0x000000ff, 0xffffffff },
    { Keyword::Highlight, 0xb5d5ffff, 0x99c8ffff },
    { Keyword::Highlighttext, 0x000000ff, 0x000000ff },
    { Keyword::Selecteditem, 0x0075ffff, 0x99c8ffff },
    { Keyword::Selecteditemtext, 0xffffffff, 0x000000ff },
    { Keyword::Mark, 0xffff00ff, 0xffff00ff },
    { Keyword::Marktext, 0x000000ff, 0x000000ff },
    { Keyword::Graytext, 0x808080ff, 0x808080ff },
    { Keyword::Accentcolor, 0x0075ffff, 0x99c8ffff },
    { Keyword::Accentcolortext, 0xffffffff, 0x000000ff },
    { Keyword::Activeborder, 0x767676ff, 0x6b6b6bff },
    { Keyword::Activecaption, 0xffffffff, 0x121212ff },
    { Keyword::Appworkspace, 0xffffffff, 0x121212ff },
    { Keyword::Background, 0xffffffff, 0x121212ff },
    { Keyword::Buttonhighlight, 0xefefefff, 0x6b6b6bff },
    { Keyword::Buttonshadow, 0xefefefff, 0x6b6b6bff },
    { Keyword::Captiontext, 0x000000ff, 0xffffffff },
    { Keyword::Inactiveborder, 0x767676ff, 0x6b6b6bff },
    { Keyword::Inactivecaption, 0xffffffff, 0x121212ff },
    { Keyword::Inactivecaptiontext, 0x808080ff, 0x808080ff },
    { Keyword::Infobackground, 0xffffffff, 0x121212ff },
    { Keyword::Infotext, 0x000000ff, 0xffffffff },
    { Keyword::Menu, 0xffffffff, 0x121212ff },
    { Keyword::Menutext, 0x000000ff, 0xffffffff },
    { Keyword::Scrollbar, 0xffffffff, 0x121212ff },
    { Keyword::Threeddarkshadow, 0x767676ff, 0x6b6b6bff },
    { Keyword::Threedface, 0xefefefff, 0x6b6b6bff },
    { Keyword::Threedhighlight, 0x767676ff, 0x6b6b6bff },
    { Keyword::Threedlightshadow, 0x767676ff, 0x6b6b6bff },
    { Keyword::Threedshadow, 0x767676ff, 0x6b6b6bff },
    { Keyword::Window, 0xffffffff, 0x121212ff },
    { Keyword::Windowframe, 0x767676ff, 0x6b6b6bff },
    { Keyword::Windowtext, 0x000000ff, 0xffffffff },
    { Keyword::WebkitLink, 0x0000eeff, 0x9e9effff },
    { Keyword::WebkitFocusRingColor, 0x0060dfff, 0x99c8ffff },
};

const SystemColorEntry* findSystemColor(Keyword keyword)
{
    for (const SystemColorEntry& entry : kSystemColors) {
        if (entry.keyword == keyword)
            return &entry;
    }
    return nullptr;
}

int hexDigit(char c)
{
    if (c >= '0' && c <= '9')
        return c - '0';
    char lower = asciiToLower(c);
    if (lower >= 'a' && lower <= 'f')
        return lower - 'a' + 10;
    return -1;
}

bool hexColor(StringView text, Color& color)
{
    usize length = text.length();
    if (length != 3 && length != 4 && length != 6 && length != 8)
        return false;
    u32 digits[8];
    for (usize index = 0; index < length; ++index) {
        int digit = hexDigit(text[index]);
        if (digit < 0)
            return false;
        digits[index] = static_cast<u32>(digit);
    }
    u32 components[4] = { 0, 0, 0, 255 };
    if (length <= 4) {
        for (usize index = 0; index < length; ++index)
            components[index] = digits[index] * 17;
    } else {
        for (usize index = 0; index < length / 2; ++index)
            components[index] = digits[index * 2] * 16 + digits[index * 2 + 1];
    }
    color = legacyColor(components[0] / 255.0, components[1] / 255.0, components[2] / 255.0, components[3] / 255.0);
    return true;
}

constexpr u32 kNamedColorCount = sizeof(kNamedColors) / sizeof(kNamedColors[0]);

u32 namedColorIndex(StringView name)
{
    if (name.length() == 0 || name.length() > 20)
        return kNamedColorCount;
    char lower[21];
    for (usize index = 0; index < name.length(); ++index)
        lower[index] = asciiToLower(name[index]);
    lower[name.length()] = 0;
    u32 low = 0;
    u32 high = kNamedColorCount;
    while (low < high) {
        u32 middle = (low + high) / 2;
        int order = strcmp(kNamedColors[middle].name, lower);
        if (order == 0)
            return middle;
        if (order < 0)
            low = middle + 1;
        else
            high = middle;
    }
    return kNamedColorCount;
}

bool lookupNamedColor(StringView name, u32& rgb)
{
    const u32 index = namedColorIndex(name);
    if (index == kNamedColorCount)
        return false;
    rgb = kNamedColors[index].rgb;
    return true;
}

enum class ChannelType : u8 {
    Number,
    Percent,
    Angle,
    None,
};

struct Channel {
    double value;
    ChannelType type;
};

bool lookupPredefinedSpace(StringView name, ColorSpace& space)
{
    struct Entry {
        StringView name;
        ColorSpace space;
    };
    static constexpr Entry kSpaces[] = {
        { "srgb", ColorSpace::Srgb },
        { "srgb-linear", ColorSpace::SrgbLinear },
        { "display-p3", ColorSpace::DisplayP3 },
        { "a98-rgb", ColorSpace::A98Rgb },
        { "prophoto-rgb", ColorSpace::ProphotoRgb },
        { "rec2020", ColorSpace::Rec2020 },
        { "xyz", ColorSpace::XyzD65 },
        { "xyz-d50", ColorSpace::XyzD50 },
        { "xyz-d65", ColorSpace::XyzD65 },
    };
    for (const Entry& entry : kSpaces) {
        if (name.equalsIgnoringAsciiCase(entry.name)) {
            space = entry.space;
            return true;
        }
    }
    return false;
}

bool lookupInterpolationSpace(StringView name, ColorSpace& space)
{
    if (lookupPredefinedSpace(name, space))
        return true;
    struct Entry {
        StringView name;
        ColorSpace space;
    };
    static constexpr Entry kSpaces[] = {
        { "lab", ColorSpace::Lab },
        { "lch", ColorSpace::Lch },
        { "oklab", ColorSpace::Oklab },
        { "oklch", ColorSpace::Oklch },
        { "hsl", ColorSpace::Hsl },
        { "hwb", ColorSpace::Hwb },
    };
    for (const Entry& entry : kSpaces) {
        if (name.equalsIgnoringAsciiCase(entry.name)) {
            space = entry.space;
            return true;
        }
    }
    return false;
}

double clampValue(double value, double minimum, double maximum)
{
    return value < minimum ? minimum : value > maximum ? maximum : value;
}

class ColorParser {
public:
    ColorParser(const ColorContext* context)
        : m_context(context ? *context : ColorContext { 0x000000ff, false })
        , m_hasContext(context != nullptr)
    {
    }

    bool color(ValueStream& stream, Color& out);
    bool deferred() const { return m_deferred; }

private:
    struct ConstantScope {
        ConstantScope(ColorParser& parser)
            : m_parser(parser)
            , m_count(parser.m_constantCount)
        {
            for (u32 index = 0; index < m_count; ++index)
                m_saved[index] = parser.m_constants[index];
            parser.m_constantCount = 0;
        }
        ~ConstantScope()
        {
            for (u32 index = 0; index < m_count; ++index)
                m_parser.m_constants[index] = m_saved[index];
            m_parser.m_constantCount = m_count;
        }
        ColorParser& m_parser;
        CalcConstant m_saved[4];
        u32 m_count;
    };

    bool function(ValueStream& stream, const Token& token, Color& out);
    bool rgb(ValueStream& stream, Color& out);
    bool hslLike(ValueStream& stream, bool hwb, Color& out);
    bool labLike(ValueStream& stream, ColorSpace space, Color& out);
    bool predefined(ValueStream& stream, Color& out);
    bool mix(ValueStream& stream, Color& out);
    bool lightDark(ValueStream& stream, Color& out);
    bool channel(ValueStream& stream, bool hue, Channel& out);
    bool alpha(ValueStream& stream, bool allowNone, double& value, bool& missing);
    bool origin(ValueStream& stream, ColorSpace space, Color& out, bool& relative);
    void setConstants(const Color& origin, const char* const names[3]);

    ColorContext m_context;
    bool m_hasContext;
    bool m_deferred { false };
    CalcConstant m_constants[4];
    u32 m_constantCount { 0 };
};

bool ColorParser::channel(ValueStream& stream, bool hue, Channel& out)
{
    const Token& token = stream.peek();
    switch (token.type) {
    case TokenType::Number:
        stream.next();
        out = Channel { token.number, ChannelType::Number };
        return true;
    case TokenType::Percentage:
        if (hue)
            return false;
        stream.next();
        out = Channel { token.number, ChannelType::Percent };
        return true;
    case TokenType::Dimension: {
        Unit unit;
        if (!hue || !lookupUnit(token.value, unit) || unitCategory(unit) != UnitCategory::Angle)
            return false;
        stream.next();
        out = Channel { canonicalAngle(token.number, unit), ChannelType::Angle };
        return true;
    }
    case TokenType::Ident:
        if (token.value.equalsIgnoringAsciiCase("none")) {
            stream.next();
            out = Channel { 0, ChannelType::None };
            return true;
        }
        for (u32 index = 0; index < m_constantCount; ++index) {
            if (token.value.equalsIgnoringAsciiCase(m_constants[index].name)) {
                stream.next();
                out = Channel { m_constants[index].value, ChannelType::Number };
                return true;
            }
        }
        return false;
    case TokenType::Function: {
        u32 saved = stream.mark();
        stream.next();
        Value value;
        if (consumeCalc(stream, token, UnitCategory::Number, false, NumberRange::Any, value, m_constants, m_constantCount) && value.kind == ValueKind::Number) {
            out = Channel { value.number, ChannelType::Number };
            return true;
        }
        if (!hue && consumeCalc(stream, token, UnitCategory::Percent, true, NumberRange::Any, value, m_constants, m_constantCount) && value.kind == ValueKind::Dimension) {
            out = Channel { value.number, ChannelType::Percent };
            return true;
        }
        if (hue && consumeCalc(stream, token, UnitCategory::Angle, false, NumberRange::Any, value, m_constants, m_constantCount) && value.kind == ValueKind::Dimension) {
            out = Channel { value.number, ChannelType::Angle };
            return true;
        }
        stream.reset(saved);
        return false;
    }
    default:
        return false;
    }
}

bool ColorParser::alpha(ValueStream& stream, bool allowNone, double& value, bool& missing)
{
    Channel channelValue;
    if (!channel(stream, false, channelValue))
        return false;
    missing = false;
    if (channelValue.type == ChannelType::None) {
        if (!allowNone)
            return false;
        missing = true;
        value = 0;
        return true;
    }
    double number = channelValue.type == ChannelType::Percent ? channelValue.value / 100 : channelValue.value;
    value = clampValue(number, 0, 1);
    return true;
}

void ColorParser::setConstants(const Color& origin, const char* const names[3])
{
    for (u32 index = 0; index < 3; ++index) {
        m_constants[index].name = StringView::fromCString(names[index]);
        m_constants[index].value = (origin.missing & (1u << index)) ? 0 : origin.channels[index];
    }
    m_constants[3].name = "alpha";
    m_constants[3].value = (origin.missing & kMissingAlpha) ? 0 : origin.alpha;
    m_constantCount = 4;
}

bool ColorParser::origin(ValueStream& stream, ColorSpace space, Color& out, bool& relative)
{
    relative = false;
    if (!stream.peek().isIdent("from"))
        return true;
    stream.next();
    Color source;
    {
        ConstantScope scope(*this);
        if (!color(stream, source))
            return false;
    }
    out = convert(source, space, false);
    relative = true;
    return true;
}

bool ColorParser::rgb(ValueStream& stream, Color& out)
{
    Color source;
    bool relative;
    if (!origin(stream, ColorSpace::Srgb, source, relative))
        return false;
    if (relative) {
        Color scaled = source;
        for (u32 index = 0; index < 3; ++index)
            scaled.channels[index] = source.channels[index] * 255;
        static const char* const kNames[3] = { "r", "g", "b" };
        setConstants(scaled, kNames);
    }
    Channel channels[3];
    double alphaValue = relative ? source.alpha : 1;
    bool alphaMissing = relative && (source.missing & kMissingAlpha);
    if (!channel(stream, false, channels[0]))
        return false;
    bool legacy = !relative && stream.peekComma();
    if (legacy) {
        if (channels[0].type == ChannelType::None)
            return false;
        for (u32 index = 1; index < 3; ++index) {
            if (!stream.consumeComma() || !channel(stream, false, channels[index]) || channels[index].type != channels[0].type)
                return false;
        }
        if (stream.consumeComma() && !alpha(stream, false, alphaValue, alphaMissing))
            return false;
    } else {
        for (u32 index = 1; index < 3; ++index) {
            if (!channel(stream, false, channels[index]))
                return false;
        }
        if (stream.consumeDelim('/') && !alpha(stream, true, alphaValue, alphaMissing))
            return false;
    }
    if (!stream.atEnd())
        return false;
    out.space = ColorSpace::Srgb;
    out.missing = alphaMissing ? kMissingAlpha : 0;
    out.alpha = alphaValue;
    out.legacy = !relative;
    for (u32 index = 0; index < 3; ++index) {
        const Channel& current = channels[index];
        double value = current.type == ChannelType::Percent ? current.value / 100 : current.value / 255;
        if (current.type == ChannelType::None) {
            value = 0;
            out.missing |= static_cast<u8>(1u << index);
        }
        out.channels[index] = relative ? value : clampValue(value, 0, 1);
    }
    return true;
}

bool ColorParser::hslLike(ValueStream& stream, bool hwb, Color& out)
{
    ColorSpace space = hwb ? ColorSpace::Hwb : ColorSpace::Hsl;
    Color source;
    bool relative;
    if (!origin(stream, space, source, relative))
        return false;
    if (relative) {
        static const char* const kHsl[3] = { "h", "s", "l" };
        static const char* const kHwb[3] = { "h", "w", "b" };
        setConstants(source, hwb ? kHwb : kHsl);
    }
    Channel channels[3];
    double alphaValue = relative ? source.alpha : 1;
    bool alphaMissing = relative && (source.missing & kMissingAlpha);
    if (!channel(stream, true, channels[0]))
        return false;
    bool legacy = !hwb && !relative && stream.peekComma();
    if (legacy) {
        if (channels[0].type == ChannelType::None)
            return false;
        for (u32 index = 1; index < 3; ++index) {
            if (!stream.consumeComma() || !channel(stream, false, channels[index]) || channels[index].type != ChannelType::Percent)
                return false;
        }
        if (stream.consumeComma() && !alpha(stream, false, alphaValue, alphaMissing))
            return false;
    } else {
        for (u32 index = 1; index < 3; ++index) {
            if (!channel(stream, false, channels[index]))
                return false;
        }
        if (stream.consumeDelim('/') && !alpha(stream, true, alphaValue, alphaMissing))
            return false;
    }
    if (!stream.atEnd())
        return false;
    Color result;
    result.space = space;
    result.alpha = alphaValue;
    result.missing = alphaMissing ? kMissingAlpha : 0;
    result.legacy = false;
    for (u32 index = 0; index < 3; ++index) {
        const Channel& current = channels[index];
        if (current.type == ChannelType::None) {
            result.channels[index] = 0;
            result.missing |= static_cast<u8>(1u << index);
        } else {
            result.channels[index] = current.value;
        }
    }
    result.channels[0] = normalizeHue(result.channels[0]);
    if (!relative) {
        result.channels[1] = clampValue(result.channels[1], 0, 100);
        result.channels[2] = clampValue(result.channels[2], 0, 100);
    }
    Color converted = convert(result, ColorSpace::Srgb, false);
    converted.missing = result.missing & kMissingAlpha;
    converted.legacy = !relative;
    if (!relative) {
        for (u32 index = 0; index < 3; ++index)
            converted.channels[index] = clampValue(converted.channels[index], 0, 1);
    }
    out = converted;
    return true;
}

bool ColorParser::labLike(ValueStream& stream, ColorSpace space, Color& out)
{
    bool polar = space == ColorSpace::Lch || space == ColorSpace::Oklch;
    bool ok = space == ColorSpace::Oklab || space == ColorSpace::Oklch;
    double lightnessScale = ok ? 0.01 : 1;
    double lightnessMaximum = ok ? 1 : 100;
    double componentScale = space == ColorSpace::Lab ? 1.25 : space == ColorSpace::Lch ? 1.5 : 0.004;
    Color source;
    bool relative;
    if (!origin(stream, space, source, relative))
        return false;
    if (relative) {
        static const char* const kLab[3] = { "l", "a", "b" };
        static const char* const kLch[3] = { "l", "c", "h" };
        setConstants(source, polar ? kLch : kLab);
    }
    Channel channels[3];
    for (u32 index = 0; index < 3; ++index) {
        if (!channel(stream, polar && index == 2, channels[index]))
            return false;
    }
    double alphaValue = relative ? source.alpha : 1;
    bool alphaMissing = relative && (source.missing & kMissingAlpha);
    if (stream.consumeDelim('/') && !alpha(stream, true, alphaValue, alphaMissing))
        return false;
    if (!stream.atEnd())
        return false;
    out.space = space;
    out.alpha = alphaValue;
    out.missing = alphaMissing ? kMissingAlpha : 0;
    out.legacy = false;
    for (u32 index = 0; index < 3; ++index) {
        const Channel& current = channels[index];
        double value = current.value;
        if (current.type == ChannelType::None) {
            value = 0;
            out.missing |= static_cast<u8>(1u << index);
        } else if (current.type == ChannelType::Percent) {
            value *= index == 0 ? lightnessScale : componentScale;
        }
        out.channels[index] = value;
    }
    out.channels[0] = clampValue(out.channels[0], 0, lightnessMaximum);
    if (polar) {
        if (out.channels[1] < 0)
            out.channels[1] = 0;
        out.channels[2] = normalizeHue(out.channels[2]);
    }
    return true;
}

bool ColorParser::predefined(ValueStream& stream, Color& out)
{
    Color source;
    bool relative = false;
    if (stream.peek().isIdent("from")) {
        stream.next();
        {
            ConstantScope scope(*this);
            if (!color(stream, source))
                return false;
        }
        relative = true;
    }
    const Token& name = stream.next();
    ColorSpace space;
    if (name.type != TokenType::Ident || !lookupPredefinedSpace(name.value, space))
        return false;
    if (relative) {
        source = convert(source, space, false);
        static const char* const kRgb[3] = { "r", "g", "b" };
        static const char* const kXyz[3] = { "x", "y", "z" };
        setConstants(source, space == ColorSpace::XyzD50 || space == ColorSpace::XyzD65 ? kXyz : kRgb);
    }
    Channel channels[3];
    for (u32 index = 0; index < 3; ++index) {
        if (!channel(stream, false, channels[index]))
            return false;
    }
    double alphaValue = relative ? source.alpha : 1;
    bool alphaMissing = relative && (source.missing & kMissingAlpha);
    if (stream.consumeDelim('/') && !alpha(stream, true, alphaValue, alphaMissing))
        return false;
    if (!stream.atEnd())
        return false;
    out.space = space;
    out.alpha = alphaValue;
    out.missing = alphaMissing ? kMissingAlpha : 0;
    out.legacy = false;
    for (u32 index = 0; index < 3; ++index) {
        const Channel& current = channels[index];
        if (current.type == ChannelType::None) {
            out.channels[index] = 0;
            out.missing |= static_cast<u8>(1u << index);
        } else {
            out.channels[index] = current.type == ChannelType::Percent ? current.value / 100 : current.value;
        }
    }
    return true;
}

bool ColorParser::mix(ValueStream& stream, Color& out)
{
    ColorSpace space = ColorSpace::Oklab;
    HueMethod method = HueMethod::Shorter;
    if (stream.peek().isIdent("in") && (!consumeInterpolationMethod(stream, space, method) || !stream.consumeComma()))
        return false;
    Color colors[2];
    double percentages[2] = { 0, 0 };
    bool specified[2] = { false, false };
    for (u32 index = 0; index < 2; ++index) {
        if (index == 1 && !stream.consumeComma())
            return false;
        Value percentage;
        if (consumePercentage(stream, percentage)) {
            if (percentage.kind != ValueKind::Dimension)
                return false;
            specified[index] = true;
            percentages[index] = percentage.number;
        }
        if (!color(stream, colors[index]))
            return false;
        if (!specified[index] && consumePercentage(stream, percentage)) {
            if (percentage.kind != ValueKind::Dimension)
                return false;
            specified[index] = true;
            percentages[index] = percentage.number;
        }
        if (specified[index] && (percentages[index] < 0 || percentages[index] > 100))
            return false;
    }
    if (!stream.atEnd())
        return false;
    if (!specified[0] && !specified[1]) {
        percentages[0] = percentages[1] = 50;
    } else if (!specified[0]) {
        percentages[0] = 100 - percentages[1];
    } else if (!specified[1]) {
        percentages[1] = 100 - percentages[0];
    }
    double total = percentages[0] + percentages[1];
    if (total <= 0)
        return false;
    double multiplier = total < 100 ? total / 100 : 1;
    double weight = percentages[1] / total;
    Color first = convert(colors[0], space, true);
    Color second = convert(colors[1], space, true);
    out.space = space;
    out.legacy = false;
    out.missing = 0;
    for (u32 index = 0; index < 4; ++index) {
        u8 bit = static_cast<u8>(1u << index);
        double* a = index < 3 ? &first.channels[index] : &first.alpha;
        double* b = index < 3 ? &second.channels[index] : &second.alpha;
        bool missingFirst = first.missing & bit;
        bool missingSecond = second.missing & bit;
        if (missingFirst && missingSecond)
            out.missing |= bit;
        else if (missingFirst)
            *a = *b;
        else if (missingSecond)
            *b = *a;
        if (missingFirst)
            first.missing &= static_cast<u8>(~bit);
        if (missingSecond)
            second.missing &= static_cast<u8>(~bit);
    }
    double alphaFirst = (out.missing & kMissingAlpha) ? 1 : first.alpha;
    double alphaSecond = (out.missing & kMissingAlpha) ? 1 : second.alpha;
    u32 hue = hueIndex(space);
    double resultAlpha = alphaFirst * (1 - weight) + alphaSecond * weight;
    for (u32 index = 0; index < 3; ++index) {
        double a = first.channels[index];
        double b = second.channels[index];
        if (index == hue) {
            a = normalizeHue(a);
            b = normalizeHue(b);
            double difference = b - a;
            switch (method) {
            case HueMethod::Shorter:
                if (difference > 180)
                    a += 360;
                else if (difference < -180)
                    b += 360;
                break;
            case HueMethod::Longer:
                if (difference > 0 && difference < 180)
                    a += 360;
                else if (difference > -180 && difference <= 0)
                    b += 360;
                break;
            case HueMethod::Increasing:
                if (difference < 0)
                    b += 360;
                break;
            case HueMethod::Decreasing:
                if (difference > 0)
                    a += 360;
                break;
            }
            out.channels[index] = normalizeHue(a * (1 - weight) + b * weight);
            continue;
        }
        double mixed = a * alphaFirst * (1 - weight) + b * alphaSecond * weight;
        out.channels[index] = resultAlpha != 0 ? mixed / resultAlpha : mixed;
    }
    out.alpha = resultAlpha * multiplier;
    return true;
}

bool ColorParser::lightDark(ValueStream& stream, Color& out)
{
    Color light;
    Color dark;
    if (!color(stream, light) || !stream.consumeComma() || !color(stream, dark) || !stream.atEnd())
        return false;
    if (!m_hasContext)
        m_deferred = true;
    out = m_context.dark ? dark : light;
    return true;
}

bool ColorParser::function(ValueStream& stream, const Token& token, Color& out)
{
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    StringView name = token.value;
    if (name.equalsIgnoringAsciiCase("rgb") || name.equalsIgnoringAsciiCase("rgba"))
        return rgb(inner, out);
    if (name.equalsIgnoringAsciiCase("hsl") || name.equalsIgnoringAsciiCase("hsla"))
        return hslLike(inner, false, out);
    if (name.equalsIgnoringAsciiCase("hwb"))
        return hslLike(inner, true, out);
    if (name.equalsIgnoringAsciiCase("lab"))
        return labLike(inner, ColorSpace::Lab, out);
    if (name.equalsIgnoringAsciiCase("lch"))
        return labLike(inner, ColorSpace::Lch, out);
    if (name.equalsIgnoringAsciiCase("oklab"))
        return labLike(inner, ColorSpace::Oklab, out);
    if (name.equalsIgnoringAsciiCase("oklch"))
        return labLike(inner, ColorSpace::Oklch, out);
    if (name.equalsIgnoringAsciiCase("color"))
        return predefined(inner, out);
    if (name.equalsIgnoringAsciiCase("color-mix"))
        return mix(inner, out);
    if (name.equalsIgnoringAsciiCase("light-dark"))
        return lightDark(inner, out);
    return false;
}

bool ColorParser::color(ValueStream& stream, Color& out)
{
    const Token& token = stream.peek();
    switch (token.type) {
    case TokenType::Ident: {
        Keyword keyword = lookupKeyword(token.value);
        if (keyword == Keyword::Currentcolor) {
            if (!m_hasContext)
                m_deferred = true;
            stream.next();
            out = fromRgba(m_context.currentColor);
            return true;
        }
        if (keyword == Keyword::Transparent) {
            stream.next();
            out = legacyColor(0, 0, 0, 0);
            return true;
        }
        if (const SystemColorEntry* entry = findSystemColor(keyword)) {
            if (!m_hasContext)
                m_deferred = true;
            stream.next();
            out = fromRgba(m_context.dark ? entry->dark : entry->light);
            return true;
        }
        u32 rgbValue;
        if (!lookupNamedColor(token.value, rgbValue))
            return false;
        stream.next();
        out = fromRgba((rgbValue << 8) | 0xff);
        return true;
    }
    case TokenType::Hash:
        if (!hexColor(token.value, out))
            return false;
        stream.next();
        return true;
    case TokenType::Function: {
        u32 saved = stream.mark();
        stream.next();
        if (function(stream, token, out))
            return true;
        stream.reset(saved);
        return false;
    }
    default:
        return false;
    }
}

bool quirkyColor(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    char buffer[16];
    usize length = 0;
    switch (token.type) {
    case TokenType::Ident:
        if (token.value.length() != 3 && token.value.length() != 6)
            return false;
        memcpy(buffer, token.value.data(), token.value.length());
        length = token.value.length();
        break;
    case TokenType::Number:
    case TokenType::Dimension: {
        if (!token.isInteger() || token.number < 0 || token.number > 999999 || (token.flags & kTokenSigned))
            return false;
        char digits[8];
        usize count = 0;
        u32 integer = static_cast<u32>(token.number);
        do {
            digits[count++] = static_cast<char>('0' + integer % 10);
            integer /= 10;
        } while (integer);
        for (usize index = 0; index < count; ++index)
            buffer[length++] = digits[count - 1 - index];
        if (token.type == TokenType::Dimension) {
            if (length + token.value.length() > 6)
                return false;
            memcpy(buffer + length, token.value.data(), token.value.length());
            length += token.value.length();
        }
        if (length < 6) {
            usize padding = 6 - length;
            memmove(buffer + padding, buffer, length);
            memset(buffer, '0', padding);
            length = 6;
        }
        break;
    }
    default:
        return false;
    }
    if (length != 3 && length != 6)
        return false;
    Color color;
    if (!hexColor(StringView(buffer, length), color))
        return false;
    stream.next();
    value = emit(color, stream.arena());
    return true;
}

}

StringView writtenColorName(const Value& value)
{
    if (value.kind != ValueKind::Color || value.colorForm() != ColorForm::Inline || !value.count)
        return StringView();
    return value.count > kNamedColorCount ? StringView("transparent") : StringView::fromCString(kNamedColors[value.count - 1].name);
}

bool namedColor(StringView name, u32& rgbaValue)
{
    if (name.equalsIgnoringAsciiCase("transparent")) {
        rgbaValue = 0;
        return true;
    }
    u32 rgbValue;
    if (!lookupNamedColor(name, rgbValue))
        return false;
    rgbaValue = (rgbValue << 8) | 0xff;
    return true;
}

bool consumeInterpolationMethod(ValueStream& stream, ColorSpace& space, HueMethod& method)
{
    u32 saved = stream.mark();
    if (!stream.next().isIdent("in")) {
        stream.reset(saved);
        return false;
    }
    const Token& name = stream.next();
    if (name.type != TokenType::Ident || !lookupInterpolationSpace(name.value, space)) {
        stream.reset(saved);
        return false;
    }
    method = HueMethod::Shorter;
    if (hueIndex(space) >= 3)
        return true;
    u32 beforeMethod = stream.mark();
    const Token& next = stream.next();
    bool known = next.type == TokenType::Ident;
    if (known) {
        if (next.value.equalsIgnoringAsciiCase("shorter"))
            method = HueMethod::Shorter;
        else if (next.value.equalsIgnoringAsciiCase("longer"))
            method = HueMethod::Longer;
        else if (next.value.equalsIgnoringAsciiCase("increasing"))
            method = HueMethod::Increasing;
        else if (next.value.equalsIgnoringAsciiCase("decreasing"))
            method = HueMethod::Decreasing;
        else
            known = false;
    }
    if (!known) {
        stream.reset(beforeMethod);
        return true;
    }
    if (!stream.next().isIdent("hue")) {
        stream.reset(saved);
        return false;
    }
    return true;
}

bool isSystemColor(Keyword keyword)
{
    return findSystemColor(keyword) != nullptr;
}

u32 systemColor(Keyword keyword, bool dark)
{
    const SystemColorEntry* entry = findSystemColor(keyword);
    if (!entry)
        return 0x000000ff;
    return dark ? entry->dark : entry->light;
}

u32 colorDataToRgba(const ColorData& data)
{
    Color color;
    for (u32 index = 0; index < 3; ++index)
        color.channels[index] = data.channels[index];
    color.alpha = data.alpha;
    color.space = data.space;
    color.missing = data.missing;
    color.legacy = false;
    return toRgba(color);
}

bool consumeColor(ValueStream& stream, Value& value, bool allowQuirk)
{
    const Token& token = stream.peek();
    u32 start = stream.mark();
    if (token.type == TokenType::Ident) {
        Keyword keyword = lookupKeyword(token.value);
        if (keyword == Keyword::Currentcolor || isSystemColor(keyword)) {
            stream.next();
            value = Value::colorKeyword(keyword);
            return true;
        }
    } else if (token.isFunction("light-dark")) {
        stream.next();
        ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
        Value pair[2];
        if (consumeColor(inner, pair[0]) && inner.consumeComma() && consumeColor(inner, pair[1]) && inner.atEnd()) {
            value = makeFunction(stream.arena(), Keyword::LightDark, pair, 2);
            return true;
        }
        stream.reset(start);
        return false;
    }
    ColorParser parser(nullptr);
    Color color;
    if (parser.color(stream, color)) {
        if (!parser.deferred()) {
            value = emit(color, stream.arena());
            u32 written = start;
            while (stream.tokens()[written].type == TokenType::Whitespace)
                ++written;
            const Token& first = stream.tokens()[written];
            if (first.type == TokenType::Ident && value.colorForm() == ColorForm::Inline)
                value.count = namedColorIndex(first.value) + 1;
            return true;
        }
        StringView text = stream.text(start, stream.mark());
        value = makeText(stream.arena(), ValueKind::Color, text);
        value.detail = static_cast<u16>(ColorForm::Deferred);
        return true;
    }
    stream.reset(start);
    if (allowQuirk && stream.quirks)
        return quirkyColor(stream, value);
    return false;
}

bool parseColorToSrgb(StringView source, u32& rgbaValue)
{
    Arena scratch(Pool::Style, 1024);
    TokenList tokens;
    tokenize(source, scratch, tokens);
    u32 end = static_cast<u32>(tokens.size());
    if (end && tokens[end - 1].type == TokenType::EndOfFile)
        --end;
    ValueStream stream(tokens, source, { 0, end }, scratch);
    ColorContext context { 0x000000ff, false };
    ColorParser parser(&context);
    Color color;
    stream.skipWhitespace();
    if (!parser.color(stream, color))
        return false;
    stream.skipWhitespace();
    if (!stream.atEnd())
        return false;
    Color srgb = convert(color, ColorSpace::Srgb, false);
    for (u32 index = 0; index < 3; ++index) {
        if (srgb.missing & (1u << index))
            srgb.channels[index] = 0;
    }
    rgbaValue = pack(srgb.channels, srgb.missing & kMissingAlpha ? 0 : srgb.alpha);
    return true;
}

u32 resolveColor(const Value& value, const ColorContext& context, Arena& scratch)
{
    switch (value.kind) {
    case ValueKind::Color: {
        if (value.colorForm() != ColorForm::Deferred)
            return value.rgba();
        StringView text = value.text();
        TokenList tokens;
        tokenize(text, scratch, tokens);
        ValueStream stream(tokens, text, TokenRange { 0, static_cast<u32>(tokens.size()) }, scratch);
        ColorParser parser(&context);
        Color color;
        if (!parser.color(stream, color) || !stream.atEnd())
            return context.currentColor;
        return toRgba(color);
    }
    case ValueKind::Keyword:
        if (value.isKeyword(Keyword::Currentcolor))
            return context.currentColor;
        return systemColor(value.keywordValue(), context.dark);
    case ValueKind::Function:
        if (value.functionName() == Keyword::LightDark && value.count == 2)
            return resolveColor(value.items()[context.dark ? 1 : 0], context, scratch);
        return context.currentColor;
    default:
        return context.currentColor;
    }
}

}
