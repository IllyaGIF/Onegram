#include "style/style_data.h"

#include "base/memory.h"

#include <stddef.h>

namespace mh::style {

bool StyleFontData::equals(const StyleFontData& other) const
{
    return fontFamily == other.fontFamily
        && fontSize == other.fontSize
        && fontStyle == other.fontStyle
        && fontWeight == other.fontWeight
        && fontStretch == other.fontStretch
        && fontVariantCaps == other.fontVariantCaps
        && fontVariantNumeric == other.fontVariantNumeric
        && fontVariantLigatures == other.fontVariantLigatures
        && fontVariantEastAsian == other.fontVariantEastAsian
        && fontVariantAlternates == other.fontVariantAlternates
        && fontVariantPosition == other.fontVariantPosition
        && fontVariantEmoji == other.fontVariantEmoji
        && fontFeatureSettings == other.fontFeatureSettings
        && fontVariationSettings == other.fontVariationSettings
        && fontKerning == other.fontKerning
        && fontOpticalSizing == other.fontOpticalSizing
        && fontSynthesisWeight == other.fontSynthesisWeight
        && fontSynthesisStyle == other.fontSynthesisStyle
        && fontSynthesisSmallCaps == other.fontSynthesisSmallCaps
        && fontSynthesisPosition == other.fontSynthesisPosition
        && fontSizeAdjust == other.fontSizeAdjust
        && fontPalette == other.fontPalette
        && fontLanguageOverride == other.fontLanguageOverride
        && textRendering == other.textRendering
        && webkitFontSmoothing == other.webkitFontSmoothing
        && mathDepth == other.mathDepth
        && mathStyle == other.mathStyle;
}

u32 StyleFontData::computeHash() const
{
    u32 hash = 2654435769u;
    hash = combineHash(hash, hashValue(fontFamily));
    hash = combineHash(hash, hashValue(fontSize));
    hash = combineHash(hash, hashValue(fontStyle));
    hash = combineHash(hash, hashValue(fontWeight));
    hash = combineHash(hash, hashValue(fontStretch));
    hash = combineHash(hash, hashValue(fontVariantCaps));
    hash = combineHash(hash, hashValue(fontVariantNumeric));
    hash = combineHash(hash, hashValue(fontVariantLigatures));
    hash = combineHash(hash, hashValue(fontVariantEastAsian));
    hash = combineHash(hash, hashValue(fontVariantAlternates));
    hash = combineHash(hash, hashValue(fontVariantPosition));
    hash = combineHash(hash, hashValue(fontVariantEmoji));
    hash = combineHash(hash, hashValue(fontFeatureSettings));
    hash = combineHash(hash, hashValue(fontVariationSettings));
    hash = combineHash(hash, hashValue(fontKerning));
    hash = combineHash(hash, hashValue(fontOpticalSizing));
    hash = combineHash(hash, hashValue(fontSynthesisWeight));
    hash = combineHash(hash, hashValue(fontSynthesisStyle));
    hash = combineHash(hash, hashValue(fontSynthesisSmallCaps));
    hash = combineHash(hash, hashValue(fontSynthesisPosition));
    hash = combineHash(hash, hashValue(fontSizeAdjust));
    hash = combineHash(hash, hashValue(fontPalette));
    hash = combineHash(hash, hashValue(fontLanguageOverride));
    hash = combineHash(hash, hashValue(textRendering));
    hash = combineHash(hash, hashValue(webkitFontSmoothing));
    hash = combineHash(hash, hashValue(mathDepth));
    hash = combineHash(hash, hashValue(mathStyle));
    return hash;
}

void StyleFontData::destroy(StyleFontData* data)
{
    destroyAt(data);
    memory::deallocate(Pool::Style, data, sizeof(StyleFontData));
}

StyleFontData* StyleFontData::create()
{
    return constructAt<StyleFontData>(memory::allocate(Pool::Style, sizeof(StyleFontData)));
}

StyleFontData* StyleFontData::clone(const StyleFontData& data)
{
    StyleFontData* copy = constructAt<StyleFontData>(memory::allocate(Pool::Style, sizeof(StyleFontData)), data);
    copy->refCount = 1;
    copy->cachedHash = 0;
    return copy;
}

bool StyleTextData::equals(const StyleTextData& other) const
{
    return scrollbarColor == other.scrollbarColor
        && visibility == other.visibility
        && color == other.color
        && lineHeight == other.lineHeight
        && letterSpacing == other.letterSpacing
        && wordSpacing == other.wordSpacing
        && textAlign == other.textAlign
        && textAlignLast == other.textAlignLast
        && textJustify == other.textJustify
        && textIndent == other.textIndent
        && textTransform == other.textTransform
        && whiteSpaceCollapse == other.whiteSpaceCollapse
        && textWrapMode == other.textWrapMode
        && textWrapStyle == other.textWrapStyle
        && wordBreak == other.wordBreak
        && overflowWrap == other.overflowWrap
        && lineBreak == other.lineBreak
        && hyphens == other.hyphens
        && hyphenateCharacter == other.hyphenateCharacter
        && hyphenateLimitChars == other.hyphenateLimitChars
        && tabSize == other.tabSize
        && textShadow == other.textShadow
        && textDecorationSkipInk == other.textDecorationSkipInk
        && textUnderlineOffset == other.textUnderlineOffset
        && textUnderlinePosition == other.textUnderlinePosition
        && textEmphasisStyle == other.textEmphasisStyle
        && textEmphasisColor == other.textEmphasisColor
        && textEmphasisPosition == other.textEmphasisPosition
        && textOrientation == other.textOrientation
        && textCombineUpright == other.textCombineUpright
        && textSpacingTrim == other.textSpacingTrim
        && textAutospace == other.textAutospace
        && textBoxEdge == other.textBoxEdge
        && direction == other.direction
        && writingMode == other.writingMode
        && webkitTextSecurity == other.webkitTextSecurity
        && webkitUserModify == other.webkitUserModify
        && listStyleType == other.listStyleType
        && listStylePosition == other.listStylePosition
        && listStyleImage == other.listStyleImage
        && quotes == other.quotes
        && cursor == other.cursor
        && pointerEvents == other.pointerEvents
        && caretColor == other.caretColor
        && accentColor == other.accentColor
        && colorScheme == other.colorScheme
        && interpolateSize == other.interpolateSize
        && forcedColorAdjust == other.forcedColorAdjust
        && printColorAdjust == other.printColorAdjust
        && imageRendering == other.imageRendering
        && imageOrientation == other.imageOrientation
        && webkitTapHighlightColor == other.webkitTapHighlightColor
        && webkitTextFillColor == other.webkitTextFillColor
        && webkitTextStrokeWidth == other.webkitTextStrokeWidth
        && webkitTextStrokeColor == other.webkitTextStrokeColor
        && textSizeAdjust == other.textSizeAdjust
        && borderCollapse == other.borderCollapse
        && borderSpacing == other.borderSpacing
        && captionSide == other.captionSide
        && emptyCells == other.emptyCells
        && orphans == other.orphans
        && widows == other.widows
        && rubyPosition == other.rubyPosition
        && rubyAlign == other.rubyAlign
        && mathShift == other.mathShift
        && dynamicRangeLimit == other.dynamicRangeLimit;
}

u32 StyleTextData::computeHash() const
{
    u32 hash = 2654435768u;
    hash = combineHash(hash, hashValue(scrollbarColor));
    hash = combineHash(hash, hashValue(visibility));
    hash = combineHash(hash, hashValue(color));
    hash = combineHash(hash, hashValue(lineHeight));
    hash = combineHash(hash, hashValue(letterSpacing));
    hash = combineHash(hash, hashValue(wordSpacing));
    hash = combineHash(hash, hashValue(textAlign));
    hash = combineHash(hash, hashValue(textAlignLast));
    hash = combineHash(hash, hashValue(textJustify));
    hash = combineHash(hash, hashValue(textIndent));
    hash = combineHash(hash, hashValue(textTransform));
    hash = combineHash(hash, hashValue(whiteSpaceCollapse));
    hash = combineHash(hash, hashValue(textWrapMode));
    hash = combineHash(hash, hashValue(textWrapStyle));
    hash = combineHash(hash, hashValue(wordBreak));
    hash = combineHash(hash, hashValue(overflowWrap));
    hash = combineHash(hash, hashValue(lineBreak));
    hash = combineHash(hash, hashValue(hyphens));
    hash = combineHash(hash, hashValue(hyphenateCharacter));
    hash = combineHash(hash, hashValue(hyphenateLimitChars));
    hash = combineHash(hash, hashValue(tabSize));
    hash = combineHash(hash, hashValue(textShadow));
    hash = combineHash(hash, hashValue(textDecorationSkipInk));
    hash = combineHash(hash, hashValue(textUnderlineOffset));
    hash = combineHash(hash, hashValue(textUnderlinePosition));
    hash = combineHash(hash, hashValue(textEmphasisStyle));
    hash = combineHash(hash, hashValue(textEmphasisColor));
    hash = combineHash(hash, hashValue(textEmphasisPosition));
    hash = combineHash(hash, hashValue(textOrientation));
    hash = combineHash(hash, hashValue(textCombineUpright));
    hash = combineHash(hash, hashValue(textSpacingTrim));
    hash = combineHash(hash, hashValue(textAutospace));
    hash = combineHash(hash, hashValue(textBoxEdge));
    hash = combineHash(hash, hashValue(direction));
    hash = combineHash(hash, hashValue(writingMode));
    hash = combineHash(hash, hashValue(webkitTextSecurity));
    hash = combineHash(hash, hashValue(webkitUserModify));
    hash = combineHash(hash, hashValue(listStyleType));
    hash = combineHash(hash, hashValue(listStylePosition));
    hash = combineHash(hash, hashValue(listStyleImage));
    hash = combineHash(hash, hashValue(quotes));
    hash = combineHash(hash, hashValue(cursor));
    hash = combineHash(hash, hashValue(pointerEvents));
    hash = combineHash(hash, hashValue(caretColor));
    hash = combineHash(hash, hashValue(accentColor));
    hash = combineHash(hash, hashValue(colorScheme));
    hash = combineHash(hash, hashValue(interpolateSize));
    hash = combineHash(hash, hashValue(forcedColorAdjust));
    hash = combineHash(hash, hashValue(printColorAdjust));
    hash = combineHash(hash, hashValue(imageRendering));
    hash = combineHash(hash, hashValue(imageOrientation));
    hash = combineHash(hash, hashValue(webkitTapHighlightColor));
    hash = combineHash(hash, hashValue(webkitTextFillColor));
    hash = combineHash(hash, hashValue(webkitTextStrokeWidth));
    hash = combineHash(hash, hashValue(webkitTextStrokeColor));
    hash = combineHash(hash, hashValue(textSizeAdjust));
    hash = combineHash(hash, hashValue(borderCollapse));
    hash = combineHash(hash, hashValue(borderSpacing));
    hash = combineHash(hash, hashValue(captionSide));
    hash = combineHash(hash, hashValue(emptyCells));
    hash = combineHash(hash, hashValue(orphans));
    hash = combineHash(hash, hashValue(widows));
    hash = combineHash(hash, hashValue(rubyPosition));
    hash = combineHash(hash, hashValue(rubyAlign));
    hash = combineHash(hash, hashValue(mathShift));
    hash = combineHash(hash, hashValue(dynamicRangeLimit));
    return hash;
}

void StyleTextData::destroy(StyleTextData* data)
{
    destroyAt(data);
    memory::deallocate(Pool::Style, data, sizeof(StyleTextData));
}

StyleTextData* StyleTextData::create()
{
    return constructAt<StyleTextData>(memory::allocate(Pool::Style, sizeof(StyleTextData)));
}

StyleTextData* StyleTextData::clone(const StyleTextData& data)
{
    StyleTextData* copy = constructAt<StyleTextData>(memory::allocate(Pool::Style, sizeof(StyleTextData)), data);
    copy->refCount = 1;
    copy->cachedHash = 0;
    return copy;
}

bool StyleSvgInheritedData::equals(const StyleSvgInheritedData& other) const
{
    return fill == other.fill
        && fillOpacity == other.fillOpacity
        && fillRule == other.fillRule
        && stroke == other.stroke
        && strokeWidth == other.strokeWidth
        && strokeOpacity == other.strokeOpacity
        && strokeLinecap == other.strokeLinecap
        && strokeLinejoin == other.strokeLinejoin
        && strokeMiterlimit == other.strokeMiterlimit
        && strokeDasharray == other.strokeDasharray
        && strokeDashoffset == other.strokeDashoffset
        && markerStart == other.markerStart
        && markerMid == other.markerMid
        && markerEnd == other.markerEnd
        && paintOrder == other.paintOrder
        && clipRule == other.clipRule
        && colorInterpolation == other.colorInterpolation
        && colorInterpolationFilters == other.colorInterpolationFilters
        && shapeRendering == other.shapeRendering
        && textAnchor == other.textAnchor
        && dominantBaseline == other.dominantBaseline;
}

u32 StyleSvgInheritedData::computeHash() const
{
    u32 hash = 2654435771u;
    hash = combineHash(hash, hashValue(fill));
    hash = combineHash(hash, hashValue(fillOpacity));
    hash = combineHash(hash, hashValue(fillRule));
    hash = combineHash(hash, hashValue(stroke));
    hash = combineHash(hash, hashValue(strokeWidth));
    hash = combineHash(hash, hashValue(strokeOpacity));
    hash = combineHash(hash, hashValue(strokeLinecap));
    hash = combineHash(hash, hashValue(strokeLinejoin));
    hash = combineHash(hash, hashValue(strokeMiterlimit));
    hash = combineHash(hash, hashValue(strokeDasharray));
    hash = combineHash(hash, hashValue(strokeDashoffset));
    hash = combineHash(hash, hashValue(markerStart));
    hash = combineHash(hash, hashValue(markerMid));
    hash = combineHash(hash, hashValue(markerEnd));
    hash = combineHash(hash, hashValue(paintOrder));
    hash = combineHash(hash, hashValue(clipRule));
    hash = combineHash(hash, hashValue(colorInterpolation));
    hash = combineHash(hash, hashValue(colorInterpolationFilters));
    hash = combineHash(hash, hashValue(shapeRendering));
    hash = combineHash(hash, hashValue(textAnchor));
    hash = combineHash(hash, hashValue(dominantBaseline));
    return hash;
}

void StyleSvgInheritedData::destroy(StyleSvgInheritedData* data)
{
    destroyAt(data);
    memory::deallocate(Pool::Style, data, sizeof(StyleSvgInheritedData));
}

StyleSvgInheritedData* StyleSvgInheritedData::create()
{
    return constructAt<StyleSvgInheritedData>(memory::allocate(Pool::Style, sizeof(StyleSvgInheritedData)));
}

StyleSvgInheritedData* StyleSvgInheritedData::clone(const StyleSvgInheritedData& data)
{
    StyleSvgInheritedData* copy = constructAt<StyleSvgInheritedData>(memory::allocate(Pool::Style, sizeof(StyleSvgInheritedData)), data);
    copy->refCount = 1;
    copy->cachedHash = 0;
    return copy;
}

bool StyleBoxData::equals(const StyleBoxData& other) const
{
    return display == other.display
        && position == other.position
        && floating == other.floating
        && clear == other.clear
        && boxSizing == other.boxSizing
        && width == other.width
        && height == other.height
        && minWidth == other.minWidth
        && minHeight == other.minHeight
        && maxWidth == other.maxWidth
        && maxHeight == other.maxHeight
        && overflowX == other.overflowX
        && overflowY == other.overflowY
        && overflowClipMargin == other.overflowClipMargin
        && zIndex == other.zIndex
        && verticalAlign == other.verticalAlign
        && textDecorationLine == other.textDecorationLine
        && textDecorationStyle == other.textDecorationStyle
        && textDecorationColor == other.textDecorationColor
        && textDecorationThickness == other.textDecorationThickness
        && textOverflow == other.textOverflow
        && unicodeBidi == other.unicodeBidi
        && zoom == other.zoom
        && tableLayout == other.tableLayout
        && boxDecorationBreak == other.boxDecorationBreak
        && objectFit == other.objectFit
        && objectPosition == other.objectPosition
        && aspectRatio == other.aspectRatio
        && contain == other.contain
        && contentVisibility == other.contentVisibility
        && containIntrinsicWidth == other.containIntrinsicWidth
        && containIntrinsicHeight == other.containIntrinsicHeight
        && containerType == other.containerType
        && containerName == other.containerName;
}

u32 StyleBoxData::computeHash() const
{
    u32 hash = 2654435770u;
    hash = combineHash(hash, hashValue(display));
    hash = combineHash(hash, hashValue(position));
    hash = combineHash(hash, hashValue(floating));
    hash = combineHash(hash, hashValue(clear));
    hash = combineHash(hash, hashValue(boxSizing));
    hash = combineHash(hash, hashValue(width));
    hash = combineHash(hash, hashValue(height));
    hash = combineHash(hash, hashValue(minWidth));
    hash = combineHash(hash, hashValue(minHeight));
    hash = combineHash(hash, hashValue(maxWidth));
    hash = combineHash(hash, hashValue(maxHeight));
    hash = combineHash(hash, hashValue(overflowX));
    hash = combineHash(hash, hashValue(overflowY));
    hash = combineHash(hash, hashValue(overflowClipMargin));
    hash = combineHash(hash, hashValue(zIndex));
    hash = combineHash(hash, hashValue(verticalAlign));
    hash = combineHash(hash, hashValue(textDecorationLine));
    hash = combineHash(hash, hashValue(textDecorationStyle));
    hash = combineHash(hash, hashValue(textDecorationColor));
    hash = combineHash(hash, hashValue(textDecorationThickness));
    hash = combineHash(hash, hashValue(textOverflow));
    hash = combineHash(hash, hashValue(unicodeBidi));
    hash = combineHash(hash, hashValue(zoom));
    hash = combineHash(hash, hashValue(tableLayout));
    hash = combineHash(hash, hashValue(boxDecorationBreak));
    hash = combineHash(hash, hashValue(objectFit));
    hash = combineHash(hash, hashValue(objectPosition));
    hash = combineHash(hash, hashValue(aspectRatio));
    hash = combineHash(hash, hashValue(contain));
    hash = combineHash(hash, hashValue(contentVisibility));
    hash = combineHash(hash, hashValue(containIntrinsicWidth));
    hash = combineHash(hash, hashValue(containIntrinsicHeight));
    hash = combineHash(hash, hashValue(containerType));
    hash = combineHash(hash, hashValue(containerName));
    return hash;
}

void StyleBoxData::destroy(StyleBoxData* data)
{
    destroyAt(data);
    memory::deallocate(Pool::Style, data, sizeof(StyleBoxData));
}

StyleBoxData* StyleBoxData::create()
{
    return constructAt<StyleBoxData>(memory::allocate(Pool::Style, sizeof(StyleBoxData)));
}

StyleBoxData* StyleBoxData::clone(const StyleBoxData& data)
{
    StyleBoxData* copy = constructAt<StyleBoxData>(memory::allocate(Pool::Style, sizeof(StyleBoxData)), data);
    copy->refCount = 1;
    copy->cachedHash = 0;
    return copy;
}

bool StyleSurroundData::equals(const StyleSurroundData& other) const
{
    return top == other.top
        && right == other.right
        && bottom == other.bottom
        && left == other.left
        && marginTop == other.marginTop
        && marginRight == other.marginRight
        && marginBottom == other.marginBottom
        && marginLeft == other.marginLeft
        && paddingTop == other.paddingTop
        && paddingRight == other.paddingRight
        && paddingBottom == other.paddingBottom
        && paddingLeft == other.paddingLeft;
}

u32 StyleSurroundData::computeHash() const
{
    u32 hash = 2654435773u;
    hash = combineHash(hash, hashValue(top));
    hash = combineHash(hash, hashValue(right));
    hash = combineHash(hash, hashValue(bottom));
    hash = combineHash(hash, hashValue(left));
    hash = combineHash(hash, hashValue(marginTop));
    hash = combineHash(hash, hashValue(marginRight));
    hash = combineHash(hash, hashValue(marginBottom));
    hash = combineHash(hash, hashValue(marginLeft));
    hash = combineHash(hash, hashValue(paddingTop));
    hash = combineHash(hash, hashValue(paddingRight));
    hash = combineHash(hash, hashValue(paddingBottom));
    hash = combineHash(hash, hashValue(paddingLeft));
    return hash;
}

void StyleSurroundData::destroy(StyleSurroundData* data)
{
    destroyAt(data);
    memory::deallocate(Pool::Style, data, sizeof(StyleSurroundData));
}

StyleSurroundData* StyleSurroundData::create()
{
    return constructAt<StyleSurroundData>(memory::allocate(Pool::Style, sizeof(StyleSurroundData)));
}

StyleSurroundData* StyleSurroundData::clone(const StyleSurroundData& data)
{
    StyleSurroundData* copy = constructAt<StyleSurroundData>(memory::allocate(Pool::Style, sizeof(StyleSurroundData)), data);
    copy->refCount = 1;
    copy->cachedHash = 0;
    return copy;
}

bool StyleBorderData::equals(const StyleBorderData& other) const
{
    return borderTopWidth == other.borderTopWidth
        && borderRightWidth == other.borderRightWidth
        && borderBottomWidth == other.borderBottomWidth
        && borderLeftWidth == other.borderLeftWidth
        && borderTopStyle == other.borderTopStyle
        && borderRightStyle == other.borderRightStyle
        && borderBottomStyle == other.borderBottomStyle
        && borderLeftStyle == other.borderLeftStyle
        && borderTopColor == other.borderTopColor
        && borderRightColor == other.borderRightColor
        && borderBottomColor == other.borderBottomColor
        && borderLeftColor == other.borderLeftColor
        && borderTopLeftRadius == other.borderTopLeftRadius
        && borderTopRightRadius == other.borderTopRightRadius
        && borderBottomRightRadius == other.borderBottomRightRadius
        && borderBottomLeftRadius == other.borderBottomLeftRadius
        && borderImageSource == other.borderImageSource
        && borderImageSlice == other.borderImageSlice
        && borderImageWidth == other.borderImageWidth
        && borderImageOutset == other.borderImageOutset
        && borderImageRepeat == other.borderImageRepeat
        && outlineWidth == other.outlineWidth
        && outlineStyle == other.outlineStyle
        && outlineColor == other.outlineColor
        && outlineOffset == other.outlineOffset;
}

u32 StyleBorderData::computeHash() const
{
    u32 hash = 2654435772u;
    hash = combineHash(hash, hashValue(borderTopWidth));
    hash = combineHash(hash, hashValue(borderRightWidth));
    hash = combineHash(hash, hashValue(borderBottomWidth));
    hash = combineHash(hash, hashValue(borderLeftWidth));
    hash = combineHash(hash, hashValue(borderTopStyle));
    hash = combineHash(hash, hashValue(borderRightStyle));
    hash = combineHash(hash, hashValue(borderBottomStyle));
    hash = combineHash(hash, hashValue(borderLeftStyle));
    hash = combineHash(hash, hashValue(borderTopColor));
    hash = combineHash(hash, hashValue(borderRightColor));
    hash = combineHash(hash, hashValue(borderBottomColor));
    hash = combineHash(hash, hashValue(borderLeftColor));
    hash = combineHash(hash, hashValue(borderTopLeftRadius));
    hash = combineHash(hash, hashValue(borderTopRightRadius));
    hash = combineHash(hash, hashValue(borderBottomRightRadius));
    hash = combineHash(hash, hashValue(borderBottomLeftRadius));
    hash = combineHash(hash, hashValue(borderImageSource));
    hash = combineHash(hash, hashValue(borderImageSlice));
    hash = combineHash(hash, hashValue(borderImageWidth));
    hash = combineHash(hash, hashValue(borderImageOutset));
    hash = combineHash(hash, hashValue(borderImageRepeat));
    hash = combineHash(hash, hashValue(outlineWidth));
    hash = combineHash(hash, hashValue(outlineStyle));
    hash = combineHash(hash, hashValue(outlineColor));
    hash = combineHash(hash, hashValue(outlineOffset));
    return hash;
}

void StyleBorderData::destroy(StyleBorderData* data)
{
    destroyAt(data);
    memory::deallocate(Pool::Style, data, sizeof(StyleBorderData));
}

StyleBorderData* StyleBorderData::create()
{
    return constructAt<StyleBorderData>(memory::allocate(Pool::Style, sizeof(StyleBorderData)));
}

StyleBorderData* StyleBorderData::clone(const StyleBorderData& data)
{
    StyleBorderData* copy = constructAt<StyleBorderData>(memory::allocate(Pool::Style, sizeof(StyleBorderData)), data);
    copy->refCount = 1;
    copy->cachedHash = 0;
    return copy;
}

bool StyleBackgroundData::equals(const StyleBackgroundData& other) const
{
    return backgroundColor == other.backgroundColor
        && backgroundImage == other.backgroundImage
        && backgroundPositionX == other.backgroundPositionX
        && backgroundPositionY == other.backgroundPositionY
        && backgroundSize == other.backgroundSize
        && backgroundRepeat == other.backgroundRepeat
        && backgroundAttachment == other.backgroundAttachment
        && backgroundOrigin == other.backgroundOrigin
        && backgroundClip == other.backgroundClip
        && backgroundBlendMode == other.backgroundBlendMode
        && boxShadow == other.boxShadow;
}

u32 StyleBackgroundData::computeHash() const
{
    u32 hash = 2654435775u;
    hash = combineHash(hash, hashValue(backgroundColor));
    hash = combineHash(hash, hashValue(backgroundImage));
    hash = combineHash(hash, hashValue(backgroundPositionX));
    hash = combineHash(hash, hashValue(backgroundPositionY));
    hash = combineHash(hash, hashValue(backgroundSize));
    hash = combineHash(hash, hashValue(backgroundRepeat));
    hash = combineHash(hash, hashValue(backgroundAttachment));
    hash = combineHash(hash, hashValue(backgroundOrigin));
    hash = combineHash(hash, hashValue(backgroundClip));
    hash = combineHash(hash, hashValue(backgroundBlendMode));
    hash = combineHash(hash, hashValue(boxShadow));
    return hash;
}

void StyleBackgroundData::destroy(StyleBackgroundData* data)
{
    destroyAt(data);
    memory::deallocate(Pool::Style, data, sizeof(StyleBackgroundData));
}

StyleBackgroundData* StyleBackgroundData::create()
{
    return constructAt<StyleBackgroundData>(memory::allocate(Pool::Style, sizeof(StyleBackgroundData)));
}

StyleBackgroundData* StyleBackgroundData::clone(const StyleBackgroundData& data)
{
    StyleBackgroundData* copy = constructAt<StyleBackgroundData>(memory::allocate(Pool::Style, sizeof(StyleBackgroundData)), data);
    copy->refCount = 1;
    copy->cachedHash = 0;
    return copy;
}

bool StyleLayoutData::equals(const StyleLayoutData& other) const
{
    return flexDirection == other.flexDirection
        && flexWrap == other.flexWrap
        && flexGrow == other.flexGrow
        && flexShrink == other.flexShrink
        && flexBasis == other.flexBasis
        && order == other.order
        && justifyContent == other.justifyContent
        && alignContent == other.alignContent
        && alignItems == other.alignItems
        && justifyItems == other.justifyItems
        && alignSelf == other.alignSelf
        && justifySelf == other.justifySelf
        && rowGap == other.rowGap
        && columnGap == other.columnGap
        && gridTemplateColumns == other.gridTemplateColumns
        && gridTemplateRows == other.gridTemplateRows
        && gridTemplateAreas == other.gridTemplateAreas
        && gridAutoColumns == other.gridAutoColumns
        && gridAutoRows == other.gridAutoRows
        && gridAutoFlow == other.gridAutoFlow
        && gridRowStart == other.gridRowStart
        && gridRowEnd == other.gridRowEnd
        && gridColumnStart == other.gridColumnStart
        && gridColumnEnd == other.gridColumnEnd
        && columnCount == other.columnCount
        && columnWidth == other.columnWidth
        && columnRuleWidth == other.columnRuleWidth
        && columnRuleStyle == other.columnRuleStyle
        && columnRuleColor == other.columnRuleColor
        && columnSpan == other.columnSpan
        && columnFill == other.columnFill
        && breakBefore == other.breakBefore
        && breakAfter == other.breakAfter
        && breakInside == other.breakInside
        && page == other.page
        && webkitLineClamp == other.webkitLineClamp
        && webkitBoxOrient == other.webkitBoxOrient
        && webkitBoxAlign == other.webkitBoxAlign
        && webkitBoxPack == other.webkitBoxPack
        && webkitBoxFlex == other.webkitBoxFlex
        && webkitBoxOrdinalGroup == other.webkitBoxOrdinalGroup
        && webkitBoxDirection == other.webkitBoxDirection;
}

u32 StyleLayoutData::computeHash() const
{
    u32 hash = 2654435774u;
    hash = combineHash(hash, hashValue(flexDirection));
    hash = combineHash(hash, hashValue(flexWrap));
    hash = combineHash(hash, hashValue(flexGrow));
    hash = combineHash(hash, hashValue(flexShrink));
    hash = combineHash(hash, hashValue(flexBasis));
    hash = combineHash(hash, hashValue(order));
    hash = combineHash(hash, hashValue(justifyContent));
    hash = combineHash(hash, hashValue(alignContent));
    hash = combineHash(hash, hashValue(alignItems));
    hash = combineHash(hash, hashValue(justifyItems));
    hash = combineHash(hash, hashValue(alignSelf));
    hash = combineHash(hash, hashValue(justifySelf));
    hash = combineHash(hash, hashValue(rowGap));
    hash = combineHash(hash, hashValue(columnGap));
    hash = combineHash(hash, hashValue(gridTemplateColumns));
    hash = combineHash(hash, hashValue(gridTemplateRows));
    hash = combineHash(hash, hashValue(gridTemplateAreas));
    hash = combineHash(hash, hashValue(gridAutoColumns));
    hash = combineHash(hash, hashValue(gridAutoRows));
    hash = combineHash(hash, hashValue(gridAutoFlow));
    hash = combineHash(hash, hashValue(gridRowStart));
    hash = combineHash(hash, hashValue(gridRowEnd));
    hash = combineHash(hash, hashValue(gridColumnStart));
    hash = combineHash(hash, hashValue(gridColumnEnd));
    hash = combineHash(hash, hashValue(columnCount));
    hash = combineHash(hash, hashValue(columnWidth));
    hash = combineHash(hash, hashValue(columnRuleWidth));
    hash = combineHash(hash, hashValue(columnRuleStyle));
    hash = combineHash(hash, hashValue(columnRuleColor));
    hash = combineHash(hash, hashValue(columnSpan));
    hash = combineHash(hash, hashValue(columnFill));
    hash = combineHash(hash, hashValue(breakBefore));
    hash = combineHash(hash, hashValue(breakAfter));
    hash = combineHash(hash, hashValue(breakInside));
    hash = combineHash(hash, hashValue(page));
    hash = combineHash(hash, hashValue(webkitLineClamp));
    hash = combineHash(hash, hashValue(webkitBoxOrient));
    hash = combineHash(hash, hashValue(webkitBoxAlign));
    hash = combineHash(hash, hashValue(webkitBoxPack));
    hash = combineHash(hash, hashValue(webkitBoxFlex));
    hash = combineHash(hash, hashValue(webkitBoxOrdinalGroup));
    hash = combineHash(hash, hashValue(webkitBoxDirection));
    return hash;
}

void StyleLayoutData::destroy(StyleLayoutData* data)
{
    destroyAt(data);
    memory::deallocate(Pool::Style, data, sizeof(StyleLayoutData));
}

StyleLayoutData* StyleLayoutData::create()
{
    return constructAt<StyleLayoutData>(memory::allocate(Pool::Style, sizeof(StyleLayoutData)));
}

StyleLayoutData* StyleLayoutData::clone(const StyleLayoutData& data)
{
    StyleLayoutData* copy = constructAt<StyleLayoutData>(memory::allocate(Pool::Style, sizeof(StyleLayoutData)), data);
    copy->refCount = 1;
    copy->cachedHash = 0;
    return copy;
}

bool StyleVisualData::equals(const StyleVisualData& other) const
{
    return opacity == other.opacity
        && transform == other.transform
        && transformOrigin == other.transformOrigin
        && transformBox == other.transformBox
        && transformStyle == other.transformStyle
        && backfaceVisibility == other.backfaceVisibility
        && perspective == other.perspective
        && perspectiveOrigin == other.perspectiveOrigin
        && translate == other.translate
        && rotate == other.rotate
        && scale == other.scale
        && offsetPath == other.offsetPath
        && offsetDistance == other.offsetDistance
        && offsetRotate == other.offsetRotate
        && offsetAnchor == other.offsetAnchor
        && offsetPosition == other.offsetPosition
        && filter == other.filter
        && backdropFilter == other.backdropFilter
        && mixBlendMode == other.mixBlendMode
        && isolation == other.isolation
        && clipPath == other.clipPath
        && clip == other.clip
        && maskImage == other.maskImage
        && maskMode == other.maskMode
        && maskRepeat == other.maskRepeat
        && maskPositionX == other.maskPositionX
        && maskPositionY == other.maskPositionY
        && maskClip == other.maskClip
        && maskOrigin == other.maskOrigin
        && maskSize == other.maskSize
        && maskComposite == other.maskComposite
        && shapeOutside == other.shapeOutside
        && shapeMargin == other.shapeMargin
        && shapeImageThreshold == other.shapeImageThreshold
        && willChange == other.willChange;
}

u32 StyleVisualData::computeHash() const
{
    u32 hash = 2654435761u;
    hash = combineHash(hash, hashValue(opacity));
    hash = combineHash(hash, hashValue(transform));
    hash = combineHash(hash, hashValue(transformOrigin));
    hash = combineHash(hash, hashValue(transformBox));
    hash = combineHash(hash, hashValue(transformStyle));
    hash = combineHash(hash, hashValue(backfaceVisibility));
    hash = combineHash(hash, hashValue(perspective));
    hash = combineHash(hash, hashValue(perspectiveOrigin));
    hash = combineHash(hash, hashValue(translate));
    hash = combineHash(hash, hashValue(rotate));
    hash = combineHash(hash, hashValue(scale));
    hash = combineHash(hash, hashValue(offsetPath));
    hash = combineHash(hash, hashValue(offsetDistance));
    hash = combineHash(hash, hashValue(offsetRotate));
    hash = combineHash(hash, hashValue(offsetAnchor));
    hash = combineHash(hash, hashValue(offsetPosition));
    hash = combineHash(hash, hashValue(filter));
    hash = combineHash(hash, hashValue(backdropFilter));
    hash = combineHash(hash, hashValue(mixBlendMode));
    hash = combineHash(hash, hashValue(isolation));
    hash = combineHash(hash, hashValue(clipPath));
    hash = combineHash(hash, hashValue(clip));
    hash = combineHash(hash, hashValue(maskImage));
    hash = combineHash(hash, hashValue(maskMode));
    hash = combineHash(hash, hashValue(maskRepeat));
    hash = combineHash(hash, hashValue(maskPositionX));
    hash = combineHash(hash, hashValue(maskPositionY));
    hash = combineHash(hash, hashValue(maskClip));
    hash = combineHash(hash, hashValue(maskOrigin));
    hash = combineHash(hash, hashValue(maskSize));
    hash = combineHash(hash, hashValue(maskComposite));
    hash = combineHash(hash, hashValue(shapeOutside));
    hash = combineHash(hash, hashValue(shapeMargin));
    hash = combineHash(hash, hashValue(shapeImageThreshold));
    hash = combineHash(hash, hashValue(willChange));
    return hash;
}

void StyleVisualData::destroy(StyleVisualData* data)
{
    destroyAt(data);
    memory::deallocate(Pool::Style, data, sizeof(StyleVisualData));
}

StyleVisualData* StyleVisualData::create()
{
    return constructAt<StyleVisualData>(memory::allocate(Pool::Style, sizeof(StyleVisualData)));
}

StyleVisualData* StyleVisualData::clone(const StyleVisualData& data)
{
    StyleVisualData* copy = constructAt<StyleVisualData>(memory::allocate(Pool::Style, sizeof(StyleVisualData)), data);
    copy->refCount = 1;
    copy->cachedHash = 0;
    return copy;
}

bool StyleRareData::equals(const StyleRareData& other) const
{
    return overflowAnchor == other.overflowAnchor
        && scrollbarGutter == other.scrollbarGutter
        && scrollbarWidth == other.scrollbarWidth
        && textBoxTrim == other.textBoxTrim
        && webkitUserDrag == other.webkitUserDrag
        && content == other.content
        && counterReset == other.counterReset
        && counterIncrement == other.counterIncrement
        && counterSet == other.counterSet
        && userSelect == other.userSelect
        && appearance == other.appearance
        && resize == other.resize
        && fieldSizing == other.fieldSizing
        && transitionProperty == other.transitionProperty
        && transitionDuration == other.transitionDuration
        && transitionTimingFunction == other.transitionTimingFunction
        && transitionDelay == other.transitionDelay
        && transitionBehavior == other.transitionBehavior
        && animationName == other.animationName
        && animationDuration == other.animationDuration
        && animationTimingFunction == other.animationTimingFunction
        && animationDelay == other.animationDelay
        && animationIterationCount == other.animationIterationCount
        && animationDirection == other.animationDirection
        && animationFillMode == other.animationFillMode
        && animationPlayState == other.animationPlayState
        && animationComposition == other.animationComposition
        && animationTimeline == other.animationTimeline
        && animationRangeStart == other.animationRangeStart
        && animationRangeEnd == other.animationRangeEnd
        && scrollTimelineName == other.scrollTimelineName
        && scrollTimelineAxis == other.scrollTimelineAxis
        && viewTimelineName == other.viewTimelineName
        && viewTimelineAxis == other.viewTimelineAxis
        && viewTimelineInset == other.viewTimelineInset
        && timelineScope == other.timelineScope
        && viewTransitionName == other.viewTransitionName
        && viewTransitionClass == other.viewTransitionClass
        && objectViewBox == other.objectViewBox
        && scrollBehavior == other.scrollBehavior
        && overscrollBehaviorX == other.overscrollBehaviorX
        && overscrollBehaviorY == other.overscrollBehaviorY
        && scrollSnapType == other.scrollSnapType
        && scrollSnapAlign == other.scrollSnapAlign
        && scrollSnapStop == other.scrollSnapStop
        && scrollMarginTop == other.scrollMarginTop
        && scrollMarginRight == other.scrollMarginRight
        && scrollMarginBottom == other.scrollMarginBottom
        && scrollMarginLeft == other.scrollMarginLeft
        && scrollPaddingTop == other.scrollPaddingTop
        && scrollPaddingRight == other.scrollPaddingRight
        && scrollPaddingBottom == other.scrollPaddingBottom
        && scrollPaddingLeft == other.scrollPaddingLeft
        && touchAction == other.touchAction
        && anchorName == other.anchorName
        && anchorScope == other.anchorScope
        && positionAnchor == other.positionAnchor
        && positionArea == other.positionArea
        && positionTryFallbacks == other.positionTryFallbacks
        && positionTryOrder == other.positionTryOrder
        && positionVisibility == other.positionVisibility
        && initialLetter == other.initialLetter
        && baselineSource == other.baselineSource;
}

u32 StyleRareData::computeHash() const
{
    u32 hash = 2654435760u;
    hash = combineHash(hash, hashValue(overflowAnchor));
    hash = combineHash(hash, hashValue(scrollbarGutter));
    hash = combineHash(hash, hashValue(scrollbarWidth));
    hash = combineHash(hash, hashValue(textBoxTrim));
    hash = combineHash(hash, hashValue(webkitUserDrag));
    hash = combineHash(hash, hashValue(content));
    hash = combineHash(hash, hashValue(counterReset));
    hash = combineHash(hash, hashValue(counterIncrement));
    hash = combineHash(hash, hashValue(counterSet));
    hash = combineHash(hash, hashValue(userSelect));
    hash = combineHash(hash, hashValue(appearance));
    hash = combineHash(hash, hashValue(resize));
    hash = combineHash(hash, hashValue(fieldSizing));
    hash = combineHash(hash, hashValue(transitionProperty));
    hash = combineHash(hash, hashValue(transitionDuration));
    hash = combineHash(hash, hashValue(transitionTimingFunction));
    hash = combineHash(hash, hashValue(transitionDelay));
    hash = combineHash(hash, hashValue(transitionBehavior));
    hash = combineHash(hash, hashValue(animationName));
    hash = combineHash(hash, hashValue(animationDuration));
    hash = combineHash(hash, hashValue(animationTimingFunction));
    hash = combineHash(hash, hashValue(animationDelay));
    hash = combineHash(hash, hashValue(animationIterationCount));
    hash = combineHash(hash, hashValue(animationDirection));
    hash = combineHash(hash, hashValue(animationFillMode));
    hash = combineHash(hash, hashValue(animationPlayState));
    hash = combineHash(hash, hashValue(animationComposition));
    hash = combineHash(hash, hashValue(animationTimeline));
    hash = combineHash(hash, hashValue(animationRangeStart));
    hash = combineHash(hash, hashValue(animationRangeEnd));
    hash = combineHash(hash, hashValue(scrollTimelineName));
    hash = combineHash(hash, hashValue(scrollTimelineAxis));
    hash = combineHash(hash, hashValue(viewTimelineName));
    hash = combineHash(hash, hashValue(viewTimelineAxis));
    hash = combineHash(hash, hashValue(viewTimelineInset));
    hash = combineHash(hash, hashValue(timelineScope));
    hash = combineHash(hash, hashValue(viewTransitionName));
    hash = combineHash(hash, hashValue(viewTransitionClass));
    hash = combineHash(hash, hashValue(objectViewBox));
    hash = combineHash(hash, hashValue(scrollBehavior));
    hash = combineHash(hash, hashValue(overscrollBehaviorX));
    hash = combineHash(hash, hashValue(overscrollBehaviorY));
    hash = combineHash(hash, hashValue(scrollSnapType));
    hash = combineHash(hash, hashValue(scrollSnapAlign));
    hash = combineHash(hash, hashValue(scrollSnapStop));
    hash = combineHash(hash, hashValue(scrollMarginTop));
    hash = combineHash(hash, hashValue(scrollMarginRight));
    hash = combineHash(hash, hashValue(scrollMarginBottom));
    hash = combineHash(hash, hashValue(scrollMarginLeft));
    hash = combineHash(hash, hashValue(scrollPaddingTop));
    hash = combineHash(hash, hashValue(scrollPaddingRight));
    hash = combineHash(hash, hashValue(scrollPaddingBottom));
    hash = combineHash(hash, hashValue(scrollPaddingLeft));
    hash = combineHash(hash, hashValue(touchAction));
    hash = combineHash(hash, hashValue(anchorName));
    hash = combineHash(hash, hashValue(anchorScope));
    hash = combineHash(hash, hashValue(positionAnchor));
    hash = combineHash(hash, hashValue(positionArea));
    hash = combineHash(hash, hashValue(positionTryFallbacks));
    hash = combineHash(hash, hashValue(positionTryOrder));
    hash = combineHash(hash, hashValue(positionVisibility));
    hash = combineHash(hash, hashValue(initialLetter));
    hash = combineHash(hash, hashValue(baselineSource));
    return hash;
}

void StyleRareData::destroy(StyleRareData* data)
{
    destroyAt(data);
    memory::deallocate(Pool::Style, data, sizeof(StyleRareData));
}

StyleRareData* StyleRareData::create()
{
    return constructAt<StyleRareData>(memory::allocate(Pool::Style, sizeof(StyleRareData)));
}

StyleRareData* StyleRareData::clone(const StyleRareData& data)
{
    StyleRareData* copy = constructAt<StyleRareData>(memory::allocate(Pool::Style, sizeof(StyleRareData)), data);
    copy->refCount = 1;
    copy->cachedHash = 0;
    return copy;
}

bool StyleSvgData::equals(const StyleSvgData& other) const
{
    return maskType == other.maskType
        && vectorEffect == other.vectorEffect
        && alignmentBaseline == other.alignmentBaseline
        && baselineShift == other.baselineShift
        && stopColor == other.stopColor
        && stopOpacity == other.stopOpacity
        && floodColor == other.floodColor
        && floodOpacity == other.floodOpacity
        && lightingColor == other.lightingColor
        && x == other.x
        && y == other.y
        && cx == other.cx
        && cy == other.cy
        && r == other.r
        && rx == other.rx
        && ry == other.ry
        && d == other.d;
}

u32 StyleSvgData::computeHash() const
{
    u32 hash = 2654435763u;
    hash = combineHash(hash, hashValue(maskType));
    hash = combineHash(hash, hashValue(vectorEffect));
    hash = combineHash(hash, hashValue(alignmentBaseline));
    hash = combineHash(hash, hashValue(baselineShift));
    hash = combineHash(hash, hashValue(stopColor));
    hash = combineHash(hash, hashValue(stopOpacity));
    hash = combineHash(hash, hashValue(floodColor));
    hash = combineHash(hash, hashValue(floodOpacity));
    hash = combineHash(hash, hashValue(lightingColor));
    hash = combineHash(hash, hashValue(x));
    hash = combineHash(hash, hashValue(y));
    hash = combineHash(hash, hashValue(cx));
    hash = combineHash(hash, hashValue(cy));
    hash = combineHash(hash, hashValue(r));
    hash = combineHash(hash, hashValue(rx));
    hash = combineHash(hash, hashValue(ry));
    hash = combineHash(hash, hashValue(d));
    return hash;
}

void StyleSvgData::destroy(StyleSvgData* data)
{
    destroyAt(data);
    memory::deallocate(Pool::Style, data, sizeof(StyleSvgData));
}

StyleSvgData* StyleSvgData::create()
{
    return constructAt<StyleSvgData>(memory::allocate(Pool::Style, sizeof(StyleSvgData)));
}

StyleSvgData* StyleSvgData::clone(const StyleSvgData& data)
{
    StyleSvgData* copy = constructAt<StyleSvgData>(memory::allocate(Pool::Style, sizeof(StyleSvgData)), data);
    copy->refCount = 1;
    copy->cachedHash = 0;
    return copy;
}

const PropertyStorage kPropertyStorage[css::kLonghandCount] = {
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, display)) },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, position)) },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, floating)) },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, clear)) },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, boxSizing)) },
    { StyleGroup::Surround, StorageKind::Length, static_cast<u16>(offsetof(StyleSurroundData, top)) },
    { StyleGroup::Surround, StorageKind::Length, static_cast<u16>(offsetof(StyleSurroundData, right)) },
    { StyleGroup::Surround, StorageKind::Length, static_cast<u16>(offsetof(StyleSurroundData, bottom)) },
    { StyleGroup::Surround, StorageKind::Length, static_cast<u16>(offsetof(StyleSurroundData, left)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Box, StorageKind::Length, static_cast<u16>(offsetof(StyleBoxData, width)) },
    { StyleGroup::Box, StorageKind::Length, static_cast<u16>(offsetof(StyleBoxData, height)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Box, StorageKind::Length, static_cast<u16>(offsetof(StyleBoxData, minWidth)) },
    { StyleGroup::Box, StorageKind::Length, static_cast<u16>(offsetof(StyleBoxData, minHeight)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Box, StorageKind::Length, static_cast<u16>(offsetof(StyleBoxData, maxWidth)) },
    { StyleGroup::Box, StorageKind::Length, static_cast<u16>(offsetof(StyleBoxData, maxHeight)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Surround, StorageKind::Length, static_cast<u16>(offsetof(StyleSurroundData, marginTop)) },
    { StyleGroup::Surround, StorageKind::Length, static_cast<u16>(offsetof(StyleSurroundData, marginRight)) },
    { StyleGroup::Surround, StorageKind::Length, static_cast<u16>(offsetof(StyleSurroundData, marginBottom)) },
    { StyleGroup::Surround, StorageKind::Length, static_cast<u16>(offsetof(StyleSurroundData, marginLeft)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Surround, StorageKind::Length, static_cast<u16>(offsetof(StyleSurroundData, paddingTop)) },
    { StyleGroup::Surround, StorageKind::Length, static_cast<u16>(offsetof(StyleSurroundData, paddingRight)) },
    { StyleGroup::Surround, StorageKind::Length, static_cast<u16>(offsetof(StyleSurroundData, paddingBottom)) },
    { StyleGroup::Surround, StorageKind::Length, static_cast<u16>(offsetof(StyleSurroundData, paddingLeft)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Border, StorageKind::Length, static_cast<u16>(offsetof(StyleBorderData, borderTopWidth)) },
    { StyleGroup::Border, StorageKind::Length, static_cast<u16>(offsetof(StyleBorderData, borderRightWidth)) },
    { StyleGroup::Border, StorageKind::Length, static_cast<u16>(offsetof(StyleBorderData, borderBottomWidth)) },
    { StyleGroup::Border, StorageKind::Length, static_cast<u16>(offsetof(StyleBorderData, borderLeftWidth)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Border, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBorderData, borderTopStyle)) },
    { StyleGroup::Border, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBorderData, borderRightStyle)) },
    { StyleGroup::Border, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBorderData, borderBottomStyle)) },
    { StyleGroup::Border, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBorderData, borderLeftStyle)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Border, StorageKind::Color, static_cast<u16>(offsetof(StyleBorderData, borderTopColor)) },
    { StyleGroup::Border, StorageKind::Color, static_cast<u16>(offsetof(StyleBorderData, borderRightColor)) },
    { StyleGroup::Border, StorageKind::Color, static_cast<u16>(offsetof(StyleBorderData, borderBottomColor)) },
    { StyleGroup::Border, StorageKind::Color, static_cast<u16>(offsetof(StyleBorderData, borderLeftColor)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Border, StorageKind::LengthPair, static_cast<u16>(offsetof(StyleBorderData, borderTopLeftRadius)) },
    { StyleGroup::Border, StorageKind::LengthPair, static_cast<u16>(offsetof(StyleBorderData, borderTopRightRadius)) },
    { StyleGroup::Border, StorageKind::LengthPair, static_cast<u16>(offsetof(StyleBorderData, borderBottomRightRadius)) },
    { StyleGroup::Border, StorageKind::LengthPair, static_cast<u16>(offsetof(StyleBorderData, borderBottomLeftRadius)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Border, StorageKind::Tree, static_cast<u16>(offsetof(StyleBorderData, borderImageSource)) },
    { StyleGroup::Border, StorageKind::Tree, static_cast<u16>(offsetof(StyleBorderData, borderImageSlice)) },
    { StyleGroup::Border, StorageKind::Tree, static_cast<u16>(offsetof(StyleBorderData, borderImageWidth)) },
    { StyleGroup::Border, StorageKind::Tree, static_cast<u16>(offsetof(StyleBorderData, borderImageOutset)) },
    { StyleGroup::Border, StorageKind::Tree, static_cast<u16>(offsetof(StyleBorderData, borderImageRepeat)) },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, overflowX)) },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, overflowY)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Box, StorageKind::Tree, static_cast<u16>(offsetof(StyleBoxData, overflowClipMargin)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, overflowAnchor)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, scrollbarGutter)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, scrollbarWidth)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, scrollbarColor)) },
    { StyleGroup::Box, StorageKind::Integer, static_cast<u16>(offsetof(StyleBoxData, zIndex)) },
    { StyleGroup::Box, StorageKind::Length, static_cast<u16>(offsetof(StyleBoxData, verticalAlign)) },
    { StyleGroup::Visual, StorageKind::Number, static_cast<u16>(offsetof(StyleVisualData, opacity)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, visibility)) },
    { StyleGroup::Text, StorageKind::Color, static_cast<u16>(offsetof(StyleTextData, color)) },
    { StyleGroup::Background, StorageKind::Color, static_cast<u16>(offsetof(StyleBackgroundData, backgroundColor)) },
    { StyleGroup::Background, StorageKind::Tree, static_cast<u16>(offsetof(StyleBackgroundData, backgroundImage)) },
    { StyleGroup::Background, StorageKind::Tree, static_cast<u16>(offsetof(StyleBackgroundData, backgroundPositionX)) },
    { StyleGroup::Background, StorageKind::Tree, static_cast<u16>(offsetof(StyleBackgroundData, backgroundPositionY)) },
    { StyleGroup::Background, StorageKind::Tree, static_cast<u16>(offsetof(StyleBackgroundData, backgroundSize)) },
    { StyleGroup::Background, StorageKind::Tree, static_cast<u16>(offsetof(StyleBackgroundData, backgroundRepeat)) },
    { StyleGroup::Background, StorageKind::Tree, static_cast<u16>(offsetof(StyleBackgroundData, backgroundAttachment)) },
    { StyleGroup::Background, StorageKind::Tree, static_cast<u16>(offsetof(StyleBackgroundData, backgroundOrigin)) },
    { StyleGroup::Background, StorageKind::Tree, static_cast<u16>(offsetof(StyleBackgroundData, backgroundClip)) },
    { StyleGroup::Background, StorageKind::Tree, static_cast<u16>(offsetof(StyleBackgroundData, backgroundBlendMode)) },
    { StyleGroup::Background, StorageKind::Tree, static_cast<u16>(offsetof(StyleBackgroundData, boxShadow)) },
    { StyleGroup::Border, StorageKind::Length, static_cast<u16>(offsetof(StyleBorderData, outlineWidth)) },
    { StyleGroup::Border, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBorderData, outlineStyle)) },
    { StyleGroup::Border, StorageKind::Color, static_cast<u16>(offsetof(StyleBorderData, outlineColor)) },
    { StyleGroup::Border, StorageKind::Length, static_cast<u16>(offsetof(StyleBorderData, outlineOffset)) },
    { StyleGroup::Font, StorageKind::Tree, static_cast<u16>(offsetof(StyleFontData, fontFamily)) },
    { StyleGroup::Font, StorageKind::Float, static_cast<u16>(offsetof(StyleFontData, fontSize)) },
    { StyleGroup::Font, StorageKind::Tree, static_cast<u16>(offsetof(StyleFontData, fontStyle)) },
    { StyleGroup::Font, StorageKind::Float, static_cast<u16>(offsetof(StyleFontData, fontWeight)) },
    { StyleGroup::Font, StorageKind::Float, static_cast<u16>(offsetof(StyleFontData, fontStretch)) },
    { StyleGroup::Font, StorageKind::Keyword, static_cast<u16>(offsetof(StyleFontData, fontVariantCaps)) },
    { StyleGroup::Font, StorageKind::Tree, static_cast<u16>(offsetof(StyleFontData, fontVariantNumeric)) },
    { StyleGroup::Font, StorageKind::Tree, static_cast<u16>(offsetof(StyleFontData, fontVariantLigatures)) },
    { StyleGroup::Font, StorageKind::Tree, static_cast<u16>(offsetof(StyleFontData, fontVariantEastAsian)) },
    { StyleGroup::Font, StorageKind::Tree, static_cast<u16>(offsetof(StyleFontData, fontVariantAlternates)) },
    { StyleGroup::Font, StorageKind::Keyword, static_cast<u16>(offsetof(StyleFontData, fontVariantPosition)) },
    { StyleGroup::Font, StorageKind::Keyword, static_cast<u16>(offsetof(StyleFontData, fontVariantEmoji)) },
    { StyleGroup::Font, StorageKind::Tree, static_cast<u16>(offsetof(StyleFontData, fontFeatureSettings)) },
    { StyleGroup::Font, StorageKind::Tree, static_cast<u16>(offsetof(StyleFontData, fontVariationSettings)) },
    { StyleGroup::Font, StorageKind::Keyword, static_cast<u16>(offsetof(StyleFontData, fontKerning)) },
    { StyleGroup::Font, StorageKind::Keyword, static_cast<u16>(offsetof(StyleFontData, fontOpticalSizing)) },
    { StyleGroup::Font, StorageKind::Keyword, static_cast<u16>(offsetof(StyleFontData, fontSynthesisWeight)) },
    { StyleGroup::Font, StorageKind::Keyword, static_cast<u16>(offsetof(StyleFontData, fontSynthesisStyle)) },
    { StyleGroup::Font, StorageKind::Keyword, static_cast<u16>(offsetof(StyleFontData, fontSynthesisSmallCaps)) },
    { StyleGroup::Font, StorageKind::Keyword, static_cast<u16>(offsetof(StyleFontData, fontSynthesisPosition)) },
    { StyleGroup::Font, StorageKind::Tree, static_cast<u16>(offsetof(StyleFontData, fontSizeAdjust)) },
    { StyleGroup::Font, StorageKind::Tree, static_cast<u16>(offsetof(StyleFontData, fontPalette)) },
    { StyleGroup::Font, StorageKind::Tree, static_cast<u16>(offsetof(StyleFontData, fontLanguageOverride)) },
    { StyleGroup::Text, StorageKind::Length, static_cast<u16>(offsetof(StyleTextData, lineHeight)) },
    { StyleGroup::Text, StorageKind::Length, static_cast<u16>(offsetof(StyleTextData, letterSpacing)) },
    { StyleGroup::Text, StorageKind::Length, static_cast<u16>(offsetof(StyleTextData, wordSpacing)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, textAlign)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, textAlignLast)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, textJustify)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, textIndent)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, textTransform)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, whiteSpaceCollapse)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, textWrapMode)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, textWrapStyle)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, wordBreak)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, overflowWrap)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, lineBreak)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, hyphens)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, hyphenateCharacter)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, hyphenateLimitChars)) },
    { StyleGroup::Text, StorageKind::Length, static_cast<u16>(offsetof(StyleTextData, tabSize)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, textShadow)) },
    { StyleGroup::Box, StorageKind::Tree, static_cast<u16>(offsetof(StyleBoxData, textDecorationLine)) },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, textDecorationStyle)) },
    { StyleGroup::Box, StorageKind::Color, static_cast<u16>(offsetof(StyleBoxData, textDecorationColor)) },
    { StyleGroup::Box, StorageKind::Length, static_cast<u16>(offsetof(StyleBoxData, textDecorationThickness)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, textDecorationSkipInk)) },
    { StyleGroup::Text, StorageKind::Length, static_cast<u16>(offsetof(StyleTextData, textUnderlineOffset)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, textUnderlinePosition)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, textEmphasisStyle)) },
    { StyleGroup::Text, StorageKind::Color, static_cast<u16>(offsetof(StyleTextData, textEmphasisColor)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, textEmphasisPosition)) },
    { StyleGroup::Box, StorageKind::Tree, static_cast<u16>(offsetof(StyleBoxData, textOverflow)) },
    { StyleGroup::Font, StorageKind::Keyword, static_cast<u16>(offsetof(StyleFontData, textRendering)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, textOrientation)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, textCombineUpright)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, textSpacingTrim)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, textAutospace)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, textBoxTrim)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, textBoxEdge)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, direction)) },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, unicodeBidi)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, writingMode)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, webkitTextSecurity)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, webkitUserModify)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, webkitUserDrag)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, listStyleType)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, listStylePosition)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, listStyleImage)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, quotes)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, content)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, counterReset)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, counterIncrement)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, counterSet)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, cursor)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, pointerEvents)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, userSelect)) },
    { StyleGroup::Text, StorageKind::Color, static_cast<u16>(offsetof(StyleTextData, caretColor)) },
    { StyleGroup::Text, StorageKind::Color, static_cast<u16>(offsetof(StyleTextData, accentColor)) },
    { StyleGroup::Text, StorageKind::Tree, static_cast<u16>(offsetof(StyleTextData, colorScheme)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, appearance)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, resize)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, fieldSizing)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, interpolateSize)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, forcedColorAdjust)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, printColorAdjust)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, imageRendering)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, imageOrientation)) },
    { StyleGroup::Text, StorageKind::Color, static_cast<u16>(offsetof(StyleTextData, webkitTapHighlightColor)) },
    { StyleGroup::Text, StorageKind::Color, static_cast<u16>(offsetof(StyleTextData, webkitTextFillColor)) },
    { StyleGroup::Text, StorageKind::Length, static_cast<u16>(offsetof(StyleTextData, webkitTextStrokeWidth)) },
    { StyleGroup::Text, StorageKind::Color, static_cast<u16>(offsetof(StyleTextData, webkitTextStrokeColor)) },
    { StyleGroup::Font, StorageKind::Keyword, static_cast<u16>(offsetof(StyleFontData, webkitFontSmoothing)) },
    { StyleGroup::Text, StorageKind::Length, static_cast<u16>(offsetof(StyleTextData, textSizeAdjust)) },
    { StyleGroup::Box, StorageKind::Number, static_cast<u16>(offsetof(StyleBoxData, zoom)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, borderCollapse)) },
    { StyleGroup::Text, StorageKind::LengthPair, static_cast<u16>(offsetof(StyleTextData, borderSpacing)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, captionSide)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, emptyCells)) },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, tableLayout)) },
    { StyleGroup::Layout, StorageKind::Keyword, static_cast<u16>(offsetof(StyleLayoutData, flexDirection)) },
    { StyleGroup::Layout, StorageKind::Keyword, static_cast<u16>(offsetof(StyleLayoutData, flexWrap)) },
    { StyleGroup::Layout, StorageKind::Number, static_cast<u16>(offsetof(StyleLayoutData, flexGrow)) },
    { StyleGroup::Layout, StorageKind::Number, static_cast<u16>(offsetof(StyleLayoutData, flexShrink)) },
    { StyleGroup::Layout, StorageKind::Length, static_cast<u16>(offsetof(StyleLayoutData, flexBasis)) },
    { StyleGroup::Layout, StorageKind::Integer, static_cast<u16>(offsetof(StyleLayoutData, order)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, justifyContent)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, alignContent)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, alignItems)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, justifyItems)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, alignSelf)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, justifySelf)) },
    { StyleGroup::Layout, StorageKind::Length, static_cast<u16>(offsetof(StyleLayoutData, rowGap)) },
    { StyleGroup::Layout, StorageKind::Length, static_cast<u16>(offsetof(StyleLayoutData, columnGap)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, gridTemplateColumns)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, gridTemplateRows)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, gridTemplateAreas)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, gridAutoColumns)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, gridAutoRows)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, gridAutoFlow)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, gridRowStart)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, gridRowEnd)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, gridColumnStart)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, gridColumnEnd)) },
    { StyleGroup::Layout, StorageKind::Integer, static_cast<u16>(offsetof(StyleLayoutData, columnCount)) },
    { StyleGroup::Layout, StorageKind::Length, static_cast<u16>(offsetof(StyleLayoutData, columnWidth)) },
    { StyleGroup::Layout, StorageKind::Length, static_cast<u16>(offsetof(StyleLayoutData, columnRuleWidth)) },
    { StyleGroup::Layout, StorageKind::Keyword, static_cast<u16>(offsetof(StyleLayoutData, columnRuleStyle)) },
    { StyleGroup::Layout, StorageKind::Color, static_cast<u16>(offsetof(StyleLayoutData, columnRuleColor)) },
    { StyleGroup::Layout, StorageKind::Keyword, static_cast<u16>(offsetof(StyleLayoutData, columnSpan)) },
    { StyleGroup::Layout, StorageKind::Keyword, static_cast<u16>(offsetof(StyleLayoutData, columnFill)) },
    { StyleGroup::Layout, StorageKind::Keyword, static_cast<u16>(offsetof(StyleLayoutData, breakBefore)) },
    { StyleGroup::Layout, StorageKind::Keyword, static_cast<u16>(offsetof(StyleLayoutData, breakAfter)) },
    { StyleGroup::Layout, StorageKind::Keyword, static_cast<u16>(offsetof(StyleLayoutData, breakInside)) },
    { StyleGroup::Text, StorageKind::Integer, static_cast<u16>(offsetof(StyleTextData, orphans)) },
    { StyleGroup::Text, StorageKind::Integer, static_cast<u16>(offsetof(StyleTextData, widows)) },
    { StyleGroup::Layout, StorageKind::Tree, static_cast<u16>(offsetof(StyleLayoutData, page)) },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, boxDecorationBreak)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, transform)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, transformOrigin)) },
    { StyleGroup::Visual, StorageKind::Keyword, static_cast<u16>(offsetof(StyleVisualData, transformBox)) },
    { StyleGroup::Visual, StorageKind::Keyword, static_cast<u16>(offsetof(StyleVisualData, transformStyle)) },
    { StyleGroup::Visual, StorageKind::Keyword, static_cast<u16>(offsetof(StyleVisualData, backfaceVisibility)) },
    { StyleGroup::Visual, StorageKind::Length, static_cast<u16>(offsetof(StyleVisualData, perspective)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, perspectiveOrigin)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, translate)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, rotate)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, scale)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, offsetPath)) },
    { StyleGroup::Visual, StorageKind::Length, static_cast<u16>(offsetof(StyleVisualData, offsetDistance)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, offsetRotate)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, offsetAnchor)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, offsetPosition)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, transitionProperty)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, transitionDuration)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, transitionTimingFunction)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, transitionDelay)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, transitionBehavior)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, animationName)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, animationDuration)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, animationTimingFunction)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, animationDelay)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, animationIterationCount)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, animationDirection)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, animationFillMode)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, animationPlayState)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, animationComposition)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, animationTimeline)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, animationRangeStart)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, animationRangeEnd)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, scrollTimelineName)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, scrollTimelineAxis)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, viewTimelineName)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, viewTimelineAxis)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, viewTimelineInset)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, timelineScope)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, viewTransitionName)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, viewTransitionClass)) },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, objectFit)) },
    { StyleGroup::Box, StorageKind::Tree, static_cast<u16>(offsetof(StyleBoxData, objectPosition)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, objectViewBox)) },
    { StyleGroup::Box, StorageKind::Tree, static_cast<u16>(offsetof(StyleBoxData, aspectRatio)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, filter)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, backdropFilter)) },
    { StyleGroup::Visual, StorageKind::Keyword, static_cast<u16>(offsetof(StyleVisualData, mixBlendMode)) },
    { StyleGroup::Visual, StorageKind::Keyword, static_cast<u16>(offsetof(StyleVisualData, isolation)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, clipPath)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, clip)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, maskImage)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, maskMode)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, maskRepeat)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, maskPositionX)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, maskPositionY)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, maskClip)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, maskOrigin)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, maskSize)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, maskComposite)) },
    { StyleGroup::Svg, StorageKind::Keyword, static_cast<u16>(offsetof(StyleSvgData, maskType)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, shapeOutside)) },
    { StyleGroup::Visual, StorageKind::Length, static_cast<u16>(offsetof(StyleVisualData, shapeMargin)) },
    { StyleGroup::Visual, StorageKind::Number, static_cast<u16>(offsetof(StyleVisualData, shapeImageThreshold)) },
    { StyleGroup::Box, StorageKind::Tree, static_cast<u16>(offsetof(StyleBoxData, contain)) },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, contentVisibility)) },
    { StyleGroup::Box, StorageKind::Tree, static_cast<u16>(offsetof(StyleBoxData, containIntrinsicWidth)) },
    { StyleGroup::Box, StorageKind::Tree, static_cast<u16>(offsetof(StyleBoxData, containIntrinsicHeight)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Box, StorageKind::Keyword, static_cast<u16>(offsetof(StyleBoxData, containerType)) },
    { StyleGroup::Box, StorageKind::Tree, static_cast<u16>(offsetof(StyleBoxData, containerName)) },
    { StyleGroup::Visual, StorageKind::Tree, static_cast<u16>(offsetof(StyleVisualData, willChange)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, scrollBehavior)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, overscrollBehaviorX)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, overscrollBehaviorY)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, scrollSnapType)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, scrollSnapAlign)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, scrollSnapStop)) },
    { StyleGroup::Rare, StorageKind::Length, static_cast<u16>(offsetof(StyleRareData, scrollMarginTop)) },
    { StyleGroup::Rare, StorageKind::Length, static_cast<u16>(offsetof(StyleRareData, scrollMarginRight)) },
    { StyleGroup::Rare, StorageKind::Length, static_cast<u16>(offsetof(StyleRareData, scrollMarginBottom)) },
    { StyleGroup::Rare, StorageKind::Length, static_cast<u16>(offsetof(StyleRareData, scrollMarginLeft)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Rare, StorageKind::Length, static_cast<u16>(offsetof(StyleRareData, scrollPaddingTop)) },
    { StyleGroup::Rare, StorageKind::Length, static_cast<u16>(offsetof(StyleRareData, scrollPaddingRight)) },
    { StyleGroup::Rare, StorageKind::Length, static_cast<u16>(offsetof(StyleRareData, scrollPaddingBottom)) },
    { StyleGroup::Rare, StorageKind::Length, static_cast<u16>(offsetof(StyleRareData, scrollPaddingLeft)) },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::None, StorageKind::Keyword, 0 },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, touchAction)) },
    { StyleGroup::Layout, StorageKind::Integer, static_cast<u16>(offsetof(StyleLayoutData, webkitLineClamp)) },
    { StyleGroup::Layout, StorageKind::Keyword, static_cast<u16>(offsetof(StyleLayoutData, webkitBoxOrient)) },
    { StyleGroup::Layout, StorageKind::Keyword, static_cast<u16>(offsetof(StyleLayoutData, webkitBoxAlign)) },
    { StyleGroup::Layout, StorageKind::Keyword, static_cast<u16>(offsetof(StyleLayoutData, webkitBoxPack)) },
    { StyleGroup::Layout, StorageKind::Number, static_cast<u16>(offsetof(StyleLayoutData, webkitBoxFlex)) },
    { StyleGroup::Layout, StorageKind::Integer, static_cast<u16>(offsetof(StyleLayoutData, webkitBoxOrdinalGroup)) },
    { StyleGroup::Layout, StorageKind::Keyword, static_cast<u16>(offsetof(StyleLayoutData, webkitBoxDirection)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, anchorName)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, anchorScope)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, positionAnchor)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, positionArea)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, positionTryFallbacks)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, positionTryOrder)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, positionVisibility)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, rubyPosition)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, rubyAlign)) },
    { StyleGroup::Font, StorageKind::Tree, static_cast<u16>(offsetof(StyleFontData, mathDepth)) },
    { StyleGroup::Font, StorageKind::Keyword, static_cast<u16>(offsetof(StyleFontData, mathStyle)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, mathShift)) },
    { StyleGroup::Rare, StorageKind::Tree, static_cast<u16>(offsetof(StyleRareData, initialLetter)) },
    { StyleGroup::Text, StorageKind::Keyword, static_cast<u16>(offsetof(StyleTextData, dynamicRangeLimit)) },
    { StyleGroup::SvgInherited, StorageKind::Tree, static_cast<u16>(offsetof(StyleSvgInheritedData, fill)) },
    { StyleGroup::SvgInherited, StorageKind::Number, static_cast<u16>(offsetof(StyleSvgInheritedData, fillOpacity)) },
    { StyleGroup::SvgInherited, StorageKind::Keyword, static_cast<u16>(offsetof(StyleSvgInheritedData, fillRule)) },
    { StyleGroup::SvgInherited, StorageKind::Tree, static_cast<u16>(offsetof(StyleSvgInheritedData, stroke)) },
    { StyleGroup::SvgInherited, StorageKind::Length, static_cast<u16>(offsetof(StyleSvgInheritedData, strokeWidth)) },
    { StyleGroup::SvgInherited, StorageKind::Number, static_cast<u16>(offsetof(StyleSvgInheritedData, strokeOpacity)) },
    { StyleGroup::SvgInherited, StorageKind::Keyword, static_cast<u16>(offsetof(StyleSvgInheritedData, strokeLinecap)) },
    { StyleGroup::SvgInherited, StorageKind::Keyword, static_cast<u16>(offsetof(StyleSvgInheritedData, strokeLinejoin)) },
    { StyleGroup::SvgInherited, StorageKind::Number, static_cast<u16>(offsetof(StyleSvgInheritedData, strokeMiterlimit)) },
    { StyleGroup::SvgInherited, StorageKind::Tree, static_cast<u16>(offsetof(StyleSvgInheritedData, strokeDasharray)) },
    { StyleGroup::SvgInherited, StorageKind::Length, static_cast<u16>(offsetof(StyleSvgInheritedData, strokeDashoffset)) },
    { StyleGroup::SvgInherited, StorageKind::Tree, static_cast<u16>(offsetof(StyleSvgInheritedData, markerStart)) },
    { StyleGroup::SvgInherited, StorageKind::Tree, static_cast<u16>(offsetof(StyleSvgInheritedData, markerMid)) },
    { StyleGroup::SvgInherited, StorageKind::Tree, static_cast<u16>(offsetof(StyleSvgInheritedData, markerEnd)) },
    { StyleGroup::SvgInherited, StorageKind::Tree, static_cast<u16>(offsetof(StyleSvgInheritedData, paintOrder)) },
    { StyleGroup::Svg, StorageKind::Keyword, static_cast<u16>(offsetof(StyleSvgData, vectorEffect)) },
    { StyleGroup::SvgInherited, StorageKind::Keyword, static_cast<u16>(offsetof(StyleSvgInheritedData, clipRule)) },
    { StyleGroup::SvgInherited, StorageKind::Keyword, static_cast<u16>(offsetof(StyleSvgInheritedData, colorInterpolation)) },
    { StyleGroup::SvgInherited, StorageKind::Keyword, static_cast<u16>(offsetof(StyleSvgInheritedData, colorInterpolationFilters)) },
    { StyleGroup::SvgInherited, StorageKind::Keyword, static_cast<u16>(offsetof(StyleSvgInheritedData, shapeRendering)) },
    { StyleGroup::SvgInherited, StorageKind::Keyword, static_cast<u16>(offsetof(StyleSvgInheritedData, textAnchor)) },
    { StyleGroup::SvgInherited, StorageKind::Keyword, static_cast<u16>(offsetof(StyleSvgInheritedData, dominantBaseline)) },
    { StyleGroup::Svg, StorageKind::Keyword, static_cast<u16>(offsetof(StyleSvgData, alignmentBaseline)) },
    { StyleGroup::Svg, StorageKind::Length, static_cast<u16>(offsetof(StyleSvgData, baselineShift)) },
    { StyleGroup::Rare, StorageKind::Keyword, static_cast<u16>(offsetof(StyleRareData, baselineSource)) },
    { StyleGroup::Svg, StorageKind::Color, static_cast<u16>(offsetof(StyleSvgData, stopColor)) },
    { StyleGroup::Svg, StorageKind::Number, static_cast<u16>(offsetof(StyleSvgData, stopOpacity)) },
    { StyleGroup::Svg, StorageKind::Color, static_cast<u16>(offsetof(StyleSvgData, floodColor)) },
    { StyleGroup::Svg, StorageKind::Number, static_cast<u16>(offsetof(StyleSvgData, floodOpacity)) },
    { StyleGroup::Svg, StorageKind::Color, static_cast<u16>(offsetof(StyleSvgData, lightingColor)) },
    { StyleGroup::Svg, StorageKind::Length, static_cast<u16>(offsetof(StyleSvgData, x)) },
    { StyleGroup::Svg, StorageKind::Length, static_cast<u16>(offsetof(StyleSvgData, y)) },
    { StyleGroup::Svg, StorageKind::Length, static_cast<u16>(offsetof(StyleSvgData, cx)) },
    { StyleGroup::Svg, StorageKind::Length, static_cast<u16>(offsetof(StyleSvgData, cy)) },
    { StyleGroup::Svg, StorageKind::Length, static_cast<u16>(offsetof(StyleSvgData, r)) },
    { StyleGroup::Svg, StorageKind::Length, static_cast<u16>(offsetof(StyleSvgData, rx)) },
    { StyleGroup::Svg, StorageKind::Length, static_cast<u16>(offsetof(StyleSvgData, ry)) },
    { StyleGroup::Svg, StorageKind::Tree, static_cast<u16>(offsetof(StyleSvgData, d)) },
};

}
