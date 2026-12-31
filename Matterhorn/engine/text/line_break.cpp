#include "text/line_break.h"

#include "text/segmentation.h"
#include "text/utf16.h"

#include <string.h>

namespace mh::text {

namespace {

using LB = LineBreakClass;

constexpr u64 bit(LB value)
{
    return 1ull << static_cast<u32>(value);
}

template <typename... Rest> constexpr u64 bit(LB value, Rest... rest)
{
    return bit(value) | bit(rest...);
}

MH_ALWAYS_INLINE bool in(LB value, u64 mask)
{
    return (mask >> static_cast<u32>(value)) & 1;
}

static_assert(static_cast<u32>(LB::Count) <= 64);

constexpr u8 kEastAsian = 1;
constexpr u8 kInitialQuote = 2;
constexpr u8 kFinalQuote = 4;
constexpr u8 kDottedCircle = 8;
constexpr u8 kUnassignedPictographic = 16;
constexpr u8 kJoinerEnd = 32;

constexpr u64 kHardBreaks = bit(LB::BK, LB::CR, LB::LF, LB::NL);
constexpr u64 kNoAttach = bit(LB::BK, LB::CR, LB::LF, LB::NL, LB::SP, LB::ZW);
constexpr u64 kLetters = bit(LB::AL, LB::HL);
constexpr u64 kHangul = bit(LB::JL, LB::JV, LB::JT, LB::H2, LB::H3);
constexpr u64 kKeepAllUnits = bit(LB::AL, LB::HL, LB::NU, LB::ID, LB::JL, LB::JV, LB::JT, LB::H2, LB::H3);
constexpr u64 kQuoteFollowers = bit(LB::SP, LB::GL, LB::WJ, LB::CL, LB::QU, LB::CP, LB::EX, LB::IS, LB::SY, LB::BK, LB::CR, LB::LF, LB::NL, LB::ZW);
constexpr u64 kQuoteLeaders = bit(LB::BK, LB::CR, LB::LF, LB::NL, LB::OP, LB::QU, LB::GL, LB::SP, LB::ZW);
constexpr u64 kHyphenLeaders = bit(LB::BK, LB::CR, LB::LF, LB::NL, LB::SP, LB::ZW, LB::CB, LB::GL);

struct Unit {
    u32 offset;
    LB lineClass;
    u8 flags;
};

enum class NumberState : u8 {
    None,
    InNumber,
    AfterClose,
};

bool isLooseStarter(u32 code)
{
    return code == 0x3005 || code == 0x303b || code == 0x309d || code == 0x309e || code == 0x30fd || code == 0x30fe;
}

LB resolveClass(u32 code, u32 properties, const LineBreakOptions& options)
{
    LB value = static_cast<LB>(properties & 63);
    switch (value) {
    case LB::AI:
    case LB::SG:
    case LB::XX:
        value = LB::AL;
        break;
    case LB::SA: {
        GeneralCategory category = static_cast<GeneralCategory>((properties >> 18) & 31);
        value = category == GeneralCategory::Mn || category == GeneralCategory::Mc ? LB::CM : LB::AL;
        break;
    }
    case LB::CJ:
        value = options.strictness == LineBreakStrictness::Auto || options.strictness == LineBreakStrictness::Strict ? LB::NS : LB::ID;
        break;
    case LB::NS:
        if (options.strictness == LineBreakStrictness::Loose && isLooseStarter(code))
            value = LB::ID;
        break;
    default:
        break;
    }
    return value;
}

u8 unitFlags(u32 code, u32 properties)
{
    u8 flags = 0;
    EastAsianWidth width = static_cast<EastAsianWidth>((properties >> 15) & 7);
    if (width == EastAsianWidth::F || width == EastAsianWidth::W || width == EastAsianWidth::H)
        flags |= kEastAsian;
    GeneralCategory category = static_cast<GeneralCategory>((properties >> 18) & 31);
    if (category == GeneralCategory::Pi)
        flags |= kInitialQuote;
    else if (category == GeneralCategory::Pf)
        flags |= kFinalQuote;
    if (code == 0x25cc)
        flags |= kDottedCircle;
    if (((properties >> 23) & 1) && category == GeneralCategory::Cn)
        flags |= kUnassignedPictographic;
    return flags;
}

usize buildUnits(const u16* text, usize length, const LineBreakOptions& options, Unit* units)
{
    usize count = 0;
    usize position = 0;
    while (position < length) {
        usize at = position;
        if (const u16 unit = text[at]; (unit | 0x20) - 'a' < 26u || unit == ' ') {
            const LB letter = options.wordBreak == WordBreakMode::BreakAll ? LB::ID : LB::AL;
            units[count++] = { static_cast<u32>(at), unit == ' ' ? LB::SP : letter, 0 };
            ++position;
            continue;
        }
        u32 code = codePointAt(text, length, at, position);
        u32 properties = unicodeProperties(code);
        LB value = resolveClass(code, properties, options);
        if (value == LB::CM || value == LB::ZWJ) {
            if (count && !in(units[count - 1].lineClass, kNoAttach)) {
                Unit& base = units[count - 1];
                base.flags = static_cast<u8>((base.flags & ~kJoinerEnd) | (value == LB::ZWJ ? kJoinerEnd : 0));
                continue;
            }
            Unit& unit = units[count++];
            unit.offset = static_cast<u32>(at);
            unit.lineClass = LB::AL;
            unit.flags = static_cast<u8>(unitFlags(code, properties) | (value == LB::ZWJ ? kJoinerEnd : 0));
            continue;
        }
        if (options.wordBreak == WordBreakMode::BreakAll && in(value, bit(LB::AL, LB::HL, LB::NU)))
            value = LB::ID;
        Unit& unit = units[count++];
        unit.offset = static_cast<u32>(at);
        unit.lineClass = value;
        unit.flags = unitFlags(code, properties);
    }
    return count;
}

MH_ALWAYS_INLINE bool isAksaraBase(const Unit& unit)
{
    return unit.lineClass == LB::AK || unit.lineClass == LB::AS || (unit.flags & kDottedCircle);
}

MH_ALWAYS_INLINE bool isAksaraLead(const Unit& unit)
{
    return unit.lineClass == LB::AK || (unit.flags & kDottedCircle);
}

struct Context {
    const Unit* units;
    usize count;
    bool looseInseparables;
    usize base;
    NumberState number;
    bool regionalOdd;
};

u8 decide(const Context& context, usize index)
{
    const Unit* units = context.units;
    const Unit& previousUnit = units[index - 1];
    const Unit& currentUnit = units[index];
    LB previous = previousUnit.lineClass;
    LB current = currentUnit.lineClass;
    bool hasNext = index + 1 < context.count;
    LB next = hasNext ? units[index + 1].lineClass : LB::Count;
    LB base = units[context.base].lineClass;

    if (previous == LB::BK)
        return kLineBreakMandatory;
    if (previous == LB::CR)
        return current == LB::LF ? kLineBreakNone : kLineBreakMandatory;
    if (previous == LB::LF || previous == LB::NL)
        return kLineBreakMandatory;
    if (in(current, kHardBreaks) || current == LB::SP || current == LB::ZW)
        return kLineBreakNone;
    if (base == LB::ZW)
        return kLineBreakAllowed;
    if (previousUnit.flags & kJoinerEnd)
        return kLineBreakNone;
    if (current == LB::WJ || previous == LB::WJ || previous == LB::GL)
        return kLineBreakNone;
    if (current == LB::GL && previous != LB::SP && previous != LB::HY && previous != LB::HH)
        return kLineBreakNone;
    if (in(current, bit(LB::EX, LB::CL, LB::CP, LB::SY)))
        return kLineBreakNone;
    if (base == LB::OP)
        return kLineBreakNone;
    if (base == LB::QU && (units[context.base].flags & kInitialQuote) && (context.base == 0 || in(units[context.base - 1].lineClass, kQuoteLeaders)))
        return kLineBreakNone;
    if (current == LB::QU && (currentUnit.flags & kFinalQuote) && (!hasNext || in(next, kQuoteFollowers)))
        return kLineBreakNone;
    if (current == LB::IS) {
        if (previous == LB::SP && next == LB::NU)
            return kLineBreakAllowed;
        return kLineBreakNone;
    }
    if ((base == LB::CL || base == LB::CP) && current == LB::NS)
        return kLineBreakNone;
    if (base == LB::B2 && current == LB::B2)
        return kLineBreakNone;
    if (previous == LB::SP)
        return kLineBreakAllowed;
    if (current == LB::QU) {
        if (!(currentUnit.flags & kInitialQuote) || !(previousUnit.flags & kEastAsian) || !hasNext || !(units[index + 1].flags & kEastAsian))
            return kLineBreakNone;
    }
    if (previous == LB::QU) {
        if (!(previousUnit.flags & kFinalQuote) || !(currentUnit.flags & kEastAsian) || index < 2 || !(units[index - 2].flags & kEastAsian))
            return kLineBreakNone;
    }
    if (current == LB::CB || previous == LB::CB)
        return kLineBreakAllowed;
    if ((previous == LB::HY || previous == LB::HH) && in(current, kLetters) && (index == 1 || in(units[index - 2].lineClass, kHyphenLeaders)))
        return kLineBreakNone;
    if (in(current, bit(LB::BA, LB::HH, LB::HY, LB::NS)) || previous == LB::BB)
        return kLineBreakNone;
    if ((previous == LB::HY || previous == LB::HH) && index >= 2 && units[index - 2].lineClass == LB::HL && current != LB::HL)
        return kLineBreakNone;
    if (previous == LB::SY && current == LB::HL)
        return kLineBreakNone;
    if (current == LB::IN && !(context.looseInseparables && previous == LB::IN))
        return kLineBreakNone;
    if ((in(previous, kLetters) && current == LB::NU) || (previous == LB::NU && in(current, kLetters)))
        return kLineBreakNone;
    if (previous == LB::PR && in(current, bit(LB::ID, LB::EB, LB::EM)))
        return kLineBreakNone;
    if (in(previous, bit(LB::ID, LB::EB, LB::EM)) && current == LB::PO)
        return kLineBreakNone;
    if ((in(previous, bit(LB::PR, LB::PO)) && in(current, kLetters)) || (in(previous, kLetters) && in(current, bit(LB::PR, LB::PO))))
        return kLineBreakNone;
    if ((current == LB::PO || current == LB::PR) && context.number != NumberState::None)
        return kLineBreakNone;
    if (previous == LB::PO || previous == LB::PR) {
        if (current == LB::NU)
            return kLineBreakNone;
        if (current == LB::OP && (next == LB::NU || (next == LB::IS && index + 2 < context.count && units[index + 2].lineClass == LB::NU)))
            return kLineBreakNone;
    }
    if ((previous == LB::HY || previous == LB::IS) && current == LB::NU)
        return kLineBreakNone;
    if (current == LB::NU && context.number == NumberState::InNumber)
        return kLineBreakNone;
    if (previous == LB::JL && in(current, bit(LB::JL, LB::JV, LB::H2, LB::H3)))
        return kLineBreakNone;
    if ((previous == LB::JV || previous == LB::H2) && (current == LB::JV || current == LB::JT))
        return kLineBreakNone;
    if ((previous == LB::JT || previous == LB::H3) && current == LB::JT)
        return kLineBreakNone;
    if ((in(previous, kHangul) && current == LB::PO) || (previous == LB::PR && in(current, kHangul)))
        return kLineBreakNone;
    if (in(previous, kLetters) && in(current, kLetters))
        return kLineBreakNone;
    if (previous == LB::AP && isAksaraBase(currentUnit))
        return kLineBreakNone;
    if (isAksaraBase(previousUnit) && (current == LB::VF || current == LB::VI))
        return kLineBreakNone;
    if (previous == LB::VI && index >= 2 && isAksaraBase(units[index - 2]) && isAksaraLead(currentUnit))
        return kLineBreakNone;
    if (isAksaraBase(previousUnit) && isAksaraBase(currentUnit) && next == LB::VF)
        return kLineBreakNone;
    if (previous == LB::IS && in(current, kLetters))
        return kLineBreakNone;
    if (in(previous, bit(LB::AL, LB::HL, LB::NU)) && current == LB::OP && !(currentUnit.flags & kEastAsian))
        return kLineBreakNone;
    if (previous == LB::CP && !(previousUnit.flags & kEastAsian) && in(current, bit(LB::AL, LB::HL, LB::NU)))
        return kLineBreakNone;
    if (previous == LB::RI && current == LB::RI && context.regionalOdd)
        return kLineBreakNone;
    if (current == LB::EM && (previous == LB::EB || (previousUnit.flags & kUnassignedPictographic)))
        return kLineBreakNone;
    return kLineBreakAllowed;
}

NumberState advanceNumber(NumberState state, LB value)
{
    if (value == LB::NU)
        return NumberState::InNumber;
    if (value == LB::SY || value == LB::IS)
        return state == NumberState::InNumber ? NumberState::InNumber : NumberState::None;
    if (value == LB::CL || value == LB::CP)
        return state == NumberState::InNumber ? NumberState::AfterClose : NumberState::None;
    return NumberState::None;
}

struct AsciiSet {
    u64 low;
    u64 high;

