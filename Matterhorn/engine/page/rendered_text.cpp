#include "page/rendered_text.h"

#include "base/utf8.h"
#include "layout/box.h"
#include "layout/inline_items.h"
#include "paint/svg.h"
#include "style/computed_style.h"
#include "text/utf16.h"

#include <lexbor/dom/interfaces/character_data.h>

namespace mh::page {

namespace {

using css::Keyword;
using style::ComputedStyle;

const ComputedStyle* styleOf(dom::Element* element)
{
    const dom::ElementData* data = dom::data(element);
    return data ? static_cast<const ComputedStyle*>(data->style) : nullptr;
}

bool hasBox(dom::Element* element)
{
    const dom::ElementData* data = dom::data(element);
    return data && data->box;
}

bool isTag(dom::Element* element, lxb_tag_id_t tag)
{
    return dom::isHtml(element) && dom::tagId(element) == tag;
}

bool hidesContents(dom::Element* element)
{
    if (!dom::isHtml(element))
        return false;
    switch (dom::tagId(element)) {
    case LXB_TAG_AUDIO:
    case LXB_TAG_CANVAS:
    case LXB_TAG_EMBED:
    case LXB_TAG_IFRAME:
    case LXB_TAG_IMG:
    case LXB_TAG_INPUT:
    case LXB_TAG_METER:
    case LXB_TAG_OBJECT:
    case LXB_TAG_PROGRESS:
    case LXB_TAG_TEXTAREA:
    case LXB_TAG_VIDEO:
        return true;
    default:
        return false;
    }
}

bool isAtomicInline(Keyword display)
{
    return display == Keyword::InlineBlock || display == Keyword::InlineFlex || display == Keyword::InlineGrid || display == Keyword::InlineTable;
}

bool isTablePart(Keyword display)
{
    switch (display) {
    case Keyword::TableCell:
    case Keyword::TableRow:
    case Keyword::TableRowGroup:
    case Keyword::TableHeaderGroup:
    case Keyword::TableFooterGroup:
    case Keyword::TableColumn:
    case Keyword::TableColumnGroup:
        return true;
    default:
        return false;
    }
}

bool dropsBlankText(Keyword display)
{
    switch (display) {
    case Keyword::Table:
    case Keyword::InlineTable:
    case Keyword::Flex:
    case Keyword::InlineFlex:
    case Keyword::Grid:
    case Keyword::InlineGrid:
        return true;
    default:
        return display != Keyword::TableCell && isTablePart(display);
    }
}

bool startsBlock(Keyword display)
{
    switch (display) {
    case Keyword::Inline:
    case Keyword::Contents:
    case Keyword::Ruby:
    case Keyword::RubyText:
        return false;
    default:
        return !isAtomicInline(display) && !isTablePart(display);
    }
}

StringView textOf(const dom::Node* node)
{
    const auto* data = reinterpret_cast<const lxb_dom_character_data_t*>(node);
    return StringView(reinterpret_cast<const char*>(data->data.data), data->data.length);
}

bool isBlank(StringView text)
{
    return text.trimmedAsciiWhitespace().isEmpty();
}

struct TableState {
    bool hasRow { false };
    bool hasCell { false };
};

class Collector {
public:
    void collectChildren(dom::Element* element, const ComputedStyle& style, TableState* table)
    {
        const bool closed = isTag(element, LXB_TAG_DETAILS) && !dom::hasAttribute(element, "open");
        const bool shadowed = dom::shadowRoot(element);
        for (dom::Node* child = element->node.first_child; child; child = child->next) {
            if (closed && !(dom::isElement(child) && isTag(dom::asElement(child), LXB_TAG_SUMMARY)))
                continue;
            if (shadowed && !dom::assignedSlot(child))
                continue;
            if (dom::isElement(child)) {
                collect(dom::asElement(child), table);
                if (closed)
                    return;
            } else if (child->type == LXB_DOM_NODE_TYPE_TEXT || child->type == LXB_DOM_NODE_TYPE_CDATA_SECTION) {
                if (!dropsBlankText(style.display()) || !isBlank(textOf(child)))
                    addText(textOf(child), style);
            }
        }
    }

