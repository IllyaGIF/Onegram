#include "dom/fragment_parser.h"

#include <lexbor/dom/interfaces/attr.h>
#include <lexbor/dom/interfaces/text.h>
#include <lexbor/html/interface.h>
#include <lexbor/tag/tag.h>

#include <string.h>

namespace mh::dom {

namespace {

enum class TagKind : u8 {
    Unsupported,
    Phrasing,
    Anchor,
    Button,
    Block,
    Paragraph,
    Heading,
    ListItem,
    DescriptionItem,
    Void,
    Rule,
};

TagKind tagKind(uintptr_t tag)
{
    switch (tag) {
    case LXB_TAG_ABBR:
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
    case LXB_TAG_INS:
    case LXB_TAG_KBD:
    case LXB_TAG_LABEL:
    case LXB_TAG_MARK:
    case LXB_TAG_Q:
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
        return TagKind::Phrasing;
    case LXB_TAG_A:
        return TagKind::Anchor;
    case LXB_TAG_BUTTON:
        return TagKind::Button;
    case LXB_TAG_ADDRESS:
    case LXB_TAG_ARTICLE:
    case LXB_TAG_ASIDE:
    case LXB_TAG_BLOCKQUOTE:
    case LXB_TAG_CENTER:
    case LXB_TAG_DETAILS:
    case LXB_TAG_DIV:
    case LXB_TAG_DL:
    case LXB_TAG_FIGCAPTION:
    case LXB_TAG_FIGURE:
    case LXB_TAG_FOOTER:
    case LXB_TAG_HEADER:
    case LXB_TAG_HGROUP:
    case LXB_TAG_MAIN:
    case LXB_TAG_MENU:
    case LXB_TAG_NAV:
    case LXB_TAG_OL:
    case LXB_TAG_SEARCH:
    case LXB_TAG_SECTION:
    case LXB_TAG_SUMMARY:
    case LXB_TAG_UL:
        return TagKind::Block;
    case LXB_TAG_P:
        return TagKind::Paragraph;
    case LXB_TAG_H1:
    case LXB_TAG_H2:
    case LXB_TAG_H3:
    case LXB_TAG_H4:
    case LXB_TAG_H5:
    case LXB_TAG_H6:
        return TagKind::Heading;
    case LXB_TAG_LI:
        return TagKind::ListItem;
    case LXB_TAG_DD:
    case LXB_TAG_DT:
        return TagKind::DescriptionItem;
    case LXB_TAG_BR:
    case LXB_TAG_IMG:
    case LXB_TAG_INPUT:
    case LXB_TAG_WBR:
        return TagKind::Void;
    case LXB_TAG_HR:
        return TagKind::Rule;
    default:
        return TagKind::Unsupported;
    }
}

bool supportsContext(const Node& context)
{
    if (context.ns != LXB_NS_HTML)
        return false;
    switch (context.local_name) {
    case LXB_TAG_BODY:
    case LXB_TAG_TD:
    case LXB_TAG_TEMPLATE:
    case LXB_TAG_TH:
        return true;
    default:
        return tagKind(context.local_name) != TagKind::Unsupported;
    }
}

enum CharacterClass : u8 {
    kEndsText = 1,
    kEndsQuotedValue = 2,
    kEndsPlainValue = 4,
    kNameCharacter = 8,
    kSpace = 16,
};

struct CharacterClasses {
    u8 table[256] {};

