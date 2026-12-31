#pragma once

#include "base/hash_map.h"
#include "base/ref.h"
#include "net/url.h"

namespace mh::net {

class BlobUrlStore;

class BlobUrlEntry {
public:
    u32 refCount { 1 };
    static void destroy(BlobUrlEntry* entry);

    const Url& origin() const { return m_origin; }
    const u8* data() const { return m_body.data(); }
    usize size() const { return m_body.size(); }
    StringView type() const { return StringView(m_type.data(), m_type.size()); }
    StringView key() const { return StringView(m_key.data(), m_key.size()); }

private:
    friend class BlobUrlStore;
    BlobUrlEntry(BlobUrlStore& store, const void* owner, Url&& origin)
        : m_store(store)
        , m_owner(owner)
        , m_origin(move(origin))
    {
    }

    BlobUrlStore& m_store;
    const void* m_owner;
    Url m_origin;
    Vector<char, Pool::Network> m_key;
    Vector<char, Pool::Network> m_type;
    Vector<u8, Pool::Network> m_body;
};

class BlobUrlStore {
public:
    static constexpr usize maximumBlobSize = 16u << 20;

    Ref<BlobUrlEntry> create(const void* owner, const Url& origin, StringView type, const u8* body, usize length, StringView address = {});
    static bool createAddress(StringView origin, Vector<char, Pool::Network>& address);
    Ref<BlobUrlEntry> find(const Url& url) const;
    void revoke(const Url& url, const Url& initiator);
    void removeOwner(const void* owner);

private:
    friend class BlobUrlEntry;
    usize m_liveBytes { 0 };
    u32 m_liveEntries { 0 };
    HashMap<StringView, Ref<BlobUrlEntry>, DefaultHash<StringView>, Pool::Network> m_entries;
};

}
