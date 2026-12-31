#pragma once

#include "net/url.h"

namespace mh::net {

class AuthenticationCache {
public:
    StringView find(const Url& url) const;
    void store(const Url& url, StringView authorization);

private:
    struct Entry {
        Vector<char, Pool::Network> origin;
        Vector<char, Pool::Network> authorization;
    };

    static constexpr usize kMaximumEntries = 32;

    Vector<Entry, Pool::Network> m_entries;
};

bool requestsBasicAuthentication(StringView challenge);
void appendBasicAuthorization(const Url& url, Vector<char, Pool::Network>& output);

}
