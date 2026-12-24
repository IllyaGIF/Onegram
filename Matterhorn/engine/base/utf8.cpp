#include "base/utf8.h"

namespace mh {

usize asciiPrefixLength(const u8* data, usize length)
{
    usize index = 0;
    while (index < length && (reinterpret_cast<uptr>(data + index) & 3)) {
        if (data[index] & 0x80)
            return index;
        ++index;
    }
    while (index + 8 <= length) {
        u32 first;
        u32 second;
        memcpy(&first, data + index, 4);
        memcpy(&second, data + index + 4, 4);
        if ((first | second) & 0x80808080u)
            break;
        index += 8;
    }
    while (index + 4 <= length) {
        u32 word;
        memcpy(&word, data + index, 4);
        if (word & 0x80808080u)
            break;
        index += 4;
    }
    while (index < length && !(data[index] & 0x80))
        ++index;
    return index;
}

bool isValidUtf8(const u8* data, usize length)
{
    usize index = 0;
    while (index < length) {
        index += asciiPrefixLength(data + index, length - index);
        if (index >= length)
            return true;
        u8 lead = data[index];
        u8 lower = 0x80;
        u8 upper = 0xBF;
        usize continuation;
        if (lead >= 0xC2 && lead <= 0xDF) {
            continuation = 1;
        } else if (lead >= 0xE0 && lead <= 0xEF) {
            continuation = 2;
            if (lead == 0xE0)
                lower = 0xA0;
            else if (lead == 0xED)
                upper = 0x9F;
        } else if (lead >= 0xF0 && lead <= 0xF4) {
            continuation = 3;
            if (lead == 0xF0)
                lower = 0x90;
            else if (lead == 0xF4)
                upper = 0x8F;
        } else {
            return false;
        }
        if (continuation > length - index - 1)
            return false;
        u8 second = data[index + 1];
        if (second < lower || second > upper)
            return false;
        for (usize offset = 2; offset <= continuation; ++offset) {
            if ((data[index + offset] & 0xC0) != 0x80)
                return false;
        }
        index += continuation + 1;
    }
    return true;
}

usize encodeUtf8(u32 codePoint, u8* output)
{
    if (codePoint >= 0xD800 && codePoint <= 0xDFFF)
        codePoint = kReplacementCharacter;
    if (codePoint < 0x80) {
        output[0] = static_cast<u8>(codePoint);
        return 1;
    }
    if (codePoint < 0x800) {
        output[0] = static_cast<u8>(0xC0 | (codePoint >> 6));
        output[1] = static_cast<u8>(0x80 | (codePoint & 0x3F));
        return 2;
    }
    if (codePoint < 0x10000) {
        output[0] = static_cast<u8>(0xE0 | (codePoint >> 12));
        output[1] = static_cast<u8>(0x80 | ((codePoint >> 6) & 0x3F));
        output[2] = static_cast<u8>(0x80 | (codePoint & 0x3F));
        return 3;
    }
    if (codePoint > 0x10FFFF)
        return encodeUtf8(kReplacementCharacter, output);
    output[0] = static_cast<u8>(0xF0 | (codePoint >> 18));
    output[1] = static_cast<u8>(0x80 | ((codePoint >> 12) & 0x3F));
    output[2] = static_cast<u8>(0x80 | ((codePoint >> 6) & 0x3F));
    output[3] = static_cast<u8>(0x80 | (codePoint & 0x3F));
    return 4;
}

}
