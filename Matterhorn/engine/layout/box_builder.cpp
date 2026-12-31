#include "layout/box_builder.h"

#include "base/memory.h"
#include "dom/form_control.h"
#include "layout/algorithms.h"
#include "layout/box_model.h"
#include "layout/counter_style.h"
#include "paint/svg.h"
#include "platform/system_memory.h"

#include <lexbor/dom/interfaces/text.h>
#include <string.h>

namespace mh::layout {

namespace {

using css::PseudoElement;
using css::ValueKind;
using style::Value;

bool isReplacedTag(u32 tag)
{
    switch (tag) {
    case LXB_TAG_IMG:
    case LXB_TAG_VIDEO:
    case LXB_TAG_CANVAS:
    case LXB_TAG_IFRAME:
    case LXB_TAG_EMBED:
    case LXB_TAG_OBJECT:
    case LXB_TAG_SVG:
    case LXB_TAG_INPUT:
    case LXB_TAG_TEXTAREA:
    case LXB_TAG_SELECT:
    case LXB_TAG_METER:
    case LXB_TAG_PROGRESS:
    case LXB_TAG_AUDIO:
        return true;
    default:
        return false;
    }
}

bool isAsciiSpace(char value)
{
    return value == ' ' || value == '\t' || value == '\n' || value == '\r' || value == '\f';
}

bool drawsNoControl(dom::Element* element, const ComputedStyle& style)
{
    if (dom::tagId(element) != LXB_TAG_INPUT || style.rare().appearance != Keyword::None)
        return false;
    const StringView type = dom::attribute(element, "type");
    return type.equalsIgnoringAsciiCase("checkbox") || type.equalsIgnoringAsciiCase("radio");
}

bool containsSlot(dom::Node* root)
{
    for (dom::Node* node = root->first_child; node; node = dom::nextInTree(root, node)) {
        if (dom::isElement(node) && dom::isHtml(dom::asElement(node)) && dom::tagId(dom::asElement(node)) == LXB_TAG_SLOT)
            return true;
    }
    return false;
}

u32 hashName(StringView name)
{
    return hashBytes(name.data(), name.length());
}

StringView counterName(const Value& value)
{
    if (value.kind == ValueKind::Function && value.count)
        return value.items()[0].text();
    return value.text();
}

}

BoxBuilder::BoxBuilder(style::StyleResolver& resolver, LayoutContext& context)
    : m_resolver(resolver)
    , m_replaced(context.replacedContent())
    , m_context(context)
{
}

StyleRef BoxBuilder::anonymousStyle(const ComputedStyle& parent, Keyword display)
{
    style::StyleBuilder builder(m_resolver.initialStyle(), &parent);
    builder.mutableBox().display = display;
    style::StyleBorderData& border = builder.mutableBorder();
    border.borderTopWidth = style::Length::fixed(0);
    border.borderRightWidth = style::Length::fixed(0);
    border.borderBottomWidth = style::Length::fixed(0);
    border.borderLeftWidth = style::Length::fixed(0);
    border.outlineWidth = style::Length::fixed(0);
    builder.mutableLayout().columnRuleWidth = style::Length::fixed(0);
    return builder.finish(m_resolver.cache());
}

StyleRef BoxBuilder::anonymousBlockStyle(const ComputedStyle& parent)
{
    auto entry = m_anonymousBlocks.add(&parent, StyleRef());
    if (entry.isNew)
        *entry.value = anonymousStyle(parent, Keyword::Block);
    return *entry.value;
}

void BoxBuilder::setFlags(Box* box, const ComputedStyle& style)
{
    Keyword position = style.position();
    if (position == Keyword::Absolute || position == Keyword::Fixed) {
        box->flags |= kBoxOutOfFlow | kBoxFormattingRoot;
        if (position == Keyword::Fixed)
            box->flags |= kBoxFixed;
    } else if (style.box().floating != Keyword::None) {
        box->flags |= kBoxFloating | kBoxFormattingRoot;
    }
    if (position == Keyword::Relative)
        box->flags |= kBoxRelative;
    else if (position == Keyword::Sticky)
        box->flags |= kBoxSticky;
    if (position != Keyword::Static || establishesTransformContext(*box))
        box->flags |= kBoxPositionedContainer;
    Keyword overflowX = style.box().overflowX;
    Keyword overflowY = style.box().overflowY;
    if ((overflowX != Keyword::Visible || overflowY != Keyword::Visible) && box->node != m_overflowSource) {
        box->flags |= kBoxClipsOverflow;
        if (overflowX != Keyword::Clip && overflowY != Keyword::Clip)
            box->flags |= kBoxFormattingRoot;
    }
    if ((supportsSizeContainment(*box) && (style.box().containerType == Keyword::Size
            || style.box().containerType == Keyword::InlineSize)) || (box->kind == BoxKind::Block && containsLayout(style.box())))
        box->flags |= kBoxFormattingRoot;
    if (box->node && dom::isElement(box->node) && dom::isHtml(dom::asElement(box->node))) {
        const u32 tag = dom::tagId(dom::asElement(box->node));
        if (tag == LXB_TAG_BUTTON)
            box->flags |= kBoxButton;
        else if (tag == LXB_TAG_FIELDSET && box->kind == BoxKind::Block)
            box->flags |= kBoxFieldset;
        if (box->kind == BoxKind::Block && box->has(kBoxButton | kBoxFieldset))
            box->flags |= kBoxFormattingRoot;
    }
    if (box->kind == BoxKind::Block && (style.layout().columnCount > 0 || !style.layout().columnWidth.isAuto())
        && style.text().writingMode == Keyword::HorizontalTb && !lineClampOf(style))
        box->flags |= kBoxFormattingRoot | kBoxMultiColumn;
    if (style.layout().columnSpan == Keyword::All && box->isInFlow() && box->kind != BoxKind::Inline)
        box->flags |= kBoxFormattingRoot | kBoxColumnSpan;
    if (box->node && box->node->parent && box->node->parent->type == LXB_DOM_NODE_TYPE_DOCUMENT)
        box->flags |= kBoxFormattingRoot;
    if (style.rightToLeft())
        box->flags |= kBoxRtl;
}

Box* BoxBuilder::createElementBox(dom::Element* element, StyleRef style)
{
    Keyword display = style->display();
    u32 tag = dom::tagId(element);
    bool html = dom::isHtml(element);
    BoxKind kind;
    u32 flags = 0;
    bool inlineLevel = false;
    switch (display) {
    case Keyword::Inline:
    case Keyword::Ruby:
    case Keyword::RubyText:
        kind = BoxKind::Inline;
        inlineLevel = true;
        break;
    case Keyword::InlineBlock:
        kind = BoxKind::Block;
        inlineLevel = true;
        flags |= kBoxFormattingRoot;
        break;
    case Keyword::InlineListItem:
        kind = BoxKind::Block;
        inlineLevel = true;
        flags |= kBoxFormattingRoot | kBoxListItem;
        break;
    case Keyword::ListItem:
        kind = BoxKind::Block;
        flags |= kBoxListItem;
        break;
    case Keyword::FlowRoot:
        kind = BoxKind::Block;
        flags |= kBoxFormattingRoot;
        break;
    case Keyword::Flex:
    case Keyword::WebkitBox:
        kind = lineClampOf(*style) ? BoxKind::Block : BoxKind::Flex;
        flags |= kBoxFormattingRoot;
        break;
    case Keyword::InlineFlex:
    case Keyword::WebkitInlineBox:
        kind = lineClampOf(*style) ? BoxKind::Block : BoxKind::Flex;
        inlineLevel = true;
        flags |= kBoxFormattingRoot;
        break;
    case Keyword::Grid:
        kind = BoxKind::Grid;
        flags |= kBoxFormattingRoot;
        break;
    case Keyword::InlineGrid:
        kind = BoxKind::Grid;
        inlineLevel = true;
        flags |= kBoxFormattingRoot;
        break;
    case Keyword::Table:
        kind = BoxKind::Table;
        flags |= kBoxFormattingRoot;
        break;
    case Keyword::InlineTable:
        kind = BoxKind::Table;
        inlineLevel = true;
        flags |= kBoxFormattingRoot;
        break;
    case Keyword::TableRowGroup:
    case Keyword::TableHeaderGroup:
    case Keyword::TableFooterGroup:
        kind = BoxKind::TableSection;
        break;
    case Keyword::TableRow:
        kind = BoxKind::TableRow;
        break;
    case Keyword::TableCell:
        kind = BoxKind::TableCell;
        flags |= kBoxFormattingRoot;
        break;
    case Keyword::TableColumn:
    case Keyword::TableColumnGroup:
        kind = BoxKind::TableColumn;
        break;
    case Keyword::TableCaption:
        kind = BoxKind::TableCaption;
        flags |= kBoxFormattingRoot;
        break;
    default:
        kind = BoxKind::Block;
        break;
    }
    const bool flexItem = (style->flags & style::kStyleBlockified) && style->box().floating == Keyword::None
        && style->box().position != Keyword::Absolute && style->box().position != Keyword::Fixed;
    if (html && tag == LXB_TAG_BR && (kind == BoxKind::Inline || (kind == BoxKind::Block && flexItem))) {
        kind = BoxKind::LineBreak;
        flags |= kBoxInlineLevel;
    } else if (html && drawsNoControl(element, *style)) {
        if (kind == BoxKind::Inline) {
            kind = BoxKind::Block;
            flags |= kBoxFormattingRoot;
        }
    } else if (html && dom::isFileInput(element)) {
        kind = BoxKind::Block;
        flags = (flags | kBoxFormattingRoot) & ~kBoxListItem;
    } else if (html && isReplacedTag(tag)) {
        if (!(tag == LXB_TAG_INPUT && dom::attribute(element, StringView::fromCString("type")).equalsIgnoringAsciiCase(StringView::fromCString("hidden")))) {
            kind = BoxKind::Replaced;
            flags &= ~kBoxListItem;
        }
    } else if (!html && tag == LXB_TAG_SVG) {
        kind = BoxKind::Replaced;
    }
    Box* box = createBox(kind, move(style), dom::asNode(element));
    box->flags |= flags;
    if (inlineLevel)
        box->flags |= kBoxInlineLevel;
    setFlags(box, box->computed());
    if (box->flags & (kBoxOutOfFlow | kBoxFloating))
        box->flags &= ~kBoxInlineLevel;
    if (kind == BoxKind::Replaced) {
        ReplacedBox* replaced = asReplaced(box);
        auto dimension = [&](const char* name, LayoutUnit& output) {
            bool ok = false;
            i32 value = parseInteger(dom::attribute(element, StringView::fromCString(name)), ok);
            if (ok && value >= 0)
                output = LayoutUnit(value);
            return ok && value >= 0;
        };
        if (tag == LXB_TAG_CANVAS || tag == LXB_TAG_IFRAME || tag == LXB_TAG_EMBED || tag == LXB_TAG_OBJECT || tag == LXB_TAG_VIDEO) {
            replaced->intrinsicWidth = LayoutUnit(300);
            replaced->intrinsicHeight = LayoutUnit(150);
            replaced->hasIntrinsicWidth = replaced->hasIntrinsicHeight = true;
        }
        const image::Image* picture = m_replaced ? m_replaced->imageFor(element) : nullptr;
        if (tag != LXB_TAG_CANVAS && picture && picture->hasInfo()) {
            const float density = m_replaced->imageDensity(element);
            replaced->intrinsicWidth = LayoutUnit::fromFloat(static_cast<float>(picture->info().width) / density);
            replaced->intrinsicHeight = LayoutUnit::fromFloat(static_cast<float>(picture->info().height) / density);
            replaced->hasIntrinsicWidth = replaced->hasIntrinsicHeight = true;
        } else if (tag == LXB_TAG_CANVAS || tag == LXB_TAG_VIDEO || tag == LXB_TAG_IMG) {
            if (dimension("width", replaced->intrinsicWidth))
                replaced->hasIntrinsicWidth = true;
            if (dimension("height", replaced->intrinsicHeight))
                replaced->hasIntrinsicHeight = true;
        }
        if (tag == LXB_TAG_SVG && !html) {
            float width = 0, height = 0;
            replaced->hasIntrinsicWidth = m_resolver.resolveAttributeLength(dom::attribute(element, "width").trimmedAsciiWhitespace(), box->computed(), width);
            replaced->hasIntrinsicHeight = m_resolver.resolveAttributeLength(dom::attribute(element, "height").trimmedAsciiWhitespace(), box->computed(), height);
            replaced->intrinsicWidth = LayoutUnit::fromFloatFloor(width);
            replaced->intrinsicHeight = LayoutUnit::fromFloatFloor(height);
            replaced->intrinsicRatio = replaced->hasIntrinsicWidth && replaced->hasIntrinsicHeight
                ? (width > 0 && height > 0 ? width / height : 0) : paint::svgAspectRatio(element);
        } else if (!(tag == LXB_TAG_IFRAME || ((tag == LXB_TAG_EMBED || tag == LXB_TAG_OBJECT) && !picture))
            && replaced->hasIntrinsicWidth && replaced->hasIntrinsicHeight && replaced->intrinsicHeight > LayoutUnit()) {
            replaced->intrinsicRatio = replaced->intrinsicWidth.toFloat() / replaced->intrinsicHeight.toFloat();
        }
    }
    return box;
}

BoxBuilder::Counter* BoxBuilder::findCounter(StringView name)
{
    u32 hash = hashName(name);
    for (usize index = m_counters.size(); index > 0; --index) {
        Counter& counter = m_counters[index - 1];
        if (counter.hash == hash && counter.name == name)
            return &counter;
    }
    return nullptr;
}

BoxBuilder::Counter& BoxBuilder::instantiate(StringView name, i32 value, bool reversed)
{
    return m_counters.emplace(Counter { hashName(name), name, value, m_depth, reversed });
}

i32 BoxBuilder::counterValue(StringView name)
{
    Counter* counter = findCounter(name);
    return counter ? counter->value : 0;
}

void BoxBuilder::popCounters()
{
    while (!m_counters.isEmpty() && m_counters.last().depth > m_depth)
        m_counters.pop();
}

void BoxBuilder::applyCounters(dom::Element* element, const ComputedStyle& style, bool listItem)
{
    const style::StyleRareData& rare = style.rare();
    const StringView listItemName = StringView::fromCString("list-item");
    auto declares = [](const Value* value) { return value && value->kind == ValueKind::List; };
    if (listItem || declares(rare.counterReset.get()) || declares(rare.counterIncrement.get()) || declares(rare.counterSet.get()))
        ++m_counterWrites;
    bool incrementsListItem = false;
    if (const Value* reset = rare.counterReset.get(); reset && reset->kind == ValueKind::List) {
        for (u32 index = 0; index < reset->count; ++index) {
            const Value& pair = reset->items()[index];
            const Value& name = pair.items()[0];
            bool reversed = name.kind == ValueKind::Function;
            StringView text = counterName(name);
            i32 value = 0;
            bool explicitValue = pair.count > 1 && pair.items()[1].kind == ValueKind::Integer;
            if (explicitValue)
                value = pair.items()[1].integer;
            if (reversed && !explicitValue && element) {
                i32 items = 0;
                for (dom::Element* child = dom::firstElementChild(dom::asNode(element)); child; child = dom::nextElementSibling(child)) {
                    const dom::ElementData* data = dom::data(child);
                    const ComputedStyle* childStyle = data ? static_cast<const ComputedStyle*>(data->style) : nullptr;
                    if (childStyle && (childStyle->display() == Keyword::ListItem || childStyle->display() == Keyword::InlineListItem))
                        ++items;
                }
                value = items + 1;
            }
            instantiate(text, value, reversed);
        }
    }
    if (const Value* increment = rare.counterIncrement.get(); increment && increment->kind == ValueKind::List) {
        for (u32 index = 0; index < increment->count; ++index) {
            const Value& pair = increment->items()[index];
            StringView text = counterName(pair.items()[0]);
            i32 amount = pair.count > 1 && pair.items()[1].kind == ValueKind::Integer ? pair.items()[1].integer : 1;
            if (text == listItemName)
                incrementsListItem = true;
            Counter* counter = findCounter(text);
            if (!counter)
                counter = &instantiate(text, 0, false);
            counter->value += amount;
        }
    }
    if (listItem && !incrementsListItem) {
        Counter* counter = findCounter(listItemName);
        if (!counter)
            counter = &instantiate(listItemName, 0, false);
        counter->value += counter->reversed ? -1 : 1;
    }
    if (const Value* set = rare.counterSet.get(); set && set->kind == ValueKind::List) {
        for (u32 index = 0; index < set->count; ++index) {
            const Value& pair = set->items()[index];
            StringView text = counterName(pair.items()[0]);
            i32 value = pair.count > 1 && pair.items()[1].kind == ValueKind::Integer ? pair.items()[1].integer : 0;
            Counter* counter = findCounter(text);
            if (!counter)
                counter = &instantiate(text, 0, false);
            counter->value = value;
        }
    }
}

usize BoxBuilder::formatCounters(StringView name, StringView separator, Keyword style, char* output, usize capacity)
{
    u32 hash = hashName(name);
    usize length = 0;
    bool first = true;
    output[0] = 0;
    for (const Counter& counter : m_counters) {
        if (counter.hash != hash || counter.name != name)
            continue;
        if (!first && length + separator.length() < capacity) {
            memcpy(output + length, separator.data(), separator.length());
            length += separator.length();
        }
        first = false;
        length += formatCounter(counter.value, style, output + length, capacity - length);
    }
    if (first)
        length = formatCounter(0, style, output, capacity);
    return length;
}

void BoxBuilder::appendText(Box* parent, const ComputedStyle& style, StringView text)
{
    if (text.isEmpty())
        return;
    Box* box = createBox(BoxKind::Text, StyleRef::retain(const_cast<ComputedStyle*>(&style)), parent->node);
    box->flags |= kBoxGenerated | kBoxInlineLevel;
    setText(*asText(box), text);
    parent->appendChild(box);
}

void BoxBuilder::appendImage(Box* parent, const ComputedStyle& style, const GeneratedImage& image, const style::TreeRef& tree, u32 index, bool marker)
{
    const bool gradient = image.value->kind == ValueKind::Gradient;
    StyleRef imageStyle = anonymousStyle(style, Keyword::Inline);
    if (gradient && !marker) {
        style::StyleBuilder builder(*imageStyle, &style);
        builder.mutableBox().width = style::Length::percent(100);
        builder.mutableBox().height = style::Length::percent(100);
        imageStyle = builder.finish(m_resolver.cache());
    }
    Box* box = createBox(BoxKind::Replaced, move(imageStyle), nullptr);
    box->flags |= kBoxGenerated | kBoxInlineLevel;
    ReplacedBox* replaced = asReplaced(box);
    replaced->generatedTree = tree;
    replaced->generatedImage = image.value;
    replaced->generatedIndex = index;
    const auto resize = [&](float width, float height) {
        replaced->intrinsicWidth = LayoutUnit::fromFloat(width);
        replaced->intrinsicHeight = LayoutUnit::fromFloat(height);
        replaced->intrinsicRatio = image.picture && height > 0 ? width / height : 0;
    };
    replaced->hasIntrinsicWidth = replaced->hasIntrinsicHeight = true;
    const image::ImageInfo* info = image.picture ? &image.picture->info() : nullptr;
    if (info) {
        replaced->picture = Ref<image::Image>::retain(image.picture);
        const float scale = style.effectiveZoom / image.density;
        resize(static_cast<float>(info->width) * scale, static_cast<float>(info->height) * scale);
    }
    if (marker && (!info || !info->hasNaturalSize)) {
        const text::Font* font = m_context.primaryFont(style);
        const float side = font ? static_cast<float>(font->metrics().roundedAscent / 2) : style.fontSize() / 2;
        resize(side, side);
    } else if (info && !info->hasNaturalSize && info->hasNaturalRatio) {
        replaced->hasIntrinsicWidth = replaced->hasIntrinsicHeight = false;
    }
    parent->appendChild(box);
}

void BoxBuilder::addContent(dom::Element* element, const style::TreeRef& tree, Box* parent, const ComputedStyle& style)
{
    const Value& content = tree.value();
    const Value* items = &content;
    u32 count = 1;
    if (content.kind == ValueKind::List && content.separator() == css::ListSeparator::Slash)
        items = &content.items()[0];
    if (items->kind == ValueKind::List) {
        count = items->count;
        items = items->items();
    }
    const Value* quotes = style.text().quotes.get();
    for (u32 index = 0; index < count; ++index) {
        const Value& item = items[index];
        char buffer[512];
        switch (item.kind) {
        case ValueKind::String:
            appendText(parent, style, item.text());
            break;
        case ValueKind::Url:
        case ValueKind::Gradient:
        case ValueKind::ImageSet:
            if (const GeneratedImage image = m_replaced ? m_replaced->generatedImage(element, item) : GeneratedImage {}; image.value)
                appendImage(parent, style, image, tree, index, false);
            break;
        case ValueKind::Keyword: {
            ++m_counterReads;
            Keyword keyword = item.keywordValue();
            bool open = keyword == Keyword::OpenQuote || keyword == Keyword::NoOpenQuote;
            bool emit = keyword == Keyword::OpenQuote || keyword == Keyword::CloseQuote;
            if (!open) {
                if (m_quoteDepth == 0)
                    break;
                --m_quoteDepth;
            }
            if (emit) {
                i32 depth = m_quoteDepth;
                if (quotes && quotes->kind == ValueKind::List && quotes->count >= 2) {
                    i32 pairs = static_cast<i32>(quotes->count / 2);
                    i32 pair = depth < pairs ? depth : pairs - 1;
                    appendText(parent, style, quotes->items()[pair * 2 + (open ? 0 : 1)].text());
                } else if (!quotes || !quotes->isKeyword(Keyword::None)) {
                    static const char* kQuotes[4] = { "\xe2\x80\x9c", "\xe2\x80\x9d", "\xe2\x80\x98", "\xe2\x80\x99" };
                    appendText(parent, style, StringView::fromCString(kQuotes[(depth == 0 ? 0 : 2) + (open ? 0 : 1)]));
                }
            }
            if (open)
                ++m_quoteDepth;
            break;
        }
        case ValueKind::Function: {
            Keyword function = item.functionName();
            if (function != Keyword::Attr)
                ++m_counterReads;
            if (function == Keyword::Attr && element && item.count) {
                appendText(parent, style, dom::attribute(element, item.items()[0].text()));
            } else if (function == Keyword::Counter && item.count) {
                Keyword counterStyle = item.count > 1 && item.items()[1].isKeyword() ? item.items()[1].keywordValue() : Keyword::Decimal;
                usize length = formatCounter(counterValue(item.items()[0].text()), counterStyle, buffer, sizeof(buffer));
                appendText(parent, style, StringView(buffer, length));
            } else if (function == Keyword::Counters && item.count >= 2) {
                Keyword counterStyle = item.count > 2 && item.items()[2].isKeyword() ? item.items()[2].keywordValue() : Keyword::Decimal;
                usize length = formatCounters(item.items()[0].text(), item.items()[1].text(), counterStyle, buffer, sizeof(buffer));
                appendText(parent, style, StringView(buffer, length));
            }
            break;
        }
        default:
            break;
        }
    }
}

void BoxBuilder::addPseudo(dom::Element* element, const ComputedStyle& style, PseudoElement pseudo, Box* parent)
{
    StyleRef pseudoStyle = m_resolver.generatedPseudoElement(element, pseudo, style);
    if (!pseudoStyle)
        return;
    const style::TreeRef tree = pseudoStyle->rare().content;
    const Value* content = tree.get();
    if (!content || content->isKeyword(Keyword::None) || content->isKeyword(Keyword::Normal) || pseudoStyle->display() == Keyword::None)
        return;
    ++m_depth;
    applyCounters(nullptr, *pseudoStyle, false);
    Box* box = createElementBox(element, pseudoStyle);
    box->flags = (box->flags | kBoxGenerated) & ~(kBoxButton | kBoxFieldset);
    if (box->kind == BoxKind::Replaced || box->kind == BoxKind::LineBreak) {
        destroyBox(box);
        box = createBox(BoxKind::Inline, pseudoStyle, dom::asNode(element));
        box->flags |= kBoxGenerated | kBoxInlineLevel;
    }
    parent->appendChild(box);
    addContent(element, tree, box, box->computed());
    fixup(box);
    --m_depth;
    popCounters();
}

void BoxBuilder::addFieldText(dom::Element* element, const ComputedStyle& style, Box* parent)
{
    StyleRef linesStyle = anonymousStyle(style, Keyword::Block);
    if (style.box().unicodeBidi == Keyword::Plaintext) {
        style::StyleBuilder builder(*linesStyle, &style);
        builder.mutableBox().unicodeBidi = Keyword::Plaintext;
        linesStyle = builder.finish(m_resolver.cache());
    }
    Box* lines = createBox(BoxKind::Block, move(linesStyle), dom::asNode(element));
    lines->flags |= kBoxGenerated | kBoxFormattingRoot | kBoxChildrenInline;
    if (style.rightToLeft())
        lines->flags |= kBoxRtl;
    parent->appendChild(lines);
    Vector<char> value;
    dom::fieldLines(element, value);
    const StringView placeholder = dom::attribute(element, "placeholder");
    if (!value.isEmpty() || placeholder.isEmpty()) {
        Box* text = createBox(BoxKind::Text, StyleRef::retain(const_cast<ComputedStyle*>(&style)), dom::asNode(element));
        text->flags |= kBoxGenerated | kBoxInlineLevel;
        setText(*asText(text), StringView(value.data(), value.size()));
        lines->appendChild(text);
        return;
    }
    StyleRef hint = m_resolver.resolvePseudoElement(element, PseudoElement::Placeholder, style);
    if (!hint || hint->display() == Keyword::None)
        return;
    Box* box = createBox(BoxKind::Inline, hint, dom::asNode(element));
    box->flags |= kBoxGenerated | kBoxInlineLevel;
    lines->appendChild(box);
    appendText(box, *hint, placeholder);
}

void BoxBuilder::addFileSelector(dom::Element* element, const ComputedStyle& style, Box* parent)
{
    style::StyleBuilder container(style, &style);
    container.mutableBox().display = Keyword::Block;
    const StyleRef containerStyle = container.finish(m_resolver.cache());
    StyleRef buttonStyle = m_resolver.resolvePseudoElement(element, PseudoElement::FileSelectorButton, *containerStyle);
    if (buttonStyle && buttonStyle->display() != Keyword::None) {
        Box* button = createElementBox(element, buttonStyle);
        button->flags = (button->flags | kBoxGenerated) & ~(kBoxButton | kBoxFieldset);
        parent->appendChild(button);
        appendText(button, button->computed(), dom::fileButtonLabel(element));
        fixup(button);
    }
    Vector<char> label;
    dom::fileLabel(element, label);
    appendText(parent, style, StringView(label.data(), label.size()));
}

void BoxBuilder::addMarker(dom::Element* element, const ComputedStyle& style, Box* parent)
{
    const Value* type = style.text().listStyleType.get();
    const style::TreeRef pictureTree = style.text().listStyleImage;
    const Value* pictureValue = pictureTree.get();
    GeneratedImage picture;
    if (m_replaced && pictureValue && !pictureValue->isKeyword())
        picture = m_replaced->generatedImage(element, *pictureValue);
    const bool pictured = picture.isAvailable();
    const bool hidden = !pictured && (!type || type->isKeyword(Keyword::None));
    StyleRef markerStyle = m_resolver.resolvePseudoElement(element, PseudoElement::Marker, style, hidden);
    if (!markerStyle && hidden)
        return;
    if (!markerStyle)
        markerStyle = anonymousStyle(style, Keyword::Inline);
    const style::TreeRef tree = markerStyle->rare().content;
    const Value* content = tree.get();
    bool customContent = content && !content->isKeyword(Keyword::Normal);
    if (customContent && content->isKeyword(Keyword::None))
        return;
    char buffer[256];
    usize length = 0;
    if (!customContent && !pictured) {
        if (hidden)
            return;
        if (type->kind == ValueKind::String) {
            length = type->count < sizeof(buffer) ? type->count : sizeof(buffer) - 1;
            memcpy(buffer, type->text().data(), length);
        } else {
            Keyword keyword = type->isKeyword() ? type->keywordValue() : Keyword::Decimal;
            if (!isBulletStyle(keyword))
                ++m_counterReads;
            length = formatCounter(counterValue(StringView::fromCString("list-item")), keyword, buffer, sizeof(buffer));
            length += counterSuffix(keyword, buffer + length, sizeof(buffer) - length);
        }
    }
    Box* box = createBox(BoxKind::ListMarker, markerStyle, dom::asNode(element));
    box->flags |= kBoxGenerated | kBoxInlineLevel | kBoxFormattingRoot | kBoxChildrenInline;
    if (style.text().listStylePosition != Keyword::Inside)
        box->flags |= kBoxOutsideMarker;
    if (markerStyle->rightToLeft())
        box->flags |= kBoxRtl;
    parent->appendChild(box);
    if (customContent)
        addContent(element, tree, box, box->computed());
    else if (pictured)
        appendImage(box, box->computed(), picture, pictureTree, 0, true);
    else
        appendText(box, box->computed(), StringView(buffer, length));
}

void BoxBuilder::buildText(dom::Node* node, Box* parent, const ComputedStyle& parentStyle)
{
    lxb_dom_text_t* text = reinterpret_cast<lxb_dom_text_t*>(node);
    if (!text->char_data.data.length)
        return;
    Box* box = createBox(BoxKind::Text, StyleRef::retain(const_cast<ComputedStyle*>(&parentStyle)), node);
    box->flags |= kBoxInlineLevel;
    TextBox* textBox = asText(box);
    textBox->text = reinterpret_cast<const char*>(text->char_data.data.data);
    textBox->length = static_cast<u32>(text->char_data.data.length);
    textBox->owned = false;
    node->user = box;
    parent->appendChild(box);
}

void BoxBuilder::buildDetails(dom::Element* element, Box* parent, const ComputedStyle& style)
{
    const bool open = dom::hasAttribute(element, "open");
    dom::Element* summary = dom::detailsSummary(element);
    if (summary) {
        buildElement(summary, parent);
    } else {
        Box* box = createBox(BoxKind::Block, anonymousBlockStyle(style), dom::asNode(element));
        box->flags |= kBoxGenerated | kBoxChildrenInline;
        char label[32];
        const usize marker = formatCounter(0, open ? Keyword::DisclosureOpen : Keyword::DisclosureClosed, label, sizeof(label));
        appendText(box, box->computed(), StringView(label, marker));
        appendText(box, box->computed(), " Details");
        parent->appendChild(box);
    }
    if (open)
        buildChildren(dom::asNode(element), parent, style, dom::asNode(summary));
}

void BoxBuilder::buildChildren(dom::Node* node, Box* parent, const ComputedStyle& parentStyle, const dom::Node* placed)
{
    for (dom::Node* child = dom::firstRenderedChild(node); child; child = dom::nextRenderedChild(node, child)) {
        if (placed && child == placed)
            continue;
        if (dom::isElement(child))
            buildElement(dom::asElement(child), parent);
        else if (child->type == LXB_DOM_NODE_TYPE_TEXT)
            buildText(child, parent, parentStyle);
    }
}

void BoxBuilder::buildContents(dom::Element* element, Box* parent, const ComputedStyle& style)
{
    dom::Node* shadow = dom::shadowRoot(element);
    const bool changedShadow = shadow && m_reuseBoxes
        && (dom::data(element)->layoutEpoch == m_layoutEpoch || insideChangedShadowTree(element)) && containsSlot(shadow);
    if (changedShadow)
        m_changedShadowTrees.push(shadow);
    addPseudo(element, style, PseudoElement::Before, parent);
    if (dom::isHtml(element) && dom::tagId(element) == LXB_TAG_DETAILS)
        buildDetails(element, parent, style);
    else
        buildChildren(dom::asNode(element), parent, style);
    addPseudo(element, style, PseudoElement::After, parent);
    if (changedShadow)
        m_changedShadowTrees.pop();
}

bool BoxBuilder::insideChangedShadowTree(dom::Element* element) const
{
    if (m_changedShadowTrees.isEmpty())
        return false;
    const dom::Node* root = dom::treeRoot(dom::asNode(element));
    for (const dom::Node* changed : m_changedShadowTrees) {
        if (changed == root)
            return true;
    }
    return false;
}

Box* BoxBuilder::takeUnchangedBox(dom::Element* element, const dom::ElementData& data, const Box& parent)
{
    auto* box = static_cast<Box*>(data.box);
    if (!m_reuseBoxes || !box || data.layoutEpoch == m_layoutEpoch || box->style.get() != data.style
        || box->has(kBoxTopLayer | kBoxCounterReader) || (m_countersVisible && box->has(kBoxCounterScope)) || parent.kind == BoxKind::Viewport
        || (dom::isHtml(element) && dom::tagId(element) == LXB_TAG_BODY))
        return nullptr;
    if (box->kind != BoxKind::Block && box->kind != BoxKind::Flex && box->kind != BoxKind::Grid
        && box->kind != BoxKind::Table && box->kind != BoxKind::Replaced)
        return nullptr;
    const Box* previousParent = box->parent;
    while (previousParent && previousParent->has(kBoxAnonymous))
        previousParent = previousParent->parent;
    if (!previousParent || previousParent->node != parent.node || previousParent->kind != parent.kind
        || previousParent->has(kBoxGenerated) || insideChangedShadowTree(element))
        return nullptr;
    if (box->has(kBoxCounterScope))
        ++m_reusedCounterWriters;
    box->parent->removeChild(box);
    ++m_reusedBoxes;
    return box;
}

void BoxBuilder::buildElement(dom::Element* element, Box* parent)
{
    dom::ElementData* data = dom::data(element);
    if (!data || !data->style || m_depth >= kMaxBoxDepth || platform::awaitsRelease())
        return;
    if ((data->state & (dom::kStateModal | dom::kStatePopoverOpen | dom::kStateFullscreen)) && element != m_buildingTopLayer && parent->kind != BoxKind::Viewport)
        return;
    const ComputedStyle& style = *static_cast<const ComputedStyle*>(data->style);
    Keyword display = style.display();
    if (display == Keyword::None)
        return;
    ++m_depth;
    popCounters();
    if (Box* unchanged = takeUnchangedBox(element, *data, *parent)) {
        parent->appendChild(unchanged);
        --m_depth;
        return;
    }
    const u32 counterWrites = m_counterWrites + m_reusedCounterWriters;
    const u32 counterReads = m_counterReads;
    bool listItem = display == Keyword::ListItem || display == Keyword::InlineListItem;
    applyCounters(element, style, listItem);
    if (display == Keyword::Contents) {
        buildContents(element, parent, style);
        --m_depth;
        return;
    }
    Box* box = createElementBox(element, StyleRef::retain(const_cast<ComputedStyle*>(&style)));
    data->box = box;
    if (element == m_buildingTopLayer) {
        box->flags &= ~(kBoxFloating | kBoxInlineLevel | kBoxRelative | kBoxSticky);
        box->flags |= kBoxTopLayer | kBoxOutOfFlow | kBoxFormattingRoot | kBoxPositionedContainer;
        if (style.position() != Keyword::Absolute)
            box->flags |= kBoxFixed;
    }
    parent->appendChild(box);
    if (box->kind == BoxKind::Replaced && data->shadowRoot && (data->shadowFlags & dom::kShadowCaptions)) {
        box->flags |= kBoxPositionedContainer;
        buildChildren(data->shadowRoot, box, style);
    } else if (box->kind == BoxKind::Replaced && dom::isHtml(element) && dom::tagId(element) == LXB_TAG_TEXTAREA) {
        addFieldText(element, style, box);
    } else if (box->kind != BoxKind::Replaced && box->kind != BoxKind::LineBreak) {
        if (listItem && box->has(kBoxListItem))
            addMarker(element, style, box);
        if (dom::isHtml(element) && dom::isFileInput(element))
            addFileSelector(element, style, box);
        else
            buildContents(element, box, style);
        if (Box* legend = renderedLegend(*box); legend && legend != box->firstChild) {
            Box* first = box->firstChild;
            box->removeChild(legend);
            box->insertBefore(legend, first);
        }
        fixup(box);
    }
    if (counterWrites != m_counterWrites + m_reusedCounterWriters || counterReads != m_counterReads)
        box->flags |= kBoxCounterScope;
    if (counterReads != m_counterReads)
        box->flags |= kBoxCounterReader;
    --m_depth;
}

bool BoxBuilder::isCollapsibleWhitespace(const Box* box) const
{
    if (box->kind != BoxKind::Text || box->has(kBoxGenerated))
        return false;
    const TextBox* text = static_cast<const TextBox*>(box);
    if (box->computed().text().whiteSpaceCollapse != Keyword::Collapse)
        return false;
    for (u32 index = 0; index < text->length; ++index) {
        if (!isAsciiSpace(text->text[index]))
            return false;
    }
    return true;
}

void BoxBuilder::fixupBlockChildren(Box* box)
{
    bool hasInline = false;
    bool hasBlock = false;
    for (Box* child = box->firstChild; child; child = child->next) {
        if (!child->isInFlow() || child->has(kBoxOutsideMarker))
            continue;
        if (child->isInlineLevel())
            hasInline = true;
        else
            hasBlock = true;
    }
    if (!hasBlock) {
        box->flags |= kBoxChildrenInline;
        return;
    }
    box->flags &= ~kBoxChildrenInline;
    if (!hasInline)
        return;
    Box* child = box->firstChild;
    while (child) {
        if (!child->isInlineLevel() && child->isInFlow()) {
            child = child->next;
            continue;
        }
        Box* runStart = child;
        Box* runEnd = child;
        bool meaningful = false;
        while (runEnd && (runEnd->isInlineLevel() || !runEnd->isInFlow())) {
            if (runEnd->isInlineLevel() && !runEnd->has(kBoxOutsideMarker) && !isCollapsibleWhitespace(runEnd))
                meaningful = true;
            runEnd = runEnd->next;
        }
        if (!meaningful) {
            Box* current = runStart;
            while (current != runEnd) {
                Box* next = current->next;
                if (isCollapsibleWhitespace(current)) {
                    box->removeChild(current);
                    destroyBox(current);
                }
                current = next;
            }
            child = runEnd;
            continue;
        }
        Box* wrapper = createBox(BoxKind::Block, anonymousBlockStyle(box->computed()), box->node);
        wrapper->flags |= kBoxAnonymous | kBoxChildrenInline;
        if (box->has(kBoxRtl))
            wrapper->flags |= kBoxRtl;
        box->insertBefore(wrapper, runStart);
        Box* current = runStart;
        while (current != runEnd) {
            Box* next = current->next;
            box->removeChild(current);
            wrapper->appendChild(current);
            current = next;
        }
        child = runEnd;
    }
}

void BoxBuilder::fixupFlexChildren(Box* box)
{
    if (box->kind == BoxKind::Grid) {
        for (Box* item = box->firstChild; item; item = item->next) {
            if (!item->isOutOfFlow())
                item->flags &= ~kBoxFloating;
        }
    }
    const Keyword display = box->computed().display();
    const bool legacy = display == Keyword::WebkitBox || display == Keyword::WebkitInlineBox;
    const auto isInlineContent = [&](const Box* item) {
        return item->kind == BoxKind::Text || item->kind == BoxKind::Inline || item->kind == BoxKind::LineBreak
            || (legacy && item->isInFlow() && item->isInlineLevel());
    };
    Box* child = box->firstChild;
    while (child) {
        if (!child->isOutOfFlow())
            child->flags |= kBoxFormattingRoot;
        bool inlineContent = isInlineContent(child);
        if (!inlineContent) {
            child->flags &= ~kBoxInlineLevel;
            child = child->next;
            continue;
        }
        Box* runStart = child;
        Box* runEnd = child;
        bool meaningful = false;
        while (runEnd && isInlineContent(runEnd)) {
            if (!isCollapsibleWhitespace(runEnd))
                meaningful = true;
            runEnd = runEnd->next;
        }
        if (!meaningful) {
            Box* current = runStart;
            while (current != runEnd) {
                Box* next = current->next;
                box->removeChild(current);
                destroyTree(current);
                current = next;
            }
            child = runEnd;
            continue;
        }
        Box* wrapper = createBox(BoxKind::Block, anonymousBlockStyle(box->computed()), box->node);
        wrapper->flags |= kBoxAnonymous | kBoxChildrenInline | kBoxFormattingRoot;
        box->insertBefore(wrapper, runStart);
        Box* current = runStart;
        while (current != runEnd) {
            Box* next = current->next;
            box->removeChild(current);
            wrapper->appendChild(current);
            current = next;
        }
        child = runEnd;
    }
}

void BoxBuilder::fixupTableChildren(Box* box)
{
    const auto kind = box->kind;
    auto validChild = [kind](const Box* child) {
        if (kind == BoxKind::TableRow)
            return child->kind == BoxKind::TableCell;
        return child->kind == BoxKind::TableRow || (kind == BoxKind::Table
            && (child->kind == BoxKind::TableSection || child->kind == BoxKind::TableColumn || child->kind == BoxKind::TableCaption));
    };
    for (auto* child = box->firstChild; child;) {
        if (child->isOutOfFlow() || validChild(child)) {
            child = child->next;
            continue;
        }
        if (isCollapsibleWhitespace(child)) {
            auto* next = child->next;
            box->removeChild(child);
            destroyTree(child);
            child = next;
            continue;
        }
        const bool isRow = kind == BoxKind::TableRow;
        auto* wrapper = createBox(isRow ? BoxKind::TableCell : BoxKind::TableRow,
            anonymousStyle(box->computed(), isRow ? Keyword::TableCell : Keyword::TableRow), nullptr);
        wrapper->flags |= kBoxAnonymous | kBoxFormattingRoot;
        box->insertBefore(wrapper, child);
        do {
            auto* next = child->next;
            box->removeChild(child);
            wrapper->appendChild(child);
            child = next;
        } while (child && !child->isOutOfFlow() && !validChild(child));
        fixup(wrapper);
    }
}

void BoxBuilder::wrapTableItems(Box* box)
{
    auto tablePart = [](const Box* child) {
        return child->kind == BoxKind::TableSection || child->kind == BoxKind::TableRow || child->kind == BoxKind::TableCell
            || child->kind == BoxKind::TableColumn || child->kind == BoxKind::TableCaption;
    };
    for (auto* child = box->firstChild; child;) {
        if (!tablePart(child) || child->isOutOfFlow()) {
            child = child->next;
            continue;
        }
        const bool inlineTable = box->kind == BoxKind::Inline;
        auto* wrapper = createBox(BoxKind::Table, anonymousStyle(box->computed(), inlineTable ? Keyword::InlineTable : Keyword::Table), nullptr);
        wrapper->flags |= kBoxAnonymous | kBoxFormattingRoot;
        if (inlineTable)
            wrapper->flags |= kBoxInlineLevel;
        box->insertBefore(wrapper, child);
        do {
            auto* next = child->next;
            box->removeChild(child);
            wrapper->appendChild(child);
            child = next;
        } while (child && !child->isOutOfFlow() && (tablePart(child)
            || (child->next && tablePart(child->next) && isCollapsibleWhitespace(child))));
        fixupTableChildren(wrapper);
    }
}

void BoxBuilder::fixup(Box* box)
{
    switch (box->kind) {
    case BoxKind::Viewport:
    case BoxKind::Block:
    case BoxKind::TableCell:
    case BoxKind::TableCaption:
    case BoxKind::ListMarker:
        wrapTableItems(box);
        fixupBlockChildren(box);
        break;
    case BoxKind::Table:
    case BoxKind::TableSection:
    case BoxKind::TableRow:
        fixupTableChildren(box);
        break;
    case BoxKind::Flex:
    case BoxKind::Grid:
        wrapTableItems(box);
        fixupFlexChildren(box);
        break;
    case BoxKind::Inline:
        wrapTableItems(box);
        for (Box* child = box->firstChild; child; child = child->next) {
            if (child->isInFlow() && !child->isInlineLevel())
                child->flags |= kBoxBlockInInline;
        }
        break;
    default:
        break;
    }
}

dom::Element* viewportOverflowSource(dom::Element* root)
{
    const auto styleOf = [](dom::Element* element) {
        const dom::ElementData* data = dom::data(element);
        return data ? static_cast<const ComputedStyle*>(data->style) : nullptr;
    };
    const auto clips = [](const ComputedStyle* style) {
        return style && (style->box().overflowX != Keyword::Visible || style->box().overflowY != Keyword::Visible);
    };
    const auto contained = [](const ComputedStyle& style) { return hasContainValue(style.box()) || containsLayout(style.box()); };
    const ComputedStyle* style = root ? styleOf(root) : nullptr;
    if (clips(style))
        return root;
    if (!style || contained(*style) || !dom::isHtml(root) || dom::tagId(root) != LXB_TAG_HTML)
        return nullptr;
    for (dom::Element* child = dom::firstElementChild(dom::asNode(root)); child; child = dom::nextElementSibling(child)) {
        if (!dom::isHtml(child) || dom::tagId(child) != LXB_TAG_BODY)
            continue;
        const ComputedStyle* body = styleOf(child);
        return clips(body) && body->display() != Keyword::Contents && body->display() != Keyword::None && !contained(*body) ? child : nullptr;
    }
    return nullptr;
}

Box* BoxBuilder::build(dom::Document& document, bool reuseBoxes)
{
    m_reuseBoxes = reuseBoxes;
    m_layoutEpoch = document.layoutEpoch();
    m_reusedBoxes = 0;
    m_counterWrites = 0;
    m_counterReads = 0;
    m_reusedCounterWriters = 0;
    m_counters.clear();
    m_quoteDepth = 0;
    m_depth = 0;
    const ComputedStyle& initial = m_resolver.initialStyle();
    Box* viewport = createBox(BoxKind::Viewport, StyleRef::retain(const_cast<ComputedStyle*>(&initial)), document.root());
    viewport->flags |= kBoxFormattingRoot | kBoxPositionedContainer;
    if (dom::Element* root = document.documentElement()) {
        dom::Element* source = viewportOverflowSource(root);
        m_overflowSource = source ? dom::asNode(source) : nullptr;
        buildElement(root, viewport);
    }
    m_overflowSource = nullptr;
    for (dom::Element* element : document.topLayer()) {
        const dom::ElementData* data = dom::data(element);
        if (!data || !data->style)
            continue;
        const ComputedStyle& style = *static_cast<const ComputedStyle*>(data->style);
        if (style.display() == Keyword::None || style.display() == Keyword::Contents)
            continue;
        StyleRef backdrop = m_resolver.resolvePseudoElement(element, PseudoElement::Backdrop, style);
        if (backdrop && backdrop->display() != Keyword::None) {
            Box* box = createBox(BoxKind::Block, move(backdrop), dom::asNode(element));
            setFlags(box, box->computed());
            box->flags |= kBoxTopLayer | kBoxBackdrop | kBoxOutOfFlow | kBoxFixed | kBoxFormattingRoot | kBoxPositionedContainer;
            viewport->appendChild(box);
        }
        m_counters.clear();
        m_depth = 0;
        m_buildingTopLayer = element;
        buildElement(element, viewport);
        m_buildingTopLayer = nullptr;
    }
    fixup(viewport);
    m_counters.clear();
    return viewport;
}

}
