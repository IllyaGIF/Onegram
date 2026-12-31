#include "page/content.h"

#include <lexbor/dom/interfaces/character_data.h>

namespace mh::page {

namespace {

using css::Keyword;

bool isText(const dom::Node* node)
{
    return node->type == LXB_DOM_NODE_TYPE_TEXT || node->type == LXB_DOM_NODE_TYPE_CDATA_SECTION;
}

StringView textOf(const dom::Node* node)
{
    const auto& data = reinterpret_cast<const lxb_dom_character_data_t*>(node)->data;
    return StringView(reinterpret_cast<const char*>(data.data), data.length);
}

usize offsetOfUtf16(StringView text, u32 units)
{
    usize position = 0;
    while (position < text.length() && units) {
        const u8 first = static_cast<u8>(text[position]);
        const usize bytes = first >= 0xf0 ? 4 : first >= 0xe0 ? 3 : first >= 0x80 ? 2 : 1;
        const u32 used = bytes == 4 ? 2 : 1;
        position = min(position + bytes, text.length());
        units -= used < units ? used : units;
    }
    return position;
}

bool isHtmlTag(const dom::Element* element, u32 tag)
{
    return dom::isHtml(element) && dom::tagId(element) == tag;
}

bool isInlineTag(dom::Element* element)
{
    switch (dom::tagId(element)) {
    case LXB_TAG_A:
    case LXB_TAG_ABBR:
    case LXB_TAG_ACRONYM:
    case LXB_TAG_B:
    case LXB_TAG_BDI:
    case LXB_TAG_BDO:
    case LXB_TAG_BIG:
    case LXB_TAG_CITE:
    case LXB_TAG_CODE:
    case LXB_TAG_DATA:
    case LXB_TAG_DEL:
    case LXB_TAG_DFN:
    case LXB_TAG_EM:
    case LXB_TAG_FONT:
    case LXB_TAG_I:
    case LXB_TAG_IMG:
    case LXB_TAG_INPUT:
    case LXB_TAG_INS:
    case LXB_TAG_KBD:
    case LXB_TAG_LABEL:
    case LXB_TAG_MARK:
    case LXB_TAG_Q:
    case LXB_TAG_RUBY:
    case LXB_TAG_S:
    case LXB_TAG_SAMP:
    case LXB_TAG_SMALL:
    case LXB_TAG_SPAN:
    case LXB_TAG_STRIKE:
    case LXB_TAG_STRONG:
    case LXB_TAG_SUB:
    case LXB_TAG_SUP:
    case LXB_TAG_TIME:
    case LXB_TAG_TT:
    case LXB_TAG_U:
    case LXB_TAG_VAR:
        return true;
    default:
        return false;
    }
}

bool isInline(dom::Element* element)
{
    const dom::ElementData* data = dom::data(element);
    const auto* style = data ? static_cast<const style::ComputedStyle*>(data->style) : nullptr;
    if (!style || style->display() == Keyword::None || style->display() == Keyword::Contents)
        return isInlineTag(element);
    switch (style->display()) {
    case Keyword::Inline:
    case Keyword::InlineBlock:
    case Keyword::InlineFlex:
    case Keyword::InlineGrid:
    case Keyword::InlineTable:
    case Keyword::WebkitInlineBox:
    case Keyword::Ruby:
        return true;
    default:
        return false;
    }
}

}

bool Content::selectedText(Vector<char>& output)
{
    const auto& range = m_pageSelection;
    if (!range.start.node || !range.end.node || !isConnected(range.start.node) || !isConnected(range.end.node)) {
        Vector<Content*, Pool::Dom> children;
        frameContents(children);
        for (Content* child : children) {
            if (child->selectedText(output))
                return true;
        }
        return false;
    }
    dom::Node* root = dom::treeRoot(range.start.node);
    dom::Node* node = range.start.node;
    dom::Node* end = range.end.node;
    const auto childAt = [](dom::Node* parent, u32 index) {
        dom::Node* child = parent->first_child;
        while (child && index--)
            child = child->next;
        return child;
    };
    if (!isText(node)) {
        dom::Node* child = childAt(node, range.start.offset);
        node = child ? child : dom::nextOutsideSubtree(root, node);
    }
    if (!isText(end)) {
        dom::Node* child = childAt(end, range.end.offset);
        end = child ? child : dom::nextOutsideSubtree(root, end);
    }
    output.clear();
    bool space = false, separates = false;
    for (; node; node = dom::nextInTree(root, node)) {
        const bool last = node == end;
        if (last && !isText(node))
            break;
        if (dom::isElement(node)) {
            dom::Element* element = dom::asElement(node);
            separates |= isHtmlTag(element, LXB_TAG_BR) || !isInline(element);
        } else if (isText(node)) {
            StringView text = textOf(node);
            if (last)
                text = text.substring(0, offsetOfUtf16(text, range.end.offset));
            if (node == range.start.node)
                text = text.substring(offsetOfUtf16(text, range.start.offset));
            for (char c : text) {
                if (isAsciiWhitespace(c)) {
                    space = true;
                    continue;
                }
                if (!output.isEmpty() && (separates || space))
                    output.push(separates ? '\n' : ' ');
                separates = space = false;
                output.push(c);
            }
        }
        if (last)
            break;
        if (!node->first_child) {
            for (dom::Node* parent = node; parent && !parent->next; parent = parent->parent)
                separates |= parent->parent && dom::isElement(parent->parent) && !isInline(dom::asElement(parent->parent));
        }
    }
    return !output.isEmpty();
}

}
