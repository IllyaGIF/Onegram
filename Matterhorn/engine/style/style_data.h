#pragma once

#include "css/property_data.h"
#include "style/style_types.h"

namespace mh::style {

enum class StyleGroup : u8 {
    Font,
    Text,
    SvgInherited,
    Box,
    Surround,
    Border,
    Background,
    Layout,
    Visual,
    Rare,
    Svg,
    Count,
    None,
};

inline constexpr u32 kStyleGroupCount = 11;
inline constexpr u32 kInheritedGroupCount = 3;

enum class StorageKind : u8 {
    Keyword,
    Length,
    LengthPair,
    Color,
    Number,
    Integer,
    Float,
    Tree,
};

struct StyleFontData {
    u32 refCount { 1 };
    u32 cachedHash { 0 };
    TreeRef fontFamily;
    float fontSize { 0 };
    TreeRef fontStyle;
    float fontWeight { 0 };
    float fontStretch { 0 };
    Keyword fontVariantCaps { Keyword::Invalid };
    TreeRef fontVariantNumeric;
    TreeRef fontVariantLigatures;
    TreeRef fontVariantEastAsian;
    TreeRef fontVariantAlternates;
    Keyword fontVariantPosition { Keyword::Invalid };
    Keyword fontVariantEmoji { Keyword::Invalid };
    TreeRef fontFeatureSettings;
    TreeRef fontVariationSettings;
    Keyword fontKerning { Keyword::Invalid };
    Keyword fontOpticalSizing { Keyword::Invalid };
    Keyword fontSynthesisWeight { Keyword::Invalid };
    Keyword fontSynthesisStyle { Keyword::Invalid };
    Keyword fontSynthesisSmallCaps { Keyword::Invalid };
    Keyword fontSynthesisPosition { Keyword::Invalid };
    TreeRef fontSizeAdjust;
    TreeRef fontPalette;
    TreeRef fontLanguageOverride;
    Keyword textRendering { Keyword::Invalid };
    Keyword webkitFontSmoothing { Keyword::Invalid };
    TreeRef mathDepth;
    Keyword mathStyle { Keyword::Invalid };

    bool equals(const StyleFontData& other) const;
    u32 computeHash() const;
    static void destroy(StyleFontData* data);
    static StyleFontData* create();
    static StyleFontData* clone(const StyleFontData& data);
};

struct StyleTextData {
    u32 refCount { 1 };
    u32 cachedHash { 0 };
    TreeRef scrollbarColor;
    Keyword visibility { Keyword::Invalid };
    StyleColor color;
    Length lineHeight;
    Length letterSpacing;
    Length wordSpacing;
    Keyword textAlign { Keyword::Invalid };
    Keyword textAlignLast { Keyword::Invalid };
    Keyword textJustify { Keyword::Invalid };
    TreeRef textIndent;
    TreeRef textTransform;
    Keyword whiteSpaceCollapse { Keyword::Invalid };
    Keyword textWrapMode { Keyword::Invalid };
    Keyword textWrapStyle { Keyword::Invalid };
    Keyword wordBreak { Keyword::Invalid };
    Keyword overflowWrap { Keyword::Invalid };
    Keyword lineBreak { Keyword::Invalid };
    Keyword hyphens { Keyword::Invalid };
    TreeRef hyphenateCharacter;
    TreeRef hyphenateLimitChars;
    Length tabSize;
    TreeRef textShadow;
    Keyword textDecorationSkipInk { Keyword::Invalid };
    Length textUnderlineOffset;
    TreeRef textUnderlinePosition;
    TreeRef textEmphasisStyle;
    StyleColor textEmphasisColor;
    TreeRef textEmphasisPosition;
    Keyword textOrientation { Keyword::Invalid };
    Keyword textCombineUpright { Keyword::Invalid };
    Keyword textSpacingTrim { Keyword::Invalid };
    Keyword textAutospace { Keyword::Invalid };
    TreeRef textBoxEdge;
    Keyword direction { Keyword::Invalid };
    Keyword writingMode { Keyword::Invalid };
    Keyword webkitTextSecurity { Keyword::Invalid };
    Keyword webkitUserModify { Keyword::Invalid };
    TreeRef listStyleType;
    Keyword listStylePosition { Keyword::Invalid };
    TreeRef listStyleImage;
    TreeRef quotes;
    TreeRef cursor;
    Keyword pointerEvents { Keyword::Invalid };
    StyleColor caretColor;
    StyleColor accentColor;
    TreeRef colorScheme;
    Keyword interpolateSize { Keyword::Invalid };
    Keyword forcedColorAdjust { Keyword::Invalid };
    Keyword printColorAdjust { Keyword::Invalid };
    Keyword imageRendering { Keyword::Invalid };
    Keyword imageOrientation { Keyword::Invalid };
    StyleColor webkitTapHighlightColor;
    StyleColor webkitTextFillColor;
    Length webkitTextStrokeWidth;
    StyleColor webkitTextStrokeColor;
    Length textSizeAdjust;
    Keyword borderCollapse { Keyword::Invalid };
    LengthPair borderSpacing;
    Keyword captionSide { Keyword::Invalid };
    Keyword emptyCells { Keyword::Invalid };
    i32 orphans { 0 };
    i32 widows { 0 };
    Keyword rubyPosition { Keyword::Invalid };
    Keyword rubyAlign { Keyword::Invalid };
    Keyword mathShift { Keyword::Invalid };
    Keyword dynamicRangeLimit { Keyword::Invalid };