    bool contains(u16 unit) const { return ((unit < 64 ? low : high) >> (unit & 63)) & 1; }
};

constexpr AsciiSet kBreaksBeforeOpening { 0x6c005e6e00000000ull, 0x7000000030000000ull };
constexpr AsciiSet kOpening { 0x1000010000000000ull, 0x0800000008000000ull };
constexpr AsciiSet kAfterHyphen { 0x70002dec00000000ull, 0x5fffffffdfffffffull };
constexpr AsciiSet kAfterQuestion { 0x73ff2d7800000000ull, 0x5fffffffdfffffffull };

bool isPrintableAscii(u16 unit)
{
    return static_cast<u16>(unit - 0x21) < 0x5e;
}

bool isAsciiLetterOrDigit(u16 unit)
{
    return static_cast<u16>((unit | 0x20) - 'a') < 26 || static_cast<u16>(unit - '0') < 10;
}

bool breaksAsciiPair(const u16* text, usize index)
{
    const u16 left = text[index - 1], right = text[index];
    if (isAsciiLetterOrDigit(left))
        return false;
    if (left == '-') {
        if (static_cast<u16>(right - '0') < 10)
            return index > 1 && isAsciiLetterOrDigit(text[index - 2]);
        return kAfterHyphen.contains(right);
    }
    if (left == '?')
        return kAfterQuestion.contains(right);
    return kBreaksBeforeOpening.contains(left) && kOpening.contains(right);
}

}

void findLineBreaks(const u16* text, usize length, const LineBreakOptions& options, Arena& scratch, u8* breaks)
{
    memset(breaks, kLineBreakNone, length + 1);
    if (length == 0)
        return;
    Arena::Marker marker = scratch.mark();
    Unit* units = static_cast<Unit*>(scratch.allocate(sizeof(Unit) * length, alignof(Unit)));
    usize count = buildUnits(text, length, options, units);
    Context context { units, count, options.strictness == LineBreakStrictness::Loose, 0, advanceNumber(NumberState::None, units[0].lineClass), units[0].lineClass == LB::RI };
    for (usize index = 1; index < count; ++index) {
        LB previous = units[index - 1].lineClass;
        if (previous == LB::AL && units[index].lineClass == LB::AL && !units[index - 1].flags) {
            context.base = index - 1;
            context.number = NumberState::None;
            context.regionalOdd = false;
            continue;
        }
        if (previous == LB::AL && units[index].lineClass == LB::SP && !units[index - 1].flags) {
            context.base = index - 1;
            context.number = NumberState::None;
            context.regionalOdd = false;
            continue;
        }
        if (previous == LB::SP && units[index].lineClass == LB::AL && units[context.base].lineClass == LB::AL) {
            breaks[units[index].offset] = kLineBreakAllowed;
            context.number = NumberState::None;
            context.regionalOdd = false;
            continue;
        }
        if (previous != LB::SP)
            context.base = index - 1;
        u8 result = decide(context, index);
        if (result == kLineBreakAllowed && options.wordBreak == WordBreakMode::KeepAll && in(previous, kKeepAllUnits) && in(units[index].lineClass, kKeepAllUnits))
            result = kLineBreakNone;
        breaks[units[index].offset] = result;
        LB current = units[index].lineClass;
        context.number = advanceNumber(context.number, current);
        context.regionalOdd = current == LB::RI && !(previous == LB::RI && context.regionalOdd);
    }
    breaks[length] = kLineBreakMandatory;
    scratch.rewind(marker);

    if (options.wordBreak != WordBreakMode::BreakAll) {
        for (usize index = 1; index < length; ++index) {
            if (isPrintableAscii(text[index]) && isPrintableAscii(text[index - 1]))
                breaks[index] = breaksAsciiPair(text, index) ? kLineBreakAllowed : kLineBreakNone;
        }
    }

    if (options.strictness == LineBreakStrictness::Anywhere) {
        GraphemeBreaker breaker;
        usize position = 0;
        while (position < length) {
            usize at = position;
            u32 code = codePointAt(text, length, at, position);
            if (breaker.boundaryBefore(code) && at > 0 && breaks[at] != kLineBreakMandatory)
                breaks[at] = kLineBreakAllowed;
        }
    }
}

}
