#include "net/http2_session.h"

#include "base/memory.h"
#include "base/utility.h"
#include "net/connection_pool.h"

#define NGHTTP2_NO_SSIZE_T
#include <nghttp2/nghttp2.h>
#include <string.h>
#include <stdio.h>

namespace mh::net {

struct Http2Session::Stream {
    i32 id;
    Http2StreamClient* client;
    const u8* body;
    usize bodyRemaining;
    u16 status;
    bool finalHeaders;
    bool paused;
    usize withheld;
};

namespace {

void* http2Malloc(size_t size, void*)
{
    return memory::tryAllocateSized(Pool::Network, size);
}

void http2Free(void* pointer, void*)
{
    memory::deallocateSized(Pool::Network, pointer);
}

void* http2Calloc(size_t count, size_t size, void*)
{
    return memory::tryAllocateSizedZeroed(Pool::Network, count, size);
}

void* http2Realloc(void* pointer, size_t size, void*)
{
    return memory::tryReallocateSized(Pool::Network, pointer, size);
}

nghttp2_mem g_http2Memory = { nullptr, &http2Malloc, &http2Free, &http2Calloc, &http2Realloc };

bool parseStatus(const u8* value, usize length, u16& status)
{
    if (length != 3)
        return false;
    u16 result = 0;
    for (usize index = 0; index < 3; ++index) {
        if (value[index] < '0' || value[index] > '9')
            return false;
        result = static_cast<u16>(result * 10 + (value[index] - '0'));
    }
    status = result;
    return result >= 100;
}

}

struct Http2Callbacks {
    static int invalidFrame(nghttp2_session*, const nghttp2_frame* frame, int error, void*)
    {
        fprintf(stderr, "[net] HTTP/2 invalid frame type=%u stream=%d error=%d\n", static_cast<unsigned>(frame->hd.type), frame->hd.stream_id, error);
        return 0;
    }
    static Http2Session::Stream* stream(nghttp2_session* session, i32 id)
    {
        return static_cast<Http2Session::Stream*>(nghttp2_session_get_stream_user_data(session, id));
    }

    static nghttp2_ssize send(nghttp2_session*, const uint8_t* data, size_t length, int, void* context)
    {
        Http2Session* self = static_cast<Http2Session*>(context);
        bool wantRead = false;
        platform::IoResult result = self->m_connection.write(data, length, wantRead);
        if (result.status == platform::IoStatus::Done)
            return static_cast<nghttp2_ssize>(result.bytes);
        if (result.status == platform::IoStatus::WouldBlock) {
            self->m_writeBlocked = true;
            self->m_writeNeedsRead = wantRead;
            return NGHTTP2_ERR_WOULDBLOCK;
        }
        fprintf(stderr, "[net] HTTP/2 write transport status=%u error=%d bytes=%zu\n", static_cast<unsigned>(result.status), result.error, length);
        return NGHTTP2_ERR_CALLBACK_FAILURE;
    }

    static nghttp2_ssize readBody(nghttp2_session*, int32_t, uint8_t* buffer, size_t length, uint32_t* flags, nghttp2_data_source* source, void*)
    {
        Http2Session::Stream* entry = static_cast<Http2Session::Stream*>(source->ptr);
        if (!entry->client)
            return NGHTTP2_ERR_TEMPORAL_CALLBACK_FAILURE;
        usize count = entry->bodyRemaining < length ? entry->bodyRemaining : length;
        if (count)
            memcpy(buffer, entry->body, count);
        entry->body += count;
        entry->bodyRemaining -= count;
        if (count && entry->client)
            entry->client->onStreamBodySent(count);
        if (!entry->bodyRemaining)
            *flags |= NGHTTP2_DATA_FLAG_EOF;
        return static_cast<nghttp2_ssize>(count);
    }

