#pragma once

#include "css/value_parser.h"

namespace mh::css {

enum class MediaType : u8 {
    All,
    Screen,
    Print,
    Unknown,
};

enum class ColorScheme : u8 {
    Light,
    Dark,
};

struct MediaEnvironment {
    float viewportWidth { 320 };
    float viewportHeight { 480 };
    float largeViewportHeight { 480 };
    float dynamicViewportHeight { 480 };
    float deviceWidth { 320 };
    float deviceHeight { 480 };
    float devicePixelRatio { 1 };
    float fontSize { 16 };
    ColorScheme colorScheme { ColorScheme::Light };
    u8 hover { 0 };
    u8 anyHover { 0 };
    u8 pointer { 1 };
    u8 anyPointer { 1 };
    u8 colorBits { 8 };
    u8 contrast { 0 };
    bool reducedMotion { false };
    bool reducedTransparency { false };
    bool reducedData { false };
    bool forcedColors { false };
    bool invertedColors { false };
    bool print { false };
    bool scripting { true };
    bool standalone { false };
    bool fullscreen { false };

    bool operator==(const MediaEnvironment&) const = default;
};

enum class ConditionKind : u8 {
    And,
    Or,
    Not,
    Feature,
    Supports,
    False,
};

enum class FeatureComparison : u8 {
    None,
    Equal,
    Less,
    LessEqual,
    Greater,
    GreaterEqual,
};

struct FeatureTest {
    Value first;
    Value second;
    u16 feature;
    FeatureComparison firstOp;
    FeatureComparison secondOp;
    bool boolean;
};

struct Condition {
    const Condition* const* children;
    const FeatureTest* test;
    const void* payload;
    u16 childCount;
    ConditionKind kind;
    bool result;
};

struct MediaQuery {
    const Condition* condition;
    MediaType type;
    bool negated;
    bool valid;
};

struct MediaQueryList {
    const MediaQuery* queries;
    u32 count;
};

enum QueryAxis : u8 {
    kQueryWidth = 1,
    kQueryHeight = 2,
    kQueryInline = 4,
    kQueryBlock = 8,
    kQueryStyle = 16,
    kQueryUnknown = 32,
};

struct ContainerDimensions {
    float width;
    float height;
    float fontSize;
    float rootFontSize;
    bool vertical;
    bool operator==(const ContainerDimensions&) const = default;
};

u8 requiredQueryAxes(const Condition* condition);
bool evaluateContainerSize(const Condition* condition, const MediaEnvironment& environment, const ContainerDimensions& sizes);

enum class ConditionDomain : u8 {
    Media,
    Container,
};

const MediaQueryList* parseMediaQueryList(const TokenList& tokens, StringView source, TokenRange range, Arena& arena);
bool evaluateMediaQueryList(const MediaQueryList* list, const MediaEnvironment& environment);
const Condition* parseCondition(ValueStream& stream, ConditionDomain domain, bool allowOr);
bool evaluateCondition(const Condition* condition, const MediaEnvironment& environment);
bool mediaQueryUsesViewport(const MediaQueryList* list);
float resolveImageSizes(StringView sizes, const MediaEnvironment& environment, float automaticWidth);

}
