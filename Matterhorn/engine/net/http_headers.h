#pragma once

#include "base/string_view.h"
#include "base/vector.h"

namespace mh::net {

class HeaderList {
public:
    void clear();
    void add(StringView name, StringView value);

    usize size() const { return m_entries.size(); }
    StringView name(usize index) const;
    StringView value(usize index) const;
    StringView get(StringView name) const;
    bool contains(StringView name) const { return indexOf(name) != kNotFound; }

    template <typename Visitor> void forEachValue(StringView name, Visitor&& visitor) const
    {
        for (usize index = 0; index < m_entries.size(); ++index) {
            if (this->name(index).equalsIgnoringAsciiCase(name))
                visitor(value(index));
        }
    }

private:
    struct Entry {
        u32 offset;
        u32 valueLength;
        u16 nameLength;
    };

    static constexpr usize kNotFound = ~static_cast<usize>(0);
    usize indexOf(StringView name) const;

    Vector<char, Pool::Network> m_storage;
    Vector<Entry, Pool::Network> m_entries;
};

bool isHttpToken(StringView text);

bool parseDecimal(StringView text, u64& value);

}
