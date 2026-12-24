#pragma once

#include "base/arena.h"
#include "base/string_view.h"
#include "base/vector.h"

namespace mh {

class Atom {
public:
    constexpr Atom() = default;
    constexpr explicit Atom(u32 id)
        : m_id(id)
    {
    }

    MH_ALWAYS_INLINE constexpr u32 id() const { return m_id; }
    MH_ALWAYS_INLINE constexpr bool isNull() const { return m_id == 0; }
    MH_ALWAYS_INLINE constexpr explicit operator bool() const { return m_id != 0; }
    MH_ALWAYS_INLINE constexpr bool operator==(Atom other) const { return m_id == other.m_id; }
    MH_ALWAYS_INLINE constexpr bool operator!=(Atom other) const { return m_id != other.m_id; }

private:
    u32 m_id { 0 };
};

template <> struct DefaultHash<Atom> {
    static MH_ALWAYS_INLINE u32 hash(Atom atom) { return mixHash(atom.id()); }
    static MH_ALWAYS_INLINE bool equal(Atom a, Atom b) { return a == b; }
};

class AtomTable {
public:
    AtomTable();
    ~AtomTable();

    AtomTable(const AtomTable&) = delete;
    AtomTable& operator=(const AtomTable&) = delete;

    Atom intern(StringView string);
    Atom internAsciiLowercase(StringView string);
    Atom find(StringView string) const;
    Atom findAsciiLowercase(StringView string) const;

    MH_ALWAYS_INLINE StringView string(Atom atom) const
    {
        MH_DCHECK(atom.id() < m_entries.size());
        const Entry& entry = m_entries[atom.id()];
        return StringView(entry.data, entry.length);
    }

    MH_ALWAYS_INLINE u32 hash(Atom atom) const
    {
        MH_DCHECK(atom.id() < m_entries.size());
        return m_entries[atom.id()].hash;
    }

    u32 count() const { return static_cast<u32>(m_entries.size() - 1); }

private:
    struct Entry {
        const char* data;
        u32 length;
        u32 hash;
    };

    static constexpr usize kLowercaseStackLimit = 256;

    u32 lookup(StringView string, u32 hash) const;
    Atom insertOwned(const char* data, usize length, u32 hash);
    void grow();

    Arena m_characters;
    Vector<Entry> m_entries;
    u32* m_index { nullptr };
    u32 m_indexCapacity { 0 };
};

}