    constexpr CharacterClasses()
    {
        for (u32 c = 0; c < 256; ++c) {
            if (c >= 0x21 && !(c >= 'A' && c <= 'Z'))
                table[c] = kNameCharacter;
        }
        for (char c : StringView("\"'<>/="))
            table[static_cast<u8>(c)] = 0;
        for (char c : StringView(" \n\t\f"))
            table[static_cast<u8>(c)] = kSpace | kEndsPlainValue;
        for (char c : StringView("<&\r\0"))
            table[static_cast<u8>(c)] |= kEndsText;
        for (char c : StringView("\"'&\r\0"))
            table[static_cast<u8>(c)] |= kEndsQuotedValue;
        for (char c : StringView("\"'<>=`&\r\0"))
            table[static_cast<u8>(c)] |= kEndsPlainValue;
    }
};

constexpr CharacterClasses kCharacters;

MH_ALWAYS_INLINE bool matches(char character, u8 classes)
{
    return kCharacters.table[static_cast<u8>(character)] & classes;
}

class FragmentParser {
public:
    FragmentParser(Document& document, lxb_html_document_t& target, StringView markup)
        : m_document(document)
        , m_target(target)
        , m_text(target.dom_document.text)
        , m_firstElement(document.elementCount())
        , m_cursor(markup.begin())
        , m_end(markup.end())
    {
    }

    Node* parseFragment();
    bool parseDocument();

private:
    struct KnownTag {
        const char* name { nullptr };
        usize length { 0 };
        uintptr_t id { 0 };
        TagKind kind { TagKind::Unsupported };
    };
    struct KnownAttribute {
        const char* name { nullptr };
        usize length { 0 };
        uintptr_t id { 0 };
    };
    static constexpr usize kKnownNames = 32;

    static usize slot(const char* name, usize length)
    {
        return (static_cast<u8>(name[0]) + static_cast<u8>(name[length - 1]) * 3 + length * 5) % kKnownNames;
    }

    Node* createNode(uintptr_t tag) { return static_cast<Node*>(lxb_html_interface_create(&m_target, tag, LXB_NS_HTML)); }
    bool parseContent(Node* root);
    void discard(Node* root);
    void announceDetails();
    bool parseText();
    bool parseStartTag();
    bool parseEndTag();
    bool parseAttributes(Element* element);
    bool parseValue(lxb_dom_attr_t* attribute);
    bool nameAttribute(lxb_dom_attr_t* attribute, const char* name, usize length);
    bool copyCharacters(lexbor_str_t& output, const char* begin, const char* end, bool hasReferences);
    const KnownTag& knownTag(const char* name, usize length);
    bool allowed(TagKind kind) const;
    void enter(Node* node, TagKind kind);
    void leave();
    void skipSpace()
    {
        while (m_cursor < m_end && matches(*m_cursor, kSpace))
            ++m_cursor;
    }
    const char* scanName() const
    {
        const char* cursor = m_cursor;
        while (cursor < m_end && matches(*cursor, kNameCharacter))
            ++cursor;
        return cursor;
    }

