#include "net/authentication.h"

namespace mh::net {

namespace {

void appendOrigin(const Url& url, Vector<char, Pool::Network>& output)
{
    output.append(url.scheme().data(), url.scheme().length());
    output.push(':');
    output.append(url.host().data(), url.host().length());
}

int hexDigit(char digit)
{
    if (digit >= '0' && digit <= '9')
        return digit - '0';
    digit = asciiToLower(digit);
    return digit >= 'a' && digit <= 'f' ? digit - 'a' + 10 : -1;
}

void appendDecoded(StringView text, Vector<char, Pool::Network>& output)
{
    for (usize index = 0; index < text.length(); ++index) {
        const int high = text[index] == '%' && index + 2 < text.length() ? hexDigit(text[index + 1]) : -1;
        const int low = high < 0 ? -1 : hexDigit(text[index + 2]);
        if (low < 0) {
            output.push(text[index]);
            continue;
        }
        output.push(static_cast<char>(high * 16 + low));
        index += 2;
    }
}

}

StringView AuthenticationCache::find(const Url& url) const
{
    Vector<char, Pool::Network> origin;
    appendOrigin(url, origin);
    for (const Entry& entry : m_entries) {
        if (StringView(entry.origin.data(), entry.origin.size()) == StringView(origin.data(), origin.size()))
            return StringView(entry.authorization.data(), entry.authorization.size());
    }
    return {};
}

void AuthenticationCache::store(const Url& url, StringView authorization)
{
    Entry entry;
    appendOrigin(url, entry.origin);
    entry.authorization.append(authorization.data(), authorization.length());
    for (Entry& known : m_entries) {
        if (StringView(known.origin.data(), known.origin.size()) == StringView(entry.origin.data(), entry.origin.size())) {
            known = move(entry);
            return;
        }
    }
    if (m_entries.size() >= kMaximumEntries)
        m_entries.removeUnordered(0);
    m_entries.push(move(entry));
}

bool requestsBasicAuthentication(StringView challenge)
{
    bool quoted = false;
    bool starts = true;
    for (usize index = 0; index < challenge.length(); ++index) {
        const char c = challenge[index];
        if (quoted) {
            if (c == '\\')
                ++index;
            else if (c == '"')
                quoted = false;
            continue;
        }
        if (c == ' ' || c == '\t')
            continue;
        if (starts) {
            const StringView rest = challenge.substring(index);
            if (rest.length() >= 5 && rest.substring(0, 5).equalsIgnoringAsciiCase("basic") && (rest.length() == 5 || rest[5] == ' ' || rest[5] == '\t' || rest[5] == ','))
                return true;
        }
        quoted = c == '"';
        starts = c == ',';
    }
    return false;
}

void appendBasicAuthorization(const Url& url, Vector<char, Pool::Network>& output)
{
    Vector<char, Pool::Network> credentials;
    appendDecoded(url.username(), credentials);
    credentials.push(':');
    appendDecoded(url.password(), credentials);
    constexpr char digits[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    output.append("Basic ", 6);
    for (usize index = 0; index < credentials.size(); index += 3) {
        const usize count = credentials.size() - index < 3 ? credentials.size() - index : 3;
        u32 group = 0;
        for (usize offset = 0; offset < 3; ++offset)
            group = group << 8 | (offset < count ? static_cast<u8>(credentials[index + offset]) : 0);
        for (usize offset = 0; offset < 4; ++offset)
            output.push(offset <= count ? digits[group >> (18 - 6 * offset) & 63] : '=');
    }
}

}
