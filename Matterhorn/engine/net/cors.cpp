#include "net/cors.h"

#include "net/mime_type.h"

namespace mh::net {

void serializeOrigin(const Url& url, Vector<char, Pool::Network>& output)
{
    output.clear();
    if (url.scheme() != StringView("http") && url.scheme() != StringView("https")) {
        output.append("null", 4);
        return;
    }
    output.append(url.scheme().data(), url.scheme().length());
    output.append("://", 3);
    output.append(url.host().data(), url.host().length());
}

bool parseSingleByteRange(StringView value, bool allowWhitespace, ByteRange& range)
{
    if (!value.startsWith("bytes"))
        return false;
    usize cursor = 5;
    auto skipWhitespace = [&] {
        while (allowWhitespace && cursor < value.length() && (value[cursor] == ' ' || value[cursor] == '\t'))
            ++cursor;
    };
    auto consume = [&](char expected) {
        skipWhitespace();
        if (cursor >= value.length() || value[cursor] != expected)
            return false;
        ++cursor;
        skipWhitespace();
        return true;
    };
    auto readNumber = [&](u64& number, bool& present) {
        usize begin = cursor;
        while (cursor < value.length() && isAsciiDigit(value[cursor])) {
            u64 digit = static_cast<u64>(value[cursor++] - '0');
            if (number > (~static_cast<u64>(0) - digit) / 10)
                return false;
            number = number * 10 + digit;
        }
        present = cursor != begin;
        return true;
    };
    range = ByteRange {};
    if (!consume('=') || !readNumber(range.first, range.hasFirst) || !consume('-')
        || !readNumber(range.last, range.hasLast))
        return false;
    return cursor == value.length() && (range.hasFirst || range.hasLast)
        && (!range.hasFirst || !range.hasLast || range.first <= range.last);
}

bool isCorsSafelistedMethod(HttpMethod method)
{
    return method == HttpMethod::Get || method == HttpMethod::Head || method == HttpMethod::Post;
}

bool isCorsSafelistedHeader(StringView name, StringView value)
{
    if (value.length() > 128)
        return false;
    if (name.equalsIgnoringAsciiCase("accept-language") || name.equalsIgnoringAsciiCase("content-language")) {
        for (char c : value) {
            if (!isAsciiAlpha(c) && !isAsciiDigit(c) && StringView(" *,-.;=").find(c) == StringView::kNotFound)
                return false;
        }
        return true;
    }
    if (name.equalsIgnoringAsciiCase("range")) {
        ByteRange range;
        return parseSingleByteRange(value, false, range) && range.hasFirst;
    }
    if (!name.equalsIgnoringAsciiCase("accept") && !name.equalsIgnoringAsciiCase("content-type"))
        return false;
    for (char c : value) {
        u8 byte = static_cast<u8>(c);
        if ((byte < 0x20 && byte != 0x09) || byte == 0x7f || StringView("\"():<>?@[\\]{}").find(c) != StringView::kNotFound)
            return false;
    }
    if (name.equalsIgnoringAsciiCase("accept"))
        return true;
    MimeType type;
    if (!MimeType::parse(value, type))
        return false;
    StringView essence = type.essence();
    return essence == StringView("application/x-www-form-urlencoded") || essence == StringView("multipart/form-data") || essence == StringView("text/plain");
}

bool isForbiddenRequestHeader(StringView name)
{
    if (name.isEmpty())
        return true;
    if (name.substring(0, 4).equalsIgnoringAsciiCase("sec-") || name.substring(0, 6).equalsIgnoringAsciiCase("proxy-"))
        return true;
    static constexpr StringView names[] = {
        "accept-charset", "accept-encoding", "access-control-request-headers", "access-control-request-method",
        "connection", "content-length", "cookie", "cookie2", "date", "dnt", "expect", "host", "keep-alive",
        "origin", "permissions-policy", "referer", "te", "trailer", "transfer-encoding", "upgrade", "user-agent", "via",
    };
    for (StringView forbidden : names) {
        if (name.equalsIgnoringAsciiCase(forbidden))
            return true;
    }
    return false;
}

bool isTokenList(StringView value)
{
    usize begin = 0;
    while (begin <= value.length()) {
        const usize comma = value.find(',', begin);
        const usize end = comma == StringView::kNotFound ? value.length() : comma;
        const StringView element = value.substring(begin, end - begin).trimmedAsciiWhitespace();
        if (!element.isEmpty() && !isHttpToken(element))
            return false;
        begin = end + 1;
    }
    return true;
}

bool headerTokenContains(StringView value, StringView token, bool ignoreCase)
{
    usize begin = 0;
    while (begin <= value.length()) {
        usize comma = value.find(',', begin);
        usize end = comma == StringView::kNotFound ? value.length() : comma;
        StringView candidate = value.substring(begin, end - begin).trimmedAsciiWhitespace();
        if (ignoreCase ? candidate.equalsIgnoringAsciiCase(token) : candidate == token)
            return true;
        if (comma == StringView::kNotFound)
            break;
        begin = comma + 1;
    }
    return false;
}

bool corsResponseAllowed(const HeaderList& headers, StringView origin, bool credentials)
{
    usize origins = 0;
    headers.forEachValue("access-control-allow-origin", [&](StringView) { ++origins; });
    if (origins != 1)
        return false;
    StringView allowed = headers.get("access-control-allow-origin").trimmedAsciiWhitespace();
    if (!credentials && allowed == StringView("*"))
        return true;
    if (allowed != origin)
        return false;
    if (!credentials)
        return true;
    usize counts = 0;
    headers.forEachValue("access-control-allow-credentials", [&](StringView) { ++counts; });
    return counts == 1 && headers.get("access-control-allow-credentials").trimmedAsciiWhitespace() == StringView("true");
}

bool corsHeaderExposed(StringView name, const HeaderList& headers, bool credentials)
{
    if (name.equalsIgnoringAsciiCase("set-cookie") || name.equalsIgnoringAsciiCase("set-cookie2"))
        return false;
    static constexpr StringView names[] = { "cache-control", "content-language", "content-length", "content-type", "expires", "last-modified", "pragma" };
    for (StringView safe : names) {
        if (name.equalsIgnoringAsciiCase(safe))
            return true;
    }
    bool exposed = false;
    headers.forEachValue("access-control-expose-headers", [&](StringView value) {
        exposed = exposed || headerTokenContains(value, name) || (!credentials && headerTokenContains(value, "*"));
    });
    return exposed;
}

}
