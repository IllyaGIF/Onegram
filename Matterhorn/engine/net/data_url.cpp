#include "net/data_url.h"

#include "net/mime_type.h"

namespace mh::net {

namespace {

bool isAsciiWhitespaceCharacter(char c)
{
    return c == ' ' || c == '\t' || c == '\n' || c == '\f' || c == '\r';
}

int hexDigit(char c)
{
    if (c >= '0' && c <= '9')
        return c - '0';
    if ((c | 0x20) >= 'a' && (c | 0x20) <= 'f')
        return (c | 0x20) - 'a' + 10;
    return -1;
}

}

bool processDataUrl(const Url& url, DataUrlResult& result)
{
    result.mimeType.clear();
    result.body.clear();
    if (url.scheme() != StringView("data"))
        return false;
    StringView input = url.withoutFragment().substring(5);
    usize comma = input.find(',');
    if (comma == StringView::kNotFound)
        return false;
    StringView mime = input.substring(0, comma);
    usize start = 0;
    usize end = mime.length();
    while (start < end && isAsciiWhitespaceCharacter(mime[start]))
        ++start;
    while (end > start && isAsciiWhitespaceCharacter(mime[end - 1]))
        --end;
    mime = mime.substring(start, end - start);

    StringView encoded = input.substring(comma + 1);
    Vector<u8> body;
    body.reserve(encoded.length());
    for (usize index = 0; index < encoded.length(); ++index) {
        char c = encoded[index];
        if (c == '%' && index + 2 < encoded.length() && hexDigit(encoded[index + 1]) >= 0 && hexDigit(encoded[index + 2]) >= 0) {
            body.push(static_cast<u8>(hexDigit(encoded[index + 1]) * 16 + hexDigit(encoded[index + 2])));
            index += 2;
            continue;
        }
        body.push(static_cast<u8>(c));
    }

    usize semicolonEnd = mime.length();
    bool base64 = false;
    if (mime.length() >= 6 && mime.substring(mime.length() - 6).equalsIgnoringAsciiCase("base64")) {
        usize cursor = mime.length() - 6;
        while (cursor > 0 && mime[cursor - 1] == ' ')
            --cursor;
        if (cursor > 0 && mime[cursor - 1] == ';') {
            base64 = true;
            semicolonEnd = cursor - 1;
        }
    }
    if (base64) {
        if (!forgivingBase64Decode(StringView(reinterpret_cast<const char*>(body.data()), body.size()), result.body))
            return false;
        mime = mime.substring(0, semicolonEnd);
    } else {
        result.body = move(body);
    }

    Vector<char> candidate;
    if (!mime.isEmpty() && mime[0] == ';')
        candidate.append("text/plain", 10);
    if (!mime.isEmpty())
        candidate.append(mime.data(), mime.length());
    MimeType parsed;
    if (MimeType::parse(StringView(candidate.data(), candidate.size()), parsed))
        parsed.serialize(result.mimeType);
    else
        result.mimeType.append("text/plain;charset=US-ASCII", 27);
    return true;
}

}
