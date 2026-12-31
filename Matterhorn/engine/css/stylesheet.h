#pragma once

#include "css/custom_syntax.h"
#include "base/atom.h"
#include "css/media_query.h"
#include "css/property_parser.h"
#include "css/selector.h"

namespace mh::css {

enum class CascadeOrigin : u8 {
    UserAgent,
    User,
    Author,
};

constexpr bool isFlowProperty(PropertyId property)
{
    return property == PropertyId::WritingMode || property == PropertyId::Direction || property == PropertyId::TextOrientation
        || property == PropertyId::All;
}

struct DeclarationBlock {
    const Declaration* items { nullptr };
    u32 count { 0 };
    bool hasImportant { false };
    bool hasPending { false };
    bool hasContent { false };
    bool hasCustom { false };
    bool hasFlow { false };
    bool onlyPixelLengths { false };
    const StringView* baseUrl { nullptr };
};

enum class RuleConditionType : u8 {
    Media,
    Container,
    StartingStyle,
    Scope,
};

struct RuleCondition {
    const RuleCondition* parent;
    const MediaQueryList* media;
    const Condition* container;
    const SelectorList* scopeStart;
    const SelectorList* scopeEnd;
    Atom containerName;
    RuleConditionType type;
};

struct StyleRule {
    const SelectorList* selectors;
    DeclarationBlock block;
    const RuleCondition* condition;
    u16 layer;
};

struct Keyframe {
    const float* offsets;
    DeclarationBlock block;
    u32 offsetCount;
    Keyword composition { Keyword::Auto };
};

struct KeyframesRule {
    Atom name;
    const Keyframe* frames;
    const RuleCondition* condition;
    u32 frameCount;
    u16 layer;
};

enum class FontSourceKind : u8 {
    Url,
    Local,
};

enum FontFormatFlag : u8 {
    kFontFormatWoff = 1,
    kFontFormatWoff2 = 2,
    kFontFormatTrueType = 4,
    kFontFormatOpenType = 8,
    kFontFormatCollection = 16,
    kFontFormatUnsupported = 128,
};

struct FontSource {
    StringView location;
    FontSourceKind kind;
    u8 formats;
};

struct UnicodeRange {
    u32 first;
    u32 last;
};

struct FontFaceRule {
    StringView family;
    const FontSource* sources;
    const UnicodeRange* ranges;
    const Declaration* descriptors;
    const RuleCondition* condition;
    u32 sourceCount;
    u32 rangeCount;
    u32 descriptorCount;
    float weightMinimum;
    float weightMaximum;
    float stretchMinimum;
    float stretchMaximum;
    float obliqueMinimum;
    float obliqueMaximum;
    u8 style;
    u8 display;
    u16 layer;
};

struct PropertyRule {
    Atom name;
    CustomSyntax syntax;
    StringView initial;
    bool inherits;
    bool hasInitial;
};

struct ImportRule {
    StringView url;
    const MediaQueryList* media;
    u16 layer;
    bool supported;
};

struct NamedDescriptor {
    StringView name;
    StringView value;
};

struct AtRuleRecord {
    StringView name;
    StringView prelude;
    const NamedDescriptor* descriptors;
    DeclarationBlock block;
    const RuleCondition* condition;
    u32 descriptorCount;
    u16 layer;
};

struct StyleSheetParseOptions {
    AtomTable& atoms;
    CascadeOrigin origin { CascadeOrigin::Author };
    bool quirks { false };
    StringView baseUrl {};
};

class StyleSheet {
public:
    explicit StyleSheet(CascadeOrigin origin, usize chunkSize = 16 * 1024);

    StyleSheet(const StyleSheet&) = delete;
    StyleSheet& operator=(const StyleSheet&) = delete;

    Arena& arena() { return m_arena; }
    CascadeOrigin origin() const { return m_origin; }

    Vector<StyleRule, Pool::Style> styleRules;
    Vector<KeyframesRule, Pool::Style> keyframes;
    Vector<FontFaceRule, Pool::Style> fontFaces;
    Vector<PropertyRule, Pool::Style> properties;
    Vector<ImportRule, Pool::Style> imports;
    Vector<Atom, Pool::Style> layerNames;
    Vector<Atom, Pool::Style> namespacePrefixes;
    Vector<AtRuleRecord, Pool::Style> counterStyles;
    Vector<AtRuleRecord, Pool::Style> pages;
    Vector<AtRuleRecord, Pool::Style> positionTries;
    Vector<AtRuleRecord, Pool::Style> fontFeatureValues;
    Vector<AtRuleRecord, Pool::Style> fontPaletteValues;
    Vector<AtRuleRecord, Pool::Style> viewTransitions;

private:
    Arena m_arena;
    CascadeOrigin m_origin;
};

StyleSheet* parseStyleSheet(StringView text, const StyleSheetParseOptions& options);
bool parseKeyframeOffsets(ValueStream&, Vector<float, Pool::Style>&);
bool parseDeclarationList(StringView text, const StyleSheetParseOptions& options, Arena& arena, DeclarationBlock& block);
void destroyStyleSheet(StyleSheet* sheet);
bool parseFontFaceDescriptor(StringView name, StringView value, const StyleSheetParseOptions& options, Arena& arena, FontFaceRule& rule,
    Vector<FontSource, Pool::Style>& sources, Vector<UnicodeRange, Pool::Style>& ranges);
bool evaluateSupportsCondition(StringView text, const StyleSheetParseOptions& options);

}