    static int beginHeaders(nghttp2_session* session, const nghttp2_frame* frame, void*)
    {
        if (frame->hd.type != NGHTTP2_HEADERS)
            return 0;
        Http2Session::Stream* entry = stream(session, frame->hd.stream_id);
        if (entry && !entry->finalHeaders)
            entry->status = 0;
        return 0;
    }

    static int header(nghttp2_session* session, const nghttp2_frame* frame, const uint8_t* name, size_t nameLength, const uint8_t* value, size_t valueLength, uint8_t, void*)
    {
        if (frame->hd.type != NGHTTP2_HEADERS)
            return 0;
        Http2Session::Stream* entry = stream(session, frame->hd.stream_id);
        if (!entry || entry->finalHeaders)
            return 0;
        if (nameLength && name[0] == ':') {
            if (nameLength == 7 && memcmp(name, ":status", 7) == 0) {
                if (!parseStatus(value, valueLength, entry->status))
                    return NGHTTP2_ERR_TEMPORAL_CALLBACK_FAILURE;
                if (entry->status >= 200 && entry->client)
                    entry->client->onStreamResponseStart(entry->status);
            }
            return 0;
        }
        if (entry->status >= 200 && entry->client)
            entry->client->onStreamHeader(StringView(reinterpret_cast<const char*>(name), nameLength), StringView(reinterpret_cast<const char*>(value), valueLength));
        return 0;
    }

    static int frameReceived(nghttp2_session* session, const nghttp2_frame* frame, void* context)
    {
        Http2Session* self = static_cast<Http2Session*>(context);
        if (frame->hd.type == NGHTTP2_GOAWAY) {
            if (frame->goaway.error_code != NGHTTP2_NO_ERROR)
                fprintf(stderr, "[net] HTTP/2 GOAWAY error=%u last_stream=%d\n", frame->goaway.error_code, frame->goaway.last_stream_id);
            if (!self->m_draining) {
                self->m_draining = true;
                self->m_observer.onSessionStateChanged(self->m_connection);
            }
            return 0;
        }
        if (frame->hd.type != NGHTTP2_HEADERS)
            return 0;
        Http2Session::Stream* entry = stream(session, frame->hd.stream_id);
        if (!entry || entry->finalHeaders || entry->status < 200)
            return 0;
        entry->finalHeaders = true;
        if (entry->client)
            entry->client->onStreamHeadersComplete();
        return 0;
    }

    static int dataChunk(nghttp2_session* session, uint8_t, int32_t id, const uint8_t* data, size_t length, void*)
    {
        Http2Session::Stream* entry = stream(session, id);
        if (entry && entry->client && entry->finalHeaders && length)
            entry->client->onStreamData(data, length);
        if (nghttp2_session_consume_connection(session, length) != 0)
            return NGHTTP2_ERR_CALLBACK_FAILURE;
        if (entry && entry->client && entry->paused)
            entry->withheld += length;
        else if (entry && nghttp2_session_consume_stream(session, id, length) != 0)
            return NGHTTP2_ERR_CALLBACK_FAILURE;
        return 0;
    }