    void collectOptions(dom::Element* select)
    {
        for (dom::Node* child = select->node.first_child; child; child = child->next) {
            if (!dom::isElement(child))
                continue;
            auto* element = dom::asElement(child);
            const bool option = isTag(element, LXB_TAG_OPTION);
            const bool block = option || isTag(element, LXB_TAG_OPTGROUP);
            const ComputedStyle* style = styleOf(element);
            if (style && style->display() == Keyword::None)
                continue;
            if (block)
                requireBreaks(1);
            if (option)
                collectOptionText(element);
            else
                collectOptions(element);
            if (block)
                requireBreaks(1);
        }
    }

    void collectSvg(dom::Element* element)
    {
        for (dom::Node* child = element->node.first_child; child; child = child->next) {
            if (!dom::isElement(child))
                continue;
            auto* inner = dom::asElement(child);
            const ComputedStyle* style = styleOf(inner);
            if ((style && style->display() == Keyword::None) || (inner->node.ns == LXB_NS_SVG && !paint::isSvgElementSelected(inner)))
                continue;
            const StringView name = dom::localName(inner);
            if (name == "text")
                collectSvgText(inner);
            else if (name == "g" || name == "a" || name == "svg" || name == "switch")
                collectSvg(inner);
        }
    }

    Vector<u16, Pool::Layout> take() { return move(m_output); }

private:
    void collect(dom::Element* element, TableState* table)
    {
        const ComputedStyle* style = styleOf(element);
        if (!style || style->display() == Keyword::None || (!hasBox(element) && style->display() != Keyword::Contents))
            return;
        const Keyword display = style->display();
        const bool visible = style->text().visibility == Keyword::Visible;
        if (isTag(element, LXB_TAG_BR)) {
            if (visible)
                addNewline();
            return;
        }
        const u32 breaks = !visible ? 0 : isTag(element, LXB_TAG_P) ? 2 : startsBlock(display) ? 1 : 0;
        const bool atomic = isAtomicInline(display) || (!breaks && (hidesContents(element) || isTag(element, LXB_TAG_SELECT)
            || (dom::tagId(element) == LXB_TAG_SVG && !dom::isHtml(element))));
        if (breaks)
            requireBreaks(breaks);
        if (atomic)
            beginAtomic();
        TableState own;
        if (display == Keyword::Table || display == Keyword::InlineTable) {
            table = &own;
        } else if (display == Keyword::TableRow && table) {
            if (table->hasRow)
                addNewline();
            table->hasRow = true;
            table->hasCell = false;
        } else if (display == Keyword::TableCell) {
            if (table && table->hasCell)
                addSeparator('\t');
            if (table)
                table->hasCell = true;
            beginLine();
        }
        if (isTag(element, LXB_TAG_SELECT))
            collectOptions(element);
        else if (dom::tagId(element) == LXB_TAG_SVG && !dom::isHtml(element))
            collectSvg(element);
        else if (!hidesContents(element))
            collectChildren(element, *style, display == Keyword::TableCell ? nullptr : table);
        if (display == Keyword::TableCell)
            beginLine();
        if (atomic)
            endAtomic();
        if (breaks)
            requireBreaks(breaks);
    }

    void collectOptionText(dom::Element* element)
    {
        const ComputedStyle* style = styleOf(element);
        for (dom::Node* child = element->node.first_child; child; child = child->next) {
            if (dom::isElement(child)) {
                const ComputedStyle* inner = styleOf(dom::asElement(child));
                if (inner && inner->display() == Keyword::None)
                    continue;
                const bool block = inner && startsBlock(inner->display());
                if (block)
                    requireBreaks(1);
                collectOptionText(dom::asElement(child));
                if (block)
                    requireBreaks(1);
            } else if (style && child->type == LXB_DOM_NODE_TYPE_TEXT) {
                addText(textOf(child), *style);
            }
        }
    }

