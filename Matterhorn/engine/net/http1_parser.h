#pragma once

#include "base/string_view.h"
#include "base/vector.h"

namespace mh::net {

class HttpResponseSink {
public:
    virtual void onResponseStart(u16 status, StringView reason) = 0;
    virtual void onResponseHeader(StringView name, StringView value) = 0;
    virtual void onResponseHeadersComplete() = 0;
    virtual void onResponseData(const u8* data, usize length) = 0;

protected:
    ~HttpResponseSink() = default;
};

class Http1ResponseParser {
public:
    enum class Result : u8 {
        NeedMore,
        Complete,
        Failed,
    };

    explicit Http1ResponseParser(HttpResponseSink& sink);

    void reset(bool requestWasHead);
    Result feed(const u8* data, usize length, usize& consumed);
    Result finishAtEof(bool acceptsUnfinishedHeaders);
    void abort() { m_aborted = true; }

    bool hasStatus() const { return m_status != 0; }
    bool isKeepAlive() const { return m_keepAlive; }
    bool readsUntilClose() const { return m_state == State::BodyUntilClose; }
    u16 status() const { return m_status; }

private:
    enum class State : u8 {
        StatusLine,
        HeaderLine,
        Body,
        BodyUntilClose,
        ChunkSize,
        ChunkData,
        ChunkDataEnd,
        Trailer,
        Complete,
        Failed,
    };

    static constexpr usize kMaximumLine = 64 * 1024;
    static constexpr usize kMaximumHeaderBytes = 256 * 1024;

    bool takeLine(const u8* data, usize length, usize& offset, StringView& line);
    bool handleStatusLine(StringView line);
    bool handleHeaderLine(StringView line);
    bool beginBody();
    bool handleChunkSize(StringView line);
    Result fail();

    HttpResponseSink& m_sink;
    Vector<char, Pool::Network> m_line;
    State m_state { State::StatusLine };
    u64 m_remaining { 0 };
    u64 m_contentLength { 0 };
    usize m_headerBytes { 0 };
    u16 m_status { 0 };
    u8 m_minorVersion { 1 };
    bool m_hasContentLength { false };
    bool m_conflictingLength { false };
    Vector<char, Pool::Network> m_lengthText;
    bool m_chunked { false };
    bool m_hasTransferEncoding { false };
    bool m_connectionClose { false };
    bool m_connectionKeepAlive { false };
    bool m_keepAlive { false };
    bool m_requestWasHead { false };
    bool m_aborted { false };
};

}
