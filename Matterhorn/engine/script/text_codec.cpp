#include "script/text_codec.h"

#include "base/memory.h"
#include "base/utf8.h"

#include <string.h>

namespace mh::script {

js::Value encodeUtf8Buffer(js::Context* context, js::Value text)
{
    size_t length = 0;
    const char* data = js::toCStringLen(context, &length, text);
    if (!data)
        return js::kException;
    js::Value result = js::newArrayBufferCopy(context, reinterpret_cast<const u8*>(data), length);
    js::freeCString(context, data);
    if (js::isException(result))
        return result;
    size_t size = 0;
    u8* bytes = js::arrayBufferBytes(context, &size, result);
    for (usize index = 0; index + 2 < size; ++index) {
        if (bytes[index] == 0xed && bytes[index + 1] >= 0xa0 && bytes[index + 1] <= 0xbf) {
            bytes[index] = 0xef;
            bytes[index + 1] = 0xbf;
            bytes[index + 2] = 0xbd;
            index += 2;
        }
    }
    return result;
}

js::Value decodeUtf8String(js::Context* context, const u8* data, usize size, bool fatal)
{
    if (isValidUtf8(data, size))
        return js::newStringLen(context, reinterpret_cast<const char*>(data), size);
    if (fatal)
        return js::throwTypeError(context, "invalid UTF-8 data");
    if (size > ~static_cast<usize>(0) / 3)
        return js::throwRangeError(context, "text buffer is too large");
    u8* sanitized = static_cast<u8*>(js::allocate(size * 3));
    if (!sanitized)
        return js::kException;
    struct Sink {
        u8* data;
        usize size { 0 };
        void appendAscii(const char* bytes, usize length)
        {
            memcpy(data + size, bytes, length);
            size += length;
        }
        void appendCodePoint(u32 point)
        {
            size += encodeUtf8(point, data + size);
        }
    } sink { sanitized };
    Utf8Decoder decoder;
    decoder.decode(data, size, sink);
    decoder.finish(sink);
    js::Value result = js::newStringLen(context, reinterpret_cast<const char*>(sanitized), sink.size);
    js::release(sanitized);
    return result;
}

js::ClassId TextDecoderState::registerClass(js::Runtime* runtime)
{
    js::ClassDefinition definition;
    definition.name = "TextDecoderState";
    definition.finalize = [](js::Runtime*, void* opaque) {
        auto* state = static_cast<TextDecoderState*>(opaque);
        destroyAt(state);
        memory::deallocate(Pool::Script, state, sizeof(TextDecoderState));
    };
    return js::newClass(runtime, definition);
}

js::Value TextDecoderState::create(js::Context* context, js::ClassId id, StringView label, bool fatal)
{
    const auto* encoding = dom::encodingForLabel(label);
    if (!encoding)
        return js::throwRangeError(context, "unknown text encoding");
    js::Value object = js::newObjectOfClass(context, js::kNull, id);
    if (js::isException(object))
        return object;
    auto* state = constructAt<TextDecoderState>(memory::allocate(Pool::Script, sizeof(TextDecoderState)));
    js::setOpaque(object, state);
    state->m_encoding = encoding;
    state->m_fatal = fatal;
    return state->restart() ? object : js::throwInternalError(context, "unable to start the text decoder");
}

TextDecoderState* TextDecoderState::from(js::Value object, js::ClassId id)
{
    return static_cast<TextDecoderState*>(js::opaque(object, id));
}

js::Value TextDecoderState::encodingName(js::Context* context, StringView label)
{
    const auto* encoding = dom::encodingForLabel(label);
    if (!encoding || encoding->encoding == LXB_ENCODING_REPLACEMENT)
        return js::kNull;
    Vector<char> name;
    for (const lxb_char_t* character = encoding->name; *character; ++character)
        name.push(asciiToLower(static_cast<char>(*character)));
    return js::newStringLen(context, name.data(), name.size());
}

bool TextDecoderState::restart()
{
    return m_decoder.begin(*m_encoding, m_fatal ? dom::LegacyDecoder::Errors::Fail : dom::LegacyDecoder::Errors::Replace);
}

js::Value TextDecoderState::decode(js::Context* context, const u8* data, usize size, bool stream)
{
    Vector<u8, Pool::Dom> output;
    const bool decoded = m_decoder.decode(data, size, output) && (stream || m_decoder.finish(output));
    if ((!decoded || !stream) && !restart())
        return js::throwInternalError(context, "unable to restart the text decoder");
    if (!decoded)
        return js::throwTypeError(context, "invalid encoded data");
    return js::newStringLen(context, reinterpret_cast<const char*>(output.data()), output.size());
}

}