    bool equals(const StyleTextData& other) const;
    u32 computeHash() const;
    static void destroy(StyleTextData* data);
    static StyleTextData* create();
    static StyleTextData* clone(const StyleTextData& data);
};

struct StyleSvgInheritedData {
    u32 refCount { 1 };
    u32 cachedHash { 0 };
    TreeRef fill;
    float fillOpacity { 0 };
    Keyword fillRule { Keyword::Invalid };
    TreeRef stroke;
    Length strokeWidth;
    float strokeOpacity { 0 };
    Keyword strokeLinecap { Keyword::Invalid };
    Keyword strokeLinejoin { Keyword::Invalid };
    float strokeMiterlimit { 0 };
    TreeRef strokeDasharray;
    Length strokeDashoffset;
    TreeRef markerStart;
    TreeRef markerMid;
    TreeRef markerEnd;
    TreeRef paintOrder;
    Keyword clipRule { Keyword::Invalid };
    Keyword colorInterpolation { Keyword::Invalid };
    Keyword colorInterpolationFilters { Keyword::Invalid };
    Keyword shapeRendering { Keyword::Invalid };
    Keyword textAnchor { Keyword::Invalid };
    Keyword dominantBaseline { Keyword::Invalid };

    bool equals(const StyleSvgInheritedData& other) const;
    u32 computeHash() const;
    static void destroy(StyleSvgInheritedData* data);
    static StyleSvgInheritedData* create();
    static StyleSvgInheritedData* clone(const StyleSvgInheritedData& data);
};

struct StyleBoxData {
    u32 refCount { 1 };
    u32 cachedHash { 0 };
    Keyword display { Keyword::Invalid };
    Keyword position { Keyword::Invalid };
    Keyword floating { Keyword::Invalid };
    Keyword clear { Keyword::Invalid };
    Keyword boxSizing { Keyword::Invalid };
    Length width;
    Length height;
    Length minWidth;
    Length minHeight;
    Length maxWidth;
    Length maxHeight;
    Keyword overflowX { Keyword::Invalid };
    Keyword overflowY { Keyword::Invalid };
    TreeRef overflowClipMargin;
    i32 zIndex { 0 };
    Length verticalAlign;
    TreeRef textDecorationLine;
    Keyword textDecorationStyle { Keyword::Invalid };
    StyleColor textDecorationColor;
    Length textDecorationThickness;
    TreeRef textOverflow;
    Keyword unicodeBidi { Keyword::Invalid };
    float zoom { 0 };
    Keyword tableLayout { Keyword::Invalid };
    Keyword boxDecorationBreak { Keyword::Invalid };
    Keyword objectFit { Keyword::Invalid };
    TreeRef objectPosition;
    TreeRef aspectRatio;
    TreeRef contain;
    Keyword contentVisibility { Keyword::Invalid };
    TreeRef containIntrinsicWidth;
    TreeRef containIntrinsicHeight;
    Keyword containerType { Keyword::Invalid };
    TreeRef containerName;

    bool equals(const StyleBoxData& other) const;
    u32 computeHash() const;
    static void destroy(StyleBoxData* data);
    static StyleBoxData* create();
    static StyleBoxData* clone(const StyleBoxData& data);
};

struct StyleSurroundData {
    u32 refCount { 1 };
    u32 cachedHash { 0 };
    Length top;
    Length right;
    Length bottom;
    Length left;
    Length marginTop;
    Length marginRight;
    Length marginBottom;
    Length marginLeft;
    Length paddingTop;
    Length paddingRight;
    Length paddingBottom;
    Length paddingLeft;

