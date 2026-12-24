#pragma once

#include "base/check.h"
#include "base/hash.h"

#include <string.h>

namespace mh {

MH_ALWAYS_INLINE constexpr char asciiToLower(char c)
{
    return (c >= 'A' && c <= 'Z') ? static_cast<char>(c + ('a' - 'A')) : c;
}

MH_ALWAYS_INLINE constexpr bool isAsciiWhitespace(char c)
{
    return c == ' ' || c == '\t' || c == '\n' || c == '\f' || c == '\r';
}

MH_ALWAYS_INLINE constexpr bool isAsciiDigit(char c)
{
    return c >= '0' && c <= '9';
}

MH_ALWAYS_INLINE constexpr bool isAsciiAlpha(char c)
{
    return (c | 0x20) >= 'a' && (c | 0x20) <= 'z';
}

class StringView {
public:
    constexpr StringView() = default;

    constexpr StringView(const char* data, usize length)
        : m_data(data)
        , m_length(length)
    {
    }

    template <usize N> constexpr StringView(const char (&literal)[N])
        : m_data(literal)
        , m_length(N - 1)
    {
    }

    static StringView fromCString(const char* string) { return StringView(string, string ? strlen(string) : 0); }

    MH_ALWAYS_INLINE constexpr const char* data() const { return m_data; }
    MH_ALWAYS_INLINE constexpr usize length() const { return m_length; }
    MH_ALWAYS_INLINE constexpr bool isEmpty() const { return m_length == 0; }
    MH_ALWAYS_INLINE constexpr const char* begin() const { return m_data; }
    MH_ALWAYS_INLINE constexpr const char* end() const { return m_data + m_length; }

    MH_ALWAYS_INLINE constexpr char operator[](usize index) const
    {
        MH_DCHECK(index < m_length);
        return m_data[index];
    }

    StringView substring(usize start, usize count = ~static_cast<usize>(0)) const
    {
        if (start > m_length)
            start = m_length;
        usize remaining = m_length - start;
        return StringView(m_data + start, count < remaining ? count : remaining);
    }

    bool operator==(StringView other) const
    {
        return m_length == other.m_length && (m_length == 0 || memcmp(m_data, other.m_data, m_length) == 0);
    }

    bool operator!=(StringView other) const { return !(*this == other); }

    bool equalsIgnoringAsciiCase(StringView other) const
    {
        if (m_length != other.m_length)
            return false;
        for (usize index = 0; index < m_length; ++index) {
            if (asciiToLower(m_data[index]) != asciiToLower(other.m_data[index]))
                return false;
        }
        return true;
    }

    bool startsWith(StringView prefix) const
    {
        return prefix.m_length <= m_length && (prefix.m_length == 0 || memcmp(m_data, prefix.m_data, prefix.m_length) == 0);
    }

    bool endsWith(StringView suffix) const
    {
        return suffix.m_length <= m_length && (suffix.m_length == 0 || memcmp(m_data + m_length - suffix.m_length, suffix.m_data, suffix.m_length) == 0);
    }

    static constexpr usize kNotFound = ~static_cast<usize>(0);

    usize find(char c, usize from = 0) const
    {
        if (from >= m_length)
            return kNotFound;
        const void* hit = memchr(m_data + from, c, m_length - from);
        return hit ? static_cast<usize>(static_cast<const char*>(hit) - m_data) : kNotFound;
    }

    usize find(StringView needle, usize from = 0) const
    {
        if (needle.m_length == 0)
            return from <= m_length ? from : kNotFound;
        if (needle.m_length > m_length)
            return kNotFound;
        usize last = m_length - needle.m_length;
        for (usize position = from; position <= last; ++position) {
            position = find(needle.m_data[0], position);
            if (position == kNotFound || position > last)
                return kNotFound;
            if (memcmp(m_data + position, needle.m_data, needle.m_length) == 0)
                return position;
        }
        return kNotFound;
    }

    StringView trimmedAsciiWhitespace() const
    {
        usize start = 0;
        usize stop = m_length;
        while (start < stop && isAsciiWhitespace(m_data[start]))
            ++start;
        while (stop > start && isAsciiWhitespace(m_data[stop - 1]))
            --stop;
        return StringView(m_data + start, stop - start);
    }

    u32 hash() const { return hashBytes(m_data, m_length); }

private:
    const char* m_data { nullptr };
    usize m_length { 0 };
};

template <> struct DefaultHash<StringView> {
    static MH_ALWAYS_INLINE u32 hash(StringView value) { return value.hash(); }
    static MH_ALWAYS_INLINE bool equal(StringView a, StringView b) { return a == b; }
};

}
