#include "style/style_resolver.h"

#include <math.h>

#include "style/presentational_hints.h"
#include "style/computed_value.h"
#include "style/ua_stylesheet.h"
#include "platform/trace.h"

#include <stdlib.h>
#include <string.h>

namespace mh::style {

using css::PropertyId;

namespace {

constexpr u8 kAttachmentHints = 0;
constexpr u8 kAttachmentRules = 1;
constexpr u8 kAttachmentInline = 2;

constexpr u8 kCustomUnresolved = 0;
constexpr u8 kCustomResolving = 1;
constexpr u8 kCustomResolved = 2;
constexpr u8 kCustomInvalid = 3;

constexpr u32 kUnmatchedDeclaration = 0xffffffffu;
constexpr u32 kMaximumCustomResolutions = 512;
constexpr u32 kMaximumMatchedStyles = 1024;
constexpr double kMinimumAnimationInterval = 16;
constexpr double kMaximumAnimationRest = 1000;
constexpr u32 kMaximumSubstitutedValues = 2048;
constexpr usize kMinimumCacheSweepThreshold = 4096;

struct InlineStyleCache {
    Arena arena;
    css::DeclarationBlock inlineBlock;
    css::DeclarationBlock hintBlock;
    u32 inlineHash;
    u32 inlineLength;
    u32 hintHash;
    bool hasInline;
    bool hasHints;

    InlineStyleCache()
        : arena(Pool::Style, 1024)
        , inlineHash(0)
        , inlineLength(0)
        , hintHash(0)
        , hasInline(false)
        , hasHints(false)
    {
    }
};

bool lessThan(const MatchedBlock& first, const MatchedBlock& second)
{
    if (first.origin != second.origin)
        return static_cast<u32>(first.origin) < static_cast<u32>(second.origin);
    if (first.fromInnerScope != second.fromInnerScope)
        return first.fromInnerScope;
    if (first.attachment != second.attachment)
        return first.attachment < second.attachment;
    if (first.layer != second.layer)
        return first.layer < second.layer;
    if (first.specificity != second.specificity)
        return first.specificity < second.specificity;
    return first.position < second.position;
}

bool importantLessThan(const MatchedBlock& first, const MatchedBlock& second)
{
    if (first.origin != second.origin)
        return static_cast<u32>(first.origin) > static_cast<u32>(second.origin);
    if (first.fromInnerScope != second.fromInnerScope)
        return second.fromInnerScope;
    if (first.attachment != second.attachment)
        return first.attachment < second.attachment;
    if (first.layer != second.layer)
        return first.layer > second.layer;
    if (first.specificity != second.specificity)
        return first.specificity < second.specificity;
    return first.position < second.position;
}

void insertionSort(Vector<u32, Pool::Style>& order, const Vector<MatchedBlock, Pool::Style>& matches, bool (*less)(const MatchedBlock&, const MatchedBlock&))
{
    for (usize index = 1; index < order.size(); ++index) {
        u32 value = order[index];
        usize position = index;
        while (position > 0 && less(matches[value], matches[order[position - 1]])) {
            order[position] = order[position - 1];
            --position;
        }
        order[position] = value;
    }
}

bool isEarlyProperty(PropertyId property)
{
    switch (property) {
    case PropertyId::Zoom:
    case PropertyId::ColorScheme:
    case PropertyId::FontFamily:
    case PropertyId::MathDepth:
    case PropertyId::FontSize:
    case PropertyId::LineHeight:
    case PropertyId::Color:
    case PropertyId::WritingMode:
    case PropertyId::Direction:
        return true;
    default:
        return false;
    }
}

constexpr PropertyId kEarlyOrder[] = {
    PropertyId::Zoom,
    PropertyId::WritingMode,
    PropertyId::Direction,
    PropertyId::ColorScheme,
    PropertyId::FontFamily,
    PropertyId::MathDepth,
    PropertyId::FontSize,
    PropertyId::LineHeight,
    PropertyId::Color,
};

void* fieldOf(void* group, const PropertyStorage& storage)
{
    return static_cast<u8*>(group) + storage.offset;
}

const void* fieldOf(const ComputedStyle& style, const PropertyStorage& storage)
{
    return static_cast<const u8*>(style.groups[static_cast<u32>(storage.group)]) + storage.offset;
}

bool fieldsEqual(StorageKind kind, const void* first, const void* second)
{
    switch (kind) {
    case StorageKind::Keyword:
        return *static_cast<const Keyword*>(first) == *static_cast<const Keyword*>(second);
    case StorageKind::Length:
        return *static_cast<const Length*>(first) == *static_cast<const Length*>(second);
    case StorageKind::LengthPair:
        return *static_cast<const LengthPair*>(first) == *static_cast<const LengthPair*>(second);
    case StorageKind::Color:
        return *static_cast<const StyleColor*>(first) == *static_cast<const StyleColor*>(second);
    case StorageKind::Number:
    case StorageKind::Float:
        return *static_cast<const float*>(first) == *static_cast<const float*>(second);
    case StorageKind::Integer:
        return *static_cast<const i32*>(first) == *static_cast<const i32*>(second);
    case StorageKind::Tree:
        return *static_cast<const TreeRef*>(first) == *static_cast<const TreeRef*>(second);
    }
    return false;
}

void copyField(StorageKind kind, void* destination, const void* source)
{
    switch (kind) {
    case StorageKind::Keyword:
        *static_cast<Keyword*>(destination) = *static_cast<const Keyword*>(source);
        return;
    case StorageKind::Length:
        *static_cast<Length*>(destination) = *static_cast<const Length*>(source);
        return;
    case StorageKind::LengthPair:
        *static_cast<LengthPair*>(destination) = *static_cast<const LengthPair*>(source);
        return;
    case StorageKind::Color:
        *static_cast<StyleColor*>(destination) = *static_cast<const StyleColor*>(source);
        return;
    case StorageKind::Number:
    case StorageKind::Float:
        *static_cast<float*>(destination) = *static_cast<const float*>(source);
        return;
    case StorageKind::Integer:
        *static_cast<i32*>(destination) = *static_cast<const i32*>(source);
        return;
    case StorageKind::Tree:
        *static_cast<TreeRef*>(destination) = *static_cast<const TreeRef*>(source);
        return;
    }
}

bool mayContainSubstitution(StringView text)
{
    for (usize index = 0; index + 3 < text.length(); ++index) {
        char a = asciiToLower(text[index]);
        if ((a == 'v' || a == 'e') && text[index + 3] == '(') {
            char b = asciiToLower(text[index + 1]);
            char c = asciiToLower(text[index + 2]);
            if ((a == 'v' && b == 'a' && c == 'r') || (a == 'e' && b == 'n' && c == 'v'))
                return true;
        }
    }
    return false;
}

bool usedDarkScheme(const Value* scheme, css::ColorScheme preference)
{
    if (!scheme || scheme->kind != css::ValueKind::List)
        return false;
    bool light = false;
    bool dark = false;
    for (u32 index = 0; index < scheme->count; ++index) {
        if (scheme->items()[index].isKeyword(Keyword::Dark))
            dark = true;
        else if (scheme->items()[index].isKeyword(Keyword::Light))
            light = true;
    }
    if (!dark)
        return false;
    return !light || preference == css::ColorScheme::Dark;
}

bool isMonospaceOnly(const TreeRef& family)
{
    const Value* value = family.get();
    if (!value || value->kind != css::ValueKind::List || value->count != 1)
        return false;
    return value->items()[0].isKeyword(Keyword::Monospace);
}

Keyword blockify(Keyword display)
{
    switch (display) {
    case Keyword::Inline:
    case Keyword::InlineBlock:
    case Keyword::TableRowGroup:
    case Keyword::TableColumn:
    case Keyword::TableColumnGroup:
    case Keyword::TableHeaderGroup:
    case Keyword::TableFooterGroup:
    case Keyword::TableRow:
    case Keyword::TableCaption:
    case Keyword::TableCell:
    case Keyword::RubyText:
        return Keyword::Block;
    case Keyword::Ruby:
        return Keyword::VendorInternalBlockRuby;
    case Keyword::Math:
        return Keyword::VendorInternalBlockMath;
    case Keyword::InlineTable:
        return Keyword::Table;
    case Keyword::InlineFlex:
        return Keyword::Flex;
    case Keyword::InlineGrid:
        return Keyword::Grid;
    case Keyword::InlineListItem:
        return Keyword::ListItem;
    case Keyword::WebkitInlineBox:
        return Keyword::WebkitBox;
    default:
        return display;
    }
}

bool isFlexOrGrid(Keyword display)
{
    return display == Keyword::Flex || display == Keyword::InlineFlex || display == Keyword::Grid || display == Keyword::InlineGrid || display == Keyword::WebkitBox || display == Keyword::WebkitInlineBox;
}

}

struct StyleResolver::ResolveState {
    explicit ResolveState(const ComputedStyle& initial, const ComputedStyle* parent)
        : builder(initial, parent)
    {
    }

