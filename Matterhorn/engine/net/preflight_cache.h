#pragma once

#include "net/http_headers.h"

namespace mh::net {

class PreflightCache {
public:
    bool allows(StringView key, StringView method, StringView headers, u64 now) const;
    void store(StringView key, StringView method, const HeaderList& response, StringView headers, bool wildcard, u64 now);
    void forget(StringView key);

private:
    enum class Kind : u8 {
        Method,
        Header,
    };

    struct Permission {
        Vector<char, Pool::Network> name;
        u64 expires;
        Kind kind;
    };

    struct Entry {
        Vector<char, Pool::Network> key;
        Vector<Permission, Pool::Network> permissions;
    };

    static bool permits(const Entry& entry, Kind kind, StringView name, u64 now);
    static void permit(Entry& entry, Kind kind, StringView name, u64 expires);
    static void permitList(Entry& entry, Kind kind, StringView list, bool wildcard, u64 expires);

    Vector<Entry, Pool::Network> m_entries;
};

}
