#include "script/compression.h"

#include "base/memory.h"

namespace mh::script {

namespace {

constexpr usize kOutputSize = 64 * 1024;
constexpr usize kMaximumInput = 1u << 30;
constexpr int kWindowBits = 15;
constexpr int kGzipWrapper = 16;
constexpr int kMemoryLevel = 8;

voidpf allocate(voidpf, uInt items, uInt size)
{
    if (size && items > ~static_cast<usize>(0) / size)
        return nullptr;
    return memory::tryAllocateSized(Pool::Script, static_cast<usize>(items) * size);
}

void release(voidpf, voidpf pointer)
{
    memory::deallocateSized(Pool::Script, pointer);
}

}

js::ClassId CompressionState::registerClass(js::Runtime* runtime)
{
    js::ClassDefinition definition;
    definition.name = "CompressionState";
    definition.finalize = [](js::Runtime*, void* opaque) {
        auto* state = static_cast<CompressionState*>(opaque);
        destroyAt(state);
        memory::deallocate(Pool::Script, state, sizeof(CompressionState));
    };
    return js::newClass(runtime, definition);
}

js::Value CompressionState::create(js::Context* context, js::ClassId id, StringView format, bool decompresses)
{
    int bits;
    if (format == StringView("gzip"))
        bits = kWindowBits + kGzipWrapper;
    else if (format == StringView("deflate"))
        bits = kWindowBits;
    else if (format == StringView("deflate-raw"))
        bits = -kWindowBits;
    else
        return js::throwTypeError(context, "Unsupported compression format");
    js::Value object = js::newObjectOfClass(context, js::kNull, id);
    if (js::isException(object))
        return object;
    auto* state = constructAt<CompressionState>(memory::allocate(Pool::Script, sizeof(CompressionState)));
    js::setOpaque(object, state);
    state->m_decompresses = decompresses;
    state->m_stream.zalloc = &allocate;
    state->m_stream.zfree = &release;
    const int status = decompresses ? inflateInit2(&state->m_stream, bits)
                                    : deflateInit2(&state->m_stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, bits, kMemoryLevel, Z_DEFAULT_STRATEGY);
    if (status != Z_OK)
        return js::throwRangeError(context, "Not enough memory for compression");
    state->m_open = true;
    return object;
}

CompressionState* CompressionState::from(js::Value object, js::ClassId id)
{
    return static_cast<CompressionState*>(js::opaque(object, id));
}

CompressionState::~CompressionState()
{
    end();
}

void CompressionState::end()
{
    if (!m_open)
        return;
    m_open = false;
    if (m_decompresses)
        inflateEnd(&m_stream);
    else
        deflateEnd(&m_stream);
}

js::Value CompressionState::process(js::Context* context, const u8* data, usize size, bool finish)
{
    if (m_failed || (!m_open && size))
        return js::throwTypeError(context, "Unexpected data after the end of the compressed stream");
    usize consumed = 0;
    usize produced = 0;
    bool more = false;
    u8* output = nullptr;
    if (m_open) {
        output = static_cast<u8*>(memory::tryAllocate(Pool::Script, kOutputSize));
        if (!output)
            return js::throwRangeError(context, "Not enough memory for compression");
        const usize offered = size < kMaximumInput ? size : kMaximumInput;
        m_stream.next_in = const_cast<Bytef*>(data);
        m_stream.avail_in = static_cast<uInt>(offered);
        m_stream.next_out = output;
        m_stream.avail_out = static_cast<uInt>(kOutputSize);
        const int status = m_decompresses ? inflate(&m_stream, Z_NO_FLUSH) : deflate(&m_stream, finish ? Z_FINISH : Z_NO_FLUSH);
        consumed = offered - m_stream.avail_in;
        produced = kOutputSize - m_stream.avail_out;
        m_stream.next_in = nullptr;
        m_stream.next_out = nullptr;
        const bool ended = status == Z_STREAM_END;
        m_failed = !ended && status != Z_OK && status != Z_BUF_ERROR;
        if (!m_failed && m_decompresses && finish && !ended && !produced)
            m_failed = true;
        if (m_failed || ended)
            end();
        if (m_failed) {
            memory::deallocate(Pool::Script, output, kOutputSize);
            return js::throwTypeError(context, m_decompresses ? "The compressed data is not valid" : "The data could not be compressed");
        }
        more = consumed < size || (!ended && (produced == kOutputSize || finish));
    }
    const js::Value values[] {
        produced ? js::newArrayBufferCopy(context, output, produced) : js::kNull,
        js::newInt64(context, static_cast<i64>(consumed)),
        js::newBool(context, more),
    };
    if (output)
        memory::deallocate(Pool::Script, output, kOutputSize);
    return js::isException(values[0]) ? js::kException : js::newArrayFrom(context, 3, values);
}

}
