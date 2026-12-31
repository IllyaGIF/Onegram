#include "net/http_headers.h"

namespace mh::net {

namespace {

bool isTokenCharacter(char c)
{
    if (isAsciiAlpha(c) || isAsciiDigit(c))
        return true;
    switch (c) {
    case '!':
    case '#':
    case '$':
    case '%':
    case '&':
    case '\'':
    case '*':
    case '+':
    case '-':
    case '.':
    case '^':
    case '_':
    case '`':
    case '|':
    case '~':
        return true;
    default:
        return false;
    }
}

}

bool isHttpToken(StringView text)
{
    for (char c : text) {
        if (!isTokenCharacter(c))
            return false;
    }
    return !text.isEmpty();
}

void HeaderList::clear()
{
    m_storage.clear();
    m_entries.clear();
}

void HeaderList::add(StringView name, StringView value)
{
    MH_CHECK(name.length() <= 0xffff);
    MH_CHECK(m_storage.size() + name.length() + value.length() <= 0xffffffffu);
    Entry entry { static_cast<u32>(m_storage.size()), static_cast<u32>(value.length()), static_cast<u16>(name.length()) };
    if (!name.isEmpty())
        m_storage.append(name.data(), name.length());
    if (!value.isEmpty())
        m_storage.append(value.data(), value.length());
    m_entries.push(entry);
}

StringView HeaderList::name(usize index) const
{
    const Entry& entry = m_entries[index];
    return StringView(m_storage.data() + entry.offset, entry.nameLength);
}

StringView HeaderList::value(usize index) const
{
    const Entry& entry = m_entries[index];
    return StringView(m_storage.data() + entry.offset + entry.nameLength, entry.valueLength);
}

usize HeaderList::indexOf(StringView wanted) const
{
    for (usize index = 0; index < m_entries.size(); ++index) {
        if (name(index).equalsIgnoringAsciiCase(wanted))
            return index;
    }
    return kNotFound;
}

StringView HeaderList::get(StringView wanted) const
{
    usize index = indexOf(wanted);
    return index == kNotFound ? StringView() : value(index);
}

bool parseDecimal(StringView text, u64& value)
{
    if (text.isEmpty())
        return false;
    value = 0;
    for (char c : text) {
        if (!isAsciiDigit(c))
            return false;
        if (value > (0xffffffffffffffffull - 9) / 10)
            return false;
        value = value * 10 + static_cast<u64>(c - '0');
    }
    return true;
}

}
