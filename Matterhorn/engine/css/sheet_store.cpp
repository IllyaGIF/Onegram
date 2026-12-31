#include "css/sheet_store.h"

#include "base/hash.h"

namespace mh::css {

namespace {

constexpr usize kMaximumUnusedBytes = 1024 * 1024;
constexpr u32 kMaximumSharedAtoms = 16 * 1024;

usize sheetBytes(StyleSheet& sheet)
{
    return sizeof(StyleSheet) + sheet.arena().bytesReserved()
        + sheet.styleRules.capacity() * sizeof(StyleRule)
        + sheet.keyframes.capacity() * sizeof(KeyframesRule)
        + sheet.fontFaces.capacity() * sizeof(FontFaceRule);
}

}

struct SheetStore::Entry {
    Vector<char, Pool::Style> text;
    Vector<char, Pool::Style> baseUrl;
    StyleSheet* sheet;
    Entry* nextWithHash;
    Entry* newer { nullptr };
    Entry* older { nullptr };
    usize bytes;
    u32 hash;
    u32 users { 1 };
    CascadeOrigin origin;
    bool quirks;

    bool matches(const SheetSource& source) const
    {
        return origin == source.origin && quirks == source.quirks && StringView(text.data(), text.size()) == source.text
            && StringView(baseUrl.data(), baseUrl.size()) == source.baseUrl;
    }
};

void SheetStore::destroy(SheetStore* store)
{
    destroyAt(store);
    memory::deallocate(Pool::Style, store, sizeof(SheetStore));
}

SheetStore::~SheetStore()
{
    evictUnused(0);
    MH_DCHECK(m_sheets.isEmpty());
}

const StyleSheet* SheetStore::acquire(const SheetSource& source)
{
    const u32 hash = hashBytes(source.text.data(), source.text.length(), hashBytes(source.baseUrl.data(), source.baseUrl.length()));
    Entry** const found = m_sources.find(hash);
    Entry* const first = found ? *found : nullptr;
    for (Entry* entry = first; entry; entry = entry->nextWithHash) {
        if (!entry->matches(source))
            continue;
        if (!entry->users++) {
            (entry->newer ? entry->newer->older : m_newestUnused) = entry->older;
            (entry->older ? entry->older->newer : m_oldestUnused) = entry->newer;
            entry->newer = entry->older = nullptr;
            m_unusedBytes -= entry->bytes;
        }
        return entry->sheet;
    }
    StyleSheetParseOptions options { m_atoms };
    options.origin = source.origin;
    options.quirks = source.quirks;
    options.baseUrl = source.baseUrl;
    auto* entry = constructAt<Entry>(memory::allocate(Pool::Style, sizeof(Entry)));
    entry->text.append(source.text.data(), source.text.length());
    entry->baseUrl.append(source.baseUrl.data(), source.baseUrl.length());
    entry->sheet = parseStyleSheet(source.text, options);
    entry->nextWithHash = first;
    entry->bytes = sizeof(Entry) + entry->text.capacity() + entry->baseUrl.capacity() + sheetBytes(*entry->sheet);
    entry->hash = hash;
    entry->origin = source.origin;
    entry->quirks = source.quirks;
    m_sources.set(hash, entry);
    m_sheets.set(entry->sheet, entry);
    return entry->sheet;
}

void SheetStore::release(const StyleSheet* sheet)
{
    if (!sheet)
        return;
    Entry* const entry = *m_sheets.find(sheet);
    if (--entry->users)
        return;
    entry->older = m_newestUnused;
    (m_newestUnused ? m_newestUnused->newer : m_oldestUnused) = entry;
    m_newestUnused = entry;
    m_unusedBytes += entry->bytes;
    evictUnused(kMaximumUnusedBytes);
}

StringView SheetStore::text(const StyleSheet* sheet) const
{
    const Entry* const entry = *m_sheets.find(sheet);
    return { entry->text.data(), entry->text.size() };
}

void SheetStore::evictUnused(usize limit)
{
    while (m_oldestUnused && m_unusedBytes > limit) {
        Entry* const entry = m_oldestUnused;
        m_oldestUnused = entry->newer;
        (m_oldestUnused ? m_oldestUnused->older : m_newestUnused) = nullptr;
        m_unusedBytes -= entry->bytes;
        remove(entry);
    }
}

void SheetStore::remove(Entry* entry)
{
    Entry** const first = m_sources.find(entry->hash);
    if (*first == entry && !entry->nextWithHash) {
        m_sources.remove(entry->hash);
    } else {
        Entry** link = first;
        while (*link != entry)
            link = &(*link)->nextWithHash;
        *link = entry->nextWithHash;
    }
    m_sheets.remove(entry->sheet);
    destroyStyleSheet(entry->sheet);
    destroyAt(entry);
    memory::deallocate(Pool::Style, entry, sizeof(Entry));
}

Ref<SheetStore> SharedSheetStore::current()
{
    if (!m_store || m_store->atoms().count() > kMaximumSharedAtoms)
        m_store = Ref<SheetStore>::adopt(constructAt<SheetStore>(memory::allocate(Pool::Style, sizeof(SheetStore))));
    return m_store;
}

void SharedSheetStore::releaseUnused()
{
    if (m_store)
        m_store->releaseUnused();
}

}
