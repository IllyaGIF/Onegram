#include "base/atom.h"

namespace mh {

AtomTable::AtomTable()
    : m_characters(Pool::Base, 8 * 1024)
{
    m_entries.push(Entry { "", 0, 0 });
}

AtomTable::~AtomTable()
{
    if (m_index)
        memory::deallocate(Pool::Base, m_index, sizeof(u32) * m_indexCapacity);
}

u32 AtomTable::lookup(StringView string, u32 hash) const
{
    if (!m_indexCapacity)
        return 0;
    u32 mask = m_indexCapacity - 1;
    u32 slot = hash & mask;
    while (true) {
        u32 id = m_index[slot];
        if (!id)
            return 0;
        const Entry& entry = m_entries[id];
        if (entry.hash == hash && entry.length == string.length() && memcmp(entry.data, string.data(), string.length()) == 0)
            return id;
        slot = (slot + 1) & mask;
    }
}

void AtomTable::grow()
{
    u32 newCapacity = m_indexCapacity ? m_indexCapacity * 2 : 64;
    u32* fresh = static_cast<u32*>(memory::allocate(Pool::Base, sizeof(u32) * newCapacity));
    for (u32 index = 0; index < newCapacity; ++index)
        fresh[index] = 0;
    u32 mask = newCapacity - 1;
    for (u32 id = 1; id < m_entries.size(); ++id) {
        u32 slot = m_entries[id].hash & mask;
        while (fresh[slot])
            slot = (slot + 1) & mask;
        fresh[slot] = id;
    }
    if (m_index)
        memory::deallocate(Pool::Base, m_index, sizeof(u32) * m_indexCapacity);
    m_index = fresh;
    m_indexCapacity = newCapacity;
}

Atom AtomTable::insertOwned(const char* data, usize length, u32 hash)
{
    MH_CHECK(length <= 0xffffffffu);
    MH_CHECK(m_entries.size() < 0xffffffffu);
    if ((m_entries.size() + 1) * 4 > static_cast<usize>(m_indexCapacity) * 3)
        grow();
    u32 id = static_cast<u32>(m_entries.size());
    m_entries.push(Entry { data, static_cast<u32>(length), hash });
    u32 mask = m_indexCapacity - 1;
    u32 slot = hash & mask;
    while (m_index[slot])
        slot = (slot + 1) & mask;
    m_index[slot] = id;
    return Atom(id);
}

Atom AtomTable::intern(StringView string)
{
    if (string.isEmpty())
        return Atom();
    u32 hash = string.hash();
    if (u32 id = lookup(string, hash))
        return Atom(id);
    return insertOwned(m_characters.copyString(string.data(), string.length()), string.length(), hash);
}

Atom AtomTable::internAsciiLowercase(StringView string)
{
    if (string.isEmpty())
        return Atom();
    Arena::Marker marker = m_characters.mark();
    char* lowered = static_cast<char*>(m_characters.allocate(string.length() + 1, 1));
    for (usize index = 0; index < string.length(); ++index)
        lowered[index] = asciiToLower(string[index]);
    lowered[string.length()] = '\0';
    StringView candidate(lowered, string.length());
    u32 hash = candidate.hash();
    if (u32 id = lookup(candidate, hash)) {
        m_characters.rewind(marker);
        return Atom(id);
    }
    return insertOwned(lowered, string.length(), hash);
}

Atom AtomTable::find(StringView string) const
{
    if (string.isEmpty())
        return Atom();
    return Atom(lookup(string, string.hash()));
}

Atom AtomTable::findAsciiLowercase(StringView string) const
{
    if (string.isEmpty())
        return Atom();
    char stackBuffer[kLowercaseStackLimit];
    char* buffer = stackBuffer;
    if (string.length() > kLowercaseStackLimit)
        buffer = static_cast<char*>(memory::allocate(Pool::Base, string.length()));
    for (usize index = 0; index < string.length(); ++index)
        buffer[index] = asciiToLower(string[index]);
    StringView candidate(buffer, string.length());
    Atom result(lookup(candidate, candidate.hash()));
    if (buffer != stackBuffer)
        memory::deallocate(Pool::Base, buffer, string.length());
    return result;
}

}
