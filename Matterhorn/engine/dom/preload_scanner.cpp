#include "dom/preload_scanner.h"

#include <lexbor/tag/const.h>

namespace mh::dom {

namespace {

constexpr usize kMaximumScopes = 512;

bool leavesForeignContent(const ScannedTag& tag)
{
    switch (tag.id()) {
    case LXB_TAG_B:
    case LXB_TAG_BIG:
    case LXB_TAG_BLOCKQUOTE:
    case LXB_TAG_BODY:
    case LXB_TAG_BR:
    case LXB_TAG_CENTER:
    case LXB_TAG_CODE:
    case LXB_TAG_DD:
    case LXB_TAG_DIV:
    case LXB_TAG_DL:
    case LXB_TAG_DT:
    case LXB_TAG_EM:
    case LXB_TAG_EMBED:
    case LXB_TAG_H1:
    case LXB_TAG_H2:
    case LXB_TAG_H3:
    case LXB_TAG_H4:
    case LXB_TAG_H5:
    case LXB_TAG_H6:
    case LXB_TAG_HEAD:
    case LXB_TAG_HR:
    case LXB_TAG_I:
    case LXB_TAG_IMG:
    case LXB_TAG_LI:
    case LXB_TAG_LISTING:
    case LXB_TAG_MENU:
    case LXB_TAG_META:
    case LXB_TAG_NOBR:
    case LXB_TAG_OL:
    case LXB_TAG_P:
    case LXB_TAG_PRE:
    case LXB_TAG_RUBY:
    case LXB_TAG_S:
    case LXB_TAG_SMALL:
    case LXB_TAG_SPAN:
    case LXB_TAG_STRONG:
    case LXB_TAG_STRIKE:
    case LXB_TAG_SUB:
    case LXB_TAG_SUP:
    case LXB_TAG_TABLE:
    case LXB_TAG_TT:
    case LXB_TAG_U:
    case LXB_TAG_UL:
    case LXB_TAG_VAR:
        return true;
    case LXB_TAG_FONT:
        return hasAttribute(tag, "color") || hasAttribute(tag, "face") || hasAttribute(tag, "size");
    default:
        return false;
    }
}

}

const lxb_html_token_attr_t* ScannedTag::find(StringView name) const
{
    for (auto* attribute = m_token.attr_first; attribute; attribute = attribute->next) {
        size_t length = 0;
        const auto* text = lxb_html_token_attr_name(attribute, &length);
        if (text && StringView(reinterpret_cast<const char*>(text), length) == name)
            return attribute;
    }
    return nullptr;
}

StringView attribute(const ScannedTag& tag, StringView name)
{
    const auto* found = tag.find(name);
    return found && found->value ? StringView(reinterpret_cast<const char*>(found->value), found->value_size) : StringView();
}

bool hasAttribute(const ScannedTag& tag, StringView name)
{
    return tag.find(name);
}

PreloadScanner::PreloadScanner(PreloadScannerClient& client, bool scripting)
    : m_client(client)
    , m_tokenizer(lxb_html_tokenizer_create())
    , m_scripting(scripting)
{
    if (!m_tokenizer)
        return;
    if (lxb_html_tokenizer_init(m_tokenizer) != LXB_STATUS_OK) {
        m_tokenizer = lxb_html_tokenizer_destroy(m_tokenizer);
        return;
    }
    lxb_html_tokenizer_callback_token_done_set(m_tokenizer, &tokenDone, this);
    if (lxb_html_tokenizer_begin(m_tokenizer) != LXB_STATUS_OK)
        m_tokenizer = lxb_html_tokenizer_destroy(m_tokenizer);
}

PreloadScanner::~PreloadScanner()
{
    lxb_html_tokenizer_destroy(m_tokenizer);
}

void PreloadScanner::scan(StringView markup)
{
    if (!m_tokenizer || markup.isEmpty())
        return;
    if (lxb_html_tokenizer_chunk(m_tokenizer, reinterpret_cast<const lxb_char_t*>(markup.data()), markup.length()) != LXB_STATUS_OK
        || lxb_html_tokenizer_flush_text(m_tokenizer) != LXB_STATUS_OK)
        m_tokenizer = lxb_html_tokenizer_destroy(m_tokenizer);
}

lxb_html_token_t* PreloadScanner::tokenDone(lxb_html_tokenizer_t* tokenizer, lxb_html_token_t* token, void* context)
{
    static_cast<PreloadScanner*>(context)->handle(*token);
    if (token->attr_first) {
        lexbor_mraw_clean(tokenizer->mraw);
        lexbor_dobject_clean(tokenizer->dobj_token_attr);
    }
    lexbor_array_obj_clean(tokenizer->parse_errors);
    return token;
}

void PreloadScanner::handle(const lxb_html_token_t& token)
{
    const ScannedTag tag(token);
    if (tag.id() < LXB_TAG_A && tag.id() != LXB_TAG__UNDEF)
        return;
    if (tag.closes())
        close(tag);
    else
        open(tag, token.type & LXB_HTML_TOKEN_TYPE_CLOSE_SELF);
}

void PreloadScanner::open(const ScannedTag& tag, bool selfClosing)
{
    if (inForeign() && leavesForeignContent(tag)) {
        while (inForeign())
            m_scopes.pop();
    }
    if (m_scopes.size() >= kMaximumScopes)
        return;
    if (inForeign()) {
        if (!selfClosing && (tag.id() == LXB_TAG_FOREIGNOBJECT || tag.id() == LXB_TAG_DESC || tag.id() == LXB_TAG_TITLE))
            m_scopes.push({ tag.id(), Scope::Integration });
        else if (!selfClosing && (tag.id() == LXB_TAG_SVG || tag.id() == LXB_TAG_MATH))
            m_scopes.push({ tag.id(), Scope::Foreign });
        return;
    }
    if (tag.id() == LXB_TAG_SVG || tag.id() == LXB_TAG_MATH) {
        if (!selfClosing)
            m_scopes.push({ tag.id(), Scope::Foreign });
        return;
    }
    lxb_html_tokenizer_set_state_by_tag(m_tokenizer, m_scripting, tag.id(), LXB_NS_HTML);
    if (tag.id() == LXB_TAG_TEMPLATE) {
        const StringView mode = attribute(tag, "shadowrootmode");
        const bool shadow = mode.equalsIgnoringAsciiCase("open") || mode.equalsIgnoringAsciiCase("closed");
        m_scopes.push({ tag.id(), shadow ? Scope::ShadowTemplate : Scope::Template });
        m_inertDepth += !shadow;
        return;
    }
    if (!m_inertDepth)
        m_client.onScannedTag(tag);
}

void PreloadScanner::close(const ScannedTag& tag)
{
    if (tag.id() == LXB_TAG_PICTURE && !m_inertDepth)
        m_client.onScannedTag(tag);
    usize index = m_scopes.size();
    while (index && m_scopes[index - 1].tag != tag.id()) {
        if (m_scopes[index - 1].tag == LXB_TAG_TEMPLATE)
            return;
        --index;
    }
    while (index && m_scopes.size() >= index) {
        m_inertDepth -= m_scopes.last().scope == Scope::Template;
        m_scopes.pop();
    }
}

}
