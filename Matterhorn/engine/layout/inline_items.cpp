#include "layout/inline_items.h"

#include "base/memory.h"
#include "base/utf8.h"
#include "dom/element.h"
#include "layout/box_model.h"
#include "text/bidi.h"
#include "text/line_break.h"
#include "text/segmentation.h"
#include "text/unicode.h"
#include "text/utf16.h"

#include <math.h>
#include <string.h>

namespace mh::layout {

namespace {

using css::ValueKind;
using style::Value;

enum class Transform : u8 {
    None,
    Uppercase,
    Lowercase,
    Capitalize,
};

constexpr u16 kHyphen = 0x2010;

struct Collector {
    InlineContent& content;
    LayoutContext& context;
    bool collapsibleSpace { true };
    bool previousLetter { false };
    bool usesBidiControls { false };
    bool uprightWritingMode { false };
};

void freeItem(InlineItem& item)
{
    if (item.shape) {
        destroyAt(item.shape);
        memory::deallocate(Pool::Layout, item.shape, sizeof(text::ShapeResult));
    }
    if (item.advances)
        memory::deallocate(Pool::Layout, item.advances, (item.end - item.start + 1) * sizeof(i32));
    item.shape = nullptr;
    item.advances = nullptr;
}

void pushCode(Vector<u16, Pool::Layout>& text, u32 code)
{
    if (code >= 0x10000) {
        text.push(static_cast<u16>(0xd800 | ((code - 0x10000) >> 10)));
        text.push(static_cast<u16>(0xdc00 | ((code - 0x10000) & 0x3ff)));
    } else {
        text.push(static_cast<u16>(code));
    }
}

InlineItem& addItem(Collector& collector, InlineItemType type, Box* box)
{
    InlineItem& item = collector.content.items.emplace();
    item.type = type;
    item.bidiLevel = 0;
    item.flags = 0;
    item.start = item.end = static_cast<u32>(collector.content.text.size());
    item.box = box;
    item.fonts = nullptr;
    item.shape = nullptr;
    item.advances = nullptr;
    return item;
}

Transform transformOf(const ComputedStyle& style)
{
    const Value* value = style.text().textTransform.get();
    if (!value)
        return Transform::None;
    const Value* items = value->kind == ValueKind::List ? value->items() : value;
    u32 count = value->kind == ValueKind::List ? value->count : 1;
    for (u32 index = 0; index < count; ++index) {
        if (items[index].isKeyword(Keyword::Uppercase))
            return Transform::Uppercase;
        if (items[index].isKeyword(Keyword::Lowercase))
            return Transform::Lowercase;
        if (items[index].isKeyword(Keyword::Capitalize))
            return Transform::Capitalize;
    }
    return Transform::None;
}

bool hasFullWidth(const ComputedStyle& style)
{
    const Value* value = style.text().textTransform.get();
    if (!value)
        return false;
    if (value->isKeyword(Keyword::FullWidth))
        return true;
    if (value->kind != ValueKind::List)
        return false;
    for (u32 index = 0; index < value->count; ++index) {
        if (value->items()[index].isKeyword(Keyword::FullWidth))
            return true;
    }
    return false;
}

bool isLetterLike(u32 code)
{
    text::GeneralCategory category = text::generalCategory(code);
    return category == text::GeneralCategory::Lu || category == text::GeneralCategory::Ll || category == text::GeneralCategory::Lt || category == text::GeneralCategory::Lm || category == text::GeneralCategory::Lo || category == text::GeneralCategory::Nd || category == text::GeneralCategory::Mn || category == text::GeneralCategory::Mc;
}

void emitTransformed(Vector<u16, Pool::Layout>& text, bool& previousLetter, u32 code, Transform transform, bool fullWidth)
{
    bool letter = isLetterLike(code);
    u32 buffer[3];
    u32 count = 0;
    switch (transform) {
    case Transform::Uppercase:
        count = text::specialUpper(code, buffer);
        if (!count)
            buffer[count++] = text::toUpper(code);
        break;
    case Transform::Lowercase:
        count = text::specialLower(code, buffer);
        if (!count)
            buffer[count++] = text::toLower(code);
        break;
    case Transform::Capitalize:
        if (letter && !previousLetter) {
            count = text::specialTitle(code, buffer);
            if (!count)
                buffer[count++] = text::toTitle(code);
        } else {
            buffer[count++] = code;
        }
        break;
    case Transform::None:
        buffer[count++] = code;
        break;
    }
    previousLetter = letter;
    for (u32 index = 0; index < count; ++index) {
        u32 value = buffer[index];
        if (fullWidth) {
            if (value == ' ')
                value = 0x3000;
            else if (value >= 0x21 && value <= 0x7e)
                value += 0xfee0;
        }
        pushCode(text, value);
    }
}

u32 decodeUtf8(const u8* data, u32 length, u32& offset)
{
    u8 lead = data[offset];
    if (lead < 0x80) {
        ++offset;
        return lead;
    }
    u32 needed = lead >= 0xf0 ? 3 : lead >= 0xe0 ? 2 : 1;
    u32 code = lead & (0x3f >> needed);
    ++offset;
    for (u32 index = 0; index < needed && offset < length; ++index)
        code = (code << 6) | (data[offset++] & 0x3f);
    return code;
}

void beginTextItem(Collector& collector, Box* box, u8 flags)
{
    InlineItem& item = addItem(collector, InlineItemType::Text, box);
    item.flags = flags;
}

void finishTextItem(Collector& collector)
{
    InlineItem& item = collector.content.items.last();
    item.end = static_cast<u32>(collector.content.text.size());
    if (item.start == item.end)
        collector.content.items.pop();
}

void addForcedBreak(Collector& collector, Box* box)
{
    InlineItem& item = addItem(collector, InlineItemType::ForcedBreak, box);
    collector.content.text.push('\n');
    item.end = item.start + 1;
    collector.collapsibleSpace = true;
}

void recordTextOffsets(Vector<TextOffsetRun, Pool::Layout>& runs, u32 first, TextOffsetRun run)
{
    if (runs.size() > first) {
        auto& last = runs.last();
        const bool linear = run.renderedEnd - run.renderedStart == run.sourceEnd - run.sourceStart;
        const bool lastLinear = last.renderedEnd - last.renderedStart == last.sourceEnd - last.sourceStart;
        if ((linear && lastLinear) || (run.renderedStart == run.renderedEnd && last.renderedStart == last.renderedEnd)) {
            last.sourceEnd = run.sourceEnd;
            last.renderedEnd = run.renderedEnd;
            return;
        }
    }
    runs.push(run);
}

void trimTextOffsets(Vector<TextOffsetRun, Pool::Layout>& runs, u32 first, u32 limit)
{
    if (runs.size() <= first || runs.last().renderedEnd <= limit)
        return;
    const u32 sourceEnd = runs.last().sourceEnd;
    u32 collapseStart = sourceEnd;
    while (runs.size() > first && runs.last().renderedStart >= limit) {
        collapseStart = runs.last().sourceStart;
        runs.pop();
    }
    if (runs.size() > first && runs.last().renderedEnd > limit) {
        auto& last = runs.last();
        collapseStart = last.sourceEnd = last.sourceStart + limit - last.renderedStart;
        last.renderedEnd = limit;
    }
    recordTextOffsets(runs, first, { collapseStart, sourceEnd, limit, limit });
}

MH_ALWAYS_INLINE bool isAsciiAlphanumeric(u8 byte)
{
    return static_cast<u8>((byte | 0x20) - 'a') < 26 || static_cast<u8>(byte - '0') < 10;
}

u32 visibleAsciiLength(const u8* data, u32 length)
{
    u32 end = 0;
    while (end < length && data[end] > ' ' && data[end] < 0x7f)
        ++end;
    return end;
}

void collectText(Collector& collector, TextBox* box)
{
    const ComputedStyle& style = box->computed();
    Keyword collapse = style.text().whiteSpaceCollapse;
    bool preserveSpaces = collapse == Keyword::Preserve || collapse == Keyword::BreakSpaces || collapse == Keyword::PreserveSpaces;
    bool preserveBreaks = collapse == Keyword::Preserve || collapse == Keyword::BreakSpaces || collapse == Keyword::PreserveBreaks;
    u8 flags = 0;
    if (preserveSpaces)
        flags |= kItemPreserveSpaces;
    if (collapse == Keyword::BreakSpaces)
        flags |= kItemBreakSpaces;
    if (style.text().textWrapMode == Keyword::Nowrap)
        flags |= kItemNoWrap;
    Transform transform = transformOf(style);
    bool fullWidth = hasFullWidth(style);
    bool security = style.text().webkitTextSecurity != Keyword::None && style.text().webkitTextSecurity != Keyword::Invalid;
    const u8* data = reinterpret_cast<const u8*>(box->text);
    u32 length = box->length;
    beginTextItem(collector, box, flags);
    Vector<u16, Pool::Layout>& text = collector.content.text;
    auto& offsetRuns = collector.content.offsetRuns;
    const bool mapOffsets = !box->has(kBoxGenerated) || (box->parent && box->parent->parent && holdsFieldText(*box->parent->parent));
    box->firstOffsetRun = static_cast<u32>(offsetRuns.size());
    u32 sourceOffset = 0;
    u32 offset = 0;
    const bool copiesUnchanged = transform == Transform::None && !fullWidth && !security;
    while (offset < length) {
        const bool tabs = preserveSpaces && data[offset] == '\t';
        if (tabs != static_cast<bool>(collector.content.items.last().flags & kItemTabs)) {
            finishTextItem(collector);
            beginTextItem(collector, box, tabs ? flags | kItemTabs : flags);
        }
        const u32 sourceStart = sourceOffset;
        if (const u32 run = copiesUnchanged ? visibleAsciiLength(data + offset, length - offset) : 0) {
            const u32 renderedStart = static_cast<u32>(text.size());
            u16* destination = text.appendUninitialized(run);
            for (u32 index = 0; index < run; ++index)
                destination[index] = data[offset + index];
            offset += run;
            sourceOffset += run;
            collector.collapsibleSpace = false;
            collector.previousLetter = isAsciiAlphanumeric(data[offset - 1]);
            if (mapOffsets)
                recordTextOffsets(offsetRuns, box->firstOffsetRun, { sourceStart, sourceOffset, renderedStart, renderedStart + run });
            continue;
        }
        u32 code = decodeUtf8(data, length, offset);
        sourceOffset += code > 0xffff ? 2 : 1;
        if (code == '\r') {
            if (offset < length && data[offset] == '\n') {
                ++offset;
                ++sourceOffset;
            }
            code = '\n';
        }
        if (code == '\n' && preserveBreaks) {
            if (!preserveSpaces) {
                InlineItem& current = collector.content.items.last();
                while (text.size() > current.start && text.last() == ' ')
                    text.pop();
                if (mapOffsets)
                    trimTextOffsets(offsetRuns, box->firstOffsetRun, static_cast<u32>(text.size()));
            }
            finishTextItem(collector);
            const u32 renderedStart = static_cast<u32>(text.size());
            addForcedBreak(collector, box);
            if (mapOffsets)
                recordTextOffsets(offsetRuns, box->firstOffsetRun, { sourceStart, sourceOffset, renderedStart, renderedStart + 1 });
            beginTextItem(collector, box, flags);
            continue;
        }
        const u32 renderedStart = static_cast<u32>(text.size());
        bool space = code == ' ' || code == '\t' || code == '\n' || code == '\f';
        if (space && !preserveSpaces) {
            if (!collector.collapsibleSpace)
                text.push(' ');
            collector.collapsibleSpace = true;
            collector.previousLetter = false;
        } else {
            collector.collapsibleSpace = false;
            if (security && !space)
                pushCode(text, 0x2022);
            else
                emitTransformed(text, collector.previousLetter, code, transform, fullWidth);
        }
        if (mapOffsets)
            recordTextOffsets(offsetRuns, box->firstOffsetRun, { sourceStart, sourceOffset, renderedStart, static_cast<u32>(text.size()) });
    }
    box->offsetRunCount = static_cast<u32>(offsetRuns.size()) - box->firstOffsetRun;
    finishTextItem(collector);
    if (!collector.content.items.isEmpty()) {
        InlineItem& last = collector.content.items.last();
        if (last.type == InlineItemType::Text && last.box == box && !preserveSpaces && last.end > last.start && text[last.end - 1] == ' ')
            last.flags |= kItemEndsWithCollapsibleSpace;
    }
}

void bidiControls(const ComputedStyle& style, u32& open1, u32& open2, u32& close1, u32& close2)
{
    bool rtl = style.rightToLeft();
    open1 = open2 = close1 = close2 = 0;
    switch (style.box().unicodeBidi) {
    case Keyword::Embed:
        open1 = rtl ? 0x202b : 0x202a;
        close1 = 0x202c;
        break;
    case Keyword::Isolate:
        open1 = rtl ? 0x2067 : 0x2066;
        close1 = 0x2069;
        break;
    case Keyword::BidiOverride:
        open1 = rtl ? 0x202e : 0x202d;
        close1 = 0x202c;
        break;
    case Keyword::IsolateOverride:
        open1 = rtl ? 0x2067 : 0x2066;
        open2 = rtl ? 0x202e : 0x202d;
        close1 = 0x202c;
        close2 = 0x2069;
        break;
    case Keyword::Plaintext:
        open1 = 0x2068;
        close1 = 0x2069;
        break;
    default:
        break;
    }
}

void addControl(Collector& collector, Box* box, u32 code)
{
    if (!code)
        return;
    InlineItem& item = addItem(collector, InlineItemType::Control, box);
    collector.content.text.push(static_cast<u16>(code));
    item.end = item.start + 1;
    collector.usesBidiControls = true;
}

void addBreakOpportunity(Collector& collector, Box* box)
{
    InlineItem& item = addItem(collector, InlineItemType::Control, box);
    collector.content.text.push(kZeroWidthSpace);
    item.end = item.start + 1;
}

void collectChildren(Collector& collector, Box* parent);

void collectBox(Collector& collector, Box* box)
{
    if (box->isOutOfFlow()) {
        addItem(collector, InlineItemType::OutOfFlow, box);
        return;
    }
    if (box->isFloating()) {
        addItem(collector, InlineItemType::Floating, box);
        return;
    }
    switch (box->kind) {
    case BoxKind::Text:
        collectText(collector, asText(box));
        return;
    case BoxKind::LineBreak:
        addForcedBreak(collector, box);
        return;
    case BoxKind::Inline: {
        u32 open1, open2, close1, close2;
        bidiControls(box->computed(), open1, open2, close1, close2);
        addItem(collector, InlineItemType::OpenTag, box);
        addControl(collector, box, open1);
        addControl(collector, box, open2);
        if (box->node && dom::isElement(box->node) && dom::isHtml(dom::asElement(box->node)) && dom::tagId(dom::asElement(box->node)) == LXB_TAG_WBR)
            addBreakOpportunity(collector, box);
        collectChildren(collector, box);
        addControl(collector, box, close1);
        addControl(collector, box, close2);
        addItem(collector, InlineItemType::CloseTag, box);
        return;
    }
    default:
        break;
    }
    if (box->has(kBoxBlockInInline)) {
        InlineItem& item = addItem(collector, InlineItemType::BlockInInline, box);
        collector.content.text.push(0xfffc);
        item.end = item.start + 1;
        collector.collapsibleSpace = true;
        return;
    }
    InlineItem& item = addItem(collector, InlineItemType::Atomic, box);
    if (box->has(kBoxOutsideMarker)) {
        item.flags |= kItemOutsideMarker;
        return;
    }
    collector.content.text.push(0xfffc);
    item.end = item.start + 1;
    collector.collapsibleSpace = false;
    collector.previousLetter = false;
}

void collectChildren(Collector& collector, Box* parent)
{
    for (Box* child = parent->firstChild; child; child = child->next)
        collectBox(collector, child);
}

void splitByLevels(InlineContent& content, const u8* levels)
{
    Vector<InlineItem, Pool::Layout> split;
    split.reserve(content.items.size());
    for (InlineItem& item : content.items) {
        if (item.end == item.start) {
            item.bidiLevel = item.start < content.text.size() ? levels[item.start] : content.baseLevel;
            if (item.start > 0 && (item.type == InlineItemType::CloseTag || item.type == InlineItemType::OutOfFlow || item.type == InlineItemType::Floating))
                item.bidiLevel = levels[item.start - 1];
            split.push(item);
            continue;
        }
        u32 start = item.start;
        while (start < item.end) {
            u8 level = levels[start];
            u32 end = start + 1;
            while (end < item.end && levels[end] == level)
                ++end;
            InlineItem piece = item;
            piece.start = start;
            piece.end = end;
            piece.bidiLevel = level;
            split.push(piece);
            start = end;
        }
    }
    content.items = move(split);
}

bool isWordSpaceCharacter(u16 unit)
{
    return unit == 0x20 || unit == 0xa0 || unit == 0x1361;
}

void shapeItem(InlineContent& content, InlineItem& item, LayoutContext& context, bool uprightWritingMode)
{
    const ComputedStyle& style = item.box->computed();
    text::FontCascade& fonts = context.fontsFor(style);
    item.fonts = &fonts;
    text::ShapeResult* shape = constructAt<text::ShapeResult>(memory::allocate(Pool::Layout, sizeof(text::ShapeResult)));
    const auto orientation = style.text().textOrientation;
    auto shaping = text::TextOrientation::Sideways;
    if (uprightWritingMode && orientation != Keyword::Sideways) {
        shaping = orientation == Keyword::Upright ? text::TextOrientation::Upright : text::TextOrientation::Mixed;
    }
    if (!(item.flags & kItemTabs))
        context.shaper().shape(content.text.data(), content.text.size(), item.start, item.end, fonts, item.bidiLevel & 1, *shape, shaping);
    item.shape = shape;
    u32 length = item.end - item.start;
    i32* advances = static_cast<i32*>(memory::allocate(Pool::Layout, (length + 1) * sizeof(i32)));
    memset(advances, 0, (length + 1) * sizeof(i32));
    for (const text::ShapedGlyph& glyph : shape->glyphs) {
        if (glyph.cluster >= item.start && glyph.cluster < item.end)
            advances[glyph.cluster - item.start + 1] += glyph.advance;
    }
    i32 letterSpacing = LayoutUnit::fromFloat(style.text().letterSpacing.isKeyword() ? 0 : style.text().letterSpacing.resolve(style.fontSize())).raw();
    i32 wordSpacing = LayoutUnit::fromFloat(style.text().wordSpacing.isKeyword() ? 0 : style.text().wordSpacing.resolve(fonts.primaryFont() ? fonts.primaryFont()->metrics().spaceAdvance : 0)).raw();
    if (letterSpacing || wordSpacing) {
        text::GraphemeBreaker breaker;
        u32 position = item.start;
        while (position < item.end) {
            usize next;
            u32 code = text::codePointAt(content.text.data(), item.end, position, next);
            if (breaker.boundaryBefore(code) && position > item.start)
                advances[position - item.start] += letterSpacing;
            position = static_cast<u32>(next);
        }
        if (item.end > item.start)
            advances[length] += letterSpacing;
        for (u32 offset = 0; offset < length; ++offset) {
            if (isWordSpaceCharacter(content.text[item.start + offset]))
                advances[offset + 1] += wordSpacing;
        }
    }
    for (u32 offset = 1; offset <= length; ++offset)
        advances[offset] += advances[offset - 1];
    item.advances = advances;
}

}

InlineContent* createInlineContent()
{
    InlineContent* content = constructAt<InlineContent>(memory::allocate(Pool::Layout, sizeof(InlineContent)));
    content->baseLevel = 0;
    content->bidi = false;
    content->itemsValid = false;
    return content;
}

void clearFragments(InlineContent& content)
{
    content.fragments.clear();
    content.ellipses.clear();
    for (text::ShapeResult* shape : content.extraShapes) {
        destroyAt(shape);
        memory::deallocate(Pool::Layout, shape, sizeof(text::ShapeResult));
    }
    content.extraShapes.clear();
}

void clearInlineItems(InlineContent& content)
{
    clearFragments(content);
    for (InlineItem& item : content.items)
        freeItem(item);
    content.items.clear();
    content.text.clear();
    content.offsetRuns.clear();
    content.breaks.clear();
    content.itemsValid = false;
}

void destroyInlineContent(InlineContent* content)
{
    clearInlineItems(*content);
    destroyAt(content);
    memory::deallocate(Pool::Layout, content, sizeof(InlineContent));
}

void appendTransformedText(Vector<u16, Pool::Layout>& text, u32 code, const ComputedStyle& style, bool& previousLetter)
{
    emitTransformed(text, previousLetter, code, transformOf(style), hasFullWidth(style));
}

void placeTabs(InlineItem& item, u32 start, LayoutUnit position)
{
    const Length& size = item.box->computed().text().tabSize;
    const text::Font* font = item.fonts->primaryFont();
    const float space = font ? font->metrics().spaceAdvance : 0;
    const float interval = size.isNumber() ? size.value() * space : size.resolve(0);
    i32* advances = item.advances - item.start;
    for (u32 offset = start; offset < item.end; ++offset) {
        float distance = 0;
        if (interval > 0) {
            distance = interval - fmodf(position.toFloat(), interval);
            if (distance < space / 2)
                distance += interval;
        }
        const LayoutUnit advance = LayoutUnit::fromFloat(distance);
        advances[offset + 1] = advances[offset] + advance.raw();
        position += advance;
    }
}

text::ShapeResult* shapeHyphen(const InlineItem& item, LayoutContext& context)
{
    Vector<u16, Pool::Layout> hyphen;
    const Value* custom = item.box->computed().text().hyphenateCharacter.get();
    if (custom && custom->kind == ValueKind::String) {
        const StringView characters = custom->text();
        decodeUtf8ToUtf16(reinterpret_cast<const u8*>(characters.data()), characters.length(), hyphen);
    } else {
        text::Font* font = item.fonts->primaryFont();
        hyphen.push(font && font->glyphFor(kHyphen) ? kHyphen : static_cast<u16>('-'));
    }
    auto* shape = constructAt<text::ShapeResult>(memory::allocate(Pool::Layout, sizeof(text::ShapeResult)));
    if (!hyphen.isEmpty())
        context.shaper().shape(hyphen.data(), hyphen.size(), 0, static_cast<u32>(hyphen.size()), *item.fonts, item.bidiLevel & 1, *shape);
    return shape;
}

LayoutUnit itemWidth(const InlineItem& item, u32 start, u32 end)
{
    if (!item.advances)
        return LayoutUnit();
    return LayoutUnit::fromRaw(item.advances[end - item.start] - item.advances[start - item.start]);
}

bool isCollapsibleSpaceAt(const InlineContent& content, const InlineItem& item, u32 offset)
{
    return item.type == InlineItemType::Text && !(item.flags & kItemPreserveSpaces) && content.text[offset] == ' ';
}

bool boundaryWraps(const Box& before, const Box& after)
{
    const Box* ancestor = before.parent;
    if (ancestor != after.parent) {
        for (; ancestor && ancestor->kind == BoxKind::Inline; ancestor = ancestor->parent) {
            const Box* other = after.parent;
            while (other && other != ancestor && other->kind == BoxKind::Inline)
                other = other->parent;
            if (other == ancestor)
                break;
        }
    }
    return !ancestor || ancestor->computed().text().textWrapMode != Keyword::Nowrap;
}

void resolveAtomicBreaks(InlineContent& content)
{
    const InlineItem* previous = nullptr;
    for (const InlineItem& item : content.items) {
        if (item.end == item.start)
            continue;
        const bool atomic = item.type == InlineItemType::Atomic;
        const bool follows = previous && previous->type == InlineItemType::Atomic;
        const InlineItem* before = previous;
        previous = &item;
        if (!before || !(atomic || follows) || (!atomic && item.type != InlineItemType::Text) || (!follows && before->type != InlineItemType::Text))
            continue;
        u8& opportunity = content.breaks[item.start];
        if (!boundaryWraps(*before->box, *item.box)) {
            opportunity = text::kLineBreakNone;
            continue;
        }
        const u16 left = content.text[item.start - 1];
        const u16 right = content.text[item.start];
        if (!follows && left == ' ' && (before->flags & kItemNoWrap))
            opportunity = text::kLineBreakNone;
        else if ((!follows && left == 0xa0) || (!atomic && right == ' ' && (item.flags & kItemNoWrap)))
            opportunity = text::kLineBreakAllowed;
    }
}

void collectInlineItems(BlockBox& block, LayoutContext& context)
{
    if (!block.inlineContent)
        block.inlineContent = createInlineContent();
    InlineContent& content = *block.inlineContent;
    if (content.itemsValid)
        return;
    clearInlineItems(content);
    const ComputedStyle& style = block.computed();
    const auto mode = style.text().writingMode;
    const bool uprightWritingMode = mode == Keyword::VerticalRl || mode == Keyword::VerticalLr;
    Collector collector { content, context };
    collector.uprightWritingMode = uprightWritingMode;
    collectChildren(collector, &block);
    const bool rtl = style.rightToLeft();
    const bool plaintext = style.box().unicodeBidi == Keyword::Plaintext;
    content.baseLevel = rtl ? 1 : 0;
    content.bidi = rtl || plaintext || collector.usesBidiControls || text::hasRightToLeft(content.text.data(), content.text.size());
    if (content.bidi && !content.text.isEmpty()) {
        Arena& scratch = context.scratch();
        Arena::Marker marker = scratch.mark();
        u8* levels = static_cast<u8*>(scratch.allocate(content.text.size(), 1));
        text::BidiDirection direction = plaintext ? text::BidiDirection::Auto : rtl ? text::BidiDirection::Rtl : text::BidiDirection::Ltr;
        const u16* bidiText = content.text.data();
        if (uprightWritingMode) {
            auto* units = static_cast<u16*>(scratch.allocate(content.text.size() * sizeof(u16), alignof(u16)));
            memcpy(units, bidiText, content.text.size() * sizeof(u16));
            for (const auto& item : content.items) {
                if (item.type == InlineItemType::Text && item.box->computed().text().textOrientation == Keyword::Upright) {
                    for (u32 i = item.start; i < item.end; ++i)
                        units[i] = 'A';
                }
            }
            bidiText = units;
        }
        content.baseLevel = text::resolveBidiLevels(bidiText, content.text.size(), direction, scratch, levels);
        splitByLevels(content, levels);
        scratch.rewind(marker);
    } else {
        for (InlineItem& item : content.items)
            item.bidiLevel = content.baseLevel;
    }
    for (InlineItem& item : content.items) {
        if (item.type == InlineItemType::Text)
            shapeItem(content, item, context, uprightWritingMode);
    }
    text::LineBreakOptions options;
    switch (style.text().lineBreak) {
    case Keyword::Loose:
        options.strictness = text::LineBreakStrictness::Loose;
        break;
    case Keyword::Normal:
        options.strictness = text::LineBreakStrictness::Normal;
        break;
    case Keyword::Strict:
        options.strictness = text::LineBreakStrictness::Strict;
        break;
    case Keyword::Anywhere:
        options.strictness = text::LineBreakStrictness::Anywhere;
        break;
    default:
        break;
    }
    if (style.text().wordBreak == Keyword::BreakAll)
        options.wordBreak = text::WordBreakMode::BreakAll;
    else if (style.text().wordBreak == Keyword::KeepAll)
        options.wordBreak = text::WordBreakMode::KeepAll;
    content.breaks.resize(content.text.size() + 1);
    text::findLineBreaks(content.text.data(), content.text.size(), options, context.scratch(), content.breaks.data());
    resolveAtomicBreaks(content);
    content.relative = false;
    for (const InlineItem& item : content.items) {
        content.relative |= item.box && item.box->has(kBoxRelative);
        if (item.type != InlineItemType::Text || item.box->computed().text().hyphens != Keyword::None)
            continue;
        for (u32 offset = item.start; offset < item.end; ++offset) {
            if (content.text[offset] == kSoftHyphen)
                content.breaks[offset + 1] = text::kLineBreakNone;
        }
    }
    content.itemsValid = true;
}

u32 renderedTextOffset(const InlineContent& content, const TextBox& box, u32 source, bool trailing)
{
    if (!box.offsetRunCount)
        return 0;
    const auto* runs = content.offsetRuns.data() + box.firstOffsetRun;
    u32 begin = 0, finish = box.offsetRunCount - 1;
    while (begin < finish) {
        const u32 middle = begin + (finish - begin) / 2;
        if (source > runs[middle].sourceEnd)
            begin = middle + 1;
        else
            finish = middle;
    }
    const auto& run = runs[begin];
    if (source <= run.sourceStart)
        return run.renderedStart;
    if (source >= run.sourceEnd)
        return run.renderedEnd;
    if (run.sourceEnd - run.sourceStart == run.renderedEnd - run.renderedStart)
        return run.renderedStart + source - run.sourceStart;
    return trailing ? run.renderedEnd : run.renderedStart;
}

TextFragmentRegion textFragmentRegion(const InlineContent& content, const FragmentItem& fragment, u32 start, u32 end, bool collapsed)
{
    const auto& item = content.items[fragment.item];
    const auto inlineSize = content.vertical ? fragment.height : fragment.width;
    auto advance = [&](u32 offset, bool trailing) {
        if (offset <= fragment.start)
            return LayoutUnit();
        if (offset >= fragment.end)
            return inlineSize;
        u32 clusterStart = fragment.shape ? fragment.start : offset;
        u32 clusterEnd = fragment.end;
        if (fragment.shape) {
            for (const auto& glyph : fragment.shape->glyphs) {
                if (glyph.cluster <= offset && glyph.cluster > clusterStart)
                    clusterStart = glyph.cluster;
                if (glyph.cluster > offset && glyph.cluster < clusterEnd)
                    clusterEnd = glyph.cluster;
            }
        }
        if (clusterStart != offset)
            offset = trailing ? clusterEnd : clusterStart;
        auto distance = itemWidth(item, fragment.start, offset);
        if (fragment.expansion != LayoutUnit()) {
            for (u32 index = fragment.start; index < offset; ++index) {
                if (content.text[index] == ' ')
                    distance += fragment.expansion;
            }
        }
        return distance;
    };
    const auto first = advance(start, false);
    const auto last = collapsed ? first : advance(end, true);
    const bool reversed = bool(fragment.bidiLevel & 1) != content.sidewaysLeft;
    const auto offset = reversed ? inlineSize - last : first;
    if (content.vertical)
        return { fragment.x, fragment.y + offset, fragment.width, last - first };
    return { fragment.x + offset, fragment.y, last - first, fragment.height };
}

}