    bool equals(const StyleSurroundData& other) const;
    u32 computeHash() const;
    static void destroy(StyleSurroundData* data);
    static StyleSurroundData* create();
    static StyleSurroundData* clone(const StyleSurroundData& data);
};

struct StyleBorderData {
    u32 refCount { 1 };
    u32 cachedHash { 0 };
    Length borderTopWidth;
    Length borderRightWidth;
    Length borderBottomWidth;
    Length borderLeftWidth;
    Keyword borderTopStyle { Keyword::Invalid };
    Keyword borderRightStyle { Keyword::Invalid };
    Keyword borderBottomStyle { Keyword::Invalid };
    Keyword borderLeftStyle { Keyword::Invalid };
    StyleColor borderTopColor;
    StyleColor borderRightColor;
    StyleColor borderBottomColor;
    StyleColor borderLeftColor;
    LengthPair borderTopLeftRadius;
    LengthPair borderTopRightRadius;
    LengthPair borderBottomRightRadius;
    LengthPair borderBottomLeftRadius;
    TreeRef borderImageSource;
    TreeRef borderImageSlice;
    TreeRef borderImageWidth;
    TreeRef borderImageOutset;
    TreeRef borderImageRepeat;
    Length outlineWidth;
    Keyword outlineStyle { Keyword::Invalid };
    StyleColor outlineColor;
    Length outlineOffset;

    bool equals(const StyleBorderData& other) const;
    u32 computeHash() const;
    static void destroy(StyleBorderData* data);
    static StyleBorderData* create();
    static StyleBorderData* clone(const StyleBorderData& data);
};

struct StyleBackgroundData {
    u32 refCount { 1 };
    u32 cachedHash { 0 };
    StyleColor backgroundColor;
    TreeRef backgroundImage;
    TreeRef backgroundPositionX;
    TreeRef backgroundPositionY;
    TreeRef backgroundSize;
    TreeRef backgroundRepeat;
    TreeRef backgroundAttachment;
    TreeRef backgroundOrigin;
    TreeRef backgroundClip;
    TreeRef backgroundBlendMode;
    TreeRef boxShadow;

    bool equals(const StyleBackgroundData& other) const;
    u32 computeHash() const;
    static void destroy(StyleBackgroundData* data);
    static StyleBackgroundData* create();
    static StyleBackgroundData* clone(const StyleBackgroundData& data);
};

struct StyleLayoutData {
    u32 refCount { 1 };
    u32 cachedHash { 0 };
    Keyword flexDirection { Keyword::Invalid };
    Keyword flexWrap { Keyword::Invalid };
    float flexGrow { 0 };
    float flexShrink { 0 };
    Length flexBasis;
    i32 order { 0 };
    TreeRef justifyContent;
    TreeRef alignContent;
    TreeRef alignItems;
    TreeRef justifyItems;
    TreeRef alignSelf;
    TreeRef justifySelf;
    Length rowGap;
    Length columnGap;
    TreeRef gridTemplateColumns;
    TreeRef gridTemplateRows;
    TreeRef gridTemplateAreas;
    TreeRef gridAutoColumns;
    TreeRef gridAutoRows;
    TreeRef gridAutoFlow;
    TreeRef gridRowStart;
    TreeRef gridRowEnd;
    TreeRef gridColumnStart;
    TreeRef gridColumnEnd;
    i32 columnCount { 0 };
    Length columnWidth;
    Length columnRuleWidth;
    Keyword columnRuleStyle { Keyword::Invalid };
    StyleColor columnRuleColor;
    Keyword columnSpan { Keyword::Invalid };
    Keyword columnFill { Keyword::Invalid };
    Keyword breakBefore { Keyword::Invalid };
    Keyword breakAfter { Keyword::Invalid };
    Keyword breakInside { Keyword::Invalid };
    TreeRef page;
    i32 webkitLineClamp { 0 };
    Keyword webkitBoxOrient { Keyword::Invalid };
    Keyword webkitBoxAlign { Keyword::Invalid };
    Keyword webkitBoxPack { Keyword::Invalid };
    float webkitBoxFlex { 0 };
    i32 webkitBoxOrdinalGroup { 0 };
    Keyword webkitBoxDirection { Keyword::Invalid };

    bool equals(const StyleLayoutData& other) const;
    u32 computeHash() const;
    static void destroy(StyleLayoutData* data);
    static StyleLayoutData* create();
    static StyleLayoutData* clone(const StyleLayoutData& data);
};

struct StyleVisualData {
    u32 refCount { 1 };
    u32 cachedHash { 0 };
    float opacity { 0 };
    TreeRef transform;
    TreeRef transformOrigin;
    Keyword transformBox { Keyword::Invalid };
    Keyword transformStyle { Keyword::Invalid };
    Keyword backfaceVisibility { Keyword::Invalid };
    Length perspective;
    TreeRef perspectiveOrigin;
    TreeRef translate;
    TreeRef rotate;
    TreeRef scale;
    TreeRef offsetPath;
    Length offsetDistance;
    TreeRef offsetRotate;
    TreeRef offsetAnchor;
    TreeRef offsetPosition;
    TreeRef filter;
    TreeRef backdropFilter;
    Keyword mixBlendMode { Keyword::Invalid };
    Keyword isolation { Keyword::Invalid };
    TreeRef clipPath;
    TreeRef clip;
    TreeRef maskImage;
    TreeRef maskMode;
    TreeRef maskRepeat;
    TreeRef maskPositionX;
    TreeRef maskPositionY;
    TreeRef maskClip;
    TreeRef maskOrigin;
    TreeRef maskSize;
    TreeRef maskComposite;
    TreeRef shapeOutside;
    Length shapeMargin;
    float shapeImageThreshold { 0 };
    TreeRef willChange;

