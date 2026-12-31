#pragma once

#include "base/hash_map.h"
#include "net/event_loop.h"
#include "net/resource_loader.h"

namespace mh::media {

class MediaRelay final : private net::IoHandler {
public:
    class Owner {
    public:
        virtual void prepareMediaRequest(net::LoadOptions& options) = 0;
        virtual bool acceptsMediaFrom(const net::Url& url) = 0;

    protected:
        ~Owner() = default;
    };

    MediaRelay(net::NetworkContext& network, Owner& owner);
    ~MediaRelay();

    MediaRelay(const MediaRelay&) = delete;
    MediaRelay& operator=(const MediaRelay&) = delete;

    bool start(const net::Url& source);
    StringView address() const { return StringView::fromCString(m_address); }

private:
    class Connection;
    struct Resource {
        net::Url url;
        u32 nextWithHash;
    };

    static constexpr usize kMaximumConnections = 16;
    static constexpr usize kMaximumResources = 65536;
    static constexpr u32 kNoResource = ~0u;

    void onIoReady(bool readable, bool writable, bool failed) override;
    static void sweep(void* self);
    void connectionClosed();
    const net::Url* resource(StringView path) const;
    bool registerResource(const net::Url& url, char (&address)[128]);

    net::NetworkContext& m_network;
    Owner& m_owner;
    Vector<Connection*, Pool::Image> m_connections;
    Vector<Resource, Pool::Image> m_resources;
    HashMap<u32, u32, DefaultHash<u32>, Pool::Image> m_resourceByHash;
    net::TimerId m_sweepTimer;
    int m_listener { -1 };
    u16 m_port { 0 };
    char m_prefix[40] {};
    char m_address[128] {};
};

}
