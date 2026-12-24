#include "net/opener_policy.h"
#include "net/cookie_jar.h"
#include "net/fetch_metadata.h"
#include "base/utf8.h"

namespace mh::net {

namespace {

class PolicyItem {
public:
    explicit PolicyItem(StringView input) : m_input(input) {}

    StringView tokenItem()
    {
        spaces();
        const auto start = m_offset;
        if (!token())
            return {};
        const auto result = m_input.substring(start, m_offset - start);
        while (take(';')) {
            spaces();
            if (m_offset == m_input.length() || !(lower(m_input[m_offset]) || m_input[m_offset] == '*'))
                return {};
            ++m_offset;
            while (m_offset < m_input.length() && keyCharacter(m_input[m_offset]))
                ++m_offset;
            if (take('=') && !bareItem())
                return {};
        }
        spaces();
        return m_offset == m_input.length() ? result : StringView();
    }

private:
    static bool lower(char c) { return c >= 'a' && c <= 'z'; }
    static bool keyCharacter(char c) { return lower(c) || isAsciiDigit(c) || c == '_' || c == '-' || c == '.' || c == '*'; }
    static bool tokenCharacter(char c)
    {
        return isAsciiAlpha(c) || isAsciiDigit(c) || c == '!' || c == '#' || c == '$' || c == '%' || c == '&' || c == '\''
            || c == '*' || c == '+' || c == '-' || c == '.' || c == '^' || c == '_' || c == '`' || c == '|' || c == '~' || c == ':' || c == '/';
    }
    bool take(char c)
    {
        if (m_offset == m_input.length() || m_input[m_offset] != c)
            return false;
        ++m_offset;
        return true;
    }
    void spaces() { while (take(' ')) {} }
    bool token()
    {
        if (m_offset == m_input.length() || !(isAsciiAlpha(m_input[m_offset]) || m_input[m_offset] == '*'))
            return false;
        while (m_offset < m_input.length() && tokenCharacter(m_input[m_offset]))
            ++m_offset;
        return true;
    }
    bool number(bool date)
    {
        take('-');
        const auto start = m_offset;
        while (m_offset < m_input.length() && isAsciiDigit(m_input[m_offset]))
            ++m_offset;
        const auto digits = m_offset - start;
        if (!digits || digits > 15)
            return false;
        if (!date && take('.')) {
            if (digits > 12)
                return false;
            const auto fraction = m_offset;
            while (m_offset < m_input.length() && isAsciiDigit(m_input[m_offset]))
                ++m_offset;
            return m_offset > fraction && m_offset - fraction <= 3;
        }
        return true;
    }
    bool string()
    {
        while (m_offset < m_input.length()) {
            const auto c = static_cast<u8>(m_input[m_offset++]);
            if (c == '"')
                return true;
            if (c < 0x20 || c > 0x7e)
                return false;
            if (c == '\\' && !(take('"') || take('\\')))
                return false;
        }
        return false;
    }
    bool bytes()
    {
        usize count = 0, padding = 0;
        while (m_offset < m_input.length()) {
            const auto c = m_input[m_offset++];
            if (c == ':')
                return count % 4 != 1 && (!padding || (count + padding) % 4 == 0);
            if (c == '=') {
                if (++padding > 2)
                    return false;
            } else if (!padding && (isAsciiAlpha(c) || isAsciiDigit(c) || c == '+' || c == '/')) {
                ++count;
            } else {
                return false;
            }
        }
        return false;
    }
    bool displayString()
    {
        if (!take('"'))
            return false;
        Vector<u8, Pool::Network> decoded;
        while (m_offset < m_input.length()) {
            const auto c = static_cast<u8>(m_input[m_offset++]);
            if (c == '"')
                return isValidUtf8(decoded.data(), decoded.size());
            if (c < 0x20 || c > 0x7e)
                return false;
            if (c != '%') {
                decoded.push(c);
                continue;
            }
            if (m_input.length() - m_offset < 2)
                return false;
            u8 byte = 0;
            for (u32 i = 0; i < 2; ++i) {
                const auto hex = m_input[m_offset++];
                if (!isAsciiDigit(hex) && !(hex >= 'a' && hex <= 'f'))
                    return false;
                byte = byte * 16 + (isAsciiDigit(hex) ? hex - '0' : hex - 'a' + 10);
            }
            decoded.push(byte);
        }
        return false;
    }
    bool bareItem()
    {
        if (take('"'))
            return string();
        if (take(':'))
            return bytes();
        if (take('?'))
            return take('0') || take('1');
        if (take('@'))
            return number(true);
        if (take('%'))
            return displayString();
        if (m_offset < m_input.length() && (isAsciiDigit(m_input[m_offset]) || m_input[m_offset] == '-'))
            return number(false);
        return token();
    }
    StringView m_input;
    usize m_offset { 0 };
};

StringView tokenHeader(const HeaderList& headers, StringView name)
{
    StringView value;
    u32 count = 0;
    headers.forEachValue(name, [&](StringView entry) { value = entry; ++count; });
    return count == 1 ? PolicyItem(value).tokenItem() : StringView();
}

}

OpenerPolicy openerPolicy(const Url& url, const HeaderList& headers)
{
    if (!isPotentiallyTrustworthy(url))
        return OpenerPolicy::UnsafeNone;
    const auto token = tokenHeader(headers, "cross-origin-opener-policy");
    if (token == "same-origin") {
        const auto embedder = tokenHeader(headers, "cross-origin-embedder-policy");
        return embedder == "require-corp" || embedder == "credentialless" ? OpenerPolicy::SameOriginPlusCoep : OpenerPolicy::SameOrigin;
    }
    if (token == "same-origin-allow-popups")
        return OpenerPolicy::SameOriginAllowPopups;
    if (token == "noopener-allow-popups")
        return OpenerPolicy::NoopenerAllowPopups;
    return OpenerPolicy::UnsafeNone;
}

bool openerPolicyRequiresNewGroup(OpenerPolicy current, const Url& currentOrigin, bool currentOpaque,
    OpenerPolicy response, const Url& responseOrigin, bool responseOpaque, bool initialAboutBlank)
{
    if (initialAboutBlank) {
        if (response == OpenerPolicy::NoopenerAllowPopups)
            return true;
        if ((current == OpenerPolicy::SameOriginAllowPopups || current == OpenerPolicy::NoopenerAllowPopups) && response == OpenerPolicy::UnsafeNone)
            return false;
    }
    if (current == OpenerPolicy::UnsafeNone && response == OpenerPolicy::UnsafeNone)
        return false;
    return current == OpenerPolicy::UnsafeNone || response == OpenerPolicy::UnsafeNone || current != response
        || currentOpaque || responseOpaque || !isSameOrigin(currentOrigin, responseOrigin);
}

}