    bool equals(const StyleVisualData& other) const;
    u32 computeHash() const;
    static void destroy(StyleVisualData* data);
    static StyleVisualData* create();
    static StyleVisualData* clone(const StyleVisualData& data);
};

struct StyleRareData {
    u32 refCount { 1 };
    u32 cachedHash { 0 };
    Keyword overflowAnchor { Keyword::Invalid };
    TreeRef scrollbarGutter;
    Keyword scrollbarWidth { Keyword::Invalid };
    Keyword textBoxTrim { Keyword::Invalid };
    Keyword webkitUserDrag { Keyword::Invalid };
    TreeRef content;
    TreeRef counterReset;
    TreeRef counterIncrement;
    TreeRef counterSet;
    Keyword userSelect { Keyword::Invalid };
    Keyword appearance { Keyword::Invalid };
    Keyword resize { Keyword::Invalid };
    Keyword fieldSizing { Keyword::Invalid };
    TreeRef transitionProperty;
    TreeRef transitionDuration;
    TreeRef transitionTimingFunction;
    TreeRef transitionDelay;
    TreeRef transitionBehavior;
    TreeRef animationName;
    TreeRef animationDuration;
    TreeRef animationTimingFunction;
    TreeRef animationDelay;
    TreeRef animationIterationCount;
    TreeRef animationDirection;
    TreeRef animationFillMode;
    TreeRef animationPlayState;
    TreeRef animationComposition;
    TreeRef animationTimeline;
    TreeRef animationRangeStart;
    TreeRef animationRangeEnd;
    TreeRef scrollTimelineName;
    TreeRef scrollTimelineAxis;
    TreeRef viewTimelineName;
    TreeRef viewTimelineAxis;
    TreeRef viewTimelineInset;
    TreeRef timelineScope;
    TreeRef viewTransitionName;
    TreeRef viewTransitionClass;
    TreeRef objectViewBox;
    Keyword scrollBehavior { Keyword::Invalid };
    Keyword overscrollBehaviorX { Keyword::Invalid };
    Keyword overscrollBehaviorY { Keyword::Invalid };
    TreeRef scrollSnapType;
    TreeRef scrollSnapAlign;
    Keyword scrollSnapStop { Keyword::Invalid };
    Length scrollMarginTop;
    Length scrollMarginRight;
    Length scrollMarginBottom;
    Length scrollMarginLeft;
    Length scrollPaddingTop;
    Length scrollPaddingRight;
    Length scrollPaddingBottom;
    Length scrollPaddingLeft;
    TreeRef touchAction;
    TreeRef anchorName;
    TreeRef anchorScope;
    TreeRef positionAnchor;
    TreeRef positionArea;
    TreeRef positionTryFallbacks;
    Keyword positionTryOrder { Keyword::Invalid };
    TreeRef positionVisibility;
    TreeRef initialLetter;
    Keyword baselineSource { Keyword::Invalid };

    bool equals(const StyleRareData& other) const;
    u32 computeHash() const;
    static void destroy(StyleRareData* data);
    static StyleRareData* create();
    static StyleRareData* clone(const StyleRareData& data);
};

struct StyleSvgData {
    u32 refCount { 1 };
    u32 cachedHash { 0 };
    Keyword maskType { Keyword::Invalid };
    Keyword vectorEffect { Keyword::Invalid };
    Keyword alignmentBaseline { Keyword::Invalid };
    Length baselineShift;
    StyleColor stopColor;
    float stopOpacity { 0 };
    StyleColor floodColor;
    float floodOpacity { 0 };
    StyleColor lightingColor;
    Length x;
    Length y;
    Length cx;
    Length cy;
    Length r;
    Length rx;
    Length ry;
    TreeRef d;

    bool equals(const StyleSvgData& other) const;
    u32 computeHash() const;
    static void destroy(StyleSvgData* data);
    static StyleSvgData* create();
    static StyleSvgData* clone(const StyleSvgData& data);
};

#define MH_STYLE_GROUPS(X) X(Font, font) X(Text, text) X(SvgInherited, svgInherited) X(Box, box) X(Surround, surround) X(Border, border) X(Background, background) X(Layout, layout) X(Visual, visual) X(Rare, rare) X(Svg, svg)

struct PropertyStorage {
    StyleGroup group;
    StorageKind kind;
    u16 offset;
};

extern const PropertyStorage kPropertyStorage[css::kLonghandCount];

}