    static int streamClosed(nghttp2_session* session, int32_t id, uint32_t errorCode, void* context)
    {
        Http2Session* self = static_cast<Http2Session*>(context);
        Http2Session::Stream* entry = stream(session, id);
        if (!entry)
            return 0;
        nghttp2_session_set_stream_user_data(session, id, nullptr);
        Http2StreamClient* client = entry->client;
        if (errorCode != NGHTTP2_NO_ERROR && errorCode != NGHTTP2_CANCEL)
            fprintf(stderr, "[net] HTTP/2 stream=%d error=%u\n", id, errorCode);
        StreamEnd end = StreamEnd::ProtocolError;
        if (errorCode == NGHTTP2_NO_ERROR && entry->finalHeaders)
            end = StreamEnd::Complete;
        else if (errorCode == NGHTTP2_REFUSED_STREAM)
            end = StreamEnd::Refused;
        else if (errorCode == NGHTTP2_HTTP_1_1_REQUIRED)
            end = StreamEnd::Http11Required;
        self->removeStream(entry);
        if (client)
            client->onStreamClosed(end);
        return 0;
    }
};

Http2Session::Http2Session(EventLoop& loop, HttpConnection& connection, Http2SessionObserver& observer, u8* readBuffer, usize readBufferSize)
    : m_loop(loop)
    , m_connection(connection)
    , m_observer(observer)
    , m_readBuffer(readBuffer)
    , m_readBufferSize(readBufferSize)
{
}

Http2Session::~Http2Session()
{
    MH_CHECK(!m_processing);
    m_loop.cancel(m_flushTimer);
    m_loop.cancel(m_livenessTimer);
    if (m_watching)
        m_loop.unwatch(m_connection.socket().descriptor());
    while (!m_streams.isEmpty()) {
        Stream* entry = m_streams.takeLast();
        Http2StreamClient* client = entry->client;
        memory::deallocate(Pool::Network, entry, sizeof(Stream));
        if (client)
            client->onStreamClosed(StreamEnd::ConnectionLost);
    }
    if (m_session)
        nghttp2_session_del(m_session);
}

bool Http2Session::start()
{
    nghttp2_session_callbacks* callbacks;
    if (nghttp2_session_callbacks_new(&callbacks) != 0)
        return false;
    nghttp2_session_callbacks_set_send_callback2(callbacks, &Http2Callbacks::send);
    nghttp2_session_callbacks_set_on_begin_headers_callback(callbacks, &Http2Callbacks::beginHeaders);
    nghttp2_session_callbacks_set_on_header_callback(callbacks, &Http2Callbacks::header);
    nghttp2_session_callbacks_set_on_frame_recv_callback(callbacks, &Http2Callbacks::frameReceived);
    nghttp2_session_callbacks_set_on_data_chunk_recv_callback(callbacks, &Http2Callbacks::dataChunk);
    nghttp2_session_callbacks_set_on_stream_close_callback(callbacks, &Http2Callbacks::streamClosed);
    nghttp2_session_callbacks_set_on_invalid_frame_recv_callback(callbacks, &Http2Callbacks::invalidFrame);
    nghttp2_option* option;
    if (nghttp2_option_new(&option) != 0) {
        nghttp2_session_callbacks_del(callbacks);
        return false;
    }
    nghttp2_option_set_no_auto_window_update(option, 1);
    nghttp2_option_set_peer_max_concurrent_streams(option, kAssumedConcurrentStreams);
    nghttp2_option_set_max_send_header_block_length(option, kMaximumHeaderListSize);
    int status = nghttp2_session_client_new3(&m_session, callbacks, this, option, &g_http2Memory);
    nghttp2_option_del(option);
    nghttp2_session_callbacks_del(callbacks);
    if (status != 0) {
        m_session = nullptr;
        return false;
    }
    const nghttp2_settings_entry settings[] = {
        { NGHTTP2_SETTINGS_ENABLE_PUSH, 0 },
        { NGHTTP2_SETTINGS_INITIAL_WINDOW_SIZE, kStreamWindow },
        { NGHTTP2_SETTINGS_MAX_HEADER_LIST_SIZE, kMaximumHeaderListSize },
        { NGHTTP2_SETTINGS_NO_RFC7540_PRIORITIES, 1 },
    };
    if (nghttp2_submit_settings(m_session, NGHTTP2_FLAG_NONE, settings, sizeof(settings) / sizeof(settings[0])) != 0)
        return false;
    if (nghttp2_session_set_local_window_size(m_session, NGHTTP2_FLAG_NONE, 0, static_cast<i32>(kConnectionWindow)) != 0)
        return false;
    m_idleSince = m_loop.now();
    m_lastReceive = m_loop.now();
    m_processing = true;
    flush();
    m_processing = false;
    if (m_closed)
        return false;
    updateInterest();
    return true;
}

i32 Http2Session::submit(const Http2Header* headers, usize count, Http2StreamClient& client, const u8* body, usize bodyLength)
{
    if (!acceptsStreams())
        return -1;
    Vector<nghttp2_nv, Pool::Network> fields;
    nghttp2_nv* nv = fields.appendUninitialized(count);
    for (usize index = 0; index < count; ++index) {
        nv[index].name = reinterpret_cast<uint8_t*>(const_cast<char*>(headers[index].name.data()));
        nv[index].namelen = headers[index].name.length();
        nv[index].value = reinterpret_cast<uint8_t*>(const_cast<char*>(headers[index].value.data()));
        nv[index].valuelen = headers[index].value.length();
        nv[index].flags = NGHTTP2_NV_FLAG_NONE;
    }
    Stream* entry = static_cast<Stream*>(memory::tryAllocate(Pool::Network, sizeof(Stream)));
    if (!entry)
        return -1;
    *entry = Stream { 0, &client, body, body ? bodyLength : 0, 0, false, false, 0 };
    m_streams.push(entry);
    nghttp2_data_provider2 provider;
    provider.source.ptr = entry;
    provider.read_callback = &Http2Callbacks::readBody;
    i32 id = nghttp2_submit_request2(m_session, nullptr, nv, count, body ? &provider : nullptr, entry);
    if (id < 0) {
        m_streams.takeLast();
        memory::deallocate(Pool::Network, entry, sizeof(Stream));
        return -1;
    }
    entry->id = id;
    if (m_loop.now() - m_lastReceive >= kLivenessIdleThreshold && !m_livenessTimer.isValid()) {
        if (nghttp2_submit_ping(m_session, NGHTTP2_FLAG_NONE, nullptr) == 0)
            m_livenessTimer = m_loop.schedule(kLivenessTimeout, &livenessTimerFired, this);
    }
    scheduleFlush();
    return id;
}

void Http2Session::setReadPaused(i32 streamId, bool paused)
{
    for (Stream* entry : m_streams) {
        if (entry->id != streamId)
            continue;
        entry->paused = paused;
        if (!paused && entry->withheld) {
            nghttp2_session_consume_stream(m_session, streamId, entry->withheld);
            entry->withheld = 0;
            scheduleFlush();
        }
        return;
    }
}

void Http2Session::cancel(i32 streamId)
{
    for (Stream* entry : m_streams) {
        if (entry->id != streamId)
            continue;
        entry->client = nullptr;
        if (m_session && !m_closed) {
            nghttp2_submit_rst_stream(m_session, NGHTTP2_FLAG_NONE, streamId, NGHTTP2_CANCEL);
            scheduleFlush();
        }
        return;
    }
}

void Http2Session::shutdown()
{
    if (m_closed)
        return;
    if (!m_draining) {
        m_draining = true;
        nghttp2_session_terminate_session(m_session, NGHTTP2_NO_ERROR);
        if (!m_processing) {
            m_processing = true;
            flush();
            m_processing = false;
        }
    }
    connectionLost();
}

void Http2Session::removeStream(Stream* stream)
{
    for (usize index = 0; index < m_streams.size(); ++index) {
        if (m_streams[index] == stream) {
            m_streams.removeUnordered(index);
            break;
        }
    }
    memory::deallocate(Pool::Network, stream, sizeof(Stream));
    if (m_streams.isEmpty()) {
        m_idleSince = m_loop.now();
        m_observer.onSessionStateChanged(m_connection);
    }
}

void Http2Session::noteActivity()
{
    m_lastReceive = m_loop.now();
    if (m_livenessTimer.isValid()) {
        m_loop.cancel(m_livenessTimer);
        m_livenessTimer = TimerId();
    }
}

void Http2Session::onIoReady(bool readable, bool writable, bool failed)
{
    if (m_closed)
        return;
    m_processing = true;
    if (writable && m_readNeedsWrite)
        readable = true;
    if (readable && m_writeNeedsRead)
        m_writeBlocked = false;
    if (writable)
        m_writeBlocked = false;
    if (readable || failed)
        receive();
    if (!m_closed)
        flush();
    m_processing = false;
    finishIfDone();
    if (!m_closed)
        updateInterest();
}

void Http2Session::receive()
{
    m_readNeedsWrite = false;
    while (!m_closed) {
        bool wantWrite = false;
        platform::IoResult result = m_connection.read(m_readBuffer, m_readBufferSize, wantWrite);
        if (result.status == platform::IoStatus::Done) {
            noteActivity();
            nghttp2_ssize consumed = nghttp2_session_mem_recv2(m_session, m_readBuffer, result.bytes);
            if (consumed < 0) {
                fprintf(stderr, "[net] HTTP/2 receive error=%lld\n", static_cast<long long>(consumed));
                flush();
                connectionLost();
                return;
            }
            continue;
        }
        if (result.status == platform::IoStatus::WouldBlock) {
            m_readNeedsWrite = wantWrite;
            return;
        }
        if (result.status == platform::IoStatus::Failed)
            fprintf(stderr, "[net] HTTP/2 transport error=%d\n", result.error);
        connectionLost();
        return;
    }
}

void Http2Session::flush()
{
    if (m_closed || m_writeBlocked)
        return;
    int error = nghttp2_session_send(m_session);
    if (error != 0) {
        fprintf(stderr, "[net] HTTP/2 send error=%d\n", error);
        connectionLost();
    }
}

void Http2Session::finishIfDone()
{
    if (m_closed || !m_session)
        return;
    if (!nghttp2_session_want_read(m_session) && !nghttp2_session_want_write(m_session))
        connectionLost();
}

void Http2Session::updateInterest()
{
    if (m_closed)
        return;
    bool write = (m_writeBlocked && !m_writeNeedsRead) || m_readNeedsWrite;
    Interest interest = write ? Interest::ReadWrite : Interest::Read;
    if (m_watching && interest == m_interest)
        return;
    m_interest = interest;
    m_watching = true;
    m_loop.watch(m_connection.socket().descriptor(), interest, this);
}

void Http2Session::scheduleFlush()
{
    if (m_processing || m_flushTimer.isValid() || m_closed)
        return;
    m_flushTimer = m_loop.schedule(0, &flushTimerFired, this);
}

void Http2Session::flushTimerFired(void* opaque)
{
    Http2Session* self = static_cast<Http2Session*>(opaque);
    self->m_flushTimer = TimerId();
    if (self->m_closed)
        return;
    self->m_processing = true;
    self->flush();
    self->m_processing = false;
    self->finishIfDone();
    if (!self->m_closed)
        self->updateInterest();
}

void Http2Session::livenessTimerFired(void* opaque)
{
    Http2Session* self = static_cast<Http2Session*>(opaque);
    self->m_livenessTimer = TimerId();
    if (self->m_closed || self->m_loop.now() - self->m_lastReceive < kLivenessTimeout)
        return;
    self->connectionLost();
}

void Http2Session::connectionLost()
{
    if (m_closed)
        return;
    m_closed = true;
    m_draining = true;
    m_loop.cancel(m_flushTimer);
    m_flushTimer = TimerId();
    m_loop.cancel(m_livenessTimer);
    m_livenessTimer = TimerId();
    if (m_watching) {
        m_loop.unwatch(m_connection.socket().descriptor());
        m_watching = false;
    }
    while (!m_streams.isEmpty()) {
        Stream* entry = m_streams.takeLast();
        nghttp2_session_set_stream_user_data(m_session, entry->id, nullptr);
        Http2StreamClient* client = entry->client;
        memory::deallocate(Pool::Network, entry, sizeof(Stream));
        if (client)
            client->onStreamClosed(StreamEnd::ConnectionLost);
    }
    m_idleSince = m_loop.now();
    m_observer.onSessionStateChanged(m_connection);
}

}