    struct EffectSample {
        const AnimationPlayback* playback;
        const css::KeyframesRule* rule;
        const Value* easing;
        AnimationSample sample;
        Keyword composition;
    };
    Vector<EffectSample, Pool::Style> effects;
    Vector<PropertyId, Pool::Style> animatedProperties;
    StyleBuilder builder;
    Vector<MatchedBlock, Pool::Style> matches;
    Vector<u16, Pool::Style> touched;
    Vector<CustomSlot, Pool::Style> customSlots;
    Vector<CustomState, Pool::Style> customs;
    HashMap<Atom, u32, DefaultHash<Atom>, Pool::Style> customSlotIndex;
    HashMap<Atom, u32, DefaultHash<Atom>, Pool::Style> customIndex;
    const ComputedStyle* parent { nullptr };
    Keyword writingMode { Keyword::HorizontalTb };
    Keyword direction { Keyword::Ltr };
    float containerWidth { -1 };
    float containerHeight { -1 };
    float containerInline { -1 };
    float containerBlock { -1 };
    float fontSize { 16 };
    float parentFontSize { 16 };
    float lineHeight { 19.2f };
    u32 color { 0x000000ff };
    bool dark { false };
    float zoom { 1 };
    u32 flags { 0 };
    bool isRoot { false };
    bool customsResolved { false };
    bool reusesCustoms { false };
    const StringView* baseUrl { nullptr };
};

AncestorFilter::AncestorFilter()
{
    clear();
}

void AncestorFilter::clear()
{
    memset(m_counters, 0, sizeof(m_counters));
}

void AncestorFilter::add(u32 hash, int delta)
{
    u8& first = m_counters[hash & (kSize - 1)];
    u8& second = m_counters[(hash >> kBits) & (kSize - 1)];
    if (delta > 0) {
        if (first < 255)
            ++first;
        if (second < 255)
            ++second;
    } else {
        if (first && first < 255)
            --first;
        if (second && second < 255)
            --second;
    }
}

void AncestorFilter::push(const dom::ElementData& data, const AtomTable& atoms)
{
    if (data.tag)
        add(combineHash(css::kBloomTagSalt, atoms.hash(data.tag)), 1);
    if (data.id)
        add(combineHash(css::kBloomIdSalt, atoms.hash(data.id)), 1);
    for (u32 index = 0; index < data.classCount; ++index)
        add(combineHash(css::kBloomClassSalt, atoms.hash(data.classes[index])), 1);
}

void AncestorFilter::pop(const dom::ElementData& data, const AtomTable& atoms)
{
    if (data.tag)
        add(combineHash(css::kBloomTagSalt, atoms.hash(data.tag)), -1);
    if (data.id)
        add(combineHash(css::kBloomIdSalt, atoms.hash(data.id)), -1);
    for (u32 index = 0; index < data.classCount; ++index)
        add(combineHash(css::kBloomClassSalt, atoms.hash(data.classes[index])), -1);
}

bool AncestorFilter::mayContain(const u32 hashes[4]) const
{
    for (u32 index = 0; index < 4; ++index) {
        u32 hash = hashes[index];
        if (!hash)
            break;
        if (!m_counters[hash & (kSize - 1)] || !m_counters[(hash >> kBits) & (kSize - 1)])
            return false;
    }
    return true;
}

StyleResolver::StyleResolver(AtomTable& atoms)
    : m_atoms(atoms)
    , m_cacheSweepThreshold(kMinimumCacheSweepThreshold)
    , m_scratch(Pool::Style, 16 * 1024)
{
    m_slots = static_cast<CascadeSlot*>(memory::allocate(Pool::Style, sizeof(CascadeSlot) * css::kLonghandCount));
    memset(m_slots, 0, sizeof(CascadeSlot) * css::kLonghandCount);
    css::StyleSheetParseOptions options { m_atoms };
    options.origin = CascadeOrigin::UserAgent;
    m_userAgent = css::parseStyleSheet(userAgentStyleSheet(), options);
    options.quirks = true;
    m_quirksSheet = css::parseStyleSheet(quirksStyleSheet(), options);
    buildInitialStyle();
}

StyleResolver::~StyleResolver()
{
    m_generatedStyles.clear();
    m_matchedStyles.clear();
    m_initial.reset();
    memory::deallocate(Pool::Style, m_slots, sizeof(CascadeSlot) * css::kLonghandCount);
    css::destroyStyleSheet(m_userAgent);
    css::destroyStyleSheet(m_quirksSheet);
}

void StyleResolver::releaseElementData(dom::ElementData& data, void*)
{
    if (data.style) {
        ComputedStyle* style = static_cast<ComputedStyle*>(const_cast<void*>(data.style));
        if (--style->refCount == 0)
            ComputedStyle::destroy(style);
        data.style = nullptr;
    }
    if (data.inlineStyle) {
        InlineStyleCache* cache = static_cast<InlineStyleCache*>(data.inlineStyle);
        destroyAt(cache);
        memory::deallocate(Pool::Style, cache, sizeof(InlineStyleCache));
        data.inlineStyle = nullptr;
    }
}

void StyleResolver::buildInitialStyle()
{
    void* groups[kStyleGroupCount];
#define MH_CREATE_GROUP(Name, name) groups[static_cast<u32>(StyleGroup::Name)] = Style##Name##Data::create();
    MH_STYLE_GROUPS(MH_CREATE_GROUP)
#undef MH_CREATE_GROUP
    ComputedStyle* style = createComputedStyle(groups);
    ConversionContext context { m_scratch };
    context.viewportWidth = m_environment.viewportWidth;
    context.viewportHeight = m_environment.viewportHeight;
    for (u32 index = 1; index < css::kLonghandCount; ++index) {
        PropertyId property = static_cast<PropertyId>(index);
        const PropertyStorage& storage = kPropertyStorage[index];
        if (storage.group == StyleGroup::None)
            continue;
        Value value;
        if (!css::parseInitialValue(property, m_scratch, value))
            continue;
        void* field = fieldOf(style->groups[static_cast<u32>(storage.group)], storage);
        const css::PropertyInfo& info = css::propertyInfo(property);
        switch (storage.kind) {
        case StorageKind::Keyword:
            *static_cast<Keyword*>(field) = value.keywordValue();
            break;
        case StorageKind::Length:
            if (info.grammar == css::Grammar::BorderWidth)
                *static_cast<Length*>(field) = convertBorderWidth(value, context);
            else if (info.grammar == css::Grammar::LineHeight)
                *static_cast<Length*>(field) = convertLineHeight(value, context);
            else
                *static_cast<Length*>(field) = convertLength(value, context);
            break;
        case StorageKind::LengthPair: {
            LengthPair pair;
            if (value.kind == css::ValueKind::List && value.count == 2) {
                pair.first = convertLength(value.items()[0], context);
                pair.second = convertLength(value.items()[1], context);
            } else {
                pair.first = pair.second = convertLength(value, context);
            }
            *static_cast<LengthPair*>(field) = pair;
            break;
        }
        case StorageKind::Color:
            *static_cast<StyleColor*>(field) = convertColor(value, context);
            break;
        case StorageKind::Number:
            *static_cast<float*>(field) = convertNumber(value, context);
            break;
        case StorageKind::Integer:
            *static_cast<i32*>(field) = convertInteger(value, context);
            break;
        case StorageKind::Float:
            if (property == PropertyId::FontSize)
                *static_cast<float*>(field) = 16;
            else if (property == PropertyId::FontWeight)
                *static_cast<float*>(field) = 400;
            else
                *static_cast<float*>(field) = 100;
            break;
        case StorageKind::Tree:
            *static_cast<TreeRef*>(field) = convertTree(value, context);
            break;
        }
        m_scratch.reset();
    }
    StyleTextData& text = *static_cast<StyleTextData*>(style->groups[static_cast<u32>(StyleGroup::Text)]);
    text.color = StyleColor::absolute(0x000000ff);
    for (u32 index = 0; index < kStyleGroupCount; ++index)
        style->groups[index] = m_cache.internGroup(static_cast<StyleGroup>(index), style->groups[index]);
    m_initial = StyleRef::adopt(m_cache.internStyle(style));
}

void StyleResolver::setEnvironment(const css::MediaEnvironment& environment)
{
    if (m_environment != environment) {
        m_environment = environment;
        m_dirty = true;
        m_appendedSheets = kRebuildRules;
        m_replacesSheets = false;
    }
}

void StyleResolver::setQuirks(bool quirks)
{
    if (m_quirks != quirks) {
        m_quirks = quirks;
        m_dirty = true;
        m_appendedSheets = kRebuildRules;
        m_replacesSheets = false;
    }
}

void StyleResolver::setAuthorSheets(const SheetEntry* sheets, u32 count)
{
    const u32 previous = static_cast<u32>(m_authorSheets.size());
    u32 common = 0;
    while (common < count && common < previous && m_authorSheets[common] == sheets[common])
        ++common;
    if (common == count && count == previous)
        return;
    if (common < previous) {
        u32 trailing = 0;
        while (trailing < previous - common && trailing < count - common && m_authorSheets[previous - trailing - 1] == sheets[count - trailing - 1])
            ++trailing;
        const u32 pending = m_dirty ? m_appendedSheets : previous;
        const auto ruleCount = [](const SheetEntry* entries, u32 first, u32 end) {
            usize rules = 0;
            for (u32 index = first; index < end; ++index)
                rules += entries[index].sheet->styleRules.size();
            return rules;
        };
        platform::trace::event("style.sheets_replaced", platform::trace::navigation(), "first=%u removed=%u added=%u total=%u removed_rules=%zu added_rules=%zu",
            common, previous - trailing - common, count - trailing - common, count,
            ruleCount(m_authorSheets.data(), common, previous - trailing), ruleCount(sheets, common, count - trailing));
        m_replacesSheets = pending != kRebuildRules || m_replacesSheets;
        if (m_replacesSheets) {
            for (u32 index = pending; index < previous; ++index)
                m_rules.noteRules(m_authorSheets[index], m_environment, m_addedRules);
            for (u32 index = common; index < previous - trailing; ++index)
                m_rules.noteRules(m_authorSheets[index], m_environment, m_addedRules);
            for (u32 index = common; index < count - trailing; ++index)
                m_rules.noteRules(sheets[index], m_environment, m_addedRules);
        }
        m_appendedSheets = kRebuildRules;
    } else if (!m_dirty) {
        m_appendedSheets = previous;
    } else if (m_appendedSheets == kRebuildRules && m_replacesSheets) {
        for (u32 index = previous; index < count; ++index)
            m_rules.noteRules(sheets[index], m_environment, m_addedRules);
    }
    m_authorSheets.clear();
    m_authorSheets.append(sheets, count);
    m_dirty = true;
}

void StyleResolver::invalidateChangedRules()
{
    if (m_addedRules.everyElement)
        invalidateAll("universal-rule");
    if (m_addedRules.keyframes) {
        m_generatedStyles.clear();
        m_generatedStylesReset = true;
        stopTrackingRestyles();
    }
}

void StyleResolver::rebuild()
{
    const u32 appended = m_appendedSheets;
    m_appendedSheets = kRebuildRules;
    m_dirty = false;
    m_matchedStyles.clear();
    m_customResolutions.clear();
    m_substitutedValues.clear();
    if (appended != kRebuildRules && appended <= m_authorSheets.size()
        && m_rules.append(m_authorSheets.data() + appended, static_cast<u32>(m_authorSheets.size()) - appended, m_environment, m_atoms, m_addedRules)) {
        invalidateChangedRules();
        return;
    }
    if (m_replacesSheets)
        invalidateChangedRules();
    else
        invalidateAll("sheets");
    m_replacesSheets = false;
    Vector<SheetEntry, Pool::Style> entries;
    entries.push(SheetEntry { m_userAgent, nullptr, CascadeOrigin::UserAgent, Atom() });
    if (m_quirks)
        entries.push(SheetEntry { m_quirksSheet, nullptr, CascadeOrigin::UserAgent, Atom() });
    for (const SheetEntry& entry : m_authorSheets)
        entries.push(entry);
    m_rules.build(entries.data(), static_cast<u32>(entries.size()), m_environment, m_atoms);
}

static dom::Element* queryParent(dom::Element* element)
{
    auto* node = dom::asNode(element);
    if (auto* slot = dom::assignedSlot(node))
        return slot;
    if (auto* host = dom::shadowHost(node->parent))
        return host;
    auto* parent = dom::parentElement(element);
    if (parent && (dom::shadowRoot(parent)
        || (dom::isHtml(parent) && dom::tagId(parent) == LXB_TAG_SLOT && dom::firstAssignedNode(parent))))
        return nullptr;
    return parent;
}

static bool hasContainerName(const Value* names, StringView name)
{
    if (!names)
        return false;
    if (names->kind == css::ValueKind::CustomIdent)
        return names->text() == name;
    if (names->kind == css::ValueKind::List) {
        for (u32 index = 0; index < names->count; ++index) {
            if (hasContainerName(&names->items()[index], name))
                return true;
        }
    }
    return false;
}

void StyleResolver::findContainerUnits(ResolveState& state, dom::Element* ancestor)
{
    if (m_sizeContainers.isEmpty())
        return;
    for (; ancestor; ancestor = queryParent(ancestor)) {
        const auto* sizes = m_sizeContainers.find(ancestor);
        const auto* data = dom::data(ancestor);
        const auto* style = data ? static_cast<const ComputedStyle*>(data->style) : nullptr;
        if (!sizes || !style)
            continue;
        const bool both = style->box().containerType == Keyword::Size;
        if (!both && style->box().containerType != Keyword::InlineSize)
            continue;
        if (state.containerWidth < 0 && (both || !sizes->vertical))
            state.containerWidth = sizes->width;
        if (state.containerHeight < 0 && (both || sizes->vertical))
            state.containerHeight = sizes->height;
        if (state.containerInline < 0)
            state.containerInline = sizes->vertical ? sizes->height : sizes->width;
        if (state.containerBlock < 0 && both)
            state.containerBlock = sizes->vertical ? sizes->width : sizes->height;
        if (state.containerWidth >= 0 && state.containerHeight >= 0 && state.containerInline >= 0 && state.containerBlock >= 0)
            return;
    }
}

bool StyleResolver::replaceSizeContainers(SizeContainers&& containers)
{
    bool changed = containers.size() != m_sizeContainers.size();
    containers.forEach([&](dom::Element* element, const css::ContainerDimensions& sizes) {
        const auto* old = m_sizeContainers.find(element);
        if (!old || !(*old == sizes))
            changed = true;
    });
    if (changed) {
        m_sizeContainers = move(containers);
        invalidateAll("containers");
    }
    return changed;
}

bool StyleResolver::matchesContainer(const css::RuleCondition& rule, dom::Element* element, bool pseudo)
{
    const u8 axes = css::requiredQueryAxes(rule.container);
    if (axes & (css::kQueryStyle | css::kQueryUnknown))
        return false;
    for (auto* ancestor = pseudo ? element : queryParent(element); ancestor; ancestor = queryParent(ancestor)) {
        const auto* data = dom::data(ancestor);
        const auto* style = data ? static_cast<const ComputedStyle*>(data->style) : nullptr;
        if (!style)
            continue;
        if (!rule.containerName.isNull() && !hasContainerName(style->box().containerName.get(), m_atoms.string(rule.containerName)))
            continue;
        const auto type = style->box().containerType;
        const bool vertical = style->text().writingMode != Keyword::HorizontalTb;
        const u8 inlineAxes = css::kQueryInline | (vertical ? css::kQueryHeight : css::kQueryWidth);
        if (axes && type != Keyword::Size && (type != Keyword::InlineSize || (axes & ~inlineAxes)))
            continue;
        if (!rule.container)
            return true;
        const auto* sizes = m_sizeContainers.find(ancestor);
        return sizes && css::evaluateContainerSize(rule.container, m_environment, *sizes);
    }
    return false;
}

bool StyleResolver::runtimeConditionsMatch(const RuleData& data, dom::Element* element, css::MatchContext& context)
{
    const css::RuleCondition* scope = nullptr;
    for (const css::RuleCondition* current = data.condition; current; current = current->parent) {
        switch (current->type) {
        case css::RuleConditionType::Container:
            if (!matchesContainer(*current, element, data.selector->pseudoElement != css::PseudoElement::None))
                return false;
            break;
        case css::RuleConditionType::StartingStyle:
            return false;
        case css::RuleConditionType::Scope:
            if (!scope)
                scope = current;
            break;
        case css::RuleConditionType::Media:
            break;
        }
    }
    if (!scope)
        return css::matchesSelector(*data.selector, element, context);
    for (dom::Element* candidate = element; candidate; candidate = dom::parentElement(candidate)) {
        bool root = scope->scopeStart ? css::matchesSelectorList(*scope->scopeStart, candidate, context) : dom::parentElement(candidate) == nullptr;
        if (!root)
            continue;
        bool limited = false;
        if (scope->scopeEnd) {
            for (dom::Element* between = element; between && between != candidate; between = dom::parentElement(between)) {
                if (css::matchesSelectorList(*scope->scopeEnd, between, context)) {
                    limited = true;
                    break;
                }
            }
        }
        if (limited)
            continue;
        dom::Element* saved = context.scope;
        context.scope = candidate;
        bool matched = css::matchesSelector(*data.selector, element, context);
        context.scope = saved;
        if (matched)
            return true;
    }
    return false;
}

void StyleResolver::collectFrom(const Vector<RuleData, Pool::Style>* rules, dom::Element* element, Vector<MatchedBlock, Pool::Style>& matches, css::MatchContext& context, dom::Node* treeScope)
{
    if (!rules)
        return;
    dom::Node* inner = dom::shadowRoot(element);
    for (const RuleData& data : *rules) {
        bool fromInnerScope = inner && inner == data.treeScope;
        if (data.origin == CascadeOrigin::Author && data.treeScope != treeScope && !fromInnerScope)
            continue;
        context.shadowHost = dom::shadowHost(data.treeScope);
        if (!context.shadowHost && m_filterActive && !m_filter.mayContain(data.ancestorHashes))
            continue;
        bool matched = (data.flags & kRuleRuntimeCondition) ? runtimeConditionsMatch(data, element, context) : css::matchesSelector(*data.selector, element, context);
        if (!matched)
            continue;
        matches.push(MatchedBlock { &data.rule->block, data.specificity, data.position, data.layerOrder, data.origin, kAttachmentRules, fromInnerScope });
    }
}

void StyleResolver::collectMatches(dom::Element* element, css::PseudoElement pseudo, Vector<MatchedBlock, Pool::Style>& matches)
{
    const RuleIndex& index = pseudo == css::PseudoElement::None ? m_rules.elementRules() : m_rules.pseudoRules(pseudo);
    const dom::ElementData* data = dom::data(element);
    css::MatchContext context { m_atoms };
    context.quirks = m_quirks;
    context.xmlDocument = element->node.owner_document->type == LXB_DOM_DOCUMENT_DTYPE_XML;
    context.pseudoElement = pseudo;
    dom::Node* root = dom::treeRoot(dom::asNode(element));
    dom::Node* treeScope = dom::shadowHost(root) ? root : nullptr;
    if (data->id)
        collectFrom(index.idRules(data->id), element, matches, context, treeScope);
    for (u32 position = 0; position < data->classCount; ++position)
        collectFrom(index.classRules(data->classes[position]), element, matches, context, treeScope);
    if (data->tag)
        collectFrom(index.tagRules(data->tag), element, matches, context, treeScope);
    collectFrom(&index.universalRules(), element, matches, context, treeScope);
    if (pseudo != css::PseudoElement::None)
        return;
    if (const css::DeclarationBlock* hints = presentationalHints(element))
        matches.push(MatchedBlock { hints, 0, 0, 0, CascadeOrigin::Author, kAttachmentHints });
    if (const css::DeclarationBlock* inlineBlock = inlineStyle(element))
        matches.push(MatchedBlock { inlineBlock, 0, 0xffffffffu, kUnlayeredOrder, CascadeOrigin::Author, kAttachmentInline });
}

const css::DeclarationBlock* StyleResolver::inlineStyle(dom::Element* element)
{
    dom::ElementData* data = const_cast<dom::ElementData*>(dom::data(element));
    StringView text = dom::attribute(element, "style");
    InlineStyleCache* cache = static_cast<InlineStyleCache*>(data->inlineStyle);
    if (text.isEmpty()) {
        if (cache && cache->hasInline) {
            cache->hasInline = false;
            cache->inlineBlock = css::DeclarationBlock();
        }
        return nullptr;
    }
    u32 hash = hashBytes(text.data(), text.length());
    if (!cache) {
        cache = constructAt<InlineStyleCache>(memory::allocate(Pool::Style, sizeof(InlineStyleCache)));
        data->inlineStyle = cache;
    }
    if (cache->hasInline && cache->inlineHash == hash && cache->inlineLength == text.length())
        return cache->inlineBlock.count ? &cache->inlineBlock : nullptr;
    css::StyleSheetParseOptions options { m_atoms };
    options.quirks = m_quirks;
    css::parseDeclarationList(text, options, cache->arena, cache->inlineBlock);
    cache->inlineHash = hash;
    cache->inlineLength = static_cast<u32>(text.length());
    cache->hasInline = true;
    return cache->inlineBlock.count ? &cache->inlineBlock : nullptr;
}

const css::DeclarationBlock* StyleResolver::presentationalHints(dom::Element* element)
{
    m_hintText.clear();
    buildPresentationalHints(element, m_hintText);
    const StringView hints(m_hintText.data(), m_hintText.size());
    dom::ElementData* data = const_cast<dom::ElementData*>(dom::data(element));
    InlineStyleCache* cache = static_cast<InlineStyleCache*>(data->inlineStyle);
    if (hints.isEmpty()) {
        if (cache)
            cache->hasHints = false;
        return nullptr;
    }
    u32 hash = hashBytes(hints.data(), hints.length()) | 1;
    if (!cache) {
        cache = constructAt<InlineStyleCache>(memory::allocate(Pool::Style, sizeof(InlineStyleCache)));
        data->inlineStyle = cache;
    }
    if (cache->hasHints && cache->hintHash == hash)
        return cache->hintBlock.count ? &cache->hintBlock : nullptr;
    css::StyleSheetParseOptions options { m_atoms };
    options.quirks = true;
    css::parseDeclarationList(hints, options, cache->arena, cache->hintBlock);
    cache->hintHash = hash;
    cache->hasHints = true;
    return cache->hintBlock.count ? &cache->hintBlock : nullptr;
}

void StyleResolver::applyDeclaration(ResolveState& state, const css::Declaration& declaration, u32 match, const MatchedBlock& block)
{
    if (declaration.flags & css::kDeclarationCustom) {
        if (const u32* index = state.customSlotIndex.find(declaration.name)) {
            CustomSlot& slot = state.customSlots[*index];
            slot.declaration = &declaration;
            slot.match = match;
            slot.layer = block.layer;
            slot.origin = block.origin;
            return;
        }
        state.customSlotIndex.set(declaration.name, static_cast<u32>(state.customSlots.size()));
        state.customSlots.push(CustomSlot { declaration.name, &declaration, match, block.layer, block.origin });
        return;
    }
    auto assign = [&](PropertyId property) {
        u32 index = static_cast<u32>(property);
        CascadeSlot& slot = m_slots[index];
        if (slot.generation != m_generation) {
            slot.generation = m_generation;
            state.touched.push(static_cast<u16>(index));
        }
        slot.declaration = &declaration;
        slot.match = match;
        slot.layer = block.layer;
        slot.origin = block.origin;
        slot.important = (declaration.flags & css::kDeclarationImportant) ? 1 : 0;
    };
    if (declaration.property == PropertyId::All) {
        for (u32 index = 1; index < css::kLonghandCount; ++index) {
            PropertyId property = static_cast<PropertyId>(index);
            if (property == PropertyId::Direction || property == PropertyId::UnicodeBidi || css::propertyInfo(property).logical())
                continue;
            assign(property);
        }
        return;
    }
    if (css::isShorthand(declaration.property))
        return;
    assign(physicalProperty(declaration.property, state.writingMode, state.direction));
}

void StyleResolver::cascade(ResolveState& state, const Vector<MatchedBlock, Pool::Style>& matches)
{
    Vector<u32, Pool::Style> order;
    order.resize(matches.size());
    for (usize index = 0; index < matches.size(); ++index)
        order[index] = static_cast<u32>(index);
    insertionSort(order, matches, lessThan);
    CustomPropertyMap* inherited = state.parent ? state.parent->inheritedCustom : nullptr;
    Vector<const css::DeclarationBlock*, Pool::Style> customBlocks;
    bool reusable = true;
    u32 customKey = DefaultHash<CustomPropertyMap*>::hash(inherited);
    for (u32 index : order) {
        const auto& block = matches[index];
        if (!block.block->hasCustom)
            continue;
        reusable &= block.attachment == kAttachmentRules && !block.block->hasImportant;
        customKey = combineHash(customKey, DefaultHash<const css::DeclarationBlock*>::hash(block.block));
        customBlocks.push(block.block);
    }
    reusable &= !customBlocks.isEmpty();
    const CustomResolution* known = reusable ? m_customResolutions.find(customKey) : nullptr;
    if (known && !known->accepts(inherited, customBlocks))
        known = nullptr;
    const auto mappingProperty = [known](const css::Declaration& declaration) {
        return declaration.flags & css::kDeclarationCustom ? !known : css::isFlowProperty(declaration.property);
    };
    for (u32 index : order) {
        const auto& block = matches[index];
        if (!block.block->hasFlow && (known || !block.block->hasCustom))
            continue;
        for (u32 item = 0; item < block.block->count; ++item) {
            const auto& declaration = block.block->items[item];
            if (!(declaration.flags & css::kDeclarationImportant) && mappingProperty(declaration))
                applyDeclaration(state, declaration, index, block);
        }
    }
    insertionSort(order, matches, importantLessThan);
    for (u32 index : order) {
        const auto& block = matches[index];
        if (!block.block->hasImportant)
            continue;
        for (u32 item = 0; item < block.block->count; ++item) {
            const auto& declaration = block.block->items[item];
            if ((declaration.flags & css::kDeclarationImportant) && mappingProperty(declaration))
                applyDeclaration(state, declaration, index, block);
        }
    }
    if (known) {
        state.builder.setCustom(known->inherited.get(), known->plain.get());
        state.customsResolved = true;
        state.reusesCustoms = true;
    } else {
        resolveCustomProperties(state, state.parent);
        if (reusable) {
            if (m_customResolutions.size() >= kMaximumCustomResolutions)
                m_customResolutions.clear();
            CustomResolution resolution;
            resolution.parent = Ref<CustomPropertyMap>::retain(inherited);
            resolution.blocks = move(customBlocks);
            resolution.inherited = Ref<CustomPropertyMap>::retain(state.builder.inheritedCustom());
            resolution.plain = Ref<CustomPropertyMap>::retain(state.builder.plainCustom());
            m_customResolutions.set(customKey, move(resolution));
        }
    }
    computeProperty(state, PropertyId::WritingMode, state.parent);
    computeProperty(state, PropertyId::Direction, state.parent);
    computeProperty(state, PropertyId::TextOrientation, state.parent);
    state.writingMode = state.builder.text().writingMode;
    state.direction = state.builder.text().direction;
    if (state.builder.text().textOrientation == Keyword::Upright
        && (state.writingMode == Keyword::VerticalRl || state.writingMode == Keyword::VerticalLr))
        state.direction = Keyword::Ltr;
    insertionSort(order, matches, lessThan);
    for (u32 index : order) {
        const MatchedBlock& block = matches[index];
        for (u32 item = 0; item < block.block->count; ++item) {
            const css::Declaration& declaration = block.block->items[item];
            if (!(declaration.flags & (css::kDeclarationImportant | css::kDeclarationCustom)))
                applyDeclaration(state, declaration, index, block);
        }
    }
    insertionSort(order, matches, importantLessThan);
    for (u32 index : order) {
        const MatchedBlock& block = matches[index];
        if (!block.block->hasImportant)
            continue;
        for (u32 item = 0; item < block.block->count; ++item) {
            const css::Declaration& declaration = block.block->items[item];
            if ((declaration.flags & css::kDeclarationImportant) && !(declaration.flags & css::kDeclarationCustom))
                applyDeclaration(state, declaration, index, block);
        }
    }
}

bool StyleResolver::lookupVariable(ResolveState& state, Atom name, StringView& value, u32 depth)
{
    if (state.customsResolved) {
        if (const TreeRef* resolved = state.builder.customProperty(name)) {
            value = resolved->value().text();
            return true;
        }
    } else if (const u32* index = state.customIndex.find(name)) {
        if (!resolveCustom(state, *index, depth + 1))
            return false;
        value = state.customs[*index].text;
        return true;
    } else if (state.parent) {
        if (const TreeRef* inherited = state.parent->inheritedCustom ? state.parent->inheritedCustom->find(name) : nullptr) {
            value = inherited->value().text();
            return true;
        }
    }
    if (const css::PropertyRule* registration = m_rules.registeredProperty(name)) {
        if (registration->hasInitial) {
            value = registration->initial;
            return true;
        }
    }
    return false;
}

bool StyleResolver::substitute(ResolveState& state, StringView text, Vector<char, Pool::Style>& output, u32 depth)
{
    if (depth > 64)
        return false;
    css::TokenList tokens;
    css::tokenize(text, m_scratch, tokens);
    usize cursor = 0;
    u32 end = static_cast<u32>(tokens.size());
    for (u32 index = 0; index < end; ++index) {
        const css::Token& token = tokens[index];
        if (token.type != css::TokenType::Function)
            continue;
        bool isVar = token.value.equalsIgnoringAsciiCase("var");
        bool isEnv = token.value.equalsIgnoringAsciiCase("env");
        if (!isVar && !isEnv)
            continue;
        u32 close = token.match < end ? token.match : end - 1;
        output.append(text.data() + cursor, token.start - cursor);
        u32 inner = index + 1;
        while (inner < close && tokens[inner].type == css::TokenType::Whitespace)
            ++inner;
        if (inner >= close || tokens[inner].type != css::TokenType::Ident)
            return false;
        StringView name = tokens[inner].value;
        u32 after = inner + 1;
        while (after < close && tokens[after].type == css::TokenType::Whitespace)
            ++after;
        bool hasFallback = after < close && tokens[after].type == css::TokenType::Comma;
        if (!hasFallback && after < close)
            return false;
        StringView fallback;
        if (hasFallback) {
            u32 fallbackStart = after + 1;
            usize begin = fallbackStart < close ? tokens[fallbackStart].start : tokens[close].start;
            usize finish = tokens[close].start;
            fallback = text.substring(begin, finish - begin);
        }
        StringView resolved;
        bool found = false;
        if (isVar) {
            if (!name.startsWith("--"))
                return false;
            Atom atom = m_atoms.find(name);
            if (atom)
                found = lookupVariable(state, atom, resolved, depth);
        } else {
            if (name.equalsIgnoringAsciiCase("safe-area-inset-top") || name.equalsIgnoringAsciiCase("safe-area-inset-right") || name.equalsIgnoringAsciiCase("safe-area-inset-bottom") || name.equalsIgnoringAsciiCase("safe-area-inset-left") || name.equalsIgnoringAsciiCase("keyboard-inset-top") || name.equalsIgnoringAsciiCase("keyboard-inset-height")) {
                resolved = StringView("0px");
                found = true;
            }
        }
        if (found) {
            output.append(resolved.data(), resolved.length());
        } else if (hasFallback) {
            if (!substitute(state, fallback, output, depth + 1))
                return false;
        } else {
            return false;
        }
        cursor = token.match < end ? tokens[close].end : text.length();
        index = close;
    }
    if (cursor < text.length())
        output.append(text.data() + cursor, text.length() - cursor);
    return true;
}

bool StyleResolver::resolveCustom(ResolveState& state, u32 index, u32 depth)
{
    CustomState& custom = state.customs[index];
    if (custom.state == kCustomResolved)
        return true;
    if (custom.state == kCustomInvalid || custom.state == kCustomResolving || depth > 64) {
        custom.state = kCustomInvalid;
        return false;
    }
    StringView text = custom.text;
    if (!mayContainSubstitution(text)) {
        custom.state = kCustomResolved;
        return true;
    }
    custom.state = kCustomResolving;
    Vector<char, Pool::Style> output;
    bool ok = substitute(state, text, output, depth);
    CustomState& updated = state.customs[index];
    if (!ok || updated.state == kCustomInvalid) {
        updated.state = kCustomInvalid;
        return false;
    }
    char* copy = m_scratch.copyString(output.data(), output.size());
    updated.text = StringView(copy, output.size());
    updated.state = kCustomResolved;
    return true;
}

bool StyleResolver::CustomResolution::accepts(const CustomPropertyMap* parentMap, const Vector<const css::DeclarationBlock*, Pool::Style>& matched) const
{
    if (parent.get() != parentMap || blocks.size() != matched.size())
        return false;
    for (usize index = 0; index < blocks.size(); ++index) {
        if (blocks[index] != matched[index])
            return false;
    }
    return true;
}

bool StyleResolver::declaredByRule(const ResolveState& state, u32 match) const
{
    return match < state.matches.size() && state.matches[match].attachment == kAttachmentRules;
}

void StyleResolver::resolveCustomProperties(ResolveState& state, const ComputedStyle* parent)
{
    state.customsResolved = state.customSlots.isEmpty();
    if (state.customsResolved)
        return;
    CustomPropertyMap* inherited = parent ? parent->inheritedCustom : nullptr;
    for (const CustomSlot& slot : state.customSlots) {
        const css::Declaration& declaration = *slot.declaration;
        StringView text = declaration.value.text();
        if (text.equalsIgnoringAsciiCase("inherit") || text.equalsIgnoringAsciiCase("unset") || text.equalsIgnoringAsciiCase("revert") || text.equalsIgnoringAsciiCase("revert-layer"))
            continue;
        const css::PropertyRule* registration = m_rules.registeredProperty(slot.name);
        CustomState value { slot.name, text, kCustomUnresolved, registration ? registration->inherits : true, registration != nullptr };
        if (text.equalsIgnoringAsciiCase("initial")) {
            value.text = registration && registration->hasInitial ? registration->initial : StringView();
            value.state = registration && registration->hasInitial ? kCustomResolved : kCustomInvalid;
        }
        state.customIndex.set(slot.name, static_cast<u32>(state.customs.size()));
        state.customs.push(value);
    }
    if (state.customs.isEmpty()) {
        state.customsResolved = true;
        return;
    }
    Vector<u32, Pool::Style> order;
    for (u32 index = 0; index < state.customs.size(); ++index) {
        resolveCustom(state, index, 0);
        order.push(index);
        usize position = order.size() - 1;
        while (position > 0 && state.customs[index].name.id() < state.customs[order[position - 1]].name.id()) {
            order[position] = order[position - 1];
            --position;
        }
        order[position] = index;
    }
    Vector<CustomProperty, Pool::Style> inheritedItems;
    Vector<CustomProperty, Pool::Style> plainItems;
    u32 parentIndex = 0;
    for (u32 index : order) {
        const CustomState& custom = state.customs[index];
        while (inherited && parentIndex < inherited->count && inherited->items[parentIndex].name.id() < custom.name.id())
            inheritedItems.push(inherited->items[parentIndex++]);
        const CustomProperty* original = inherited && parentIndex < inherited->count && inherited->items[parentIndex].name == custom.name ? &inherited->items[parentIndex++] : nullptr;
        if (custom.state != kCustomResolved)
            continue;
        StringView text = custom.text;
        TreeRef value = original && original->value.value().text() == text ? original->value : makeTree(css::makeText(m_scratch, css::ValueKind::Unparsed, text));
        CustomProperty property { custom.name, move(value) };
        if (custom.inherits)
            inheritedItems.push(property);
        else
            plainItems.push(property);
    }
    while (inherited && parentIndex < inherited->count)
        inheritedItems.push(inherited->items[parentIndex++]);
    auto createMap = [&](const Vector<CustomProperty, Pool::Style>& items) {
        return items.isEmpty() ? Ref<CustomPropertyMap>()
            : Ref<CustomPropertyMap>::adopt(m_cache.internCustom(CustomPropertyMap::create(items.data(), static_cast<u32>(items.size()))));
    };
    Ref<CustomPropertyMap> inheritedMap = createMap(inheritedItems);
    Ref<CustomPropertyMap> plainMap = createMap(plainItems);
    state.builder.setCustom(inheritedMap.get(), plainMap.get());
    state.customsResolved = true;
}

void StyleResolver::collectReusedCustomProperties(ResolveState& state)
{
    if (!state.reusesCustoms)
        return;
    state.reusesCustoms = false;
    Vector<u32, Pool::Style> order;
    order.resize(state.matches.size());
    for (usize index = 0; index < state.matches.size(); ++index)
        order[index] = static_cast<u32>(index);
    insertionSort(order, state.matches, lessThan);
    for (u32 index : order) {
        const auto& block = state.matches[index];
        for (u32 item = 0; block.block->hasCustom && item < block.block->count; ++item) {
            if (block.block->items[item].flags & css::kDeclarationCustom)
                applyDeclaration(state, block.block->items[item], index, block);
        }
    }
}

bool StyleResolver::revertedValue(ResolveState& state, PropertyId property, const CascadeSlot& slot, bool layerOnly, Value& value)
{
    const MatchedBlock* best = nullptr;
    const css::Declaration* winner = nullptr;
    for (u32 index = 0; index < state.matches.size(); ++index) {
        const MatchedBlock& block = state.matches[index];
        bool lower = layerOnly ? (block.origin == slot.origin && block.layer < slot.layer) || static_cast<u32>(block.origin) < static_cast<u32>(slot.origin) : static_cast<u32>(block.origin) < static_cast<u32>(slot.origin);
        if (!lower)
            continue;
        for (u32 item = 0; item < block.block->count; ++item) {
            const css::Declaration& declaration = block.block->items[item];
            if (declaration.flags & css::kDeclarationCustom)
                continue;
            PropertyId target = declaration.property == PropertyId::All ? property : physicalProperty(declaration.property, state.writingMode, state.direction);
            if (target != property)
                continue;
            if (!best || lessThan(*best, block)) {
                best = &block;
                winner = &declaration;
            }
        }
    }
    if (!winner)
        return false;
    if (winner->flags & css::kDeclarationPending)
        return false;
    value = winner->value;
    if (value.isKeyword(Keyword::Revert) || value.isKeyword(Keyword::RevertLayer))
        return false;
    state.baseUrl = best->block->baseUrl;
    return true;
}

bool StyleResolver::cascadedValue(ResolveState& state, const CascadeSlot& slot, Value& value)
{
    const css::Declaration& declaration = *slot.declaration;
    if (!(declaration.flags & css::kDeclarationPending)) {
        value = declaration.value;
        return true;
    }
    if (!state.customsResolved || !declaredByRule(state, slot.match))
        return parsePendingValue(state, declaration, value);
    const SubstitutionKey key { &declaration, state.builder.inheritedCustom(), state.builder.plainCustom() };
    const SubstitutedValue* known = m_substitutedValues.find(key);
    if (!known) {
        SubstitutedValue substituted;
        substituted.inherited = Ref<CustomPropertyMap>::retain(state.builder.inheritedCustom());
        substituted.plain = Ref<CustomPropertyMap>::retain(state.builder.plainCustom());
        if (parsePendingValue(state, declaration, value))
            substituted.value = makeTree(value);
        if (m_substitutedValues.size() >= kMaximumSubstitutedValues)
            m_substitutedValues.clear();
        known = &m_substitutedValues.set(key, move(substituted));
    }
    if (known->value.isNull())
        return false;
    value = known->value.value();
    return true;
}

bool StyleResolver::parsePendingValue(ResolveState& state, const css::Declaration& declaration, Value& value)
{
    Vector<char, Pool::Style> output;
    if (!substitute(state, declaration.value.text(), output, 0))
        return false;
    char* text = m_scratch.copyString(output.data(), output.size());
    StringView source(text, output.size());
    css::TokenList tokens;
    css::tokenize(source, m_scratch, tokens);
    css::PropertySink sink;
    css::PropertyParserContext context { m_scratch, m_quirks };
    u16 shorthand = declaration.value.detail;
    PropertyId parsed = shorthand ? static_cast<PropertyId>(shorthand) : declaration.property;
    if (!css::parseProperty(parsed, tokens, source, css::TokenRange { 0, static_cast<u32>(tokens.size()) }, false, context, sink))
        return false;
    for (u32 index = 0; index < sink.count; ++index) {
        if (sink.items[index].property == declaration.property) {
            value = sink.items[index].value;
            return true;
        }
    }
    return false;
}

void StyleResolver::copyFromStyle(ResolveState& state, PropertyId property, const ComputedStyle& source)
{
    const PropertyStorage& storage = kPropertyStorage[static_cast<u32>(property)];
    if (storage.group == StyleGroup::None)
        return;
    const void* from = fieldOf(source, storage);
    const void* current = static_cast<const u8*>(state.builder.group(storage.group)) + storage.offset;
    if (fieldsEqual(storage.kind, from, current))
        return;
    copyField(storage.kind, fieldOf(state.builder.mutableGroup(storage.group), storage), from);
}

void StyleResolver::applyValue(ResolveState& state, PropertyId property, const Value& value, const ComputedStyle* parent)
{
    const PropertyStorage& storage = kPropertyStorage[static_cast<u32>(property)];
    if (storage.group == StyleGroup::None)
        return;
    ConversionContext context { m_scratch };
    context.containerWidth = state.containerWidth;
    context.containerHeight = state.containerHeight;
    context.containerInline = state.containerInline;
    context.containerBlock = state.containerBlock;
    context.vertical = state.writingMode != Keyword::HorizontalTb;
    context.fontSize = state.fontSize;
    context.parentFontSize = state.parentFontSize;
    context.rootFontSize = m_rootStyle && !state.isRoot ? m_rootStyle->fontSize() : 16 * state.zoom;
    context.lineHeight = state.lineHeight;
    context.rootLineHeight = context.rootFontSize * 1.2f;
    context.viewportWidth = m_environment.viewportWidth;
    context.viewportHeight = m_environment.viewportHeight;
    context.zoom = state.zoom;
    context.currentColor = property == PropertyId::Color ? (parent ? parent->color() : 0x000000ff) : state.color;
    context.dark = state.dark;
    context.baseUrl = state.baseUrl;
    const css::PropertyInfo& info = css::propertyInfo(property);
    const void* current = static_cast<const u8*>(state.builder.group(storage.group)) + storage.offset;
    switch (storage.kind) {
    case StorageKind::Keyword: {
        Keyword keyword = value.isKeyword() ? value.keywordValue() : Keyword::Invalid;
        if (property == PropertyId::Display && value.kind == css::ValueKind::List && value.count == 2) {
            Keyword outer = value.items()[0].keywordValue();
            Keyword inner = value.items()[1].keywordValue();
            if (inner == Keyword::Ruby)
                keyword = Keyword::VendorInternalBlockRuby;
            else if (inner == Keyword::Math)
                keyword = Keyword::VendorInternalBlockMath;
            else if (inner == Keyword::FlowRoot)
                keyword = outer == Keyword::InlineListItem ? Keyword::InlineListItem : Keyword::ListItem;
        }
        if (property == PropertyId::TextAlign && keyword == Keyword::VendorInternalCenter) {
            Keyword inherited = parent ? parent->text().textAlign : Keyword::Start;
            keyword = inherited == Keyword::Start || inherited == Keyword::VendorInternalCenter ? Keyword::Center : inherited;
        }
        if (property == PropertyId::TextAlign && keyword == Keyword::MatchParent) {
            Keyword inherited = parent ? parent->text().textAlign : Keyword::Start;
            Keyword parentDirection = parent && parent->rightToLeft() ? Keyword::Rtl : Keyword::Ltr;
            if (inherited == Keyword::Start)
                keyword = parentDirection == Keyword::Rtl ? Keyword::Right : Keyword::Left;
            else if (inherited == Keyword::End)
                keyword = parentDirection == Keyword::Rtl ? Keyword::Left : Keyword::Right;
            else
                keyword = inherited;
        }
        if (*static_cast<const Keyword*>(current) != keyword)
            *static_cast<Keyword*>(fieldOf(state.builder.mutableGroup(storage.group), storage)) = keyword;
        break;
    }
    case StorageKind::Length: {
        Length length;
        if (info.grammar == css::Grammar::BorderWidth)
            length = convertBorderWidth(value, context);
        else if (info.grammar == css::Grammar::LineHeight)
            length = convertLineHeight(value, context);
        else
            length = convertLength(value, context);
        if (*static_cast<const Length*>(current) != length)
            *static_cast<Length*>(fieldOf(state.builder.mutableGroup(storage.group), storage)) = length;
        break;
    }
    case StorageKind::LengthPair: {
        LengthPair pair;
        if (value.kind == css::ValueKind::List && value.count == 2) {
            pair.first = convertLength(value.items()[0], context);
            pair.second = convertLength(value.items()[1], context);
        } else {
            pair.first = convertLength(value, context);
            pair.second = pair.first;
        }
        if (*static_cast<const LengthPair*>(current) != pair)
            *static_cast<LengthPair*>(fieldOf(state.builder.mutableGroup(storage.group), storage)) = pair;
        break;
    }
    case StorageKind::Color: {
        StyleColor color = convertColor(value, context);
        if (property == PropertyId::Color) {
            if (color.kind != ColorKind::Absolute)
                color = StyleColor::absolute(context.currentColor);
            state.color = color.rgba;
        }
        if (*static_cast<const StyleColor*>(current) != color)
            *static_cast<StyleColor*>(fieldOf(state.builder.mutableGroup(storage.group), storage)) = color;
        break;
    }
    case StorageKind::Number: {
        float number = convertNumber(value, context);
        if (*static_cast<const float*>(current) != number)
            *static_cast<float*>(fieldOf(state.builder.mutableGroup(storage.group), storage)) = number;
        break;
    }
    case StorageKind::Integer: {
        i32 integer = convertInteger(value, context);
        if (*static_cast<const i32*>(current) != integer)
            *static_cast<i32*>(fieldOf(state.builder.mutableGroup(storage.group), storage)) = integer;
        break;
    }
    case StorageKind::Float: {
        float number;
        if (property == PropertyId::FontSize)
            number = convertFontSize(value, context, isMonospaceOnly(state.builder.font().fontFamily));
        else if (property == PropertyId::FontWeight)
            number = convertFontWeight(value, parent ? parent->font().fontWeight : 400);
        else
            number = convertFontStretch(value);
        if (*static_cast<const float*>(current) != number)
            *static_cast<float*>(fieldOf(state.builder.mutableGroup(storage.group), storage)) = number;
        break;
    }
    case StorageKind::Tree: {
        TreeRef tree = convertTree(value, context);
        if (*static_cast<const TreeRef*>(current) != tree)
            *static_cast<TreeRef*>(fieldOf(state.builder.mutableGroup(storage.group), storage)) = tree;
        break;
    }
    }
    state.flags |= context.flags;
}

void StyleResolver::computeProperty(ResolveState& state, PropertyId property, const ComputedStyle* parent)
{
    const CascadeSlot& slot = m_slots[static_cast<u32>(property)];
    if (slot.generation != m_generation)
        return;
    Value value;
    bool valid = cascadedValue(state, slot, value);
    state.baseUrl = slot.match < state.matches.size() ? state.matches[slot.match].block->baseUrl : nullptr;
    Keyword wide = valid && value.isKeyword() ? value.keywordValue() : Keyword::Invalid;
    if (wide == Keyword::Revert || wide == Keyword::RevertLayer) {
        Value reverted;
        if (revertedValue(state, property, slot, wide == Keyword::RevertLayer, reverted)) {
            value = reverted;
            wide = value.isKeyword() ? value.keywordValue() : Keyword::Invalid;
        } else {
            wide = Keyword::Unset;
        }
    }
    bool inherited = css::propertyInfo(property).inherited();
    if (!valid)
        wide = Keyword::Unset;
    if (wide == Keyword::Unset)
        wide = inherited ? Keyword::Inherit : Keyword::Initial;
    if (wide == Keyword::Inherit) {
        if (!inherited)
            state.flags |= kStyleInheritsExplicitly;
        copyFromStyle(state, property, parent ? *parent : *m_initial);
    } else if (wide == Keyword::Initial) {
        copyFromStyle(state, property, *m_initial);
    } else {
        applyValue(state, property, value, parent);
    }
    switch (property) {
    case PropertyId::FontSize:
        state.fontSize = state.builder.font().fontSize;
        state.lineHeight = state.fontSize * 1.2f;
        break;
    case PropertyId::LineHeight: {
        const Length& lineHeight = state.builder.text().lineHeight;
        if (lineHeight.isNumber())
            state.lineHeight = lineHeight.value() * state.fontSize;
        else if (lineHeight.isFixed())
            state.lineHeight = lineHeight.value();
        else
            state.lineHeight = state.fontSize * 1.2f;
        break;
    }
    case PropertyId::Color:
        state.color = state.builder.text().color.rgba;
        break;
    case PropertyId::Zoom: {
        float zoom = state.builder.box().zoom;
        float parentZoom = parent ? parent->effectiveZoom : 1;
        state.zoom = zoom < 0 ? 1 : parentZoom * (zoom == 0 ? 1 : zoom);
        state.builder.setZoom(state.zoom);
        break;
    }
    case PropertyId::ColorScheme:
        state.dark = usedDarkScheme(state.builder.text().colorScheme.get(), m_environment.colorScheme);
        break;
    default:
        break;
    }
}

void StyleResolver::computeProperties(ResolveState& state, const ComputedStyle* parent)
{
    for (PropertyId property : kEarlyOrder)
        computeProperty(state, property, parent);
    for (u16 index : state.touched) {
        PropertyId property = static_cast<PropertyId>(index);
        if (!isEarlyProperty(property))
            computeProperty(state, property, parent);
    }
}

void StyleResolver::adjust(ResolveState& state, dom::Element* element, const ComputedStyle* parent)
{
    const StyleBoxData& box = state.builder.box();
    Keyword display = box.display;
    Keyword adjusted = display;
    bool outOfFlow = box.position == Keyword::Absolute || box.position == Keyword::Fixed;
    bool gridParent = parent && (parent->display() == Keyword::Grid || parent->display() == Keyword::InlineGrid);
    if (parent && parent->display() == Keyword::Contents && element) {
        for (dom::Element* ancestor = dom::parentElement(element); ancestor; ancestor = dom::parentElement(ancestor)) {
            const dom::ElementData* data = dom::data(ancestor);
            if (!data || !data->style) break;
            Keyword outer = static_cast<const ComputedStyle*>(data->style)->display();
            if (outer == Keyword::Contents) continue;
            gridParent = outer == Keyword::Grid || outer == Keyword::InlineGrid;
            break;
        }
    }
    if (display != Keyword::None) {
        if (state.isRoot) {
            adjusted = display == Keyword::Contents ? Keyword::Block : blockify(display);
        } else if (outOfFlow || box.floating != Keyword::None) {
            adjusted = blockify(display);
        } else if ((gridParent || (parent && isFlexOrGrid(parent->display()))) && display != Keyword::Contents) {
            adjusted = blockify(display);
        }
    }
    if (adjusted != display) {
        state.builder.mutableBox().display = adjusted;
        state.flags |= kStyleBlockified;
    }
    if ((outOfFlow || gridParent) && box.floating != Keyword::None)
        state.builder.mutableBox().floating = Keyword::None;
    Keyword overflowX = box.overflowX;
    Keyword overflowY = box.overflowY;
    auto scrollable = [](Keyword value) { return value != Keyword::Visible && value != Keyword::Clip; };
    if (scrollable(overflowX) != scrollable(overflowY)) {
        auto fix = [](Keyword value) { return value == Keyword::Visible ? Keyword::Auto : value == Keyword::Clip ? Keyword::Hidden : value; };
        StyleBoxData& mutableBox = state.builder.mutableBox();
        mutableBox.overflowX = fix(overflowX);
        mutableBox.overflowY = fix(overflowY);
    }
    const StyleBorderData& border = state.builder.border();
    bool needsFix = false;
    Keyword styles[4] = { border.borderTopStyle, border.borderRightStyle, border.borderBottomStyle, border.borderLeftStyle };
    const Length* widths[4] = { &border.borderTopWidth, &border.borderRightWidth, &border.borderBottomWidth, &border.borderLeftWidth };
    for (u32 index = 0; index < 4; ++index) {
        if ((styles[index] == Keyword::None || styles[index] == Keyword::Hidden) && !widths[index]->isZero())
            needsFix = true;
    }
    if ((border.outlineStyle == Keyword::None) && !border.outlineWidth.isZero())
        needsFix = true;
    if (needsFix) {
        StyleBorderData& mutableBorder = state.builder.mutableBorder();
        Length zero = Length::fixed(0);
        if (styles[0] == Keyword::None || styles[0] == Keyword::Hidden)
            mutableBorder.borderTopWidth = zero;
        if (styles[1] == Keyword::None || styles[1] == Keyword::Hidden)
            mutableBorder.borderRightWidth = zero;
        if (styles[2] == Keyword::None || styles[2] == Keyword::Hidden)
            mutableBorder.borderBottomWidth = zero;
        if (styles[3] == Keyword::None || styles[3] == Keyword::Hidden)
            mutableBorder.borderLeftWidth = zero;
        if (mutableBorder.outlineStyle == Keyword::None)
            mutableBorder.outlineWidth = zero;
    }
    const StyleLayoutData& layout = state.builder.layout();
    if ((layout.columnRuleStyle == Keyword::None || layout.columnRuleStyle == Keyword::Hidden) && !layout.columnRuleWidth.isZero())
        state.builder.mutableLayout().columnRuleWidth = Length::fixed(0);
    if (element && dom::isHtml(element) && (dom::tagId(element) == LXB_TAG_A || dom::tagId(element) == LXB_TAG_AREA) && dom::hasAttribute(element, "href"))
        state.flags |= kStyleIsLink | kStyleInsideLink;
    if (parent && parent->has(kStyleInsideLink))
        state.flags |= kStyleInsideLink;
    if (state.isRoot)
        state.flags |= kStyleIsRoot;
    if (state.dark)
        state.flags |= kStyleUsedDarkScheme;
}

StyleRef StyleResolver::resolveCanvasFont(StringView font, const ComputedStyle* element)
{
    if (font.isEmpty() || font.length() > 2048)
        return {};
    Arena syntax(Pool::Style, 1024);
    css::TokenList tokens;
    css::tokenize(font, syntax, tokens);
    css::TokenRange range { 0, static_cast<u32>(tokens.size()) };
    if (css::cssWideKeyword(tokens, range) != Keyword::Invalid)
        return {};
    css::PropertySink properties;
    if (!css::parseProperty(PropertyId::Font, tokens, font, range, false, { syntax, false }, properties))
        return {};
    ResolveState state(*m_initial, nullptr);
    state.fontSize = element ? element->fontSize() : 10;
    state.parentFontSize = state.fontSize;
    auto apply = [&](const css::Declaration& entry) {
        if (!entry.flags && !entry.value.isKeyword(Keyword::Initial))
            applyValue(state, entry.property, entry.value, element);
    };
    for (u32 index = 0; index < properties.count; ++index) {
        const auto& entry = properties.items[index];
        if (entry.flags)
            return {};
        if (entry.property != PropertyId::FontSize)
            apply(entry);
    }
    for (u32 index = 0; index < properties.count; ++index) {
        if (properties.items[index].property == PropertyId::FontSize)
            apply(properties.items[index]);
    }
    StyleRef resolved = state.builder.finish(m_cache);
    m_scratch.reset();
    return resolved;
}

void StyleResolver::updateAnimationTime(double time)
{
    m_animationTime = time;
    m_playback.forEach([&](u32, AnimationPlayback& playback) { playback.updateFinished(time); });
}

void StyleResolver::beginAnimationUpdate(double time)
{
    updateAnimationTime(time);
    if (m_animationEventSampling)
        m_pendingCssEvents = false;
    ++m_animationGeneration;
    m_animationsRunning = false;
    m_restingUntil = __builtin_huge_val();
}

double StyleResolver::restingTime(dom::Element* element, const AnimatedBase& base) const
{
    if (!m_independentAnimation || base.woken || !m_independentAnimation(m_independentAnimationContext, element))
        return 0;
    constexpr css::PseudoElement generated[] { css::PseudoElement::Before, css::PseudoElement::After, css::PseudoElement::Marker, css::PseudoElement::Backdrop };
    for (const auto pseudo : generated) {
        if (animatesGeneratedStyle(AnimationTarget { element, pseudo }))
            return 0;
    }
    double until = base.sampled + kMaximumAnimationRest;
    const auto rests = [&](const AnimationPlayback& playback) {
        const auto state = playback.playState(m_animationTime);
        if (state == PlaybackState::Idle || state == PlaybackState::Paused)
            return true;
        if (playback.rate != 1 || isnan(playback.startTime))
            return false;
        const auto& timing = playback.timing;
        const double end = playback.startTime + timing.endTime();
        if (state == PlaybackState::Finished)
            return end <= base.sampled;
        const double start = playback.startTime + timing.delay;
        const double active = base.sampled - start;
        double boundary = end;
        if (active < 0)
            boundary = start;
        else if (timing.duration > 0 && active < timing.activeDuration())
            boundary = start + fmin((floor(active / timing.duration) + 1) * timing.duration, timing.activeDuration());
        if (boundary > base.sampled)
            until = fmin(until, boundary);
        return true;
    };
    const AnimationTarget target { element, css::PseudoElement::None };
    if (const auto* players = m_animationPlayers.find(target)) {
        for (const auto& player : players->list) {
            const auto* playback = m_playback.find(player.id);
            if (playback && !rests(*playback))
                return 0;
        }
    }
    if (const auto* ids = m_scriptAnimationTargets.find(element)) {
        for (const auto id : *ids) {
            const auto* playback = m_playback.find(id);
            if (playback && !rests(*playback))
                return 0;
        }
    }
    if (const auto* transitions = m_transitionTargets.find(target)) {
        for (const auto& transition : transitions->transitions) {
            const auto* playback = m_playback.find(transition.animation);
            if (playback && !rests(*playback))
                return 0;
        }
    }
    return until;
}

double StyleResolver::nextAnimationTime(double now) const
{
    if (m_pendingCssEvents)
        return now;
    double next = m_restingUntil;
    if (!m_animationsRunning) {
        if (!isfinite(next))
            return next;
        m_animatedBases.forEach([&](dom::Element* element, const AnimatedBase& base) {
            if (base.resting)
                next = fmin(next, restingTime(element, base));
        });
        return next;
    }
    bool resting = true;
    m_playback.forEach([&](u32, const AnimationPlayback& playback) {
        if (!resting || !playback.rate || playback.playState(m_animationTime) != PlaybackState::Running)
            return;
        const auto* base = playback.target && playback.pseudo == css::PseudoElement::None ? m_animatedBases.find(playback.target) : nullptr;
        const double until = base ? restingTime(playback.target, *base) : 0;
        resting = until > now;
        next = fmin(next, until);
    });
    return resting ? next : now;
}

double StyleResolver::animationSampleTime(const dom::Element* element) const
{
    const auto* base = m_animatedBases.find(const_cast<dom::Element*>(element));
    return base ? base->sampled : m_animationTime;
}

bool StyleResolver::wakeAnimations(dom::Element* element, double now)
{
    bool woken = false;
    const auto wake = [&](AnimatedBase& base) {
        if (base.sampled + kMinimumAnimationInterval > now)
            return;
        base.woken = true;
        woken = true;
    };
    if (!element) {
        m_animatedBases.forEach([&](dom::Element*, AnimatedBase& base) { wake(base); });
        return woken;
    }
    if (m_animatedBases.isEmpty())
        return false;
    for (; element; element = queryParent(element)) {
        if (auto* base = m_animatedBases.find(element))
            wake(*base);
    }
    return woken;
}

void StyleResolver::finishAnimationUpdate()
{
    Vector<AnimationTarget, Pool::Style> removed;
    m_animationPlayers.forEach([&](const AnimationTarget& target, const AnimationPlayers& players) {
        if (players.generation == m_animationGeneration)
            return;
        for (const auto& player : players.list)
            detachAnimation(player);
        removed.push(target);
    });
    for (const auto& target : removed)
        m_animationPlayers.remove(target);
    removed.clear();
    m_transitionTargets.forEach([&](const AnimationTarget& target, const TransitionTarget& transitions) {
        if (transitions.generation == m_animationGeneration)
            return;
        for (const auto& transition : transitions.transitions) {
            if (auto* playback = m_playback.find(transition.animation))
                detachPlayback(*playback, m_animationTime);
        }
        removed.push(target);
    });
    for (const auto& target : removed)
        m_transitionTargets.remove(target);
    Vector<dom::Element*, Pool::Style> expiredBases;
    m_animatedBases.forEach([&](dom::Element* element, const AnimatedBase& base) {
        if (base.generation != m_animationGeneration)
            expiredBases.push(element);
    });
    for (dom::Element* element : expiredBases)
        m_animatedBases.remove(element);

    Vector<u32, Pool::Style> unretained;
    m_playback.forEach([&](u32 id, AnimationPlayback& playback) {
        if (playback.fromScript && !playback.retained) {
            unretained.push(id);
            return;
        }
        const auto state = playback.playState(m_animationTime);
        if (state == PlaybackState::Finished && !playback.reportedFinished && playback.retained)
            animationEvent(playback, AnimationEventType::PlaybackFinish, playback.currentTime(m_animationTime));
        playback.reportedFinished = state == PlaybackState::Finished;
        if (playback.fromScript && state == PlaybackState::Running && playback.hasTimeline && playback.rate
            && (playback.rate < 0 || isfinite(playback.timing.endTime()))) {
            const auto* base = playback.target && playback.pseudo == css::PseudoElement::None ? m_animatedBases.find(playback.target) : nullptr;
            m_animationsRunning |= !base || !base->resting;
        }
    });
    struct Property {
        PropertyId id;
        Atom name;
    };
    auto properties = [](const AnimationPlayback& playback) {
        Vector<Property, Pool::Style> result;
        if (playback.keyframes) {
            const auto& rule = playback.keyframes->rule;
            for (u32 frame = 0; frame < rule.frameCount; ++frame) {
                const auto& block = rule.frames[frame].block;
                for (u32 index = 0; index < block.count; ++index) {
                    const auto& declaration = block.items[index];
                    if (!(declaration.flags & css::kDeclarationImportant))
                        result.push({ declaration.property, declaration.name });
                }
            }
        }
        return result;
    };
    Vector<AnimationPlayback*, Pool::Style> replaceable;
    m_playback.forEach([&](u32, AnimationPlayback& playback) {
        if (!playback.fromScript || !playback.hasTimeline || !playback.affectsStyle()
            || playback.playState(m_animationTime) != PlaybackState::Finished)
            return;
        const auto sample = sampleAnimation(playback.timing, playback.currentTime(m_animationTime), playback.rate < 0);
        if (sample.applies && dom::shadowIncludingRoot(dom::asNode(playback.target))->type == LXB_DOM_NODE_TYPE_DOCUMENT)
            replaceable.push(&playback);
    });
    Vector<AnimationPlayback*, Pool::Style> replaced;
    for (auto* playback : replaceable) {
        if (playback->replaceState)
            continue;
        auto uncovered = properties(*playback);
        for (const auto* later : replaceable) {
            if (later->id <= playback->id || later->target != playback->target || later->pseudo != playback->pseudo)
                continue;
            const auto covers = properties(*later);
            for (usize index = 0; index < uncovered.size();) {
                bool covered = false;
                for (const auto& property : covers)
                    covered |= property.id == uncovered[index].id && property.name == uncovered[index].name;
                if (covered) uncovered.removeUnordered(index);
                else ++index;
            }
        }
        if (uncovered.isEmpty())
            replaced.push(playback);
    }
    for (auto* playback : replaced) {
        playback->replaceState = 1;
        animationEvent(*playback, AnimationEventType::PlaybackRemove, playback->currentTime(m_animationTime));
    }
    for (const auto id : unretained)
        releasePlayback(id);
}


static int animationTreeOrder(dom::Node* a, dom::Node* b)
{
    if (a == b)
        return 0;
    if (!a || !b)
        return a ? -1 : 1;
    auto depth = [](dom::Node* node) {
        usize result = 0;
        while ((node = dom::shadowIncludingParent(node)))
            ++result;
        return result;
    };
    auto ad = depth(a);
    auto bd = depth(b);
    while (ad > bd) {
        a = dom::shadowIncludingParent(a);
        --ad;
        if (a == b)
            return 1;
    }
    while (bd > ad) {
        b = dom::shadowIncludingParent(b);
        --bd;
        if (a == b)
            return -1;
    }
    while (dom::shadowIncludingParent(a) != dom::shadowIncludingParent(b)) {
        a = dom::shadowIncludingParent(a);
        b = dom::shadowIncludingParent(b);
    }
    for (auto* node = a->next; node; node = node->next) {
        if (node == b)
            return -1;
    }
    for (auto* node = b->next; node; node = node->next) {
        if (node == a)
            return 1;
    }
    return reinterpret_cast<usize>(a) < reinterpret_cast<usize>(b) ? -1 : 1;
}

static unsigned animationPseudoOrder(css::PseudoElement pseudo)
{
    switch (pseudo) {
    case css::PseudoElement::None: return 0;
    case css::PseudoElement::Marker: return 1;
    case css::PseudoElement::Before: return 2;
    case css::PseudoElement::After: return 4;
    default: return 3;
    }
}

Vector<AnimationEvent, Pool::Style> StyleResolver::takeAnimationEvents()
{
    if (m_animationEvents.size() > 1) {
        qsort(m_animationEvents.data(), m_animationEvents.size(), sizeof(AnimationEvent), [](const void* lhs, const void* rhs) {
            const auto& a = *static_cast<const AnimationEvent*>(lhs);
            const auto& b = *static_cast<const AnimationEvent*>(rhs);
            if (a.scheduledTime != b.scheduledTime)
                return a.scheduledTime < b.scheduledTime ? -1 : 1;
            if (const int order = animationTreeOrder(a.element ? dom::asNode(a.element) : nullptr, b.element ? dom::asNode(b.element) : nullptr))
                return order;
            if (a.pseudo != b.pseudo)
                return animationPseudoOrder(a.pseudo) < animationPseudoOrder(b.pseudo) ? -1 : 1;
            if (a.position != b.position)
                return a.position < b.position ? -1 : 1;
            if (!a.element && !b.element && a.animation != b.animation)
                return a.animation < b.animation ? -1 : 1;
            return a.sequence < b.sequence ? -1 : a.sequence != b.sequence;
        });
    }
    return move(m_animationEvents);
}

void StyleResolver::removeScriptEffectTarget(u32 id, dom::Element* target)
{
    if (auto* ids = m_scriptAnimationTargets.find(target)) {
        for (usize index = 0; index < ids->size(); ++index) {
            if ((*ids)[index] == id) {
                ids->remove(index);
                break;
            }
        }
        if (ids->isEmpty())
            m_scriptAnimationTargets.remove(target);
    }
}

void StyleResolver::releasePlayback(u32 id)
{
    const auto* playback = m_playback.find(id);
    if (!playback || !playback->detached || playback->retained || playback->pendingEvents)
        return;
    if (playback->fromScript && playback->affectsStyle()) {
        const auto sample = sampleAnimation(playback->timing, playback->currentTime(m_animationTime), playback->rate < 0);
        if ((sample.applies || sample.phase == AnimationPhase::Before) && dom::shadowIncludingRoot(dom::asNode(playback->target))->type == LXB_DOM_NODE_TYPE_DOCUMENT)
            return;
    }
    removeScriptEffectTarget(id, playback->target);
    m_playback.remove(id);
}

void StyleResolver::completeAnimationEvent(u32 id)
{
    auto* playback = m_playback.find(id);
    if (playback && playback->pendingEvents) {
        --playback->pendingEvents;
        releasePlayback(id);
    }
}

void StyleResolver::animationEvent(AnimationPlayback& playback, AnimationEventType type, double elapsed)
{
    if (!playback.owner && type != AnimationEventType::PlaybackFinish && type != AnimationEventType::PlaybackCancel && type != AnimationEventType::PlaybackRemove)
        return;
    double scheduled = -INFINITY;
    if (type == AnimationEventType::PlaybackCancel || type == AnimationEventType::PlaybackRemove)
        scheduled = m_animationTime;
    else if (type == AnimationEventType::PlaybackFinish && !isnan(playback.startTime) && playback.rate)
        scheduled = playback.startTime + (playback.rate < 0 ? 0 : playback.timing.endTime()) / playback.rate;
    else if (type != AnimationEventType::Cancel && !isnan(playback.startTime) && playback.rate)
        scheduled = playback.startTime + (playback.timing.delay + elapsed) / playback.rate;
    ++playback.pendingEvents;
    m_animationEvents.push({ playback.owner, playback.name, elapsed / 1000, scheduled,
        type == AnimationEventType::PlaybackFinish && !isnan(playback.finishNotificationTime) ? playback.finishNotificationTime : m_animationTime, playback.id,
        playback.position, static_cast<u32>(m_animationEvents.size()), playback.pseudo, type, playback.transition != PropertyId::Invalid });
}

void StyleResolver::queueAnimationEvents(AnimationPlayback& playback, const AnimationSample& sample)
{
    if (!m_animationEventSampling && sample.phase != AnimationPhase::Idle) {
        m_pendingCssEvents |= playback.previous.phase != sample.phase || playback.previous.iteration != sample.iteration;
        return;
    }
    const auto& timing = playback.timing;
    const auto previous = playback.previous.phase;
    const auto phase = sample.phase;
    const double start = fmax(0, fmin(-timing.delay, timing.activeDuration()));
    const double end = fmax(0, fmin(timing.endTime() - timing.delay, timing.activeDuration()));
    if (phase == AnimationPhase::Idle) {
        if (previous != AnimationPhase::Idle && previous != AnimationPhase::After)
            animationEvent(playback, AnimationEventType::Cancel, playback.cancellationTime);
    } else {
        if ((previous == AnimationPhase::Idle || previous == AnimationPhase::Before) && phase != AnimationPhase::Before)
            animationEvent(playback, AnimationEventType::Start, start);
        else if (previous == AnimationPhase::After && phase != AnimationPhase::After)
            animationEvent(playback, AnimationEventType::Start, end);

        if (previous != AnimationPhase::After && phase == AnimationPhase::After)
            animationEvent(playback, AnimationEventType::End, end);
        else if ((previous == AnimationPhase::Active || previous == AnimationPhase::After) && phase == AnimationPhase::Before) {
            animationEvent(playback, AnimationEventType::End, start);
            if (previous == AnimationPhase::After && playback.owner && m_animationEvents.size() >= 2)
                m_animationEvents.last().scheduledTime = m_animationEvents[m_animationEvents.size() - 2].scheduledTime;
        }
        else if (previous == AnimationPhase::Active && phase == AnimationPhase::Active && sample.iteration != playback.previous.iteration) {
            const auto boundary = sample.iteration + (playback.previous.iteration > sample.iteration ? 1 : 0);
            animationEvent(playback, AnimationEventType::Iteration, (boundary - timing.iterationStart) * timing.duration);
        }
    }
    playback.previous = sample;
}

void StyleResolver::detachPlayback(AnimationPlayback& playback, double now)
{
    const auto id = playback.id;
    if (!isnan(playback.currentTime(now)))
        animationEvent(playback, AnimationEventType::PlaybackCancel, 0);
    playback.cancel(now);
    queueAnimationEvents(playback, sampleAnimation(playback.timing, NAN));
    playback.owner = nullptr;
    playback.detached = true;
    releasePlayback(id);
}

void StyleResolver::detachAnimation(const AnimationPlayer& player)
{
    if (auto* playback = m_playback.find(player.id))
        detachPlayback(*playback, m_animationTime);
}

void StyleResolver::removedAnimationSubtree(dom::Node* root, double now)
{
    if (m_animationPlayers.isEmpty() && m_transitionTargets.isEmpty())
        return;
    auto within = [root](const AnimationTarget& target) {
        for (auto* node = dom::asNode(target.element); node; node = dom::shadowIncludingParent(node)) {
            if (node == root)
                return true;
        }
        return false;
    };
    Vector<AnimationTarget, Pool::Style> removed;
    m_animationPlayers.forEach([&](const AnimationTarget& target, const AnimationPlayers& players) {
        if (!within(target))
            return;
        for (const auto& player : players.list) {
            if (auto* playback = m_playback.find(player.id))
                detachPlayback(*playback, now);
        }
        removed.push(target);
    });
    for (const auto& target : removed)
        m_animationPlayers.remove(target);
    removed.clear();
    m_transitionTargets.forEach([&](const AnimationTarget& target, const TransitionTarget& entry) {
        if (!within(target))
            return;
        for (const auto& transition : entry.transitions) {
            if (auto* playback = m_playback.find(transition.animation))
                detachPlayback(*playback, now);
        }
        removed.push(target);
    });
    for (const auto& target : removed)
        m_transitionTargets.remove(target);
}

void StyleResolver::animationsFor(dom::Node* root, bool subtree, Vector<u32, Pool::Script>& ids) const
{
    if (!root)
        return;
    Vector<const AnimationPlayback*, Pool::Style> active;
    m_playback.forEach([&](u32, const AnimationPlayback& animation) {
        if (!animation.affectsStyle())
            return;
        const auto sample = sampleAnimation(animation.timing, animation.currentTime(m_animationTime), animation.rate < 0);
        if (sample.phase == AnimationPhase::Idle || (sample.phase == AnimationPhase::After && !sample.applies))
            return;
        for (auto* node = dom::asNode(animation.target); node; node = subtree ? node->parent : nullptr) {
            if (node == root) {
                active.push(&animation);
                break;
            }
        }
    });
    if (active.size() > 1) {
        qsort(active.data(), active.size(), sizeof(const AnimationPlayback*), [](const void* lhs, const void* rhs) {
            const auto& a = **static_cast<const AnimationPlayback* const*>(lhs);
            const auto& b = **static_cast<const AnimationPlayback* const*>(rhs);
            if (const int order = animationTreeOrder(dom::asNode(a.target), dom::asNode(b.target)))
                return order;
            if (a.pseudo != b.pseudo)
                return animationPseudoOrder(a.pseudo) < animationPseudoOrder(b.pseudo) ? -1 : 1;
            if (a.position != b.position)
                return a.position < b.position ? -1 : 1;
            return a.id < b.id ? -1 : a.id != b.id;
        });
    }
    for (const auto* animation : active)
        ids.push(animation->id);
}

bool StyleResolver::animationInfo(u32 id, double now, AnimationInfo& info) const
{
    const auto* playback = m_playback.find(id);
    if (!playback)
        return false;
    const auto time = playback->currentTime(now);
    const bool transition = playback->transition != PropertyId::Invalid;
    const auto sample = sampleAnimation(playback->timing, time, playback->rate < 0);
    const auto progress = sample.applies ? animationEasing(transition ? nullptr : playback->easing.get(), sample.progress, sample.before) : NAN;
    info = { m_atoms.string(playback->name), playback->target, playback->timing, time,
        playback->startTime, playback->rate, playback->playState(now), playback->pseudo, playback->hasTimeline,
        playback->hasEffect, transition, progress, sample.applies ? sample.iteration : NAN, playback->replaceState,
        playback->pendingEvents, playback->reportedFinished };
    return true;
}

bool StyleResolver::animationAction(u32 id, double now, AnimationAction action, double number, dom::Element* target)
{
    auto* playback = m_playback.find(id);
    if (!playback)
        return false;
    invalidatePlayback(*playback);
    switch (action) {
    case AnimationAction::Read: break;
    case AnimationAction::Seek: playback->seek(now, number); break;
    case AnimationAction::StartTime: playback->setStartTime(now, number); break;
    case AnimationAction::Rate: playback->setRate(now, number); break;
    case AnimationAction::Play:
        if (!playback->play(now))
            return false;
        playback->overridePause = true;
        break;
    case AnimationAction::Pause:
        if (playback->rate < 0 && isnan(playback->currentTime(now)) && !isfinite(playback->timing.endTime()))
            return false;
        playback->pause(now);
        playback->overridePause = true;
        break;
    case AnimationAction::Finish:
        if (!playback->finish(now))
            return false;
        playback->overridePause = true;
        break;
    case AnimationAction::Cancel:
        if (!isnan(playback->currentTime(now)))
            animationEvent(*playback, AnimationEventType::PlaybackCancel, 0);
        playback->cancel(now);
        queueAnimationEvents(*playback, sampleAnimation(playback->timing, NAN));
        break;
    case AnimationAction::Timeline: playback->updateTimeline(now, !isnan(number), number); break;
    case AnimationAction::Target:
        if (playback->target != target)
            removeScriptEffectTarget(id, playback->target);
        playback->target = target;
        playback->hasEffect = number > 0;
        if (!playback->hasEffect) {
            if (playback->previous.phase == AnimationPhase::Active)
                animationEvent(*playback, AnimationEventType::End, 0);
            if (playback->previous.phase != AnimationPhase::Idle)
                playback->previous.phase = AnimationPhase::After;
            playback->overrideTiming = true;
            playback->timing = { 0, 0, 1, Keyword::Normal, Keyword::None, false };
        }
        break;
    case AnimationAction::Persist:
        playback->replaceState = 2;
        break;
    case AnimationAction::ReadyPlay: {
        const auto time = playback->currentTime(now);
        playback->setStartTime(now, now - (playback->rate ? time / playback->rate : 0));
        if (playback->rate > 0 && time >= playback->timing.endTime())
            playback->holdTime = time;
        break;
    }
    case AnimationAction::Retain: playback->retained = true; break;
    case AnimationAction::Release:
        playback->retained = false;
        releasePlayback(id);
        return true;
    }
    if (playback->playState(now) != PlaybackState::Finished) {
        playback->reportedFinished = false;
        playback->finishNotificationTime = NAN;
    } else if (!playback->reportedFinished && isnan(playback->finishNotificationTime)) {
        playback->finishNotificationTime = m_animationTime;
    }
    invalidatePlayback(*playback);
    return true;
}

u32 StyleResolver::createAnimation(double now)
{
    const auto id = ++m_nextAnimationId;
    auto& playback = *m_playback.add(id, id, nullptr, now,
        AnimationTiming { 0, 0, 1, Keyword::Normal, Keyword::None, false }).value;
    playback.fromScript = true;
    playback.detached = true;
    playback.hasEffect = false;
    playback.cancel(now);
    return id;
}

bool StyleResolver::configureAnimation(u32 id, dom::Element* target, const AnimationTiming& timing, StringView easing,
    Keyword composition, css::PseudoElement pseudo, const AnimationFrameInput* input, u32 count, bool updateKeyframes, bool iterationAccumulate)
{
    auto* playback = m_playback.find(id);
    if (!playback)
        return false;
    invalidatePlayback(*playback);
    Arena parsing(Pool::Style, 512);
    css::TokenList tokens;
    css::tokenize(easing, parsing, tokens);
    css::PropertySink sink;
    if (!css::parseProperty(PropertyId::AnimationTimingFunction, tokens, easing,
            { 0, static_cast<u32>(tokens.size()) }, false, { parsing, m_quirks }, sink) || sink.count != 1)
        return false;
    const auto* value = &sink.items[0].value;
    if (value->kind == css::ValueKind::List) {
        if (value->count != 1)
            return false;
        value = value->items();
    }
    playback->easing = makeTree(*value);
    if (updateKeyframes) {
        auto* data = constructAt<ScriptKeyframes>(memory::allocate(Pool::Style, sizeof(ScriptKeyframes)));
        auto* frames = data->arena.makeArray<css::Keyframe>(count);
        for (u32 index = 0; index < count; ++index) {
            auto* offset = data->arena.makeArray<float>(1);
            *offset = input[index].offset;
            css::DeclarationBlock block;
            css::parseDeclarationList(input[index].declarations, { m_atoms }, data->arena, block);
            frames[index] = { offset, block, 1, input[index].composition };
        }
        data->rule.frames = frames;
        data->rule.frameCount = count;
        playback->keyframes = Ref<ScriptKeyframes>::adopt(data);
    }
    const bool scriptedEffect = playback->keyframes.get() || playback->fromScript || target != playback->owner;
    if (playback->target && playback->target != target)
        removeScriptEffectTarget(id, playback->target);
    if (scriptedEffect && target) {
        auto& ids = *m_scriptAnimationTargets.add(target).value;
        bool exists = false;
        for (const auto existing : ids)
            exists |= existing == id;
        if (!exists)
            ids.push(id);
    }
    const auto previousTime = playback->currentTime(m_animationTime);
    playback->target = target;
    playback->timing = timing;
    if (!isnan(previousTime) && previousTime > timing.endTime())
        playback->holdTime = previousTime;
    playback->overrideTiming = true;
    playback->composition = composition;
    playback->iterationComposition = iterationAccumulate ? Keyword::Accumulate : Keyword::Replace;
    playback->pseudo = pseudo;
    playback->hasEffect = true;
    invalidatePlayback(*playback);
    return true;
}

void StyleResolver::animationKeyframes(u32 id, Vector<AnimationFrameInput, Pool::Script>& output, Arena& arena) const
{
    const auto* playback = m_playback.find(id);
    if (!playback)
        return;
    const css::KeyframesRule* rule = playback->keyframes ? &playback->keyframes->rule : nullptr;
    if (!rule) {
        if (const auto* entry = m_rules.keyframes(playback->name))
            rule = entry->rule;
    }
    if (!rule)
        return;
    for (u32 index = 0; index < rule->frameCount; ++index) {
        const auto& key = rule->frames[index];
        Vector<char> declarations;
        for (u32 declaration = 0; declaration < key.block.count; ++declaration) {
            const auto& item = key.block.items[declaration];
            if (item.flags & css::kDeclarationImportant)
                continue;
            const auto name = item.flags & css::kDeclarationCustom ? m_atoms.string(item.name) : css::propertyName(item.property);
            declarations.append(name.data(), name.length());
            declarations.push(':');
            serializeCssValue(item.value, declarations);
            declarations.push(';');
        }
        const auto text = StringView(arena.copyString(declarations.data(), declarations.size()), declarations.size());
        for (u32 offset = 0; offset < key.offsetCount; ++offset)
            output.push({ key.offsets[offset], text });
    }
}

static bool animatableProperty(PropertyId property)
{
    const auto index = static_cast<u32>(property);
    return property != PropertyId::Invalid && index < css::kLonghandCount
        && !(property >= PropertyId::AnimationName && property <= PropertyId::AnimationRangeEnd)
        && property != PropertyId::Direction && property != PropertyId::UnicodeBidi
        && property != PropertyId::WritingMode && property != PropertyId::ContainerName && property != PropertyId::ContainerType
        && kPropertyStorage[index].group != StyleGroup::None;
}

bool StyleResolver::commitAnimation(u32 id, Vector<AnimationStyleValue, Pool::Script>& output, Arena& arena, StyleRef& computed)
{
    const auto* playback = m_playback.find(id);
    if (!playback || !playback->target)
        return false;
    auto* element = playback->target;
    const auto* parentElement = queryParent(element);
    const auto* parentData = parentElement ? dom::data(parentElement) : nullptr;
    const auto* parent = parentData && parentData->style ? static_cast<const ComputedStyle*>(parentData->style) : nullptr;
    const auto previous = m_commitAnimation;
    m_commitAnimation = id;
    const auto style = resolveElement(element, parent);
    computed = style;
    m_commitAnimation = previous;
    playback = m_playback.find(id);
    if (!playback)
        return false;
    const css::KeyframesRule* rule = playback->keyframes ? &playback->keyframes->rule : nullptr;
    if (!rule) {
        const auto* entry = m_rules.keyframes(playback->name);
        if (entry)
            rule = entry->rule;
    }
    struct Property {
        PropertyId id;
        Atom name;
    };
    Vector<Property, Pool::Style> properties;
    auto add = [&](PropertyId property, Atom name) {
        for (const auto& item : properties) {
            if (item.id == property && item.name == name)
                return;
        }
        properties.push({ property, name });
    };
    if (playback->transition != PropertyId::Invalid)
        add(playback->transition, {});
    if (rule) {
        for (u32 frame = 0; frame < rule->frameCount; ++frame) {
            const auto& block = rule->frames[frame].block;
            for (u32 item = 0; item < block.count; ++item) {
                const auto& declaration = block.items[item];
                if (declaration.flags & css::kDeclarationImportant)
                    continue;
                if (declaration.flags & css::kDeclarationCustom)
                    add(PropertyId::Invalid, declaration.name);
                else {
                    const auto property = physicalProperty(declaration.property, style->text().writingMode, style->text().direction);
                    if (animatableProperty(property))
                        add(property, {});
                }
            }
        }
    }
    for (const auto& property : properties) {
        Vector<char> value;
        if (property.id != PropertyId::Invalid)
            serializeComputedValue(*style, property.id, value);
        else if (const auto* custom = style->customProperty(property.name))
            serializeCssValue(custom->value(), value);
        const auto name = property.name ? m_atoms.string(property.name) : css::propertyName(property.id);
        output.push({ StringView(arena.copyString(name.data(), name.length()), name.length()),
            StringView(arena.copyString(value.data(), value.size()), value.size()) });
    }
    return true;
}

void StyleResolver::sampleTransition(Transition& transition, ResolveState& state)
{
    auto* playback = m_playback.find(transition.animation);
    if (!playback)
        return;
    const auto sample = samplePlayback(*playback);
    if (!m_commitAnimation)
        queueAnimationEvents(*playback, sample);
    m_animationsRunning |= playback->playState(m_animationTime) == PlaybackState::Running && playback->rate;
    if (sample.applies && playback->hasEffect)
        interpolateTransition(transition, *playback, sample, state);
}

void StyleResolver::interpolateTransition(const Transition& transition, const AnimationPlayback& playback, const AnimationSample& sample, ResolveState& state)
{
    const auto property = transition.property;
    const auto& storage = kPropertyStorage[static_cast<u32>(property)];
    void* output = fieldOf(state.builder.mutableGroup(storage.group), storage);
    const auto* first = fieldOf(*transition.first, storage);
    const auto* last = fieldOf(*transition.last, storage);
    const auto progress = animationEasing(playback.easing.get(), sample.progress, sample.before);
    const auto mark = m_scratch.mark();
    if (!interpolateAnimationProperty(property, storage.kind, output, first, last, output, progress, state.color, Keyword::Replace, m_scratch))
        copyField(storage.kind, output, progress < 0.5 ? first : last);
    m_scratch.rewind(mark);
}

void StyleResolver::applyTransitions(ResolveState& state, dom::Element* element, css::PseudoElement pseudo)
{
    const auto& rare = state.builder.rare();
    const auto* properties = rare.transitionProperty.get();
    const auto* durations = rare.transitionDuration.get();
    const auto* delays = rare.transitionDelay.get();
    const AnimationTarget target { element, pseudo };
    auto* existing = m_transitionTargets.find(target);
    if (m_commitAnimation) {
        if (existing) {
            for (auto& transition : existing->transitions) {
                const auto* playback = m_playback.find(transition.animation);
                if (playback && includesPlayback(*playback))
                    sampleTransition(transition, state);
            }
        }
        return;
    }
    if (!element || state.builder.box().display == Keyword::None)
        return;
    const auto length = properties && properties->kind == css::ValueKind::List ? properties->count : 1u;
    auto indexFor = [&](PropertyId property) -> i32 {
        for (u32 index = length; index; --index) {
            const auto* item = animationListItem(rare.transitionProperty, index - 1);
            if (!item || item->isKeyword(Keyword::All))
                return index - 1;
            const auto named = item->kind == css::ValueKind::Integer ? static_cast<PropertyId>(item->integer)
                : item->kind == css::ValueKind::CustomIdent ? css::lookupProperty(item->text()) : PropertyId::Invalid;
            if (css::isShorthand(named)) {
                const auto& shorthand = css::shorthandInfo(named);
                for (u32 part = 0; part < shorthand.longhandCount; ++part) {
                    if (physicalProperty(css::kShorthandLonghands[shorthand.longhandOffset + part], state.writingMode, state.direction) == property)
                        return index - 1;
                }
            } else if (physicalProperty(named, state.writingMode, state.direction) == property) {
                return index - 1;
            }
        }
        return -1;
    };
    const auto nonzeroTime = [](const Value* value) {
        if (!value)
            return false;
        if (value->kind == css::ValueKind::List) {
            for (u32 index = 0; index < value->count; ++index) {
                if (animationTime(&value->items()[index]) > 0)
                    return true;
            }
            return false;
        }
        return animationTime(value) > 0;
    };
    if (!existing && ((!nonzeroTime(durations) && !nonzeroTime(delays)) || (properties && properties->isKeyword(Keyword::None))))
        return;

    StyleBuilder snapshot(*m_initial, nullptr);
    snapshot.snapshotGroups(state.builder);
    auto base = snapshot.finish(m_cache);
    auto& entry = existing ? *existing : *m_transitionTargets.add(target).value;
    const bool update = entry.generation != m_animationGeneration;
    entry.generation = m_animationGeneration;
    if (update && entry.base && entry.base.get() != base.get()) {
        for (u32 id = 1; id < css::kLonghandCount; ++id) {
            const auto property = static_cast<PropertyId>(id);
            const auto& storage = kPropertyStorage[id];
            if (!animatableProperty(property) || css::propertyInfo(property).logical())
                continue;
            const auto* first = fieldOf(*entry.base, storage);
            const auto* last = fieldOf(*base, storage);
            if (fieldsEqual(storage.kind, first, last))
                continue;
            bool animated = false;
            for (const auto existing : state.animatedProperties)
                animated |= existing == property;
            if (animated)
                continue;
            const auto index = indexFor(property);
            const auto duration = index >= 0 ? animationTime(animationListItem(rare.transitionDuration, index)) : 0;
            const auto delay = index >= 0 ? animationTime(animationListItem(rare.transitionDelay, index)) : 0;
            const auto* behavior = index >= 0 ? animationListItem(rare.transitionBehavior, index) : nullptr;
            const bool discrete = behavior && behavior->isKeyword(Keyword::AllowDiscrete);
            StyleRef from = entry.base;
            StyleRef reversingStart = from;
            double shortening = 1;
            for (usize current = 0; current < entry.transitions.size(); ++current) {
                auto& old = entry.transitions[current];
                if (old.property != property)
                    continue;
                auto* playback = m_playback.find(old.animation);
                if (playback && playback->previous.phase != AnimationPhase::After) {
                    sampleTransition(old, state);
                    StyleBuilder sampled(*m_initial, nullptr);
                    sampled.snapshotGroups(state.builder);
                    from = sampled.finish(m_cache);
                    copyField(storage.kind, fieldOf(state.builder.mutableGroup(storage.group), storage), last);
                    if (fieldsEqual(storage.kind, fieldOf(*old.reversingStart, storage), last)) {
                        const auto eased = animationEasing(playback->easing.get(), playback->previous.progress, playback->previous.before);
                        shortening = fmin(1, fabs(eased * old.shortening + 1 - old.shortening));
                        reversingStart = old.last;
                    }
                }
                if (playback)
                    detachPlayback(*playback, m_animationTime);
                entry.transitions.remove(current);
                break;
            }
            if (duration + delay <= 0)
                continue;
            if (!discrete && (storage.kind == StorageKind::Keyword && property != PropertyId::Visibility))
                continue;
            const auto animation = ++m_nextAnimationId;
            const AnimationTiming timing { duration * shortening, delay < 0 ? delay * shortening : delay,
                1, Keyword::Normal, Keyword::Backwards, false };
            auto& playback = *m_playback.add(animation, animation, element, m_animationTime, timing).value;
            playback.name = m_atoms.intern(css::propertyName(property));
            playback.position = id;
            playback.pseudo = pseudo;
            playback.transition = property;
            if (const auto* easing = animationListItem(rare.transitionTimingFunction, index))
                playback.easing = makeTree(*easing);
            animationEvent(playback, AnimationEventType::Run, fmax(0, fmin(-timing.delay, timing.activeDuration())));
            entry.transitions.push({ property, animation, move(from), base, move(reversingStart), shortening });
        }
    }
    entry.base = move(base);
    for (usize index = 0; index < entry.transitions.size();) {
        auto& transition = entry.transitions[index];
        sampleTransition(transition, state);
        auto* playback = m_playback.find(transition.animation);
        if (!playback || playback->previous.phase == AnimationPhase::After || isnan(playback->currentTime(m_animationTime))) {
            if (playback) {
                const auto id = playback->id;
                playback->detached = true;
                playback->owner = nullptr;
                releasePlayback(id);
            }
            entry.transitions.remove(index);
        } else {
            ++index;
        }
    }
}

void StyleResolver::sampleKeyframes(ResolveState& state, const css::KeyframesRule& rule, const ComputedStyle& underlying,
    const ComputedStyle* parent, const Value* timing, double progress, bool before, Keyword composition, double accumulationCount)
{
    struct FramePoint {
        const css::Declaration* declaration { nullptr };
        const Value* timing { nullptr };
        double offset;
        Keyword composition { Keyword::Auto };
    };
    struct PropertyTrack {
        FramePoint first { nullptr, nullptr, 0 };
        FramePoint last { nullptr, nullptr, 1 };
        FramePoint end { nullptr, nullptr, 1 };
    };
    HashMap<u32, PropertyTrack, DefaultHash<u32>, Pool::Style> tracks;
    for (u32 index = 0; index < rule.frameCount; ++index) {
        const auto& key = rule.frames[index];
        const Value* segmentTiming = nullptr;
        for (u32 declaration = 0; declaration < key.block.count; ++declaration) {
            const auto& item = key.block.items[declaration];
            if (item.property == PropertyId::AnimationTimingFunction && !item.flags) {
                segmentTiming = &item.value;
                if (segmentTiming->kind == css::ValueKind::List && segmentTiming->count)
                    segmentTiming = segmentTiming->items();
            }
        }
        for (u32 declaration = 0; declaration < key.block.count; ++declaration) {
            const auto& item = key.block.items[declaration];
            if (item.flags & (css::kDeclarationImportant | css::kDeclarationCustom))
                continue;
            const auto property = physicalProperty(item.property, state.writingMode, state.direction);
            if (!animatableProperty(property))
                continue;
            const auto id = static_cast<u32>(property);
            const auto& cascaded = m_slots[id];
            if (!m_commitAnimation && cascaded.generation == m_generation && cascaded.important)
                continue;
            bool recorded = false;
            for (const auto existing : state.animatedProperties)
                recorded |= existing == property;
            if (!recorded)
                state.animatedProperties.push(property);
            auto& track = *tracks.add(id, PropertyTrack {}).value;
            for (u32 position = 0; position < key.offsetCount; ++position) {
                const double offset = key.offsets[position];
                if ((offset < progress || (offset == progress && progress < 1)) && offset >= track.first.offset)
                    track.first = { &item, segmentTiming, offset, key.composition };
                if ((offset > progress || (offset == progress && progress == 1)) && offset <= track.last.offset)
                    track.last = { &item, segmentTiming, offset, key.composition };
                if (offset == 1) track.end = { &item, segmentTiming, offset, key.composition };
            }
        }
    }

    tracks.forEach([&](u32 id, const PropertyTrack& track) {
        const auto property = static_cast<PropertyId>(id);
        const auto& storage = kPropertyStorage[id];
        void* output = fieldOf(state.builder.mutableGroup(storage.group), storage);
        auto resolvePoint = [&](const FramePoint& point) -> StyleRef {
            if (!point.declaration)
                return {};
            CascadeSlot slot {};
            slot.declaration = point.declaration;
            slot.match = kUnmatchedDeclaration;
            const auto mark = m_scratch.mark();
            Value value;
            if (!cascadedValue(state, slot, value)) {
                m_scratch.rewind(mark);
                return {};
            }
            ResolveState keyframe(underlying, &underlying);
            keyframe.zoom = state.zoom;
            keyframe.color = state.color;
            keyframe.fontSize = state.fontSize;
            keyframe.parentFontSize = state.parentFontSize;
            keyframe.lineHeight = state.lineHeight;
            keyframe.writingMode = state.writingMode;
            keyframe.direction = state.direction;
            keyframe.containerWidth = state.containerWidth;
            keyframe.containerHeight = state.containerHeight;
            keyframe.containerInline = state.containerInline;
            keyframe.containerBlock = state.containerBlock;
            keyframe.dark = state.dark;
            auto keyword = value.isKeyword() ? value.keywordValue() : Keyword::Invalid;
            if (keyword == Keyword::Unset)
                keyword = css::propertyInfo(property).inherited() ? Keyword::Inherit : Keyword::Initial;
            if (keyword == Keyword::Inherit)
                copyFromStyle(keyframe, property, parent ? *parent : *m_initial);
            else if (keyword == Keyword::Initial)
                copyFromStyle(keyframe, property, *m_initial);
            else if (keyword != Keyword::Revert && keyword != Keyword::RevertLayer)
                applyValue(keyframe, property, value, parent);
            auto result = keyframe.builder.finish(m_cache);
            m_scratch.rewind(mark);
            return result;
        };
        const auto a = resolvePoint(track.first);
        const auto b = track.first.declaration == track.last.declaration ? a : resolvePoint(track.last);
        const auto distance = track.last.offset - track.first.offset;
        const auto fraction = distance > 0 ? (progress - track.first.offset) / distance : 1;
        const auto* easing = track.first.timing ? track.first.timing : timing;
        const auto eased = easing ? animationEasing(easing, fraction, before) : fraction;
        const auto mark = m_scratch.mark();
        StyleBuilder left(a ? *a : underlying, nullptr);
        StyleBuilder right(b ? *b : underlying, nullptr);
        auto* leftValue = fieldOf(left.mutableGroup(storage.group), storage);
        auto* rightValue = fieldOf(right.mutableGroup(storage.group), storage);
        if (accumulationCount > 0 && isfinite(accumulationCount)) {
            const auto end = resolvePoint(track.end);
            StyleBuilder power(end ? *end : underlying, nullptr);
            auto* increment = fieldOf(power.mutableGroup(storage.group), storage);
            for (auto count = floor(accumulationCount); count >= 1; count = floor(count / 2)) {
                if (fmod(count, 2) >= 1) {
                    interpolateAnimationProperty(property, storage.kind, leftValue, increment, increment, leftValue, 0, state.color, Keyword::Accumulate, m_scratch);
                    interpolateAnimationProperty(property, storage.kind, rightValue, increment, increment, rightValue, 0, state.color, Keyword::Accumulate, m_scratch);
                }
                if (count >= 2)
                    interpolateAnimationProperty(property, storage.kind, increment, increment, increment, increment, 0, state.color, Keyword::Accumulate, m_scratch);
            }
        }
        const auto firstComposition = track.first.composition == Keyword::Auto ? composition : track.first.composition;
        const auto lastComposition = track.last.composition == Keyword::Auto ? composition : track.last.composition;
        if (a && firstComposition != Keyword::Replace)
            interpolateAnimationProperty(property, storage.kind, leftValue, leftValue, leftValue, output, 0, state.color, firstComposition, m_scratch);
        if (b && lastComposition != Keyword::Replace)
            interpolateAnimationProperty(property, storage.kind, rightValue, rightValue, rightValue, output, 0, state.color, lastComposition, m_scratch);
        if (!interpolateAnimationProperty(property, storage.kind, output, leftValue, rightValue, output, eased, state.color, Keyword::Replace, m_scratch))
            copyField(storage.kind, output, eased < 0.5 ? leftValue : rightValue);
        m_scratch.rewind(mark);
    });
}

void StyleResolver::applyAnimations(ResolveState& state, dom::Element* element, css::PseudoElement pseudo, const ComputedStyle*)
{
    if (!m_rules.hasKeyframes() || !element || !m_animationGeneration || state.builder.box().display == Keyword::None)
        return;
    const auto& rare = state.builder.rare();
    if (!namesAnimation(rare.animationName))
        return;
    const auto* names = rare.animationName.get();
    const AnimationTarget target { element, pseudo };
    const auto length = names->kind == css::ValueKind::List ? names->count : 1;

    auto& entry = *m_animationPlayers.add(target, AnimationPlayers {}).value;
    const bool update = entry.generation != m_animationGeneration;
    entry.generation = m_animationGeneration;
    for (auto& player : entry.list)
        player.matched = false;
    Vector<AnimationPlayer, Pool::Style> next;
    Vector<const css::KeyframesRule*, Pool::Style> rules;
    Vector<u32, Pool::Style> indices;
    for (u32 index = length; index;) {
        --index;
        const auto* name = animationListItem(rare.animationName, index);
        if (!name || (name->kind != css::ValueKind::String && name->kind != css::ValueKind::CustomIdent))
            continue;
        const auto atom = m_atoms.find(name->text());
        const auto* keyframes = atom ? m_rules.keyframes(atom) : nullptr;
        const auto* timeline = animationListItem(rare.animationTimeline, index);
        if (!keyframes || (timeline && !timeline->isKeyword(Keyword::Auto)))
            continue;
        const auto* iterations = animationListItem(rare.animationIterationCount, index);
        const auto* direction = animationListItem(rare.animationDirection, index);
        const auto* fill = animationListItem(rare.animationFillMode, index);
        const auto* playing = animationListItem(rare.animationPlayState, index);
        const AnimationTiming timing {
            animationTime(animationListItem(rare.animationDuration, index)),
            animationTime(animationListItem(rare.animationDelay, index)),
            iterations ? iterations->isKeyword(Keyword::Infinite) ? __builtin_huge_val() : iterations->number : 1,
            direction ? direction->keywordValue() : Keyword::Normal,
            fill ? fill->keywordValue() : Keyword::None,
            playing && playing->isKeyword(Keyword::Paused)
        };
        AnimationPlayer player { atom, 0, true };
        const usize oldCount = entry.list.size();
        for (usize previous = 0; previous < oldCount; ++previous) {
            auto& old = entry.list[previous];
            if (old.name == atom && !old.matched) {
                old.matched = true;
                player = old;
                break;
            }
        }
        const bool created = !player.id;
        if (created)
            player.id = ++m_nextAnimationId;
        auto& playback = *m_playback.add(player.id, player.id, element, m_animationTime, timing).value;
        playback.name = atom;
        playback.pseudo = pseudo;
        playback.position = index;
        if (!playback.overrideTiming)
            playback.updateCssTiming(m_animationTime, timing);
        const auto time = playback.currentTime(m_animationTime);
        const auto sample = sampleAnimation(playback.timing, time, playback.rate < 0);
        if ((update || created) && playback.hasEffect)
            queueAnimationEvents(playback, sample);
        m_animationsRunning |= playback.playState(m_animationTime) == PlaybackState::Running && playback.rate;
        next.push(player);
        rules.push(keyframes->rule);
        indices.push(index);
    }
    for (const auto& old : entry.list) {
        if (!old.matched)
            detachAnimation(old);
    }
    entry.list = move(next);
    if (rules.isEmpty())
        return;
    const auto& players = entry.list;
    for (usize index = rules.size(); index;) {
        --index;
        const auto* playback = m_playback.find(players[index].id);
        if (!playback || playback->target != element || playback->keyframes)
            continue;
        const auto* composition = animationListItem(rare.animationComposition, indices[index]);
        const auto* easing = animationListItem(rare.animationTimingFunction, indices[index]);
        if (!easing)
            easing = m_scratch.make<Value>(Value::keyword(Keyword::Ease));
        queueKeyframeSample(state, *playback, *rules[index], easing,
            playback->overrideTiming ? playback->composition : composition ? composition->keywordValue() : Keyword::Replace);
    }
}

AnimationSample StyleResolver::samplePlayback(const AnimationPlayback& playback) const
{
    auto timing = playback.timing;
    const auto time = playback.currentTime(m_animationTime);
    if (m_commitAnimation && (time == fmax(0, fmin(timing.delay, timing.endTime()))
        || time == fmax(0, fmin(timing.delay + timing.activeDuration(), timing.endTime()))))
        timing.fill = Keyword::Both;
    return sampleAnimation(timing, time, playback.rate < 0);
}

bool StyleResolver::includesPlayback(const AnimationPlayback& playback) const
{
    if (!m_commitAnimation)
        return playback.affectsStyle();
    const auto* limit = m_playback.find(m_commitAnimation);
    if (!limit || !playback.hasEffect || !playback.target || (playback.replaceState == 1 && playback.id != limit->id))
        return false;
    const auto category = [](const AnimationPlayback& animation) {
        return animation.transition != PropertyId::Invalid ? 2 : animation.fromScript ? 1 : 0;
    };
    const auto a = category(playback), b = category(*limit);
    return a < b || (a == b && (a == 1 ? playback.id <= limit->id : playback.position <= limit->position));
}

void StyleResolver::queueKeyframeSample(ResolveState& state, const AnimationPlayback& playback,
    const css::KeyframesRule& rule, const Value* easing, Keyword composition)
{
    if (!includesPlayback(playback))
        return;
    const auto sample = samplePlayback(playback);
    if (!sample.applies)
        return;
    state.effects.push({ &playback, &rule, easing, sample, composition });
}

void StyleResolver::applyScriptAnimations(ResolveState& state, dom::Element* element, css::PseudoElement pseudo, const ComputedStyle*)
{
    const auto* ids = m_scriptAnimationTargets.find(element);
    if (!ids)
        return;
    for (const auto id : *ids) {
        auto* playback = m_playback.find(id);
        if (!playback || playback->target != element || playback->pseudo != pseudo || !playback->keyframes)
            continue;
        m_animationsRunning |= playback->playState(m_animationTime) == PlaybackState::Running && playback->rate;
        queueKeyframeSample(state, *playback, playback->keyframes->rule, nullptr, playback->composition);
    }
}

void StyleResolver::sampleCustomKeyframes(ResolveState& state, const css::KeyframesRule& rule, const Value* timing, double progress, bool before)
{
    struct Point {
        const css::Declaration* declaration { nullptr };
        const Value* timing { nullptr };
        double offset;
    };
    struct Track {
        Point first { nullptr, nullptr, 0 };
        Point last { nullptr, nullptr, 1 };
    };
    HashMap<Atom, Track, DefaultHash<Atom>, Pool::Style> tracks;
    for (u32 index = 0; index < rule.frameCount; ++index) {
        const auto& frame = rule.frames[index];
        const Value* easing = timing;
        for (u32 item = 0; item < frame.block.count; ++item) {
            const auto& declaration = frame.block.items[item];
            if (declaration.property == PropertyId::AnimationTimingFunction && !declaration.flags)
                easing = declaration.value.kind == css::ValueKind::List && declaration.value.count ? declaration.value.items() : &declaration.value;
        }
        for (u32 item = 0; item < frame.block.count; ++item) {
            const auto& declaration = frame.block.items[item];
            if (!(declaration.flags & css::kDeclarationCustom) || (declaration.flags & css::kDeclarationImportant))
                continue;
            auto& track = *tracks.add(declaration.name, Track {}).value;
            for (u32 position = 0; position < frame.offsetCount; ++position) {
                const auto offset = frame.offsets[position];
                if ((offset < progress || (offset == progress && progress < 1)) && offset >= track.first.offset)
                    track.first = { &declaration, easing, offset };
                if ((offset > progress || (offset == progress && progress == 1)) && offset <= track.last.offset)
                    track.last = { &declaration, easing, offset };
            }
        }
    }
    tracks.forEach([&](Atom name, const Track& track) {
        const auto distance = track.last.offset - track.first.offset;
        const auto fraction = distance > 0 ? (progress - track.first.offset) / distance : 1;
        const auto* easing = track.first.timing ? track.first.timing : timing;
        const auto eased = easing ? animationEasing(easing, fraction, before) : fraction;
        const auto* declaration = eased < 0.5 ? track.first.declaration : track.last.declaration;
        if (!declaration)
            return;
        if (auto* slot = state.customSlotIndex.find(name)) {
            auto& existing = state.customSlots[*slot];
            if (!m_commitAnimation && (existing.declaration->flags & css::kDeclarationImportant))
                return;
            existing.declaration = declaration;
            existing.match = kUnmatchedDeclaration;
        } else {
            state.customSlotIndex.set(name, static_cast<u32>(state.customSlots.size()));
            state.customSlots.push({ name, declaration, kUnmatchedDeclaration, 0, CascadeOrigin::Author });
        }
    });
}

static bool declaresCustomProperties(const css::KeyframesRule& rule)
{
    for (u32 frame = 0; frame < rule.frameCount; ++frame) {
        const auto& block = rule.frames[frame].block;
        for (u32 item = 0; item < block.count; ++item) {
            if (block.items[item].flags & css::kDeclarationCustom)
                return true;
        }
    }
    return false;
}

bool StyleResolver::animatesCustomProperties(dom::Element* element) const
{
    if (const auto* players = m_animationPlayers.find(AnimationTarget { element, css::PseudoElement::None })) {
        for (const auto& player : players->list) {
            const auto* keyframes = m_rules.keyframes(player.name);
            if (keyframes && declaresCustomProperties(*keyframes->rule))
                return true;
        }
    }
    if (const auto* ids = m_scriptAnimationTargets.find(element)) {
        for (const auto id : *ids) {
            const auto* playback = m_playback.find(id);
            if (playback && playback->keyframes && declaresCustomProperties(playback->keyframes->rule))
                return true;
        }
    }
    return false;
}

void StyleResolver::storeAnimatedBase(ResolveState& state, dom::Element* element)
{
    if (animatesCustomProperties(element))
        return;
    StyleBuilder snapshot(*m_initial, nullptr);
    snapshot.snapshotGroups(state.builder);
    snapshot.setCustom(state.builder.inheritedCustom(), state.builder.plainCustom());
    snapshot.setZoom(state.builder.zoom());
    snapshot.addFlags(state.flags);
    AnimatedBase base;
    base.style = snapshot.finish(m_cache);
    base.generation = m_animationGeneration;
    base.sampled = m_animationTime;
    for (const u16 index : state.touched) {
        if (m_slots[index].important)
            base.important.push(static_cast<PropertyId>(index));
    }
    m_animatedBases.set(element, move(base));
}

void StyleResolver::applyAnimatedEffects(ResolveState& state, dom::Element* element, css::PseudoElement pseudo, const ComputedStyle* parent)
{
    applyAnimations(state, element, pseudo, parent);
    applyScriptAnimations(state, element, pseudo, parent);
    applyEffectStack(state, parent);
    applyTransitions(state, element, pseudo);
}

StyleRef StyleResolver::resolveAnimatedElement(dom::Element* element, const ComputedStyle* parent, const AnimatedBase& base)
{
    ++m_generation;
    ResolveState state(*base.style, nullptr);
    restoreAnimatedBase(state, element, parent, base);
    applyAnimatedEffects(state, element, css::PseudoElement::None, parent);
    state.builder.addFlags(state.flags);
    StyleRef resolved = state.builder.finish(m_cache);
    m_scratch.reset();
    return resolved;
}

void StyleResolver::restoreAnimatedBase(ResolveState& state, dom::Element* element, const ComputedStyle* parent, const AnimatedBase& base)
{
    const ComputedStyle& style = *base.style;
    state.parent = parent;
    state.isRoot = parent == nullptr;
    state.builder.setCustom(style.inheritedCustom, style.plainCustom);
    state.builder.setZoom(style.effectiveZoom);
    state.customsResolved = true;
    state.fontSize = style.fontSize();
    state.parentFontSize = parent ? parent->fontSize() : 16;
    const Length& lineHeight = style.text().lineHeight;
    state.lineHeight = lineHeight.isNumber() ? lineHeight.value() * state.fontSize : lineHeight.isFixed() ? lineHeight.value() : state.fontSize * 1.2f;
    state.color = style.color();
    state.zoom = style.effectiveZoom;
    state.dark = style.has(kStyleUsedDarkScheme);
    state.writingMode = style.text().writingMode;
    state.direction = style.uprightDirection() ? Keyword::Ltr : style.text().direction;
    state.flags = style.flags;
    findContainerUnits(state, queryParent(element));
    for (const PropertyId property : base.important) {
        CascadeSlot& slot = m_slots[static_cast<u32>(property)];
        slot.generation = m_generation;
        slot.important = 1;
    }
}

bool StyleResolver::isVisualProperty(PropertyId property)
{
    return property == PropertyId::Transform || property == PropertyId::Translate || property == PropertyId::Rotate
        || property == PropertyId::Scale || property == PropertyId::Opacity;
}

static constexpr u32 kVisualShift = static_cast<u32>(VisualPart::Shift);
static constexpr u32 kVisualShape = static_cast<u32>(VisualPart::Shape);

static u32 visualReach(PropertyId property)
{
    return property == PropertyId::Translate ? kVisualShift : kVisualShape;
}

static u32 visualReach(const css::KeyframesRule& rule)
{
    u32 reach = 0;
    for (u32 index = 0; index < rule.frameCount; ++index) {
        const auto& block = rule.frames[index].block;
        for (u32 item = 0; item < block.count; ++item) {
            const auto& declaration = block.items[item];
            if (declaration.flags & css::kDeclarationCustom)
                return 0;
            if (declaration.property == PropertyId::AnimationTimingFunction || declaration.property == PropertyId::AnimationComposition)
                continue;
            if (!StyleResolver::isVisualProperty(declaration.property))
                return 0;
            reach |= visualReach(declaration.property);
        }
    }
    return reach ? reach : kVisualShape;
}

bool StyleResolver::visualMotion(dom::Element* element, css::PseudoElement pseudo, VisualMotion& motion) const
{
    if (pseudo != css::PseudoElement::None || !m_animatedBases.contains(element))
        return false;
    bool shaping = false, shifting = false, mixed = false;
    const auto join = [](VisualTimeline& timeline, bool& running, const VisualTimeline& next) {
        if (!running) {
            timeline = next;
            running = true;
            return;
        }
        timeline.uniform &= next.uniform && timeline.start == next.start && timeline.duration == next.duration
            && timeline.iterations == next.iterations && timeline.direction == next.direction;
        timeline.start = fmin(timeline.start, next.start);
        timeline.end = fmax(timeline.end, next.end);
    };
    const auto settle = [](VisualTimeline& timeline) {
        if (timeline.uniform)
            return true;
        if (!isfinite(timeline.end))
            return false;
        timeline.duration = timeline.end - timeline.start;
        timeline.iterations = 1;
        timeline.direction = Keyword::Normal;
        return true;
    };
    const auto include = [&](const AnimationPlayback& playback, u32 reach) {
        const auto state = playback.playState(m_animationTime);
        if (!playback.affectsStyle() || state == PlaybackState::Idle || state == PlaybackState::Finished)
            return true;
        const auto& timing = playback.timing;
        const double current = playback.currentTime(m_animationTime);
        if (state != PlaybackState::Running || playback.rate != 1 || isnan(current) || timing.duration <= 0 || timing.iterationStart != 0
            || playback.iterationComposition == Keyword::Accumulate)
            return false;
        const double start = m_animationTime - current + timing.delay;
        const VisualTimeline next { start, timing.duration, timing.iterations, start + timing.activeDuration(), timing.direction, true };
        mixed |= reach == (kVisualShift | kVisualShape);
        if (reach == kVisualShift)
            join(motion.shift, shifting, next);
        else
            join(motion.shape, shaping, next);
        return true;
    };
    const AnimationTarget target { element, pseudo };
    if (const auto* players = m_animationPlayers.find(target)) {
        for (const auto& player : players->list) {
            const auto* playback = m_playback.find(player.id);
            if (!playback || playback->target != element || playback->keyframes)
                continue;
            const auto* entry = m_rules.keyframes(player.name);
            const u32 reach = entry ? visualReach(*entry->rule) : 0;
            if (!reach || !include(*playback, reach))
                return false;
        }
    }
    if (const auto* ids = m_scriptAnimationTargets.find(element)) {
        for (const auto id : *ids) {
            const auto* playback = m_playback.find(id);
            if (!playback || playback->target != element || playback->pseudo != pseudo || !playback->keyframes)
                continue;
            const u32 reach = visualReach(playback->keyframes->rule);
            if (!reach || !include(*playback, reach))
                return false;
        }
    }
    if (const auto* transitions = m_transitionTargets.find(target)) {
        for (const auto& transition : transitions->transitions) {
            const auto* playback = m_playback.find(transition.animation);
            if (!playback)
                continue;
            if (!isVisualProperty(transition.property) || !include(*playback, visualReach(transition.property)))
                return false;
        }
    }
    if (!shaping && !shifting)
        return false;
    motion.split = false;
    if (shifting) {
        VisualTimeline joined = motion.shape;
        join(joined, shaping, motion.shift);
        motion.split = !joined.uniform && !mixed && !isfinite(joined.end);
        if (!motion.split)
            motion.shape = joined;
    }
    return settle(motion.shape) && (!motion.split || settle(motion.shift));
}

void StyleResolver::visualStops(dom::Element* element, css::PseudoElement pseudo, VisualPart part, Vector<float, Pool::Style>& stops) const
{
    const auto collect = [&](const css::KeyframesRule& rule) {
        if (!(visualReach(rule) & static_cast<u32>(part)))
            return;
        for (u32 index = 0; index < rule.frameCount; ++index)
            stops.append(rule.frames[index].offsets, rule.frames[index].offsetCount);
    };
    if (const auto* players = m_animationPlayers.find(AnimationTarget { element, pseudo })) {
        for (const auto& player : players->list) {
            const auto* playback = m_playback.find(player.id);
            const auto* entry = m_rules.keyframes(player.name);
            if (playback && entry && playback->target == element && !playback->keyframes)
                collect(*entry->rule);
        }
    }
    if (const auto* ids = m_scriptAnimationTargets.find(element)) {
        for (const auto id : *ids) {
            const auto* playback = m_playback.find(id);
            if (playback && playback->target == element && playback->pseudo == pseudo && playback->keyframes)
                collect(playback->keyframes->rule);
        }
    }
}

StyleRef StyleResolver::visualStyleAt(dom::Element* element, css::PseudoElement pseudo, double time, VisualPart part)
{
    const AnimatedBase* base = pseudo == css::PseudoElement::None ? m_animatedBases.find(element) : nullptr;
    if (!base || m_dirty)
        return {};
    const auto* parentElement = queryParent(element);
    const auto* parentData = parentElement ? dom::data(parentElement) : nullptr;
    const auto* parent = parentData ? static_cast<const ComputedStyle*>(parentData->style) : nullptr;
    const double frameTime = m_animationTime;
    m_animationTime = time;
    ++m_generation;
    ResolveState state(*base->style, nullptr);
    restoreAnimatedBase(state, element, parent, *base);
    const AnimationTarget target { element, pseudo };
    const auto covers = [part](u32 reach) { return part == VisualPart::All || (reach & static_cast<u32>(part)); };
    if (const auto* players = m_animationPlayers.find(target)) {
        const auto& rare = base->style->rare();
        for (const auto& player : players->list) {
            const auto* playback = m_playback.find(player.id);
            const auto* entry = m_rules.keyframes(player.name);
            if (!playback || !entry || playback->target != element || playback->keyframes || !covers(visualReach(*entry->rule)))
                continue;
            const auto* composition = animationListItem(rare.animationComposition, playback->position);
            const auto* easing = animationListItem(rare.animationTimingFunction, playback->position);
            if (!easing)
                easing = m_scratch.make<Value>(Value::keyword(Keyword::Ease));
            queueKeyframeSample(state, *playback, *entry->rule, easing,
                playback->overrideTiming ? playback->composition : composition ? composition->keywordValue() : Keyword::Replace);
        }
    }
    if (const auto* ids = m_scriptAnimationTargets.find(element)) {
        for (const auto id : *ids) {
            const auto* playback = m_playback.find(id);
            if (playback && playback->target == element && playback->pseudo == pseudo && playback->keyframes && covers(visualReach(playback->keyframes->rule)))
                queueKeyframeSample(state, *playback, playback->keyframes->rule, nullptr, playback->composition);
        }
    }
    applyEffectStack(state, parent);
    if (const auto* transitions = m_transitionTargets.find(target)) {
        for (const auto& transition : transitions->transitions) {
            const auto* playback = m_playback.find(transition.animation);
            if (!playback || !playback->hasEffect || !covers(visualReach(transition.property)))
                continue;
            const auto sample = samplePlayback(*playback);
            if (sample.applies)
                interpolateTransition(transition, *playback, sample, state);
        }
    }
    state.builder.addFlags(state.flags);
    StyleRef style = state.builder.finish(m_cache);
    m_scratch.reset();
    m_animationTime = frameTime;
    return style;
}

StyleRef StyleResolver::resolveAnimationTick(dom::Element* element, const ComputedStyle* parent)
{
    AnimatedBase* base = m_animatedBases.find(element);
    if (!base)
        return resolveElement(element, parent, true, true, true);
    base->generation = m_animationGeneration;
    base->sampled = m_animationTime;
    base->resting = false;
    base->woken = false;
    return resolveAnimatedElement(element, parent, *base);
}

void StyleResolver::applyEffectStack(ResolveState& state, const ComputedStyle* parent)
{
    if (state.effects.isEmpty())
        return;
    if (state.effects.size() > 1) {
        qsort(state.effects.data(), state.effects.size(), sizeof(ResolveState::EffectSample), [](const void* lhs, const void* rhs) {
            const auto& a = *static_cast<const ResolveState::EffectSample*>(lhs)->playback;
            const auto& b = *static_cast<const ResolveState::EffectSample*>(rhs)->playback;
            if (a.fromScript != b.fromScript)
                return a.fromScript ? 1 : -1;
            if (!a.fromScript && a.position != b.position)
                return a.position < b.position ? -1 : 1;
            return a.id < b.id ? -1 : a.id != b.id;
        });
    }
    bool custom = false;
    for (const auto& effect : state.effects)
        custom |= declaresCustomProperties(*effect.rule);
    if (custom) {
        collectReusedCustomProperties(state);
        for (const auto& effect : state.effects)
            sampleCustomKeyframes(state, *effect.rule, effect.easing,
                effect.playback->easing.get() ? animationEasing(effect.playback->easing.get(), effect.sample.progress, effect.sample.before) : effect.sample.progress, effect.sample.before);
        state.customs.clear();
        state.customIndex.clear();
        resolveCustomProperties(state, parent);
        computeProperties(state, parent);
    }
    for (const auto& effect : state.effects) {
        StyleBuilder base(*m_initial, nullptr);
        base.snapshotGroups(state.builder);
        const auto underlying = base.finish(m_cache);
        sampleKeyframes(state, *effect.rule, *underlying, parent, effect.easing,
            effect.playback->easing.get() ? animationEasing(effect.playback->easing.get(), effect.sample.progress, effect.sample.before) : effect.sample.progress, effect.sample.before, effect.composition,
            effect.playback->iterationComposition == Keyword::Accumulate ? effect.sample.iteration : 0);
    }
}

bool StyleResolver::MatchedStyle::accepts(const ResolveState& state) const
{
    if (parent.get() != state.parent || matches.size() != state.matches.size())
        return false;
    for (usize index = 0; index < matches.size(); ++index) {
        if (matches[index] != state.matches[index])
            return false;
    }
    return true;
}

bool StyleResolver::canShareStyle(dom::Element* element, const ResolveState& state) const
{
    if (!state.parent || state.parent->display() == Keyword::Contents || !m_sizeContainers.isEmpty())
        return false;
    if (dom::isHtml(element) && (dom::tagId(element) == LXB_TAG_A || dom::tagId(element) == LXB_TAG_AREA))
        return false;
    if (!state.matches.isEmpty() && state.matches.last().attachment != kAttachmentRules)
        return false;
    const AnimationTarget target { element, css::PseudoElement::None };
    return !m_animationPlayers.contains(target) && !m_transitionTargets.contains(target) && !m_scriptAnimationTargets.contains(element);
}

StyleRef StyleResolver::resolveElement(dom::Element* element, const ComputedStyle* parent, bool animate)
{
    return resolveElement(element, parent, animate, false, false);
}

StyleRef StyleResolver::resolveElement(dom::Element* element, const ComputedStyle* parent, bool animate, bool share, bool captureAnimatedBase)
{
    if (m_dirty)
        rebuild();
    ++m_generation;
    ResolveState state(*m_initial, parent);
    state.parent = parent;
    state.isRoot = parent == nullptr;
    state.fontSize = parent ? parent->fontSize() : 16;
    state.parentFontSize = state.fontSize;
    state.color = parent ? parent->color() : 0x000000ff;
    state.zoom = parent ? parent->effectiveZoom : 1;
    if (parent) {
        const Length& lineHeight = parent->text().lineHeight;
        state.lineHeight = lineHeight.isNumber() ? lineHeight.value() * state.fontSize : lineHeight.isFixed() ? lineHeight.value() : state.fontSize * 1.2f;
        state.dark = usedDarkScheme(parent->text().colorScheme.get(), m_environment.colorScheme);
    }
    if (!m_sizeContainers.isEmpty())
        findContainerUnits(state, queryParent(element));
    collectMatches(element, css::PseudoElement::None, state.matches);
    u32 key = 0;
    share = share && canShareStyle(element, state);
    if (share) {
        key = parent->cachedHash;
        for (const auto& match : state.matches)
            key = combineHash(key, match.position);
        const auto* entry = m_matchedStyles.find(key);
        if (entry && entry->accepts(state))
            return entry->style;
    }
    cascade(state, state.matches);
    computeProperties(state, parent);
    adjust(state, element, parent);
    if (captureAnimatedBase)
        storeAnimatedBase(state, element);
    if (animate)
        applyAnimatedEffects(state, element, css::PseudoElement::None, parent);
    state.builder.addFlags(state.flags);
    StyleRef style = state.builder.finish(m_cache);
    m_scratch.reset();
    if (share && !namesAnimation(style->rare().animationName) && canShareStyle(element, state)) {
        if (m_matchedStyles.size() >= kMaximumMatchedStyles)
            m_matchedStyles.clear();
        m_matchedStyles.set(key, MatchedStyle { StyleRef::retain(const_cast<ComputedStyle*>(parent)), move(state.matches), style });
    }
    return style;
}

StyleRef StyleResolver::resolvePseudoElement(dom::Element* element, css::PseudoElement pseudo, const ComputedStyle& elementStyle, bool generatedBox)
{
    if (m_dirty)
        rebuild();
    if (!m_rules.hasPseudoRules(pseudo))
        return StyleRef();
    ++m_generation;
    ResolveState state(*m_initial, &elementStyle);
    state.parent = &elementStyle;
    state.fontSize = elementStyle.fontSize();
    state.parentFontSize = state.fontSize;
    state.color = elementStyle.color();
    state.zoom = elementStyle.effectiveZoom;
    bool inheritedFilter = m_filterActive;
    if (!inheritedFilter) {
        m_filter.clear();
        for (dom::Element* ancestor = dom::parentElement(element); ancestor; ancestor = dom::parentElement(ancestor)) {
            if (const dom::ElementData* data = dom::data(ancestor))
                m_filter.push(*data, m_atoms);
        }
        m_filterActive = true;
    }
    findContainerUnits(state, element);
    collectMatches(element, pseudo, state.matches);
    m_filterActive = inheritedFilter;
    if (state.matches.isEmpty())
        return StyleRef();
    const bool requiresContent = generatedBox && (pseudo == css::PseudoElement::Before || pseudo == css::PseudoElement::After);
    if (requiresContent) {
        bool hasContent = false;
        for (const auto& match : state.matches) {
            if (match.block->hasContent) {
                hasContent = true;
                break;
            }
        }
        if (!hasContent)
            return StyleRef();
    }
    cascade(state, state.matches);
    if (requiresContent) {
        const CascadeSlot& content = m_slots[static_cast<u32>(PropertyId::Content)];
        if (content.generation != m_generation || (!(content.declaration->flags & css::kDeclarationPending) && (content.declaration->value.isKeyword(Keyword::None) || content.declaration->value.isKeyword(Keyword::Normal)))) {
            m_scratch.reset();
            return StyleRef();
        }
    }
    computeProperties(state, &elementStyle);
    adjust(state, nullptr, &elementStyle);
    if (pseudo == css::PseudoElement::Before || pseudo == css::PseudoElement::After || pseudo == css::PseudoElement::Marker || pseudo == css::PseudoElement::Backdrop)
        applyAnimations(state, element, pseudo, &elementStyle);
    applyScriptAnimations(state, element, pseudo, &elementStyle);
    applyEffectStack(state, &elementStyle);
    applyTransitions(state, element, pseudo);
    state.builder.addFlags(state.flags);
    StyleRef style = state.builder.finish(m_cache);
    m_scratch.reset();
    return style;
}

StyleRef StyleResolver::generatedPseudoElement(dom::Element* element, css::PseudoElement pseudo, const ComputedStyle& elementStyle)
{
    const AnimationTarget target { element, pseudo };
    if (const StyleRef* cached = m_generatedStyles.find(target)) {
        if (!animatesGeneratedStyle(target) || sampledGeneratedStyle(target)) {
            if (*cached && (*cached)->display() != Keyword::None)
                retainGeneratedAnimation(target);
            return *cached;
        }
    }
    StyleRef style = resolvePseudoElement(element, pseudo, elementStyle, true);
    m_generatedStyles.set(target, style);
    return style;
}

void StyleResolver::forgetGeneratedStyles(dom::Element* element)
{
    if (m_generatedStyles.isEmpty())
        return;
    m_generatedStyles.remove(AnimationTarget { element, css::PseudoElement::Before });
    m_generatedStyles.remove(AnimationTarget { element, css::PseudoElement::After });
}

static bool affectsChildren(const ComputedStyle& previous, const ComputedStyle& next)
{
    for (u32 index = 0; index < kInheritedGroupCount; ++index) {
        if (previous.groups[index] != next.groups[index])
            return true;
    }
    return previous.inheritedCustom != next.inheritedCustom || previous.effectiveZoom != next.effectiveZoom
        || previous.display() != next.display() || previous.has(kStyleInsideLink) != next.has(kStyleInsideLink);
}

static bool changesMarker(const ComputedStyle& previous, const ComputedStyle& next)
{
    if (next.display() != Keyword::ListItem || (&previous.text() == &next.text() && &previous.font() == &next.font()))
        return false;
    const Value* type = next.text().listStyleType.get();
    return type && !type->isKeyword(Keyword::None);
}

bool StyleResolver::refreshGeneratedStyles(dom::Document& document, dom::Element* element, const ComputedStyle* previous, const ComputedStyle& next, bool animationTick)
{
    if (previous && previous != &next && changesMarker(*previous, next))
        return false;
    const bool sameInheritance = animationTick && previous && !affectsChildren(*previous, next);
    StyleRef before;
    StyleRef currentBefore;
    constexpr css::PseudoElement generated[] = { css::PseudoElement::Before, css::PseudoElement::After };
    for (const css::PseudoElement pseudo : generated) {
        const AnimationTarget target { element, pseudo };
        const StyleRef* cached = m_generatedStyles.find(target);
        if (!cached) {
            document.noteLayoutChange(dom::asNode(element));
            continue;
        }
        const StyleRef superseded = *cached;
        if (!superseded && !m_rules.hasPseudoRules(pseudo))
            continue;
        const bool reusable = sameInheritance && (!superseded || !superseded->has(kStyleInheritsExplicitly))
            && (!animatesGeneratedStyle(target) || sampledGeneratedStyle(target));
        if (!reusable)
            m_generatedStyles.remove(target);
        const StyleRef current = generatedPseudoElement(element, pseudo, next);
        if (pseudo == css::PseudoElement::Before) {
            before = superseded;
            currentBefore = current;
        } else if (superseded && superseded.get() == before.get() && current.get() != currentBefore.get()) {
            return false;
        }
        if (current.get() == superseded.get())
            continue;
        document.noteLayoutChange(dom::asNode(element));
        if (!current || !superseded)
            return false;
        noteGeneratedRestyle(*dom::data(element), pseudo, superseded, current);
    }
    return true;
}

bool StyleResolver::animatesGeneratedStyle(const AnimationTarget& target) const
{
    const auto* players = m_animationPlayers.find(target);
    const auto* transitions = m_transitionTargets.find(target);
    if ((players && !players->list.isEmpty()) || (transitions && !transitions->transitions.isEmpty()))
        return true;
    if (const auto* ids = m_scriptAnimationTargets.find(target.element)) {
        for (const auto id : *ids) {
            const auto* playback = m_playback.find(id);
            if (playback && playback->pseudo == target.pseudo && playback->affectsStyle())
                return true;
        }
    }
    return false;
}

bool StyleResolver::sampledGeneratedStyle(const AnimationTarget& target) const
{
    const auto* players = m_animationPlayers.find(target);
    const auto* transitions = m_transitionTargets.find(target);
    return (players || transitions) && (!players || players->generation == m_animationGeneration)
        && (!transitions || transitions->generation == m_animationGeneration);
}

void StyleResolver::retainGeneratedAnimation(const AnimationTarget& target)
{
    if (auto* players = m_animationPlayers.find(target))
        players->generation = m_animationGeneration;
    if (auto* transitions = m_transitionTargets.find(target))
        transitions->generation = m_animationGeneration;
}

void StyleResolver::noteAnimatedGeneratedLayout(dom::Document& document) const
{
    auto note = [&](const AnimationTarget& target) {
        if (target.element && target.pseudo != css::PseudoElement::None)
            document.noteLayoutChange(dom::asNode(target.element));
    };
    m_animationPlayers.forEach([&](const AnimationTarget& target, const AnimationPlayers&) { note(target); });
    m_transitionTargets.forEach([&](const AnimationTarget& target, const TransitionTarget&) { note(target); });
    m_playback.forEach([&](u32, const AnimationPlayback& playback) { note({ playback.target, playback.pseudo }); });
}

void StyleResolver::refreshAnimatedGeneratedStyles(dom::Document& document)
{
    if (!m_tracksRestyles || m_generatedStyles.isEmpty())
        return;
    Vector<dom::Element*, Pool::Style> elements;
    HashMap<dom::Element*, bool, DefaultHash<dom::Element*>, Pool::Style> pending;
    auto collect = [&](const AnimationTarget& target) {
        if (target.element && m_generatedStyles.contains(target) && !pending.contains(target.element)) {
            pending.set(target.element, true);
            elements.push(target.element);
        }
    };
    m_animationPlayers.forEach([&](const AnimationTarget& target, const AnimationPlayers&) { collect(target); });
    m_transitionTargets.forEach([&](const AnimationTarget& target, const TransitionTarget&) { collect(target); });
    m_playback.forEach([&](u32, const AnimationPlayback& playback) {
        if (playback.pseudo != css::PseudoElement::None && playback.affectsStyle())
            collect({ playback.target, playback.pseudo });
    });
    for (dom::Element* element : elements) {
        const auto* data = dom::data(element);
        if (!data || !data->style || data->styleGeneration != m_documentGeneration)
            continue;
        const auto& style = *static_cast<const ComputedStyle*>(data->style);
        if (style.display() == Keyword::None)
            continue;
        if (!refreshGeneratedStyles(document, element, &style, style, true)) {
            stopTrackingRestyles();
            forgetGeneratedStyles(element);
            document.noteLayoutChange(dom::asNode(element));
            return;
        }
    }
}

void StyleResolver::noteGeneratedRestyle(const dom::ElementData& data, css::PseudoElement pseudo, const StyleRef& previous, const StyleRef& next)
{
    for (GeneratedRestyle& restyle : m_generatedRestyles) {
        if (restyle.owner == &data && restyle.pseudo == pseudo) {
            restyle.next = next;
            return;
        }
    }
    m_generatedRestyles.push({ &data, pseudo, previous, next });
}

static const ComputedStyle* storeElementStyle(dom::ElementData& data, StyleRef style, u32 generation)
{
    StyleRef previous = StyleRef::adopt(static_cast<ComputedStyle*>(const_cast<void*>(data.style)));
    data.style = style.leak();
    data.styleGeneration = generation;
    return static_cast<const ComputedStyle*>(data.style);
}

const ComputedStyle* StyleResolver::resolveStyleForCSSOM(dom::Document& document, dom::Element* element)
{
    Vector<dom::Element*, Pool::Style> unresolved;
    const ComputedStyle* parent = nullptr;
    auto* root = document.documentElement();
    for (auto* candidate = element; candidate; candidate = queryParent(candidate)) {
        const auto* data = dom::data(candidate);
        if (data && data->style && data->styleGeneration == m_documentGeneration) {
            parent = static_cast<const ComputedStyle*>(data->style);
            break;
        }
        unresolved.push(candidate);
    }
    if (!parent && (unresolved.isEmpty() || unresolved.last() != root))
        return nullptr;
    while (!unresolved.isEmpty()) {
        auto* candidate = unresolved.last();
        unresolved.pop();
        auto style = resolveElement(candidate, parent, false);
        forgetGeneratedStyles(candidate);
        document.noteLayoutChange(dom::asNode(candidate));
        parent = storeElementStyle(*document.ensureData(candidate), move(style), m_documentGeneration);
    }
    return parent;
}

static void markStyleChange(dom::Element* element, u8 change)
{
    if (auto* data = dom::data(element))
        data->styleChange |= change;
}

void StyleResolver::invalidatePlayback(const AnimationPlayback& playback)
{
    if (playback.target)
        markStyleChange(playback.target, dom::kStyleChangeSelf);
    if (playback.owner)
        markStyleChange(playback.owner, dom::kStyleChangeSelf);
}

void StyleResolver::invalidateSiblings(dom::Node* node, bool following, bool preceding)
{
    if (following) {
        for (dom::Node* sibling = node->next; sibling; sibling = sibling->next) {
            if (dom::isElement(sibling))
                markStyleChange(dom::asElement(sibling), dom::kStyleChangeSubtree);
        }
    }
    if (preceding) {
        for (dom::Node* sibling = node->prev; sibling; sibling = sibling->prev) {
            if (dom::isElement(sibling))
                markStyleChange(dom::asElement(sibling), dom::kStyleChangeSubtree);
        }
    }
}

void StyleResolver::invalidateParent(dom::Node* parent)
{
    if (!parent || parent->type == LXB_DOM_NODE_TYPE_DOCUMENT)
        invalidateAll("root");
    else if (dom::isElement(parent))
        markStyleChange(dom::asElement(parent), dom::kStyleChangeSelf);
}

void StyleResolver::invalidateFormAncestors(dom::Node* node)
{
    if (!m_rules.hasFormStateSelectors())
        return;
    for (dom::Node* ancestor = node->parent; ancestor; ancestor = ancestor->parent) {
        if (dom::isElement(ancestor))
            markStyleChange(dom::asElement(ancestor), dom::kStyleChangeSelf);
    }
}

bool StyleResolver::invalidateRelational(dom::Node* node)
{
    if (m_rules.hasRelationalSelectors()) {
        invalidateAll("relational");
        return true;
    }
    if (m_rules.hasAncestorRelationalSelectors()) {
        const bool preceding = m_rules.hasPrecedingRelationalSelectors();
        for (dom::Node* current = node; current; current = current->parent) {
            if (current != node)
                invalidateRelationalAnchor(current);
            for (dom::Node* sibling = preceding ? current->prev : nullptr; sibling; sibling = sibling->prev)
                invalidateRelationalAnchor(sibling);
        }
    }
    return false;
}

void StyleResolver::invalidateRelationalAnchor(dom::Node* anchor)
{
    if (!dom::isElement(anchor))
        return;
    dom::Element* element = dom::asElement(anchor);
    const auto* data = dom::data(element);
    markStyleChange(element, dom::kStyleChangeSelf | (data ? m_rules.relationalAnchorChange(*data) : 0));
    if (data && m_rules.affectsRelationalSiblings(*data))
        invalidateSiblings(anchor, true, false);
}

void StyleResolver::invalidateElement(dom::Element* element)
{
    if (invalidateRelational(dom::asNode(element)))
        return;
    markStyleChange(element, dom::kStyleChangeSubtree);
    const bool siblingList = m_rules.hasSiblingListSelectors();
    invalidateSiblings(dom::asNode(element), siblingList || m_rules.hasSiblingSelectors(), siblingList);
}

void StyleResolver::invalidateDependents(dom::Element* element, u8 dependents)
{
    if (invalidateRelational(dom::asNode(element)))
        return;
    markStyleChange(element, dependents & kDependentSubtree ? dom::kStyleChangeSubtree : dom::kStyleChangeSelf);
    const bool siblingList = m_rules.hasSiblingListSelectors();
    invalidateSiblings(dom::asNode(element), siblingList || (dependents & kDependentSiblings), siblingList);
}

void StyleResolver::invalidateClasses(dom::Element* element, const Atom* previous, u32 previousCount)
{
    const auto* data = dom::data(element);
    if (!data || m_quirks || m_rules.hasScopedRules()) {
        invalidateElement(element);
        return;
    }
    const auto contains = [](const Atom* classes, u32 count, Atom name) {
        for (u32 index = 0; index < count; ++index) {
            if (classes[index] == name)
                return true;
        }
        return false;
    };
    u8 dependents = m_rules.attributeDependents(m_atoms.find("class"));
    for (u32 index = 0; index < previousCount; ++index) {
        if (!contains(data->classes, data->classCount, previous[index]))
            dependents |= m_rules.classDependents(previous[index]);
    }
    for (u32 index = 0; index < data->classCount; ++index) {
        if (!contains(previous, previousCount, data->classes[index]))
            dependents |= m_rules.classDependents(data->classes[index]);
    }
    invalidateDependents(element, dependents);
}

static bool affectsOnlyAttributeSelectors(dom::Element* element, StringView name)
{
    if (name.startsWith("data-") || name.startsWith("aria-"))
        return true;
    if (element->node.ns == LXB_NS_SVG)
        return name != StringView("id") && name != StringView("class") && name != StringView("lang") && name != StringView("dir") && name != StringView("href");
    static const char* const names[] = { "role", "src", "srcset", "sizes", "alt", "title", "tabindex", "loading", "decoding", "draggable" };
    for (const char* candidate : names) {
        if (name == StringView::fromCString(candidate))
            return true;
    }
    return false;
}

void StyleResolver::invalidateAttribute(dom::Element* element, StringView name)
{
    const bool xml = element->node.owner_document->type == LXB_DOM_DOCUMENT_DTYPE_XML;
    if (xml || m_rules.hasScopedRules() || !affectsOnlyAttributeSelectors(element, name)) {
        invalidateElement(element);
        return;
    }
    const Atom atom = m_atoms.findAsciiLowercase(name);
    invalidateDependents(element, atom ? m_rules.attributeDependents(atom) : 0);
}

void StyleResolver::invalidatePositionedSiblings(dom::Node* node)
{
    const bool siblingList = m_rules.hasSiblingListSelectors();
    const bool following = siblingList || m_rules.hasSiblingSelectors() || m_rules.hasLeadingPositionSelectors();
    const bool preceding = siblingList || m_rules.hasTrailingPositionSelectors();
    invalidateSiblings(node, following, preceding);
    if (!following && m_rules.hasFirstChildSelectors()) {
        if (dom::Element* next = dom::nextElementSibling(dom::asElement(node)))
            markStyleChange(next, dom::kStyleChangeSubtree);
    }
    if (!preceding && m_rules.hasLastChildSelectors()) {
        if (dom::Element* previous = dom::previousElementSibling(dom::asElement(node)))
            markStyleChange(previous, dom::kStyleChangeSubtree);
    }
}

void StyleResolver::invalidateFormControl(dom::Element* element)
{
    invalidateElement(element);
    for (dom::Node* ancestor = dom::asNode(element)->parent; ancestor; ancestor = ancestor->parent) {
        if (dom::isElement(ancestor))
            markStyleChange(dom::asElement(ancestor), dom::kStyleChangeSelf);
    }
}

void StyleResolver::invalidateInlineStyle(dom::Element* element)
{
    if (m_rules.hasStyleAttributeSelectors())
        invalidateElement(element);
    else
        markStyleChange(element, dom::kStyleChangeSelf);
}

void StyleResolver::invalidateInsertion(dom::Node* node)
{
    if (invalidateRelational(node))
        return;
    invalidateParent(node->parent);
    invalidateFormAncestors(node);
    if (!dom::isElement(node))
        return;
    markStyleChange(dom::asElement(node), dom::kStyleChangeSubtree);
    invalidatePositionedSiblings(node);
}

void StyleResolver::invalidateRemoval(dom::Node* node)
{
    if (invalidateRelational(node))
        return;
    invalidateParent(node->parent);
    invalidateFormAncestors(node);
    if (dom::isElement(node))
        invalidatePositionedSiblings(node);
}

void StyleResolver::invalidateChildren(dom::Node* parent)
{
    if (invalidateRelational(parent))
        return;
    if (parent->type == LXB_DOM_NODE_TYPE_DOCUMENT)
        invalidateAll("root");
    else if (dom::isElement(parent))
        invalidateRelationalAnchor(parent);
    invalidateFormAncestors(parent);
}

void StyleResolver::retainAnimationState(dom::Element* element)
{
    const AnimationTarget target { element, css::PseudoElement::None };
    if (auto* players = m_animationPlayers.find(target))
        players->generation = m_animationGeneration;
    if (auto* transitions = m_transitionTargets.find(target))
        transitions->generation = m_animationGeneration;
    if (const auto* base = m_animatedBases.find(element); base && !(base->resting && base->generation == m_animationGeneration))
        m_animatedBases.remove(element);
}

void StyleResolver::markAnimatedElement(dom::Element* element)
{
    if (auto* base = m_animatedBases.find(element)) {
        const double until = restingTime(element, *base);
        base->resting = until > m_animationTime;
        if (base->resting) {
            base->generation = m_animationGeneration;
            m_restingUntil = fmin(m_restingUntil, until);
            return;
        }
    }
    markStyleChange(element, dom::kStyleChangeAnimation);
}

void StyleResolver::markAnimatedElements()
{
    m_animationPlayers.forEach([&](const AnimationTarget& target, const AnimationPlayers& players) {
        if (target.pseudo == css::PseudoElement::None && !players.list.isEmpty())
            markAnimatedElement(target.element);
    });
    m_transitionTargets.forEach([&](const AnimationTarget& target, const TransitionTarget& transitions) {
        if (target.pseudo == css::PseudoElement::None && !transitions.transitions.isEmpty())
            markAnimatedElement(target.element);
    });
    m_scriptAnimationTargets.forEach([&](dom::Element* element, const Vector<u32, Pool::Style>&) {
        markAnimatedElement(element);
    });
}

static bool affectsDescendants(const ComputedStyle& previous, const ComputedStyle& next, bool root)
{
    if (root && (previous.fontSize() != next.fontSize() || !(previous.text().lineHeight == next.text().lineHeight)))
        return true;
    return previous.box().containerType != next.box().containerType
        || !(previous.box().containerName == next.box().containerName);
}

void StyleResolver::sweepStyleCache()
{
    if (m_cache.entryCount() < m_cacheSweepThreshold)
        return;
    m_rootStyle = nullptr;
    m_matchedStyles.clear();
    m_cache.sweep();
    const usize doubled = m_cache.entryCount() * 2;
    m_cacheSweepThreshold = doubled > kMinimumCacheSweepThreshold ? doubled : kMinimumCacheSweepThreshold;
}

void StyleResolver::resolveDocument(dom::Document& document)
{
    if (m_dirty)
        rebuild();
    sweepStyleCache();
    const bool all = m_recalcAll;
    m_recalcAll = false;
    m_lastPass = { 0, 0, all, all ? m_recalcCause : "marks", nullptr, 0, 0 };
    const dom::Element* marked = nullptr;
    u32 markedAt = 0;
    const auto noteMarked = [&](const dom::Element* next) {
        if (marked && m_lastPass.resolved - markedAt > m_lastPass.widestCount) {
            m_lastPass.widest = marked;
            m_lastPass.widestCount = m_lastPass.resolved - markedAt;
        }
        marked = next;
        markedAt = m_lastPass.resolved;
    };
    const bool added = !all && !m_addedRules.isEmpty();
    document.setDataReleaser(releaseElementData, this);
    ++m_documentGeneration;
    m_hasSizeContainers = false;
    dom::Element* root = document.documentElement();
    if (!root)
        return;
    if (m_generatedStylesReset) {
        m_generatedStylesReset = false;
        document.invalidateLayoutTree();
    }
    if (all) {
        stopTrackingRestyles();
    } else {
        markAnimatedElements();
    }
    enum Scope : u8 { None, Dependents, Children, Subtree };
    struct Frame {
        dom::Element* element;
        const ComputedStyle* style;
        Scope scope;
    };
    Vector<Frame, Pool::Style> stack;
    m_filter.clear();
    m_filterActive = true;
    m_rootStyle = nullptr;
    dom::Element* element = root;
    const ComputedStyle* parentStyle = nullptr;
    Scope inherited = all ? Subtree : None;
    auto nextElement = [](dom::Node* parent, dom::Node* child) -> dom::Element* {
        for (; child; child = dom::nextRenderedChild(parent, child)) {
            if (dom::isElement(child))
                return dom::asElement(child);
        }
        return nullptr;
    };
    while (element) {
        dom::ElementData* data = document.ensureData(element);
        const auto* previous = static_cast<const ComputedStyle*>(data->style);
        const u8 addedChange = added ? addedRulesChange(*data, previous, element == root) : 0;
        const u8 change = data->styleChange | addedChange;
        m_lastPass.matchedAddedRules += addedChange != 0;
        data->styleChange = 0;
        const ComputedStyle* raw = previous;
        Scope scope = inherited == Subtree ? Subtree : None;
        const bool dependsOnParent = inherited > Dependents || (inherited == Dependents && previous && previous->has(kStyleInheritsExplicitly));
        if (dependsOnParent || change || !previous) {
            if (inherited != Subtree && (change & dom::kStyleChangeSubtree))
                noteMarked(element);
            const bool previouslyHidden = previous && previous->display() == Keyword::None;
            StyleRef replaced = m_tracksRestyles ? StyleRef::retain(const_cast<ComputedStyle*>(previous)) : StyleRef();
            const bool animationTick = change == dom::kStyleChangeAnimation && previous && !previouslyHidden && !dependsOnParent;
            if (!animationTick)
                m_animatedBases.remove(element);
            raw = storeElementStyle(*data, animationTick ? resolveAnimationTick(element, parentStyle)
                : resolveElement(element, parentStyle, true, true, false), m_documentGeneration);
            const StyleRef superseded = replaced;
            noteRestyle(*data, move(replaced), raw);
            ++m_lastPass.resolved;
            if (raw != previous) {
                ++m_lastPass.changed;
                document.noteLayoutChange(dom::asNode(element));
            }
            if (!previous || (!m_tracksRestyles && raw->display() == Keyword::None)) {
                forgetGeneratedStyles(element);
            } else if (!refreshGeneratedStyles(document, element, superseded.get(), *raw, animationTick)) {
                stopTrackingRestyles();
                forgetGeneratedStyles(element);
                document.noteLayoutChange(dom::asNode(element));
            }
            if (!previous || previouslyHidden || (change & dom::kStyleChangeSubtree))
                scope = Subtree;
            else if (raw != previous && scope == None)
                scope = affectsDescendants(*previous, *raw, element == root) ? Subtree
                    : affectsChildren(*previous, *raw) ? Children : Dependents;
        } else {
            data->styleGeneration = m_documentGeneration;
            retainAnimationState(element);
        }
        m_hasSizeContainers |= raw->box().containerType == Keyword::Size || raw->box().containerType == Keyword::InlineSize;
        if (!m_rootStyle) {
            m_rootStyle = raw;
            if (m_matchedRootFontSize != raw->fontSize()) {
                m_matchedRootFontSize = raw->fontSize();
                m_matchedStyles.clear();
            }
        }
        dom::Node* node = dom::asNode(element);
        dom::Element* child = nextElement(node, dom::firstRenderedChild(node));
        if (child && raw->display() != Keyword::None) {
            m_filter.push(*data, m_atoms);
            stack.push(Frame { element, raw, scope });
            parentStyle = raw;
            inherited = scope;
            element = child;
            continue;
        }
        while (element) {
            dom::Node* parent = dom::asNode(stack.isEmpty() ? root : stack.last().element);
            dom::Element* sibling = element == root ? nullptr : nextElement(parent, dom::nextRenderedChild(parent, dom::asNode(element)));
            if (sibling) {
                element = sibling;
                break;
            }
            if (stack.isEmpty()) {
                element = nullptr;
                break;
            }
            Frame frame = stack.last();
            stack.pop();
            m_filter.pop(*dom::data(frame.element), m_atoms);
            element = frame.element;
            parentStyle = stack.isEmpty() ? nullptr : stack.last().style;
            inherited = stack.isEmpty() ? (all ? Subtree : None) : stack.last().scope;
            if (element == root) {
                element = nullptr;
                break;
            }
        }
    }
    noteMarked(nullptr);
    m_filterActive = false;
    m_addedRules.clear();
    refreshAnimatedGeneratedStyles(document);
    noteAnimatedGeneratedLayout(document);
}

void StyleResolver::noteRestyle(const dom::ElementData& data, StyleRef previous, const ComputedStyle* next)
{
    if (!m_tracksRestyles || previous.get() == next)
        return;
    if (!previous) {
        stopTrackingRestyles();
        return;
    }
    if (!m_restyled.contains(&data))
        m_restyled.set(&data, move(previous));
}

void StyleResolver::stopTrackingRestyles()
{
    m_tracksRestyles = false;
    m_restyled.clear();
    m_generatedRestyles.clear();
}

void StyleResolver::clearRestyles()
{
    m_restyled.clear();
    m_generatedRestyles.clear();
    m_tracksRestyles = true;
}

void StyleResolver::retainGeneratedTransitions()
{
    m_transitionTargets.forEach([&](const AnimationTarget& target, TransitionTarget& transitions) {
        if (target.pseudo != css::PseudoElement::None)
            transitions.generation = m_animationGeneration;
    });
}

bool StyleResolver::animatesMarkerOrBackdrop() const
{
    bool animates = false;
    auto resolvedDuringBuild = [](css::PseudoElement pseudo) {
        return pseudo == css::PseudoElement::Marker || pseudo == css::PseudoElement::Backdrop;
    };
    m_animationPlayers.forEach([&](const AnimationTarget& target, const AnimationPlayers& players) {
        animates |= resolvedDuringBuild(target.pseudo) && !players.list.isEmpty();
    });
    m_transitionTargets.forEach([&](const AnimationTarget& target, const TransitionTarget& transitions) {
        animates |= resolvedDuringBuild(target.pseudo) && !transitions.transitions.isEmpty();
    });
    m_playback.forEach([&](u32, const AnimationPlayback& playback) {
        animates |= resolvedDuringBuild(playback.pseudo) && playback.affectsStyle();
    });
    return animates;
}

u8 StyleResolver::addedRulesChange(const dom::ElementData& data, const ComputedStyle* style, bool root) const
{
    u8 change = m_addedRules.change(data);
    if (root && m_addedRules.root)
        change |= dom::kStyleChangeSelf;
    if (m_addedRules.keyframes && style && namesAnimation(style->rare().animationName))
        change |= dom::kStyleChangeSelf;
    return change;
}

}
