#pragma once

#include "css/value_parser.h"

namespace mh::css {

enum class SyntaxType : u8 {
    Ident,
    Angle,
    Color,
    CustomIdent,
    Image,
    Integer,
    Length,
    LengthPercentage,
    Number,
    Percentage,
    Resolution,
    String,
    Time,
    TransformFunction,
    TransformList,
    Url,
};

enum class SyntaxMultiplier : u8 {
    Single,
    SpaceList,
    CommaList,
};

struct SyntaxComponent {
    SyntaxType type;
    SyntaxMultiplier multiplier;
    StringView ident;
};

struct CustomSyntax {
    const SyntaxComponent* components { nullptr };
    u32 count { 0 };

    bool universal() const { return count == 0; }
};

bool parseCustomSyntax(StringView text, Arena& arena, CustomSyntax& syntax);
bool matchesCustomSyntax(const CustomSyntax& syntax, StringView text, Arena& arena);
bool isIndependentValue(const CustomSyntax& syntax, StringView text, Arena& arena);

}
