#include "dom/meta_charset.h"

#include "dom/text_decoder.h"

#include <lexbor/html/encoding.h>

namespace mh::dom {

namespace {

bool isSpace(u8 byte)
{
    return byte == ' ' || byte == '\t' || byte == '\n' || byte == '\r' || byte == '\f';
}

const lxb_encoding_data_t* declaredEncoding(const u8* begin, const u8* end)
{
    const lxb_encoding_data_t* result = nullptr;
    lxb_html_encoding_t sniff;
    if (lxb_html_encoding_init(&sniff) != LXB_STATUS_OK)
        return nullptr;
    if (lxb_html_encoding_determine(&sniff, begin, end) == LXB_STATUS_OK && lxb_html_encoding_meta_length(&sniff)) {
        const lxb_html_encoding_entry_t* entry = lxb_html_encoding_meta_entry(&sniff, 0);
        result = encodingForLabel(StringView(reinterpret_cast<const char*>(entry->name), static_cast<usize>(entry->end - entry->name)));
        if (result && (result->encoding == LXB_ENCODING_UTF_16BE || result->encoding == LXB_ENCODING_UTF_16LE))
            result = lxb_encoding_data(LXB_ENCODING_UTF_8);
        if (result && result->encoding == LXB_ENCODING_X_USER_DEFINED)
            result = lxb_encoding_data(LXB_ENCODING_WINDOWS_1252);
    }
    lxb_html_encoding_destroy(&sniff, false);
    return result;
}

bool belongsToHead(StringView name)
{
    static constexpr StringView names[] = { "html", "head", "meta", "link", "script", "style", "title", "base", "noscript", "object" };
    for (StringView known : names) {
        if (name.equalsIgnoringAsciiCase(known))
            return true;
    }
    return false;
}

bool holdsRawText(StringView name)
{
    return name.equalsIgnoringAsciiCase("script") || name.equalsIgnoringAsciiCase("style") || name.equalsIgnoringAsciiCase("title");
}

usize tagEnd(StringView text, usize position)
{
    char quote = 0;
    bool startsValue = false;
    for (; position < text.length(); ++position) {
        const char symbol = text[position];
        if (quote)
            quote = symbol == quote ? 0 : quote;
        else if (startsValue && (symbol == '"' || symbol == '\''))
            quote = symbol;
        else if (symbol == '>')
            return position + 1;
        if (!isSpace(static_cast<u8>(symbol)))
            startsValue = !quote && symbol == '=';
    }
    return StringView::kNotFound;
}

usize nameEnd(StringView text, usize position)
{
    while (position < text.length() && !isSpace(static_cast<u8>(text[position])) && text[position] != '>' && text[position] != '/')
        ++position;
    return position < text.length() ? position : StringView::kNotFound;
}

usize closingTag(StringView text, usize position, StringView name)
{
    for (; position + 2 + name.length() < text.length(); ++position) {
        if (text[position] == '<' && text[position + 1] == '/' && text.substring(position + 2, name.length()).equalsIgnoringAsciiCase(name))
            return position;
    }
    return StringView::kNotFound;
}

}

bool MetaCharsetScanner::finish()
{
    m_done = true;
    return true;
}

bool MetaCharsetScanner::scan(const u8* bytes, usize size)
{
    if (m_done)
        return true;
    if (!m_prescanned) {
        m_prescanned = size >= kPrescanLength;
        m_encoding = declaredEncoding(bytes, bytes + (m_prescanned ? kPrescanLength : size));
        if (m_encoding)
            return finish();
    }
    const StringView text(reinterpret_cast<const char*>(bytes), size);
    while (m_position < size) {
        if (isSpace(bytes[m_position])) {
            ++m_position;
            continue;
        }
        if (text[m_position] != '<')
            return finish();
        const usize start = m_position;
        if (start + 1 >= size)
            return false;
        const char kind = text[start + 1];
        if (kind == '!' || kind == '?') {
            if (kind == '!' && size - start < 4)
                return false;
            const bool comment = text.substring(start, 4) == StringView("<!--");
            const usize end = comment ? text.find(StringView("-->"), start + 2) : text.find('>', start + 2);
            if (end == StringView::kNotFound)
                return false;
            m_position = end + (comment ? 3 : 1);
            continue;
        }
        const usize nameStart = start + (kind == '/' ? 2 : 1);
        const usize nameStop = nameEnd(text, nameStart);
        if (nameStop == StringView::kNotFound)
            return false;
        const StringView name = text.substring(nameStart, nameStop - nameStart);
        if (!belongsToHead(name) || (kind == '/' && (name.equalsIgnoringAsciiCase("head") || name.equalsIgnoringAsciiCase("html"))))
            return finish();
        const usize end = tagEnd(text, nameStop);
        if (end == StringView::kNotFound)
            return false;
        if (kind != '/' && name.equalsIgnoringAsciiCase("meta")) {
            m_encoding = declaredEncoding(bytes + start, bytes + end);
            if (m_encoding)
                return finish();
        }
        if (kind != '/' && holdsRawText(name)) {
            const usize closing = closingTag(text, end, name);
            if (closing == StringView::kNotFound)
                return false;
            m_position = closing;
            continue;
        }
        m_position = end;
    }
    return false;
}

}
