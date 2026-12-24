#include "layout/box_builder.h"

#include "base/memory.h"
#include "layout/box_model.h"
#include "layout/counter_style.h"
#include "paint/svg.h"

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

i32 parseInteger(StringView text, bool& ok)
{
    usize index = 0;
    while (index < text.length() && isAsciiSpace(text[index]))
        ++index;
    bool negative = false;
    if (index < text.length() && (text[index] == '-' || text[index] == '+')) {
        negative = text[index] == '-';
        ++index;
    }
    i64 result = 0;
    usize digits = 0;
    while (index < text.length() && text[index] >= '0' && text[index] <= '9') {
        result = result * 10 + (text[index] - '0');
        if (result > 0x7fffffff)
            result = 0x7fffffff;
        ++index;
        ++digits;
    }
    ok = digits > 0;
    return static_cast<i32>(negative ? -result : result);
}

}

BoxBuilder::BoxBuilder(style::StyleResolver& resolver, const ReplacedContent* replaced)
    : m_resolver(resolver)
    , m_replaced(replaced)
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
    if (supportsSizeContainment(*box) && (style.box().containerType == Keyword::Size
        || style.box().containerType == Keyword::InlineSize))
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
        kind = BoxKind::Flex;
        flags |= kBoxFormattingRoot;
        break;
    case Keyword::InlineFlex:
    case Keyword::WebkitInlineBox:
        kind = BoxKind::Flex;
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
    if (html && tag == LXB_TAG_BR && kind == BoxKind::Inline) {
        kind = BoxKind::LineBreak;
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
            replaced->intrinsicWidth = LayoutUnit(static_cast<i32>(picture->info().width));
            replaced->intrinsicHeight = LayoutUnit(static_cast<i32>(picture->info().height));
            replaced->hasIntrinsicWidth = replaced->hasIntrinsicHeight = true;
        } else if (tag == LXB_TAG_CANVAS || tag == LXB_TAG_VIDEO || tag == LXB_TAG_IMG) {
            if (dimension("width", replaced->intrinsicWidth))
                replaced->hasIntrinsicWidth = true;
            if (dimension("height", replaced->intrinsicHeight))
                replaced->hasIntrinsicHeight = true;
        }
        if (tag == LXB_TAG_SVG && !html)
            replaced->intrinsicRatio = paint::svgAspectRatio(element);
        else if (replaced->hasIntrinsicWidth && replaced->hasIntrinsicHeight && replaced->intrinsicHeight > LayoutUnit())
            replaced->intrinsicRatio = replaced->intrinsicWidth.toFloat() / replaced->intrinsicHeight.toFloat();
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
        ++m_counterUses;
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
    TextBox* textBox = asText(box);
    char* copy = static_cast<char*>(memory::allocate(Pool::Layout, text.length()));
    memcpy(copy, text.data(), text.length());
    textBox->text = copy;
    textBox->length = static_cast<u32>(text.length());
    textBox->owned = true;
    parent->appendChild(box);
}

