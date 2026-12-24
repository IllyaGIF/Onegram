#pragma once

#include "base/arena.h"
#include "text/unicode_data.h"

namespace mh::text {

enum class BidiDirection : u8 {
    Ltr,
    Rtl,
    Auto,
};

inline constexpr u8 kBidiMaxDepth = 125;

MH_ALWAYS_INLINE bool isBidiRemovedClass(BidiClass value)
{
    return value == BidiClass::BN || value == BidiClass::LRE || value == BidiClass::RLE || value == BidiClass::LRO || value == BidiClass::RLO || value == BidiClass::PDF;
}

u8 resolveBidiClasses(const BidiClass* classes, const u32* codes, usize count, BidiDirection direction, Arena& scratch, u8* levels);
u8 resolveBidiLevels(const u16* text, usize length, BidiDirection direction, Arena& scratch, u8* levels);
void applyBidiLineRules(const BidiClass* classes, usize start, usize end, u8 paragraphLevel, u8* levels);
void applyBidiLineRules(const u16* text, usize start, usize end, u8 paragraphLevel, u8* levels);
void reorderBidiLine(const u8* levels, usize count, u32* visualToLogical);
bool hasRightToLeft(const u16* text, usize length);

}
