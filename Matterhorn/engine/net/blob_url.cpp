#include "net/blob_url.h"

#include "net/cors.h"
#include "net/fetch_metadata.h"
#include "platform/entropy.h"

namespace mh::net {

namespace {

constexpr usize kMaximumLiveBytes = 32u << 20;
constexpr u32 kMaximumLiveEntries = 8192;

}

void BlobUrlEntry::destroy(BlobUrlEntry* entry)
{
    entry->m_store.m_liveBytes -= entry->size();
    --entry->m_store.m_liveEntries;
    destroyAt(entry);
    memory::deallocate(Pool::Network, entry, sizeof(BlobUrlEntry));
}

Ref<BlobUrlEntry> BlobUrlStore::create(const void* owner, const Url& origin, StringView type, const u8* body, usize length)
{
    if (type.length() > 8192 || length > maximumBlobSize || length > kMaximumLiveBytes - m_liveBytes || m_liveEntries >= kMaximumLiveEntries)
        return {};
    if (origin.scheme() != "http" && origin.scheme() != "https")
        return {};
    u8 token[16];
    if (!platform::fillRandom(token, sizeof(token)))
        return {};
    token[6] = (token[6] & 0x0f) | 0x40;
    token[8] = (token[8] & 0x3f) | 0x80;
    Vector<char, Pool::Network> serializedOrigin;
    serializeOrigin(origin, serializedOrigin);
    Vector<char, Pool::Network> key;
    key.append("blob:", 5);
    key.append(serializedOrigin.data(), serializedOrigin.size());
    key.push('/');
    constexpr char hex[] = "0123456789abcdef";
    for (usize index = 0; index < sizeof(token); ++index) {
        if (index == 4 || index == 6 || index == 8 || index == 10)
            key.push('-');
        key.push(hex[token[index] >> 4]);
        key.push(hex[token[index] & 15]);
    }
    if (m_entries.contains(StringView(key.data(), key.size())))
        return {};
    Url originKey;
    if (!Url::parse(StringView(serializedOrigin.data(), serializedOrigin.size()), nullptr, originKey))
        return {};
    void* storage = memory::tryAllocate(Pool::Network, sizeof(BlobUrlEntry));
    if (!storage)
        return {};
    auto entry = Ref<BlobUrlEntry>::adopt(new (storage, PlacementTag {}) BlobUrlEntry(*this, owner, move(originKey)));
    entry->m_key = move(key);
    if (!type.isEmpty())
        entry->m_type.append(type.data(), type.length());
    if (length)
        entry->m_body.append(body, length);
    m_liveBytes += length;
    ++m_liveEntries;
    m_entries.add(entry->key(), entry);
    return entry;
}

Ref<BlobUrlEntry> BlobUrlStore::find(const Url& url) const
{
    const auto* entry = m_entries.find(url.withoutFragment());
    return entry ? *entry : Ref<BlobUrlEntry>();
}

void BlobUrlStore::revoke(const Url& url, const Url& initiator)
{
    StringView key = url.href();
    const auto* entry = m_entries.find(key);
    if (entry && isSameOrigin((*entry)->origin(), initiator))
        m_entries.remove(key);
}

void BlobUrlStore::removeOwner(const void* owner)
{
    Vector<StringView, Pool::Network> owned;
    m_entries.forEach([&](StringView key, const Ref<BlobUrlEntry>& entry) {
        if (entry->m_owner == owner)
            owned.push(key);
    });
    for (StringView key : owned)
        m_entries.remove(key);
}

}
