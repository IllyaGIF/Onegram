#include "net/content_decoder.h"

#include "base/memory.h"

#include <brotli/decode.h>
#include <string.h>
#include <zlib.h>

namespace mh::net {

namespace {

constexpr usize kOutputSize = 8 * 1024;
constexpr usize kMaximumPendingInput = 256 * 1024;

voidpf zlibAllocate(voidpf, uInt items, uInt size)
{
    if (size && items > ~static_cast<usize>(0) / size)
        return nullptr;
    return memory::tryAllocateSized(Pool::Network, static_cast<usize>(items) * size);
}

void zlibFree(voidpf, voidpf pointer)
{
    memory::deallocateSized(Pool::Network, pointer);
}

void* brotliAllocate(void*, size_t size)
{
    return memory::tryAllocateSized(Pool::Network, size);
}

void brotliFree(void*, void* pointer)
{
    memory::deallocateSized(Pool::Network, pointer);
}

bool isAllocationFailure(BrotliDecoderErrorCode code)
{
    return code <= BROTLI_DECODER_ERROR_ALLOC_CONTEXT_MODES && code >= BROTLI_DECODER_ERROR_ALLOC_BLOCK_TYPE_TREES;
}

}

struct ContentDecoder::Stream {
    z_stream z;
    bool initialized;
};

ContentEncoding parseContentEncoding(StringView value)
{
    ContentEncoding result = ContentEncoding::Identity;
    usize start = 0;
    while (start <= value.length()) {
        usize comma = value.find(',', start);
        usize end = comma == StringView::kNotFound ? value.length() : comma;
        StringView token = value.substring(start, end - start).trimmedAsciiWhitespace();
        ContentEncoding current = ContentEncoding::Unsupported;
        if (token.isEmpty() || token.equalsIgnoringAsciiCase("identity"))
            current = ContentEncoding::Identity;
        else if (token.equalsIgnoringAsciiCase("gzip") || token.equalsIgnoringAsciiCase("x-gzip"))
            current = ContentEncoding::Gzip;
        else if (token.equalsIgnoringAsciiCase("deflate"))
            current = ContentEncoding::Deflate;
        else if (token.equalsIgnoringAsciiCase("br"))
            current = ContentEncoding::Brotli;
        if (current == ContentEncoding::Unsupported)
            return ContentEncoding::Unsupported;
        if (current != ContentEncoding::Identity) {
            if (result != ContentEncoding::Identity)
                return ContentEncoding::Unsupported;
            result = current;
        }
        if (comma == StringView::kNotFound)
            break;
        start = comma + 1;
    }
    return result;
}

ContentDecoder::~ContentDecoder()
{
    MH_CHECK(!m_busy);
    releaseNow();
}

void ContentDecoder::release()
{
    if (m_busy) {
        m_releaseRequested = true;
        return;
    }
    releaseNow();
}

void ContentDecoder::releaseNow()
{
    if (m_stream) {
        if (m_stream->initialized)
            inflateEnd(&m_stream->z);
        memory::deallocate(Pool::Network, m_stream, sizeof(Stream));
        m_stream = nullptr;
    }
    if (m_brotli) {
        BrotliDecoderDestroyInstance(m_brotli);
        m_brotli = nullptr;
    }
    if (m_output) {
        memory::deallocate(Pool::Network, m_output, kOutputSize);
        m_output = nullptr;
    }
    if (m_pending) {
        memory::deallocate(Pool::Network, m_pending, kMaximumPendingInput);
        m_pending = nullptr;
    }
    m_pendingLength = 0;
    m_paused = false;
    m_encoding = ContentEncoding::Identity;
    m_headerLength = 0;
    m_formatKnown = false;
    m_ended = false;
    m_receivedInput = false;
    m_releaseRequested = false;
}

DecodeStatus ContentDecoder::initializeInflate(int windowBits)
{
    memset(&m_stream->z, 0, sizeof(m_stream->z));
    m_stream->z.zalloc = &zlibAllocate;
    m_stream->z.zfree = &zlibFree;
    int status = inflateInit2(&m_stream->z, windowBits);
    if (status != Z_OK)
        return status == Z_MEM_ERROR ? DecodeStatus::OutOfMemory : DecodeStatus::Corrupt;
    m_stream->initialized = true;
    m_formatKnown = true;
    return DecodeStatus::Ok;
}

DecodeStatus ContentDecoder::begin(ContentEncoding encoding)
{
    MH_CHECK(!m_busy);
    releaseNow();
    if (encoding == ContentEncoding::Unsupported)
        return DecodeStatus::Corrupt;
    if (encoding == ContentEncoding::Identity)
        return DecodeStatus::Ok;
    m_encoding = encoding;
    if (encoding == ContentEncoding::Brotli) {
        m_brotli = BrotliDecoderCreateInstance(&brotliAllocate, &brotliFree, nullptr);
        m_output = static_cast<u8*>(memory::tryAllocate(Pool::Network, kOutputSize));
        if (!m_brotli || !m_output) {
            releaseNow();
            return DecodeStatus::OutOfMemory;
        }
        return DecodeStatus::Ok;
    }
    m_stream = static_cast<Stream*>(memory::tryAllocate(Pool::Network, sizeof(Stream)));
    if (m_stream)
        m_stream->initialized = false;
    m_output = static_cast<u8*>(memory::tryAllocate(Pool::Network, kOutputSize));
    if (!m_stream || !m_output) {
        releaseNow();
        return DecodeStatus::OutOfMemory;
    }
    if (encoding == ContentEncoding::Gzip) {
        DecodeStatus status = initializeInflate(15 + 32);
        if (status != DecodeStatus::Ok)
            releaseNow();
        return status;
    }
    return DecodeStatus::Ok;
}

DecodeStatus ContentDecoder::inflateInput(const u8* data, usize length, DecodedSink& sink)
{
    z_stream& z = m_stream->z;
    z.next_in = const_cast<Bytef*>(data);
    z.avail_in = static_cast<uInt>(length);
    while (!m_releaseRequested) {
        if (m_ended) {
            if (m_encoding != ContentEncoding::Gzip || z.avail_in < 2 || z.next_in[0] != 0x1f || z.next_in[1] != 0x8b)
                return DecodeStatus::Ok;
            if (inflateReset(&z) != Z_OK)
                return DecodeStatus::Corrupt;
            m_ended = false;
        }
        z.next_out = m_output;
        z.avail_out = static_cast<uInt>(kOutputSize);
        int status = inflate(&z, Z_NO_FLUSH);
        usize produced = kOutputSize - z.avail_out;
        if (produced)
            sink.onDecodedData(m_output, produced);
        if (status == Z_STREAM_END)
            m_ended = true;
        if (status == Z_MEM_ERROR)
            return DecodeStatus::OutOfMemory;
        if (status != Z_STREAM_END && status != Z_BUF_ERROR && status != Z_OK)
            return DecodeStatus::Corrupt;
        if (m_releaseRequested)
            return DecodeStatus::Ok;
        if (sink.shouldPauseDecoded())
            return pauseInput(z.next_in, z.avail_in);
        if (status == Z_STREAM_END)
            continue;
        if (status == Z_BUF_ERROR) {
            if (produced == kOutputSize)
                continue;
            return z.avail_in == 0 ? DecodeStatus::Ok : DecodeStatus::Corrupt;
        }
        if (z.avail_in == 0 && produced < kOutputSize)
            return DecodeStatus::Ok;
    }
    return DecodeStatus::Ok;
}

DecodeStatus ContentDecoder::brotliInput(const u8* data, usize length, DecodedSink& sink)
{
    const u8* next = data;
    size_t available = length;
    while (!m_releaseRequested && !m_ended) {
        size_t availableOut = kOutputSize;
        u8* output = m_output;
        BrotliDecoderResult result = BrotliDecoderDecompressStream(m_brotli, &available, &next, &availableOut, &output, nullptr);
        usize produced = kOutputSize - availableOut;
        if (produced)
            sink.onDecodedData(m_output, produced);
        if (result == BROTLI_DECODER_RESULT_ERROR)
            return isAllocationFailure(BrotliDecoderGetErrorCode(m_brotli)) ? DecodeStatus::OutOfMemory : DecodeStatus::Corrupt;
        if (result == BROTLI_DECODER_RESULT_SUCCESS)
            m_ended = true;
        if (m_releaseRequested)
            return DecodeStatus::Ok;
        if (sink.shouldPauseDecoded())
            return pauseInput(next, available);
        if (result != BROTLI_DECODER_RESULT_NEEDS_MORE_OUTPUT)
            return DecodeStatus::Ok;
    }
    return DecodeStatus::Ok;
}

DecodeStatus ContentDecoder::pauseInput(const u8* data, usize length)
{
    if (length > kMaximumPendingInput - m_pendingLength)
        return DecodeStatus::OutOfMemory;
    if (length && !m_pending) {
        m_pending = static_cast<u8*>(memory::tryAllocate(Pool::Network, kMaximumPendingInput));
        if (!m_pending)
            return DecodeStatus::OutOfMemory;
    }
    if (length)
        memcpy(m_pending + m_pendingLength, data, length);
    m_pendingLength += length;
    m_paused = true;
    return DecodeStatus::Ok;
}

DecodeStatus ContentDecoder::resume(DecodedSink& sink)
{
    MH_CHECK(!m_busy);
    if (!m_paused)
        return DecodeStatus::Ok;
    u8* pending = m_pending;
    usize length = m_pendingLength;
    m_pending = nullptr;
    m_pendingLength = 0;
    m_paused = false;
    DecodeStatus status;
    if (length) {
        status = decode(pending, length, sink);
    } else if (m_brotli || m_formatKnown) {
        m_busy = true;
        status = settle(m_brotli ? brotliInput(nullptr, 0, sink) : inflateInput(nullptr, 0, sink));
    } else {
        status = DecodeStatus::Ok;
    }
    if (pending)
        memory::deallocate(Pool::Network, pending, kMaximumPendingInput);
    return status;
}

DecodeStatus ContentDecoder::settle(DecodeStatus status)
{
    m_busy = false;
    if (m_releaseRequested) {
        releaseNow();
        return DecodeStatus::Ok;
    }
    return status;
}

DecodeStatus ContentDecoder::decode(const u8* data, usize length, DecodedSink& sink)
{
    MH_CHECK(!m_busy);
    if (m_encoding == ContentEncoding::Identity) {
        if (length)
            sink.onDecodedData(data, length);
        return DecodeStatus::Ok;
    }
    if (!length)
        return DecodeStatus::Ok;
    if (m_paused || sink.shouldPauseDecoded())
        return pauseInput(data, length);
    m_receivedInput = true;
    m_busy = true;
    if (m_brotli)
        return settle(brotliInput(data, length, sink));
    if (!m_formatKnown) {
        while (length && m_headerLength < 2) {
            m_header[m_headerLength++] = *data++;
            --length;
        }
        if (m_headerLength < 2)
            return settle(DecodeStatus::Ok);
        bool zlibWrapped = (m_header[0] & 0x0f) == 8 && ((m_header[0] << 8) | m_header[1]) % 31 == 0;
        DecodeStatus status = initializeInflate(zlibWrapped ? 15 : -15);
        if (status == DecodeStatus::Ok)
            status = inflateInput(m_header, 2, sink);
        if (status != DecodeStatus::Ok || !length)
            return settle(status);
        if (m_paused)
            return settle(pauseInput(data, length));
    }
    return settle(inflateInput(data, length, sink));
}

DecodeStatus ContentDecoder::finish(DecodedSink& sink)
{
    MH_CHECK(!m_busy);
    DecodeStatus status = DecodeStatus::Ok;
    if (m_brotli) {
        if (m_receivedInput && !m_ended)
            status = DecodeStatus::Corrupt;
    } else if (m_stream && !m_formatKnown && m_headerLength) {
        m_busy = true;
        status = initializeInflate(-15);
        if (status == DecodeStatus::Ok)
            status = inflateInput(m_header, m_headerLength, sink);
        m_busy = false;
    }
    if (m_stream && m_receivedInput && !m_ended && status == DecodeStatus::Ok)
        status = DecodeStatus::Corrupt;
    releaseNow();
    return status;
}

}
