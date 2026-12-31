#include "layout/layout_context.h"

#include "text/sfnt.h"

namespace mh::layout {

namespace {

using css::ValueKind;
using style::Value;

void addFeatures(const Value* value, text::FontDescription& description)
{
    if (!value || value->kind != ValueKind::List)
        return;
    for (u32 index = 0; index < value->count; ++index) {
        const Value& entry = value->items()[index];
        const Value* parts = entry.kind == ValueKind::List ? entry.items() : &entry;
        u32 count = entry.kind == ValueKind::List ? entry.count : 1;
        if (!count || parts[0].kind != ValueKind::String || parts[0].count != 4)
            continue;
        StringView tag = parts[0].text();
        u32 setting = 1;
        if (count > 1) {
            if (parts[1].kind == ValueKind::Integer)
                setting = static_cast<u32>(parts[1].integer);
            else if (parts[1].kind == ValueKind::Number)
                setting = static_cast<u32>(parts[1].number);
            else if (parts[1].isKeyword(css::Keyword::Off))
                setting = 0;
        }
        description.addFeature(text::makeTag(tag[0], tag[1], tag[2], tag[3]), setting);
    }
}

void addVariations(const Value* value, text::FontDescription& description)
{
    if (!value || value->kind != ValueKind::List)
        return;
    for (u32 index = 0; index < value->count; ++index) {
        const Value& entry = value->items()[index];
        if (entry.kind != ValueKind::List || entry.count < 2 || entry.items()[0].kind != ValueKind::String || entry.items()[0].count != 4)
            continue;
        StringView tag = entry.items()[0].text();
        const Value& amount = entry.items()[1];
        float number = amount.kind == ValueKind::Integer ? static_cast<float>(amount.integer) : amount.number;
        description.addVariation(text::makeTag(tag[0], tag[1], tag[2], tag[3]), number);
    }
}

bool hasKeyword(const Value* value, Keyword keyword)
{
    if (!value)
        return false;
    if (value->isKeyword(keyword))
        return true;
    if (value->kind != ValueKind::List)
        return false;
    for (u32 index = 0; index < value->count; ++index) {
        if (value->items()[index].isKeyword(keyword))
            return true;
    }
    return false;
}

text::GenericFamily genericFor(Keyword keyword, bool& known)
{
    known = true;
    switch (keyword) {
    case Keyword::Serif:
        return text::GenericFamily::Serif;
    case Keyword::SansSerif:
        return text::GenericFamily::SansSerif;
    case Keyword::Monospace:
        return text::GenericFamily::Monospace;
    case Keyword::Cursive:
        return text::GenericFamily::Cursive;
    case Keyword::Fantasy:
        return text::GenericFamily::Fantasy;
    case Keyword::SystemUi:
        return text::GenericFamily::SystemUi;
    case Keyword::UiSerif:
        return text::GenericFamily::UiSerif;
    case Keyword::UiSansSerif:
        return text::GenericFamily::UiSansSerif;
    case Keyword::UiMonospace:
        return text::GenericFamily::UiMonospace;
    case Keyword::UiRounded:
        return text::GenericFamily::UiRounded;
    case Keyword::Emoji:
        return text::GenericFamily::Emoji;
    case Keyword::Math:
        return text::GenericFamily::Math;
    case Keyword::Fangsong:
        return text::GenericFamily::Fangsong;
    default:
        known = false;
        return text::GenericFamily::SansSerif;
    }
}

}

void describeFont(const ComputedStyle& style, text::FontDescription& description)
{
    describeFont(style.font(), description);
}

void describeFont(const style::StyleFontData& font, text::FontDescription& description)
{
    description = text::FontDescription();
    if (const Value* families = font.fontFamily.get()) {
        const Value* items = families->kind == ValueKind::List ? families->items() : families;
        u32 count = families->kind == ValueKind::List ? families->count : 1;
        for (u32 index = 0; index < count; ++index) {
            const Value& item = items[index];
            if (item.kind == ValueKind::String || item.kind == ValueKind::CustomIdent) {
                description.addFamily(item.text());
            } else if (item.isKeyword()) {
                bool known;
                text::GenericFamily generic = genericFor(item.keywordValue(), known);
                if (known)
                    description.addGeneric(generic);
            }
        }
    }
    if (!description.familyCount)
        description.addGeneric(text::GenericFamily::Serif);
    description.size = font.fontSize;
    description.request.weight = font.fontWeight;
    description.request.stretch = font.fontStretch;
    if (const Value* slope = font.fontStyle.get()) {
        if (slope->isKeyword(Keyword::Italic)) {
            description.request.slope = text::FontSlope::Italic;
        } else if (slope->isKeyword(Keyword::Oblique)) {
            description.request.slope = text::FontSlope::Oblique;
            description.request.obliqueAngle = 14;
        } else if (slope->kind == ValueKind::List && slope->count == 2) {
            description.request.slope = text::FontSlope::Oblique;
            description.request.obliqueAngle = slope->items()[1].number;
        }
    }
    description.synthesis = 0;
    if (font.fontSynthesisWeight != Keyword::None)
        description.synthesis |= text::kAllowSyntheticBold;
    if (font.fontSynthesisStyle != Keyword::None)
        description.synthesis |= text::kAllowSyntheticOblique;
    description.opticalSizing = font.fontOpticalSizing != Keyword::None;
    if (font.fontKerning == Keyword::None)
        description.addFeature(text::makeTag('k', 'e', 'r', 'n'), 0);
    const Value* ligatures = font.fontVariantLigatures.get();
    if (ligatures && ligatures->isKeyword(Keyword::None)) {
        description.addFeature(text::makeTag('l', 'i', 'g', 'a'), 0);
        description.addFeature(text::makeTag('c', 'l', 'i', 'g'), 0);
        description.addFeature(text::makeTag('d', 'l', 'i', 'g'), 0);
        description.addFeature(text::makeTag('h', 'l', 'i', 'g'), 0);
        description.addFeature(text::makeTag('c', 'a', 'l', 't'), 0);
    } else if (ligatures) {
        if (hasKeyword(ligatures, Keyword::NoCommonLigatures)) {
            description.addFeature(text::makeTag('l', 'i', 'g', 'a'), 0);
            description.addFeature(text::makeTag('c', 'l', 'i', 'g'), 0);
        }
        if (hasKeyword(ligatures, Keyword::DiscretionaryLigatures))
            description.addFeature(text::makeTag('d', 'l', 'i', 'g'), 1);
        if (hasKeyword(ligatures, Keyword::HistoricalLigatures))
            description.addFeature(text::makeTag('h', 'l', 'i', 'g'), 1);
        if (hasKeyword(ligatures, Keyword::NoContextual))
            description.addFeature(text::makeTag('c', 'a', 'l', 't'), 0);
    }
    switch (font.fontVariantCaps) {
    case Keyword::SmallCaps:
        description.addFeature(text::makeTag('s', 'm', 'c', 'p'), 1);
        break;
    case Keyword::AllSmallCaps:
        description.addFeature(text::makeTag('s', 'm', 'c', 'p'), 1);
        description.addFeature(text::makeTag('c', '2', 's', 'c'), 1);
        break;
    case Keyword::PetiteCaps:
        description.addFeature(text::makeTag('p', 'c', 'a', 'p'), 1);
        break;
    case Keyword::AllPetiteCaps:
        description.addFeature(text::makeTag('p', 'c', 'a', 'p'), 1);
        description.addFeature(text::makeTag('c', '2', 'p', 'c'), 1);
        break;
    case Keyword::Unicase:
        description.addFeature(text::makeTag('u', 'n', 'i', 'c'), 1);
        break;
    case Keyword::TitlingCaps:
        description.addFeature(text::makeTag('t', 'i', 't', 'l'), 1);
        break;
    default:
        break;
    }
    const Value* numeric = font.fontVariantNumeric.get();
    struct NumericFeature {
        Keyword keyword;
        char tag[5];
    };
    static constexpr NumericFeature kNumeric[] = {
        { Keyword::LiningNums, "lnum" },
        { Keyword::OldstyleNums, "onum" },
        { Keyword::ProportionalNums, "pnum" },
        { Keyword::TabularNums, "tnum" },
        { Keyword::DiagonalFractions, "frac" },
        { Keyword::StackedFractions, "afrc" },
        { Keyword::Ordinal, "ordn" },
        { Keyword::SlashedZero, "zero" },
    };
    for (const NumericFeature& feature : kNumeric) {
        if (hasKeyword(numeric, feature.keyword))
            description.addFeature(text::makeTag(feature.tag[0], feature.tag[1], feature.tag[2], feature.tag[3]), 1);
    }
    if (font.fontVariantPosition == Keyword::Sub)
        description.addFeature(text::makeTag('s', 'u', 'b', 's'), 1);
    else if (font.fontVariantPosition == Keyword::Super)
        description.addFeature(text::makeTag('s', 'u', 'p', 's'), 1);
    addFeatures(font.fontFeatureSettings.get(), description);
    addVariations(font.fontVariationSettings.get(), description);
}

LayoutContext::LayoutContext(text::FontContext& fonts)
    : m_fonts(fonts)
    , m_shaper(fonts.shaper())
    , m_scratch(Pool::Layout, 64 * 1024)
{
}

LayoutContext::~LayoutContext()
{
    releaseCaches();
}

void LayoutContext::releaseCaches()
{
    m_cascades.forEach([](void* group, Ref<text::FontCascade>&) { style::releaseGroup(style::StyleGroup::Font, group); });
    m_cascades.clear();
    releaseLineStorage(lineStorage);
    lineStorage = nullptr;
}

void LayoutContext::setViewport(LayoutUnit width, LayoutUnit height)
{
    m_viewportWidth = width;
    m_viewportHeight = height;
}

bool LayoutContext::fontUnits(const style::StyleFontData& font, style::FontUnits& units)
{
    text::FontDescription description;
    describeFont(font, description);
    Ref<text::FontCascade> cascade = m_fonts.cascade(description, m_selector);
    const text::Font* primary = cascade->primaryFont();
    if (!primary)
        return false;
    const text::FontMetrics& metrics = primary->metrics();
    units = { metrics.xHeight, metrics.zeroAdvance, metrics.capHeight, metrics.ideographicAdvance, static_cast<float>(metrics.lineSpacing) };
    return true;
}

text::FontCascade& LayoutContext::fontsFor(const ComputedStyle& style)
{
    void* group = style.groups[static_cast<u32>(style::StyleGroup::Font)];
    if (Ref<text::FontCascade>* cached = m_cascades.find(group)) {
        if (!(*cached)->isStale())
            return **cached;
    }
    text::FontDescription description;
    describeFont(style, description);
    Ref<text::FontCascade> cascade = m_fonts.cascade(description, m_selector);
    text::FontCascade& result = *cascade;
    auto added = m_cascades.add(group);
    if (added.isNew)
        style::retainGroup(style::StyleGroup::Font, group);
    *added.value = move(cascade);
    return result;
}

}