void BoxBuilder::addContent(dom::Element* element, const Value& content, Box* parent, const ComputedStyle& style)
{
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
        case ValueKind::Keyword: {
            ++m_counterUses;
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
                ++m_counterUses;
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
    const Value* content = pseudoStyle->rare().content.get();
    if (!content || content->isKeyword(Keyword::None) || content->isKeyword(Keyword::Normal) || pseudoStyle->display() == Keyword::None)
        return;
    ++m_depth;
    applyCounters(nullptr, *pseudoStyle, false);
    Box* box = createElementBox(element, pseudoStyle);
    box->flags |= kBoxGenerated;
    if (box->kind == BoxKind::Replaced || box->kind == BoxKind::LineBreak) {
        destroyBox(box);
        box = createBox(BoxKind::Inline, pseudoStyle, dom::asNode(element));
        box->flags |= kBoxGenerated | kBoxInlineLevel;
    }
    parent->appendChild(box);
    addContent(element, *content, box, box->computed());
    fixup(box);
    --m_depth;
    popCounters();
}

void BoxBuilder::addMarker(dom::Element* element, const ComputedStyle& style, Box* parent)
{
    StyleRef markerStyle = m_resolver.resolvePseudoElement(element, PseudoElement::Marker, style);
    if (!markerStyle)
        markerStyle = anonymousStyle(style, Keyword::Inline);
    const Value* content = markerStyle->rare().content.get();
    bool customContent = content && !content->isKeyword(Keyword::Normal);
    if (customContent && content->isKeyword(Keyword::None))
        return;
    char buffer[256];
    usize length = 0;
    if (!customContent) {
        const Value* type = style.text().listStyleType.get();
        if (!type || type->isKeyword(Keyword::None))
            return;
        if (type->kind == ValueKind::String) {
            length = type->count < sizeof(buffer) ? type->count : sizeof(buffer) - 1;
            memcpy(buffer, type->text().data(), length);
        } else {
            Keyword keyword = type->isKeyword() ? type->keywordValue() : Keyword::Decimal;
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
        addContent(element, *content, box, box->computed());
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

void BoxBuilder::buildChildren(dom::Node* node, Box* parent, const ComputedStyle& parentStyle)
{
    for (dom::Node* child = dom::firstRenderedChild(node); child; child = dom::nextRenderedChild(node, child)) {
        if (dom::isElement(child))
            buildElement(dom::asElement(child), parent);
        else if (child->type == LXB_DOM_NODE_TYPE_TEXT)
            buildText(child, parent, parentStyle);
    }
}

Box* BoxBuilder::takeUnchangedBox(dom::Element* element, const dom::ElementData& data, const Box& parent)
{
    auto* box = static_cast<Box*>(data.box);
    if (!m_reuseBoxes || !box || data.layoutEpoch == m_layoutEpoch || box->style.get() != data.style
        || box->has(kBoxTopLayer | kBoxCounterScope) || parent.kind == BoxKind::Viewport
        || (dom::isHtml(element) && dom::tagId(element) == LXB_TAG_BODY))
        return nullptr;
    if (box->kind != BoxKind::Block && box->kind != BoxKind::Flex && box->kind != BoxKind::Grid
        && box->kind != BoxKind::Table && box->kind != BoxKind::Replaced)
        return nullptr;
    const Box* previousParent = box->parent;
    while (previousParent && previousParent->has(kBoxAnonymous))
        previousParent = previousParent->parent;
    if (!previousParent || previousParent->node != parent.node || previousParent->kind != parent.kind
        || previousParent->has(kBoxGenerated))
        return nullptr;
    box->parent->removeChild(box);
    ++m_reusedBoxes;
    return box;
}

void BoxBuilder::buildElement(dom::Element* element, Box* parent)
{
    dom::ElementData* data = dom::data(element);
    if (!data || !data->style || m_depth >= kMaxBoxDepth)
        return;
    if ((data->state & dom::kStateModal) && element != m_buildingTopLayer)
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
    const u32 counterUses = m_counterUses;
    bool listItem = display == Keyword::ListItem || display == Keyword::InlineListItem;
    applyCounters(element, style, listItem);
    if (display == Keyword::Contents) {
        addPseudo(element, style, PseudoElement::Before, parent);
        buildChildren(dom::asNode(element), parent, style);
        addPseudo(element, style, PseudoElement::After, parent);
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
    if (box->kind != BoxKind::Replaced && box->kind != BoxKind::LineBreak) {
        if (listItem && box->has(kBoxListItem))
            addMarker(element, style, box);
        addPseudo(element, style, PseudoElement::Before, box);
        buildChildren(dom::asNode(element), box, style);
        addPseudo(element, style, PseudoElement::After, box);
        fixup(box);
    }
    if (counterUses != m_counterUses)
        box->flags |= kBoxCounterScope;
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
        Box* wrapper = createBox(BoxKind::Block, anonymousStyle(box->computed(), Keyword::Block), box->node);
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
    Box* child = box->firstChild;
    while (child) {
        if (!child->isOutOfFlow())
            child->flags |= kBoxFormattingRoot;
        bool inlineContent = child->kind == BoxKind::Text || child->kind == BoxKind::Inline || child->kind == BoxKind::LineBreak;
        if (!inlineContent) {
            child->flags &= ~kBoxInlineLevel;
            child = child->next;
            continue;
        }
        Box* runStart = child;
        Box* runEnd = child;
        bool meaningful = false;
        while (runEnd && (runEnd->kind == BoxKind::Text || runEnd->kind == BoxKind::Inline || runEnd->kind == BoxKind::LineBreak)) {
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
        Box* wrapper = createBox(BoxKind::Block, anonymousStyle(box->computed(), Keyword::Block), box->node);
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

dom::Node* BoxBuilder::viewportOverflowSource(dom::Element* root) const
{
    auto clips = [](dom::Element* element) {
        const dom::ElementData* data = dom::data(element);
        if (!data || !data->style)
            return false;
        const ComputedStyle& style = *static_cast<const ComputedStyle*>(data->style);
        return style.box().overflowX != Keyword::Visible || style.box().overflowY != Keyword::Visible;
    };
    if (clips(root))
        return dom::asNode(root);
    if (!dom::isHtml(root) || dom::tagId(root) != LXB_TAG_HTML)
        return nullptr;
    for (dom::Element* child = dom::firstElementChild(dom::asNode(root)); child; child = dom::nextElementSibling(child)) {
        if (dom::isHtml(child) && dom::tagId(child) == LXB_TAG_BODY)
            return clips(child) ? dom::asNode(child) : nullptr;
    }
    return nullptr;
}

Box* BoxBuilder::build(dom::Document& document, bool reuseBoxes)
{
    m_reuseBoxes = reuseBoxes;
    m_layoutEpoch = document.layoutEpoch();
    m_reusedBoxes = 0;
    m_counterUses = 0;
    m_counters.clear();
    m_quoteDepth = 0;
    m_depth = 0;
    const ComputedStyle& initial = m_resolver.initialStyle();
    Box* viewport = createBox(BoxKind::Viewport, StyleRef::retain(const_cast<ComputedStyle*>(&initial)), document.root());
    viewport->flags |= kBoxFormattingRoot | kBoxPositionedContainer;
    if (dom::Element* root = document.documentElement()) {
        m_overflowSource = viewportOverflowSource(root);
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
