#pragma once

#include "base/string_view.h"
#include "base/vector.h"
#include "net/url.h"

namespace mh::net {

class HstsStore {
public:
    HstsStore() = default;
    ~HstsStore();

    HstsStore(const HstsStore&) = delete;
    HstsStore& operator=(const HstsStore&) = delete;

    void processHeader(const Url& url, StringView value, i64 now);
    bool shouldUpgrade(StringView host, i64 now) const;
    bool upgrade(const Url& url, i64 now, Url& upgraded) const;

    bool save(const char* path, i64 now) const;
    bool load(const char* path, i64 now);
    void clear();
    usize count() const { return m_entries.size(); }

    static constexpr usize kMaximumEntries = 2000;

private:
    struct Entry {
        char* host;
        u16 hostLength;
        bool includeSubdomains;
        i64 expiry;

        StringView name() const { return StringView(host, hostLength); }
    };

    void removeAt(usize index);
    void insert(StringView host, bool includeSubdomains, i64 expiry);

    Vector<Entry, Pool::Network> m_entries;
};

}