    void collectSvgText(dom::Element* element)
    {
        const ComputedStyle* style = styleOf(element);
        if (!style || style->display() == Keyword::None)
            return;
        for (dom::Node* child = element->node.first_child; child; child = child->next) {
            if (dom::isElement(child))
                collectSvgText(dom::asElement(child));
            else if (child->type == LXB_DOM_NODE_TYPE_TEXT)
                addText(textOf(child), *style);
        }
    }

    void addText(StringView source, const ComputedStyle& style)
    {
        if (style.text().visibility != Keyword::Visible)
            return;
        const Keyword collapse = style.text().whiteSpaceCollapse;
        const bool preservesSpaces = collapse == Keyword::Preserve || collapse == Keyword::BreakSpaces || collapse == Keyword::PreserveSpaces;
        const bool preservesBreaks = collapse == Keyword::Preserve || collapse == Keyword::BreakSpaces || collapse == Keyword::PreserveBreaks;
        Vector<u16, Pool::Layout> units;
        decodeUtf8ToUtf16(reinterpret_cast<const u8*>(source.data()), source.length(), units);
        for (usize offset = 0; offset < units.size();) {
            u32 code = text::codePointAt(units.data(), units.size(), offset, offset);
            if (code == '\r') {
                if (offset < units.size() && units[offset] == '\n')
                    ++offset;
                code = '\n';
            }
            if (code == '\n' && preservesBreaks) {
                addNewline();
            } else if (!preservesSpaces && (code == ' ' || code == '\t' || code == '\n' || code == '\f')) {
                m_pendingSpace = m_pendingSpace || !m_lineStart;
                m_previousLetter = false;
            } else {
                flush();
                layout::appendTransformedText(m_output, code, style, m_previousLetter);
                m_lineStart = false;
            }
        }
    }

    void flush()
    {
        if (!m_output.isEmpty()) {
            for (; m_breaks; --m_breaks)
                m_output.push('\n');
        }
        m_breaks = 0;
        if (m_pendingSpace)
            m_output.push(' ');
        m_pendingSpace = false;
    }

    void beginLine()
    {
        m_pendingSpace = false;
        m_lineStart = true;
        m_previousLetter = false;
    }

    void requireBreaks(u32 count)
    {
        beginLine();
        m_breaks = count > m_breaks ? count : m_breaks;
    }

    void addSeparator(u16 code)
    {
        beginLine();
        flush();
        m_output.push(code);
    }

    void addNewline() { addSeparator('\n'); }

    void beginAtomic()
    {
        if (m_pendingSpace)
            flush();
        m_lineStart = true;
        m_previousLetter = false;
    }

    void endAtomic()
    {
        m_pendingSpace = false;
        m_lineStart = false;
        m_previousLetter = false;
    }

    Vector<u16, Pool::Layout> m_output;
    u32 m_breaks { 0 };
    bool m_pendingSpace { false };
    bool m_lineStart { true };
    bool m_previousLetter { false };
};

}

bool isBeingRendered(dom::Element* element)
{
    for (dom::Node* node = dom::asNode(element); dom::isElement(node); node = node->parent) {
        const ComputedStyle* style = styleOf(dom::asElement(node));
        if (hasBox(dom::asElement(node)))
            return true;
        if (!style || style->display() != Keyword::Contents)
            return false;
    }
    return false;
}

Vector<u16, Pool::Layout> renderedText(dom::Element* element)
{
    Collector collector;
    const ComputedStyle* style = styleOf(element);
    TableState table;
    if (isTag(element, LXB_TAG_SELECT))
        collector.collectOptions(element);
    else if (style && !hidesContents(element) && !isTag(element, LXB_TAG_BR))
        collector.collectChildren(element, *style, &table);
    return collector.take();
}

}
