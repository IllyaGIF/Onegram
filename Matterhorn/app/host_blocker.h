#pragma once

#include "base/vector.h"
#include "net/http_transaction.h"
#include "platform/thread.h"

namespace mh::app {

class HostBlocker final : public net::RequestFilter {
public:
    HostBlocker() = default;
    ~HostBlocker();

    HostBlocker(const HostBlocker&) = delete;
    HostBlocker& operator=(const HostBlocker&) = delete;

    bool open(const char* path);
    void setEnabled(bool enabled);
    void setAllowedSites(const Vector<Vector<char>>& hosts);
    bool allowsRequest(const net::Url& url, const net::Url& site, net::RequestDestination destination) override;

    static StringView siteOf(StringView host);

private:
    bool contains(u64 hash) const;
    bool blocksHost(StringView host) const;

    platform::Mutex m_mutex;
    const u64* m_hashes { nullptr };
    usize m_count { 0 };
    Vector<u64> m_allowedSites;
    bool m_enabled { true };
};

}
