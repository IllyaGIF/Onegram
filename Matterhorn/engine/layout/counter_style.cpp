#include "layout/counter_style.h"

#include <stdio.h>
#include <string.h>

namespace mh::layout {

using css::Keyword;

namespace {

struct Writer {
    char* output;
    usize capacity;
    usize length;

    void append(const char* text, usize count)
    {
        if (length + count >= capacity)
            return;
        memcpy(output + length, text, count);
        length += count;
        output[length] = 0;
    }

    void append(const char* text) { append(text, strlen(text)); }

    void appendCode(u32 code)
    {
        char bytes[4];
        usize count;
        if (code < 0x80) {
            bytes[0] = static_cast<char>(code);
            count = 1;
        } else if (code < 0x800) {
            bytes[0] = static_cast<char>(0xc0 | (code >> 6));
            bytes[1] = static_cast<char>(0x80 | (code & 0x3f));
            count = 2;
        } else if (code < 0x10000) {
            bytes[0] = static_cast<char>(0xe0 | (code >> 12));
            bytes[1] = static_cast<char>(0x80 | ((code >> 6) & 0x3f));
            bytes[2] = static_cast<char>(0x80 | (code & 0x3f));
            count = 3;
        } else {
            bytes[0] = static_cast<char>(0xf0 | (code >> 18));
            bytes[1] = static_cast<char>(0x80 | ((code >> 12) & 0x3f));
            bytes[2] = static_cast<char>(0x80 | ((code >> 6) & 0x3f));
            bytes[3] = static_cast<char>(0x80 | (code & 0x3f));
            count = 4;
        }
        append(bytes, count);
    }
};

void decimal(Writer& writer, i32 value, u32 minimumDigits)
{
    char buffer[16];
    u32 magnitude = value < 0 ? static_cast<u32>(-static_cast<i64>(value)) : static_cast<u32>(value);
    int length = snprintf(buffer, sizeof(buffer), "%0*u", static_cast<int>(minimumDigits), magnitude);
    if (value < 0)
        writer.append("-");
    writer.append(buffer, static_cast<usize>(length));
}

void numericSymbols(Writer& writer, i32 value, const u32* digits)
{
    if (value < 0) {
        writer.append("-");
        value = -value;
    }
    u32 stack[16];
    u32 count = 0;
    u32 magnitude = static_cast<u32>(value);
    do {
        stack[count++] = digits[magnitude % 10];
        magnitude /= 10;
    } while (magnitude);
    while (count)
        writer.appendCode(stack[--count]);
}

bool alphabetic(Writer& writer, i32 value, const u32* symbols, u32 symbolCount)
{
    if (value < 1)
        return false;
    u32 stack[16];
    u32 count = 0;
    u32 magnitude = static_cast<u32>(value);
    while (magnitude) {
        --magnitude;
        stack[count++] = symbols[magnitude % symbolCount];
        magnitude /= symbolCount;
    }
    while (count)
        writer.appendCode(stack[--count]);
    return true;
}

struct Additive {
    u32 weight;
    const char* symbol;
};

bool additive(Writer& writer, i32 value, const Additive* symbols, u32 count, i32 maximum)
{
    if (value < 1 || value > maximum)
        return false;
    u32 remaining = static_cast<u32>(value);
    for (u32 index = 0; index < count && remaining; ++index) {
        while (remaining >= symbols[index].weight) {
            writer.append(symbols[index].symbol);
            remaining -= symbols[index].weight;
        }
    }
    return remaining == 0;
}

constexpr Additive kLowerRoman[] = { { 1000, "m" }, { 900, "cm" }, { 500, "d" }, { 400, "cd" }, { 100, "c" }, { 90, "xc" }, { 50, "l" }, { 40, "xl" }, { 10, "x" }, { 9, "ix" }, { 5, "v" }, { 4, "iv" }, { 1, "i" } };
constexpr Additive kUpperRoman[] = { { 1000, "M" }, { 900, "CM" }, { 500, "D" }, { 400, "CD" }, { 100, "C" }, { 90, "XC" }, { 50, "L" }, { 40, "XL" }, { 10, "X" }, { 9, "IX" }, { 5, "V" }, { 4, "IV" }, { 1, "I" } };
constexpr Additive kUpperArmenian[] = {
    { 9000, "\xd5\x94" }, { 8000, "\xd5\x93" }, { 7000, "\xd5\x92" }, { 6000, "\xd5\x91" }, { 5000, "\xd5\x90" }, { 4000, "\xd5\x8f" }, { 3000, "\xd5\x8e" }, { 2000, "\xd5\x8d" }, { 1000, "\xd5\x8c" },
    { 900, "\xd5\x8b" }, { 800, "\xd5\x8a" }, { 700, "\xd5\x89" }, { 600, "\xd5\x88" }, { 500, "\xd5\x87" }, { 400, "\xd5\x86" }, { 300, "\xd5\x85" }, { 200, "\xd5\x84" }, { 100, "\xd5\x83" },
    { 90, "\xd5\x82" }, { 80, "\xd5\x81" }, { 70, "\xd5\x80" }, { 60, "\xd4\xbf" }, { 50, "\xd4\xbe" }, { 40, "\xd4\xbd" }, { 30, "\xd4\xbc" }, { 20, "\xd4\xbb" }, { 10, "\xd4\xba" },
    { 9, "\xd4\xb9" }, { 8, "\xd4\xb8" }, { 7, "\xd4\xb7" }, { 6, "\xd4\xb6" }, { 5, "\xd4\xb5" }, { 4, "\xd4\xb4" }, { 3, "\xd4\xb3" }, { 2, "\xd4\xb2" }, { 1, "\xd4\xb1" },
};
constexpr Additive kLowerArmenian[] = {
    { 9000, "\xd6\x84" }, { 8000, "\xd6\x83" }, { 7000, "\xd6\x82" }, { 6000, "\xd6\x81" }, { 5000, "\xd6\x80" }, { 4000, "\xd5\xbf" }, { 3000, "\xd5\xbe" }, { 2000, "\xd5\xbd" }, { 1000, "\xd5\xbc" },
    { 900, "\xd5\xbb" }, { 800, "\xd5\xba" }, { 700, "\xd5\xb9" }, { 600, "\xd5\xb8" }, { 500, "\xd5\xb7" }, { 400, "\xd5\xb6" }, { 300, "\xd5\xb5" }, { 200, "\xd5\xb4" }, { 100, "\xd5\xb3" },
    { 90, "\xd5\xb2" }, { 80, "\xd5\xb1" }, { 70, "\xd5\xb0" }, { 60, "\xd5\xaf" }, { 50, "\xd5\xae" }, { 40, "\xd5\xad" }, { 30, "\xd5\xac" }, { 20, "\xd5\xab" }, { 10, "\xd5\xaa" },
    { 9, "\xd5\xa9" }, { 8, "\xd5\xa8" }, { 7, "\xd5\xa7" }, { 6, "\xd5\xa6" }, { 5, "\xd5\xa5" }, { 4, "\xd5\xa4" }, { 3, "\xd5\xa3" }, { 2, "\xd5\xa2" }, { 1, "\xd5\xa1" },
};
constexpr Additive kGeorgian[] = {
    { 10000, "\xe1\x83\xb5" }, { 9000, "\xe1\x83\xb0" }, { 8000, "\xe1\x83\xaf" }, { 7000, "\xe1\x83\xb4" }, { 6000, "\xe1\x83\xae" }, { 5000, "\xe1\x83\xad" }, { 4000, "\xe1\x83\xac" }, { 3000, "\xe1\x83\xab" }, { 2000, "\xe1\x83\xaa" }, { 1000, "\xe1\x83\xa9" },
    { 900, "\xe1\x83\xa8" }, { 800, "\xe1\x83\xa7" }, { 700, "\xe1\x83\xa6" }, { 600, "\xe1\x83\xa5" }, { 500, "\xe1\x83\xa4" }, { 400, "\xe1\x83\xb3" }, { 300, "\xe1\x83\xa2" }, { 200, "\xe1\x83\xa1" }, { 100, "\xe1\x83\xa0" },
    { 90, "\xe1\x83\x9f" }, { 80, "\xe1\x83\x9e" }, { 70, "\xe1\x83\x9d" }, { 60, "\xe1\x83\xb2" }, { 50, "\xe1\x83\x9c" }, { 40, "\xe1\x83\x9b" }, { 30, "\xe1\x83\x9a" }, { 20, "\xe1\x83\x99" }, { 10, "\xe1\x83\x98" },
    { 9, "\xe1\x83\x97" }, { 8, "\xe1\x83\xb1" }, { 7, "\xe1\x83\x96" }, { 6, "\xe1\x83\x95" }, { 5, "\xe1\x83\x94" }, { 4, "\xe1\x83\x93" }, { 3, "\xe1\x83\x92" }, { 2, "\xe1\x83\x91" }, { 1, "\xe1\x83\x90" },
};
constexpr Additive kHebrew[] = {
    { 10000, "\xd7\x99\xd7\xb3" }, { 9000, "\xd7\x98\xd7\xb3" }, { 8000, "\xd7\x97\xd7\xb3" }, { 7000, "\xd7\x96\xd7\xb3" }, { 6000, "\xd7\x95\xd7\xb3" }, { 5000, "\xd7\x94\xd7\xb3" }, { 4000, "\xd7\x93\xd7\xb3" }, { 3000, "\xd7\x92\xd7\xb3" }, { 2000, "\xd7\x91\xd7\xb3" }, { 1000, "\xd7\x90\xd7\xb3" },
    { 400, "\xd7\xaa" }, { 300, "\xd7\xa9" }, { 200, "\xd7\xa8" }, { 100, "\xd7\xa7" }, { 90, "\xd7\xa6" }, { 80, "\xd7\xa4" }, { 70, "\xd7\xa2" }, { 60, "\xd7\xa1" }, { 50, "\xd7\xa0" },
    { 40, "\xd7\x9e" }, { 30, "\xd7\x9c" }, { 20, "\xd7\x9b" }, { 19, "\xd7\x99\xd7\x98" }, { 18, "\xd7\x99\xd7\x97" }, { 17, "\xd7\x99\xd7\x96" }, { 16, "\xd7\x98\xd7\x96" }, { 15, "\xd7\x98\xd7\x95" },
    { 10, "\xd7\x99" }, { 9, "\xd7\x98" }, { 8, "\xd7\x97" }, { 7, "\xd7\x96" }, { 6, "\xd7\x95" }, { 5, "\xd7\x94" }, { 4, "\xd7\x93" }, { 3, "\xd7\x92" }, { 2, "\xd7\x91" }, { 1, "\xd7\x90" },
};

constexpr u32 kLowerLatin[] = { 'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm', 'n', 'o', 'p', 'q', 'r', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z' };
constexpr u32 kUpperLatin[] = { 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', 'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z' };
constexpr u32 kLowerGreek[] = { 0x3b1, 0x3b2, 0x3b3, 0x3b4, 0x3b5, 0x3b6, 0x3b7, 0x3b8, 0x3b9, 0x3ba, 0x3bb, 0x3bc, 0x3bd, 0x3be, 0x3bf, 0x3c0, 0x3c1, 0x3c3, 0x3c4, 0x3c5, 0x3c6, 0x3c7, 0x3c8, 0x3c9 };
constexpr u32 kHiragana[] = { 0x3042, 0x3044, 0x3046, 0x3048, 0x304a, 0x304b, 0x304d, 0x304f, 0x3051, 0x3053, 0x3055, 0x3057, 0x3059, 0x305b, 0x305d, 0x305f, 0x3061, 0x3064, 0x3066, 0x3068, 0x306a, 0x306b, 0x306c, 0x306d, 0x306e, 0x306f, 0x3072, 0x3075, 0x3078, 0x307b, 0x307e, 0x307f, 0x3080, 0x3081, 0x3082, 0x3084, 0x3086, 0x3088, 0x3089, 0x308a, 0x308b, 0x308c, 0x308d, 0x308f, 0x3090, 0x3091, 0x3092, 0x3093 };
constexpr u32 kKatakana[] = { 0x30a2, 0x30a4, 0x30a6, 0x30a8, 0x30aa, 0x30ab, 0x30ad, 0x30af, 0x30b1, 0x30b3, 0x30b5, 0x30b7, 0x30b9, 0x30bb, 0x30bd, 0x30bf, 0x30c1, 0x30c4, 0x30c6, 0x30c8, 0x30ca, 0x30cb, 0x30cc, 0x30cd, 0x30ce, 0x30cf, 0x30d2, 0x30d5, 0x30d8, 0x30db, 0x30de, 0x30df, 0x30e0, 0x30e1, 0x30e2, 0x30e4, 0x30e6, 0x30e8, 0x30e9, 0x30ea, 0x30eb, 0x30ec, 0x30ed, 0x30ef, 0x30f0, 0x30f1, 0x30f2, 0x30f3 };
constexpr u32 kHiraganaIroha[] = { 0x3044, 0x308d, 0x306f, 0x306b, 0x307b, 0x3078, 0x3068, 0x3061, 0x308a, 0x306c, 0x308b, 0x3092, 0x308f, 0x304b, 0x3088, 0x305f, 0x308c, 0x305d, 0x3064, 0x306d, 0x306a, 0x3089, 0x3080, 0x3046, 0x3090, 0x306e, 0x304a, 0x304f, 0x3084, 0x307e, 0x3051, 0x3075, 0x3053, 0x3048, 0x3066, 0x3042, 0x3055, 0x304d, 0x3086, 0x3081, 0x307f, 0x3057, 0x3091, 0x3072, 0x3082, 0x305b, 0x3059 };
constexpr u32 kKatakanaIroha[] = { 0x30a4, 0x30ed, 0x30cf, 0x30cb, 0x30db, 0x30d8, 0x30c8, 0x30c1, 0x30ea, 0x30cc, 0x30eb, 0x30f2, 0x30ef, 0x30ab, 0x30e8, 0x30bf, 0x30ec, 0x30bd, 0x30c4, 0x30cd, 0x30ca, 0x30e9, 0x30e0, 0x30a6, 0x30f0, 0x30ce, 0x30aa, 0x30af, 0x30e4, 0x30de, 0x30b1, 0x30d5, 0x30b3, 0x30a8, 0x30c6, 0x30a2, 0x30b5, 0x30ad, 0x30e6, 0x30e1, 0x30df, 0x30b7, 0x30f1, 0x30d2, 0x30e2, 0x30bb, 0x30b9 };
constexpr u32 kCyrillicLower[] = { 0x430, 0x431, 0x432, 0x433, 0x434, 0x435, 0x436, 0x437, 0x438, 0x43a, 0x43b, 0x43c, 0x43d, 0x43e, 0x43f, 0x440, 0x441, 0x442, 0x443, 0x444, 0x445, 0x446, 0x447, 0x448, 0x449, 0x44d, 0x44e, 0x44f };
constexpr u32 kCyrillicUpper[] = { 0x410, 0x411, 0x412, 0x413, 0x414, 0x415, 0x416, 0x417, 0x418, 0x41a, 0x41b, 0x41c, 0x41d, 0x41e, 0x41f, 0x420, 0x421, 0x422, 0x423, 0x424, 0x425, 0x426, 0x427, 0x428, 0x429, 0x42d, 0x42e, 0x42f };
constexpr u32 kLowerRussian[] = { 0x430, 0x431, 0x432, 0x433, 0x434, 0x435, 0x436, 0x437, 0x438, 0x43a, 0x43b, 0x43c, 0x43d, 0x43e, 0x43f, 0x440, 0x441, 0x442, 0x443, 0x444, 0x445, 0x446, 0x447, 0x448, 0x449, 0x44d, 0x44e, 0x44f };
constexpr u32 kUpperRussian[] = { 0x410, 0x411, 0x412, 0x413, 0x414, 0x415, 0x416, 0x417, 0x418, 0x41a, 0x41b, 0x41c, 0x41d, 0x41e, 0x41f, 0x420, 0x421, 0x422, 0x423, 0x424, 0x425, 0x426, 0x427, 0x428, 0x429, 0x42d, 0x42e, 0x42f };
constexpr u32 kLowerUkrainian[] = { 0x430, 0x431, 0x432, 0x433, 0x434, 0x435, 0x454, 0x436, 0x437, 0x438, 0x456, 0x43a, 0x43b, 0x43c, 0x43d, 0x43e, 0x43f, 0x440, 0x441, 0x442, 0x443, 0x444, 0x445, 0x446, 0x447, 0x448, 0x44e, 0x44f };
constexpr u32 kUpperUkrainian[] = { 0x410, 0x411, 0x412, 0x413, 0x414, 0x415, 0x404, 0x416, 0x417, 0x418, 0x406, 0x41a, 0x41b, 0x41c, 0x41d, 0x41e, 0x41f, 0x420, 0x421, 0x422, 0x423, 0x424, 0x425, 0x426, 0x427, 0x428, 0x42e, 0x42f };
constexpr u32 kCjkDigits[] = { 0x3007, 0x4e00, 0x4e8c, 0x4e09, 0x56db, 0x4e94, 0x516d, 0x4e03, 0x516b, 0x4e5d };

template <usize N> bool alphabeticTable(Writer& writer, i32 value, const u32 (&symbols)[N])
{
    return alphabetic(writer, value, symbols, static_cast<u32>(N));
}

template <usize N> bool additiveTable(Writer& writer, i32 value, const Additive (&symbols)[N], i32 maximum)
{
    return additive(writer, value, symbols, static_cast<u32>(N), maximum);
}

void cjkIdeographic(Writer& writer, i32 value)
{
    if (value < 0) {
        writer.appendCode(0x8ca0);
        value = -value;
    }
    if (value == 0) {
        writer.appendCode(kCjkDigits[0]);
        return;
    }
    if (value >= 10000) {
        numericSymbols(writer, value, kCjkDigits);
        return;
    }
    static constexpr u32 kUnits[4] = { 0, 0x5341, 0x767e, 0x5343 };
    u32 digits[4] = { static_cast<u32>(value / 1000), static_cast<u32>(value / 100 % 10), static_cast<u32>(value / 10 % 10), static_cast<u32>(value % 10) };
    bool pendingZero = false;
    bool started = false;
    for (u32 index = 0; index < 4; ++index) {
        u32 digit = digits[index];
        u32 unit = kUnits[3 - index];
        if (!digit) {
            if (started)
                pendingZero = true;
            continue;
        }
        if (pendingZero)
            writer.appendCode(kCjkDigits[0]);
        pendingZero = false;
        if (!(digit == 1 && unit == 0x5341 && !started))
            writer.appendCode(kCjkDigits[digit]);
        if (unit)
            writer.appendCode(unit);
        started = true;
    }
}

}

bool isSymbolicCounterStyle(Keyword style)
{
    return style == Keyword::Disc || style == Keyword::Circle || style == Keyword::Square || style == Keyword::DisclosureOpen || style == Keyword::DisclosureClosed;
}

usize formatCounter(i32 value, Keyword style, char* output, usize capacity)
{
    Writer writer { output, capacity, 0 };
    if (capacity)
        output[0] = 0;
    bool done = true;
    switch (style) {
    case Keyword::None:
        break;
    case Keyword::Disc:
        writer.appendCode(0x2022);
        break;
    case Keyword::Circle:
        writer.appendCode(0x25e6);
        break;
    case Keyword::Square:
        writer.appendCode(0x25aa);
        break;
    case Keyword::DisclosureOpen:
        writer.appendCode(0x25be);
        break;
    case Keyword::DisclosureClosed:
        writer.appendCode(0x25b8);
        break;
    case Keyword::DecimalLeadingZero:
        decimal(writer, value, 2);
        break;
    case Keyword::LowerRoman:
        done = additiveTable(writer, value, kLowerRoman, 3999);
        break;
    case Keyword::UpperRoman:
        done = additiveTable(writer, value, kUpperRoman, 3999);
        break;
    case Keyword::LowerAlpha:
    case Keyword::LowerLatin:
        done = alphabeticTable(writer, value, kLowerLatin);
        break;
    case Keyword::UpperAlpha:
    case Keyword::UpperLatin:
        done = alphabeticTable(writer, value, kUpperLatin);
        break;
    case Keyword::LowerGreek:
        done = alphabeticTable(writer, value, kLowerGreek);
        break;
    case Keyword::Armenian:
    case Keyword::UpperArmenian:
        done = additiveTable(writer, value, kUpperArmenian, 9999);
        break;
    case Keyword::LowerArmenian:
        done = additiveTable(writer, value, kLowerArmenian, 9999);
        break;
    case Keyword::Georgian:
        done = additiveTable(writer, value, kGeorgian, 19999);
        break;
    case Keyword::Hebrew:
        done = additiveTable(writer, value, kHebrew, 10999);
        break;
    case Keyword::CjkDecimal:
        if (value < 0)
            done = false;
        else
            numericSymbols(writer, value, kCjkDigits);
        break;
    case Keyword::CjkIdeographic:
        cjkIdeographic(writer, value);
        break;
    case Keyword::Hiragana:
        done = alphabeticTable(writer, value, kHiragana);
        break;
    case Keyword::Katakana:
        done = alphabeticTable(writer, value, kKatakana);
        break;
    case Keyword::HiraganaIroha:
        done = alphabeticTable(writer, value, kHiraganaIroha);
        break;
    case Keyword::KatakanaIroha:
        done = alphabeticTable(writer, value, kKatakanaIroha);
        break;
    case Keyword::CyrillicLower:
        done = alphabeticTable(writer, value, kCyrillicLower);
        break;
    case Keyword::CyrillicUpper:
        done = alphabeticTable(writer, value, kCyrillicUpper);
        break;
    case Keyword::LowerRussian:
        done = alphabeticTable(writer, value, kLowerRussian);
        break;
    case Keyword::UpperRussian:
        done = alphabeticTable(writer, value, kUpperRussian);
        break;
    case Keyword::LowerUkrainian:
        done = alphabeticTable(writer, value, kLowerUkrainian);
        break;
    case Keyword::UpperUkrainian:
        done = alphabeticTable(writer, value, kUpperUkrainian);
        break;
    default:
        decimal(writer, value, 1);
        break;
    }
    if (!done) {
        writer.length = 0;
        if (capacity)
            output[0] = 0;
        decimal(writer, value, 1);
    }
    return writer.length;
}

usize counterSuffix(Keyword style, char* output, usize capacity)
{
    Writer writer { output, capacity, 0 };
    if (capacity)
        output[0] = 0;
    switch (style) {
    case Keyword::None:
        break;
    case Keyword::Disc:
    case Keyword::Circle:
    case Keyword::Square:
    case Keyword::DisclosureOpen:
    case Keyword::DisclosureClosed:
        writer.append(" ");
        break;
    case Keyword::CjkDecimal:
    case Keyword::CjkIdeographic:
    case Keyword::Hiragana:
    case Keyword::Katakana:
    case Keyword::HiraganaIroha:
    case Keyword::KatakanaIroha:
        writer.appendCode(0x3001);
        break;
    default:
        writer.append(". ");
        break;
    }
    return writer.length;
}

}
