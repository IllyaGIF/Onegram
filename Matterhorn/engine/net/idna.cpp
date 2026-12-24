#include "net/idna.h"

#include "base/utf8.h"
#include "net/idna_tables.h"
#include "text/unicode.h"

namespace mh::net {

namespace {

constexpr u32 kBase = 36;
constexpr u32 kTMin = 1;
constexpr u32 kTMax = 26;
constexpr u32 kSkew = 38;
constexpr u32 kDamp = 700;
constexpr u32 kInitialBias = 72;
constexpr u32 kInitialN = 128;
constexpr u32 kZeroWidthNonJoiner = 0x200C;
constexpr u32 kZeroWidthJoiner = 0x200D;
constexpr u8 kViramaClass = 9;

u32 adaptBias(u32 delta, u32 points, bool first)
{
    delta = first ? delta / kDamp : delta / 2;
    delta += delta / points;
    u32 k = 0;
    while (delta > ((kBase - kTMin) * kTMax) / 2) {
        delta /= kBase - kTMin;
        k += kBase;
    }
    return k + (kBase - kTMin + 1) * delta / (delta + kSkew);
}

u32 threshold(u32 k, u32 bias)
{
    if (k <= bias)
        return kTMin;
    if (k >= bias + kTMax)
        return kTMax;
    return k - bias;
}

char digitCharacter(u32 value)
{
    return static_cast<char>(value < 26 ? 'a' + value : '0' + (value - 26));
}

const IdnaRange& lookup(u32 codePoint)
{
    usize low = 0;
    usize high = kIdnaRangeCount;
    while (high - low > 1) {
        usize middle = low + (high - low) / 2;
        if (kIdnaRanges[middle].start <= codePoint)
            low = middle;
        else
            high = middle;
    }
    return kIdnaRanges[low];
}

IdnaStatus statusOf(u32 codePoint)
{
    return static_cast<IdnaStatus>(lookup(codePoint).status);
}

bool isAscii(const u32* points, usize count)
{
    for (usize index = 0; index < count; ++index) {
        if (points[index] >= 0x80)
            return false;
    }
    return true;
}

bool startsWithAcePrefix(const u32* points, usize count)
{
    return count >= 4 && points[0] == 'x' && points[1] == 'n' && points[2] == '-' && points[3] == '-';
}

bool joinersValid(const u32* label, usize count)
{
    for (usize index = 0; index < count; ++index) {
        u32 c = label[index];
        if (c != kZeroWidthNonJoiner && c != kZeroWidthJoiner)
            continue;
        if (index > 0 && text::combiningClass(label[index - 1]) == kViramaClass)
            continue;
        if (c == kZeroWidthJoiner)
            return false;
        isize before = static_cast<isize>(index) - 1;
        while (before >= 0 && text::joiningType(label[before]) == text::JoiningType::T)
            --before;
        if (before < 0)
            return false;
        text::JoiningType left = text::joiningType(label[before]);
        if (left != text::JoiningType::L && left != text::JoiningType::D)
            return false;
        usize after = index + 1;
        while (after < count && text::joiningType(label[after]) == text::JoiningType::T)
            ++after;
        if (after >= count)
            return false;
        text::JoiningType right = text::joiningType(label[after]);
        if (right != text::JoiningType::R && right != text::JoiningType::D)
            return false;
    }
    return true;
}

bool labelValid(const u32* label, usize count, bool fromPunycode)
{
    if (!count)
        return true;
    if (fromPunycode && !text::isNfc(label, count))
        return false;
    if (startsWithAcePrefix(label, count))
        return false;
    if (text::isMark(label[0]))
        return false;
    for (usize index = 0; index < count; ++index) {
        if (label[index] == '.')
            return false;
        IdnaStatus status = statusOf(label[index]);
        if (status != IdnaStatus::Valid && status != IdnaStatus::Deviation)
            return false;
    }
    return joinersValid(label, count);
}

bool isRightToLeftClass(text::BidiClass bidi)
{
    return bidi == text::BidiClass::R || bidi == text::BidiClass::AL || bidi == text::BidiClass::AN;
}

bool bidiLabelValid(const u32* label, usize count)
{
    using text::BidiClass;
    if (!count)
        return true;
    BidiClass first = text::bidiClass(label[0]);
    if (first != BidiClass::L && first != BidiClass::R && first != BidiClass::AL)
        return false;
    bool rightToLeft = first != BidiClass::L;
    bool hasEuropean = false;
    bool hasArabic = false;
    isize last = static_cast<isize>(count) - 1;
    while (last >= 0 && text::bidiClass(label[last]) == BidiClass::NSM)
        --last;
    if (last < 0)
        return false;
    for (usize index = 0; index < count; ++index) {
        BidiClass bidi = text::bidiClass(label[index]);
        if (rightToLeft) {
            switch (bidi) {
            case BidiClass::R:
            case BidiClass::AL:
            case BidiClass::ES:
            case BidiClass::CS:
            case BidiClass::ET:
            case BidiClass::ON:
            case BidiClass::BN:
            case BidiClass::NSM:
                break;
            case BidiClass::AN:
                hasArabic = true;
                break;
            case BidiClass::EN:
                hasEuropean = true;
                break;
            default:
                return false;
            }
        } else {
            switch (bidi) {
            case BidiClass::L:
            case BidiClass::EN:
            case BidiClass::ES:
            case BidiClass::CS:
            case BidiClass::ET:
            case BidiClass::ON:
            case BidiClass::BN:
            case BidiClass::NSM:
                break;
            default:
                return false;
            }
        }
    }
    BidiClass end = text::bidiClass(label[last]);
    if (rightToLeft)
        return (end == BidiClass::R || end == BidiClass::AL || end == BidiClass::EN || end == BidiClass::AN) && !(hasEuropean && hasArabic);
    return end == BidiClass::L || end == BidiClass::EN;
}

struct CodePointCollector {
    Vector<u32> points;
    bool invalid { false };
    void appendAscii(const char* data, usize length)
    {
        for (usize index = 0; index < length; ++index)
            points.push(static_cast<u8>(data[index]));
    }
    void appendCodePoint(u32 codePoint)
    {
        if (codePoint == kReplacementCharacter)
            invalid = true;
        points.push(codePoint);
    }
};

struct Label {
    u32 start;
    u32 length;
    u32 decodedStart;
    u32 decodedLength;
    bool ace;
};

}

bool punycodeEncode(const u32* points, usize count, Vector<char>& output)
{
    usize basicCount = 0;
    for (usize index = 0; index < count; ++index) {
        if (points[index] < 0x80) {
            output.push(static_cast<char>(points[index]));
            ++basicCount;
        }
    }
    usize handled = basicCount;
    if (basicCount)
        output.push('-');
    u32 n = kInitialN;
    u32 delta = 0;
    u32 bias = kInitialBias;
    while (handled < count) {
        u32 next = 0xffffffffu;
        for (usize index = 0; index < count; ++index) {
            if (points[index] >= n && points[index] < next)
                next = points[index];
        }
        u64 increment = static_cast<u64>(next - n) * (handled + 1);
        if (increment + delta > 0xffffffffu)
            return false;
        delta += static_cast<u32>(increment);
        n = next;
        for (usize index = 0; index < count; ++index) {
            if (points[index] < n && ++delta == 0)
                return false;
            if (points[index] != n)
                continue;
            u32 q = delta;
            for (u32 k = kBase;; k += kBase) {
                u32 t = threshold(k, bias);
                if (q < t)
                    break;
                output.push(digitCharacter(t + (q - t) % (kBase - t)));
                q = (q - t) / (kBase - t);
            }
            output.push(digitCharacter(q));
            bias = adaptBias(delta, static_cast<u32>(handled + 1), handled == basicCount);
            delta = 0;
            ++handled;
        }
        ++delta;
        ++n;
    }
    return true;
}

bool punycodeDecode(StringView input, Vector<u32>& output)
{
    output.clear();
    usize lastDash = StringView::kNotFound;
    for (usize index = 0; index < input.length(); ++index) {
        if (input[index] == '-')
            lastDash = index;
    }
    usize cursor = 0;
    if (lastDash != StringView::kNotFound) {
        for (usize index = 0; index < lastDash; ++index) {
            u8 c = static_cast<u8>(input[index]);
            if (c >= 0x80)
                return false;
            output.push(c);
        }
        cursor = lastDash + 1;
    }
    u32 n = kInitialN;
    u32 bias = kInitialBias;
    u64 i = 0;
    while (cursor < input.length()) {
        u64 oldI = i;
        u64 weight = 1;
        for (u32 k = kBase;; k += kBase) {
            if (cursor >= input.length())
                return false;
            char c = input[cursor++];
            u32 digit;
            if (c >= 'a' && c <= 'z')
                digit = static_cast<u32>(c - 'a');
            else if (c >= 'A' && c <= 'Z')
                digit = static_cast<u32>(c - 'A');
            else if (c >= '0' && c <= '9')
                digit = static_cast<u32>(c - '0') + 26;
            else
                return false;
            i += digit * weight;
            if (i > 0xffffffffu)
                return false;
            u32 t = threshold(k, bias);
            if (digit < t)
                break;
            weight *= kBase - t;
            if (weight > 0xffffffffu)
                return false;
        }
        u32 length = static_cast<u32>(output.size() + 1);
        bias = adaptBias(static_cast<u32>(i - oldI), length, oldI == 0);
        u64 grown = n + i / length;
        if (grown > 0x10ffff)
            return false;
        n = static_cast<u32>(grown);
        if (n >= 0xd800 && n <= 0xdfff)
            return false;
        i %= length;
        output.insert(static_cast<usize>(i), n);
        ++i;
    }
    return true;
}

bool domainToAscii(StringView domain, Vector<char>& output)
{
    output.clear();
    bool asciiOnly = true;
    for (char c : domain) {
        if (static_cast<u8>(c) >= 0x80) {
            asciiOnly = false;
            break;
        }
    }
    if (asciiOnly) {
        output.reserve(domain.length());
        for (char c : domain)
            output.push(asciiToLower(c));
        return !output.isEmpty();
    }

    Utf8Decoder decoder;
    CodePointCollector collector;
    decoder.decode(reinterpret_cast<const u8*>(domain.data()), domain.length(), collector);
    decoder.finish(collector);
    if (collector.invalid)
        return false;

    Vector<u32> mapped;
    mapped.reserve(collector.points.size());
    for (u32 codePoint : collector.points) {
        const IdnaRange& range = lookup(codePoint);
        switch (static_cast<IdnaStatus>(range.status)) {
        case IdnaStatus::Ignored:
            break;
        case IdnaStatus::Mapped:
            mapped.append(kIdnaMappingData + range.offset, range.length);
            break;
        case IdnaStatus::Valid:
        case IdnaStatus::Deviation:
        case IdnaStatus::Disallowed:
            mapped.push(codePoint);
            break;
        }
    }

    Vector<u32> normalized;
    text::normalizeNfc(mapped.data(), mapped.size(), normalized);

    Vector<Label> labels;
    Vector<u32> decoded;
    Vector<u32> scratch;
    usize start = 0;
    bool bidiDomain = false;
    while (start <= normalized.size()) {
        usize end = start;
        while (end < normalized.size() && normalized[end] != '.')
            ++end;
        const u32* label = normalized.data() + start;
        usize length = end - start;
        Label entry { static_cast<u32>(start), static_cast<u32>(length), 0, 0, false };
        if (startsWithAcePrefix(label, length)) {
            if (!isAscii(label, length))
                return false;
            Vector<char> ascii;
            for (usize index = 4; index < length; ++index)
                ascii.push(static_cast<char>(label[index]));
            if (!punycodeDecode(StringView(ascii.data(), ascii.size()), scratch))
                return false;
            if (scratch.isEmpty() || isAscii(scratch.data(), scratch.size()))
                return false;
            entry.ace = true;
            entry.decodedStart = static_cast<u32>(decoded.size());
            entry.decodedLength = static_cast<u32>(scratch.size());
            decoded.append(scratch.data(), scratch.size());
            if (!labelValid(scratch.data(), scratch.size(), true))
                return false;
        } else if (!labelValid(label, length, false)) {
            return false;
        }
        const u32* checked = entry.ace ? decoded.data() + entry.decodedStart : label;
        usize checkedLength = entry.ace ? entry.decodedLength : length;
        for (usize index = 0; index < checkedLength && !bidiDomain; ++index)
            bidiDomain = isRightToLeftClass(text::bidiClass(checked[index]));
        labels.push(entry);
        if (end >= normalized.size())
            break;
        start = end + 1;
    }

    if (bidiDomain) {
        for (const Label& entry : labels) {
            const u32* checked = entry.ace ? decoded.data() + entry.decodedStart : normalized.data() + entry.start;
            usize checkedLength = entry.ace ? entry.decodedLength : entry.length;
            if (!bidiLabelValid(checked, checkedLength))
                return false;
        }
    }

    for (usize index = 0; index < labels.size(); ++index) {
        if (index)
            output.push('.');
        const Label& entry = labels[index];
        const u32* label = normalized.data() + entry.start;
        if (entry.ace || isAscii(label, entry.length)) {
            for (usize offset = 0; offset < entry.length; ++offset)
                output.push(static_cast<char>(label[offset]));
            continue;
        }
        output.push('x');
        output.push('n');
        output.push('-');
        output.push('-');
        if (!punycodeEncode(label, entry.length, output))
            return false;
    }
    return !output.isEmpty();
}

}
