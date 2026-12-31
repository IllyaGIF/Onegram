#pragma once

#include "base/string_view.h"
#include "base/vector.h"
#include "net/event_loop.h"

struct nghttp2_session;

namespace mh::net {

class HttpConnection;

enum class StreamEnd : u8 {
    Complete,
    Refused,
    Http11Required,
    ProtocolError,
    ConnectionLost,
};

class Http2StreamClient {
public:
    virtual void onStreamResponseStart(u16 status) = 0;
    virtual void onStreamHeader(StringView name, StringView value) = 0;
    virtual void onStreamHeadersComplete() = 0;
    virtual void onStreamData(const u8* data, usize length) = 0;
    virtual void onStreamBodySent(usize length) = 0;
    virtual void onStreamClosed(StreamEnd end) = 0;

protected:
    ~Http2StreamClient() = default;
};

class Http2SessionObserver {
public:
    virtual void onSessionStateChanged(HttpConnection& connection) = 0;

protected:
    ~Http2SessionObserver() = default;
};

struct Http2Header {
    StringView name;
    StringView value;
};

class Http2Session final : private IoHandler {
public:
    Http2Session(EventLoop& loop, HttpConnection& connection, Http2SessionObserver& observer, u8* readBuffer, usize readBufferSize);
    ~Http2Session();

    Http2Session(const Http2Session&) = delete;
    Http2Session& operator=(const Http2Session&) = delete;

    bool start();
    i32 submit(const Http2Header* headers, usize count, Http2StreamClient& client, const u8* body = nullptr, usize bodyLength = 0);
    void cancel(i32 streamId);
    void setReadPaused(i32 streamId, bool paused);
    void shutdown();

    bool acceptsStreams() const { return !m_draining && !m_closed; }
    bool isClosed() const { return m_closed; }
    bool isBusy() const { return m_processing; }
    usize streamCount() const { return m_streams.size(); }
    u64 idleSince() const { return m_idleSince; }

    static constexpr u32 kStreamWindow = 64 * 1024;
    static constexpr u32 kConnectionWindow = 4 * 1024 * 1024;
    static constexpr u32 kMaximumHeaderListSize = 256 * 1024;
    static constexpr u32 kAssumedConcurrentStreams = 100;
    static constexpr u32 kLivenessIdleThreshold = 10000;
    static constexpr u32 kLivenessTimeout = 5000;

private:
    struct Stream;
    friend struct Http2Callbacks;

    void onIoReady(bool readable, bool writable, bool failed) override;
    static void flushTimerFired(void* self);
    static void livenessTimerFired(void* self);

    void receive();
    void flush();
    void updateInterest();
    void scheduleFlush();
    void connectionLost();
    void finishIfDone();
    void removeStream(Stream* stream);
    void noteActivity();

    EventLoop& m_loop;
    HttpConnection& m_connection;
    Http2SessionObserver& m_observer;
    nghttp2_session* m_session { nullptr };
    u8* m_readBuffer;
    usize m_readBufferSize;
    Vector<Stream*, Pool::Network> m_streams;
    TimerId m_flushTimer;
    TimerId m_livenessTimer;
    u64 m_idleSince { 0 };
    u64 m_lastReceive { 0 };
    Interest m_interest { Interest::None };
    bool m_watching { false };
    bool m_writeBlocked { false };
    bool m_writeNeedsRead { false };
    bool m_readNeedsWrite { false };
    bool m_processing { false };
    bool m_draining { false };
    bool m_closed { false };
};

}
