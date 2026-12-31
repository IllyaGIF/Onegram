#pragma once

#include "base/hash_map.h"
#include "base/ref.h"
#include "css/stylesheet.h"

namespace mh::css {

struct SheetSource {
    StringView text;
    StringView baseUrl {};
    CascadeOrigin origin { CascadeOrigin::Author };
    bool quirks { false };
};

class SheetStore {
public:
    SheetStore() = default;
    ~SheetStore();
    static void destroy(SheetStore*);

    SheetStore(const SheetStore&) = delete;
    SheetStore& operator=(const SheetStore&) = delete;

    AtomTable& atoms() { return m_atoms; }
    const StyleSheet* acquire(const SheetSource& source);
    void release(const StyleSheet* sheet);
    StringView text(const StyleSheet* sheet) const;
    void releaseUnused() { evictUnused(0); }

    u32 refCount { 1 };

private:
    struct Entry;

    void evictUnused(usize limit);
    void remove(Entry* entry);

    AtomTable m_atoms;
    HashMap<u32, Entry*, DefaultHash<u32>, Pool::Style> m_sources;
    HashMap<const StyleSheet*, Entry*, DefaultHash<const StyleSheet*>, Pool::Style> m_sheets;
    Entry* m_newestUnused { nullptr };
    Entry* m_oldestUnused { nullptr };
    usize m_unusedBytes { 0 };
};

class SharedSheetStore {
public:
    Ref<SheetStore> current();
    void releaseUnused();

private:
    Ref<SheetStore> m_store;
};

}