    Document& m_document;
    lxb_html_document_t& m_target;
    lexbor_mraw_t* m_text;
    usize m_firstElement;
    const char* m_cursor;
    const char* m_end;
    Node* m_root { nullptr };
    Node* m_current { nullptr };
    u32 m_openAnchors { 0 };
    u32 m_openButtons { 0 };
    u32 m_openParagraphs { 0 };
    KnownTag m_tags[kKnownNames];
    KnownAttribute m_attributes[kKnownNames];
    Vector<Element*, Pool::Dom> m_details;
};

Node* FragmentParser::parseFragment()
{
    Node* root = createNode(LXB_TAG_HTML);
    if (!root)
        return nullptr;
    if (!parseContent(root)) {
        discard(root);
        return nullptr;
    }
    announceDetails();
    return root;
}

void FragmentParser::announceDetails()
{
    for (Element* details : m_details)
        m_document.announceDetails(details);
}

void FragmentParser::discard(Node* root)
{
    lxb_dom_node_destroy_deep(root);
    m_document.discardElementsAfter(m_firstElement);
}

bool FragmentParser::parseDocument()
{
    skipSpace();
    if (m_cursor == m_end || m_target.iframe_srcdoc)
        return false;
    Node* html = createNode(LXB_TAG_HTML);
    if (!html)
        return false;
    Node* head = createNode(LXB_TAG_HEAD);
    Node* body = createNode(LXB_TAG_BODY);
    if (head)
        lxb_dom_node_insert_child_wo_events(html, head);
    const bool complete = head && body && parseContent(body);
    if (body)
        lxb_dom_node_insert_child_wo_events(html, body);
    if (!complete) {
        discard(html);
        return false;
    }
    auto& document = m_target.dom_document;
    m_document.refreshElement(asElement(html));
    m_document.refreshElement(asElement(head));
    m_document.refreshElement(asElement(body));
    lxb_dom_node_insert_child_wo_events(&document.node, html);
    lxb_dom_document_attach_element(&document, asElement(html));
    m_target.head = reinterpret_cast<lxb_html_head_element_t*>(head);
    m_target.body = reinterpret_cast<lxb_html_body_element_t*>(body);
    document.compat_mode = LXB_DOM_DOCUMENT_CMODE_QUIRKS;
    m_target.ready_state = LXB_HTML_DOCUMENT_READY_STATE_COMPLETE;
    announceDetails();
    return true;
}

bool FragmentParser::parseContent(Node* root)
{
    m_root = root;
    m_current = root;
    while (m_cursor < m_end) {
        if (*m_cursor != '<') {
            if (!parseText())
                return false;
            continue;
        }
        if (++m_cursor == m_end)
            return false;
        if (*m_cursor == '/') {
            ++m_cursor;
            if (!parseEndTag())
                return false;
        } else if (!parseStartTag()) {
            return false;
        }
    }
    return true;
}

usize appendUtf8(char* output, u32 codePoint)
{
    if (codePoint < 0x80) {
        output[0] = static_cast<char>(codePoint);
        return 1;
    }
    if (codePoint < 0x800) {
        output[0] = static_cast<char>(0xC0 | codePoint >> 6);
        output[1] = static_cast<char>(0x80 | (codePoint & 0x3F));
        return 2;
    }
    output[0] = static_cast<char>(0xE0 | codePoint >> 12);
    output[1] = static_cast<char>(0x80 | (codePoint >> 6 & 0x3F));
    output[2] = static_cast<char>(0x80 | (codePoint & 0x3F));
    return 3;
}

u32 numericReference(const char* begin, const char* end)
{
    const bool hexadecimal = begin < end && *begin == 'x';
    if (hexadecimal)
        ++begin;
    if (begin == end || end - begin > 5)
        return 0;
    u32 value = 0;
    for (; begin < end; ++begin) {
        const char c = *begin;
        if (c >= '0' && c <= '9')
            value = value * (hexadecimal ? 16 : 10) + static_cast<u32>(c - '0');
        else if (hexadecimal && ((c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')))
            value = value * 16 + static_cast<u32>((c | 0x20) - 'a' + 10);
        else
            return 0;
    }
    return (value >= 0x20 && value < 0x7F) || (value >= 0xA0 && value < 0xD800) ? value : 0;
}

u32 namedReference(StringView name)
{
    if (name == StringView("amp"))
        return '&';
    if (name == StringView("lt"))
        return '<';
    if (name == StringView("gt"))
        return '>';
    if (name == StringView("quot"))
        return '"';
    if (name == StringView("nbsp"))
        return 0xA0;
    return 0;
}

bool FragmentParser::copyCharacters(lexbor_str_t& output, const char* begin, const char* end, bool hasReferences)
{
    const usize length = static_cast<usize>(end - begin);
    if (!lexbor_str_init(&output, m_text, length))
        return false;
    char* target = reinterpret_cast<char*>(output.data);
    if (!hasReferences) {
        memcpy(target, begin, length);
        target += length;
    } else {
        constexpr usize kLongestReference = 8;
        while (begin < end) {
            if (*begin != '&') {
                *target++ = *begin++;
                continue;
            }
            const char* name = begin + 1;
            const usize available = static_cast<usize>(end - name);
            const auto* semicolon = static_cast<const char*>(memchr(name, ';', available < kLongestReference ? available : kLongestReference));
            if (!semicolon)
                return false;
            const u32 codePoint = *name == '#' ? numericReference(name + 1, semicolon) : namedReference(StringView(name, static_cast<usize>(semicolon - name)));
            if (!codePoint)
                return false;
            target += appendUtf8(target, codePoint);
            begin = semicolon + 1;
        }
    }
    *target = '\0';
    output.length = static_cast<usize>(target - reinterpret_cast<char*>(output.data));
    return true;
}

bool FragmentParser::parseText()
{
    const char* begin = m_cursor;
    const char* cursor = begin;
    bool hasReferences = false;
    for (; cursor < m_end; ++cursor) {
        if (!matches(*cursor, kEndsText))
            continue;
        if (*cursor == '<')
            break;
        if (*cursor != '&')
            return false;
        hasReferences = true;
    }
    Node* node = createNode(LXB_TAG__TEXT);
    if (!node)
        return false;
    lxb_dom_node_insert_child_wo_events(m_current, node);
    m_cursor = cursor;
    return copyCharacters(reinterpret_cast<lxb_dom_text_t*>(node)->char_data.data, begin, cursor, hasReferences);
}

const FragmentParser::KnownTag& FragmentParser::knownTag(const char* name, usize length)
{
    KnownTag& known = m_tags[slot(name, length)];
    if (known.length != length || memcmp(known.name, name, length)) {
        const auto* data = lxb_tag_data_by_name(m_target.dom_document.tags, reinterpret_cast<const lxb_char_t*>(name), length);
        known.name = name;
        known.length = length;
        known.id = data ? data->tag_id : LXB_TAG__UNDEF;
        known.kind = tagKind(known.id);
    }
    return known;
}

bool FragmentParser::allowed(TagKind kind) const
{
    switch (kind) {
    case TagKind::Unsupported:
        return false;
    case TagKind::Phrasing:
    case TagKind::Void:
        return true;
    case TagKind::Anchor:
        return !m_openAnchors;
    case TagKind::Button:
        return !m_openButtons;
    case TagKind::Block:
    case TagKind::Paragraph:
    case TagKind::Rule:
        return !m_openParagraphs;
    case TagKind::Heading:
        return !m_openParagraphs && tagKind(m_current->local_name) != TagKind::Heading;
    case TagKind::ListItem:
        return !m_openParagraphs && (m_current == m_root || m_current->local_name == LXB_TAG_UL || m_current->local_name == LXB_TAG_OL);
    case TagKind::DescriptionItem:
        return !m_openParagraphs && (m_current == m_root || m_current->local_name == LXB_TAG_DL);
    }
    return false;
}

void FragmentParser::enter(Node* node, TagKind kind)
{
    m_current = node;
    m_openAnchors += kind == TagKind::Anchor;
    m_openButtons += kind == TagKind::Button;
    m_openParagraphs += kind == TagKind::Paragraph;
}

void FragmentParser::leave()
{
    m_openAnchors -= m_current->local_name == LXB_TAG_A;
    m_openButtons -= m_current->local_name == LXB_TAG_BUTTON;
    m_openParagraphs -= m_current->local_name == LXB_TAG_P;
    m_current = m_current->parent;
}

bool FragmentParser::parseStartTag()
{
    const char* name = m_cursor;
    if (*name < 'a' || *name > 'z')
        return false;
    m_cursor = scanName();
    if (m_cursor == m_end)
        return false;
    const KnownTag& tag = knownTag(name, static_cast<usize>(m_cursor - name));
    if (!allowed(tag.kind))
        return false;
    Node* node = createNode(tag.id);
    if (!node)
        return false;
    const bool complete = parseAttributes(asElement(node));
    lxb_dom_node_insert_child_wo_events(m_current, node);
    if (!complete)
        return false;
    m_document.refreshElement(asElement(node), false);
    if (tag.id == LXB_TAG_DETAILS)
        m_details.push(asElement(node));
    if (tag.kind != TagKind::Void && tag.kind != TagKind::Rule)
        enter(node, tag.kind);
    return true;
}

bool FragmentParser::parseEndTag()
{
    const char* name = m_cursor;
    m_cursor = scanName();
    if (m_cursor == name || m_cursor == m_end || *m_cursor != '>' || m_current == m_root)
        return false;
    if (knownTag(name, static_cast<usize>(m_cursor - name)).id != m_current->local_name)
        return false;
    ++m_cursor;
    leave();
    return true;
}

bool FragmentParser::nameAttribute(lxb_dom_attr_t* attribute, const char* name, usize length)
{
    KnownAttribute& known = m_attributes[slot(name, length)];
    if (known.length != length || memcmp(known.name, name, length)) {
        if (lxb_dom_attr_set_name(attribute, reinterpret_cast<const lxb_char_t*>(name), length, true) != LXB_STATUS_OK)
            return false;
        known.name = name;
        known.length = length;
        known.id = attribute->node.local_name;
        return true;
    }
    attribute->node.local_name = known.id;
    return true;
}

bool FragmentParser::parseValue(lxb_dom_attr_t* attribute)
{
    if (m_cursor == m_end)
        return false;
    const char quote = *m_cursor == '"' || *m_cursor == '\'' ? *m_cursor++ : '\0';
    const u8 ends = quote ? kEndsQuotedValue : kEndsPlainValue;
    const char* begin = m_cursor;
    bool hasReferences = false;
    for (; m_cursor < m_end; ++m_cursor) {
        const char c = *m_cursor;
        if (!matches(c, ends))
            continue;
        if (c == '&') {
            hasReferences = true;
            continue;
        }
        if (quote ? c == quote : c == '>' || matches(c, kSpace))
            break;
        if (!quote || c == '\r' || c == '\0')
            return false;
    }
    const char* end = m_cursor;
    if (end == m_end || (!quote && begin == end))
        return false;
    if (quote)
        ++m_cursor;
    attribute->value = &attribute->own_value;
    return copyCharacters(attribute->own_value, begin, end, hasReferences);
}

bool FragmentParser::parseAttributes(Element* element)
{
    while (true) {
        const char* before = m_cursor;
        skipSpace();
        if (m_cursor == m_end)
            return false;
        if (*m_cursor == '>') {
            ++m_cursor;
            return true;
        }
        if (*m_cursor == '/') {
            if (++m_cursor == m_end || *m_cursor != '>')
                return false;
            ++m_cursor;
            return true;
        }
        const char* name = m_cursor;
        m_cursor = scanName();
        if (m_cursor == name || name == before)
            return false;
        auto* attribute = lxb_dom_attr_interface_create(&m_target.dom_document);
        if (!attribute)
            return false;
        bool complete = nameAttribute(attribute, name, static_cast<usize>(m_cursor - name));
        for (const auto* other = element->first_attr; other && complete; other = other->next)
            complete = other->node.local_name != attribute->node.local_name;
        if (complete) {
            const char* afterName = m_cursor;
            skipSpace();
            if (m_cursor < m_end && *m_cursor == '=') {
                ++m_cursor;
                skipSpace();
                complete = parseValue(attribute);
            } else {
                m_cursor = afterName;
            }
        }
        if (!complete) {
            lxb_dom_attr_interface_destroy(attribute);
            return false;
        }
        lxb_dom_element_attr_append(element, attribute);
    }
}

}

Node* parseWellFormedFragment(Document& document, const Node& context, StringView markup)
{
    return supportsContext(context) ? FragmentParser(document, *document.raw(), markup).parseFragment() : nullptr;
}

bool parseWellFormedDocument(Document& document, lxb_html_document_t& target, StringView markup)
{
    return FragmentParser(document, target, markup).parseDocument();
}

}
