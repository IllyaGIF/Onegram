#include "script/text_codec.h"

#include "base/utf8.h"

#include <string.h>

namespace mh::script {

JSValue encodeUtf8Buffer(JSContext* context, JSValueConst text)
{
    size_t length = 0;
    const char* data = JS_ToCStringLen(context, &length, text);
    if (!data)
        return JS_EXCEPTION;
    JSValue result = JS_NewArrayBufferCopy(context, reinterpret_cast<const u8*>(data), length);
    JS_FreeCString(context, data);
    if (JS_IsException(result))
        return result;
    size_t size = 0;
    u8* bytes = JS_GetArrayBuffer(context, &size, result);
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

JSValue decodeUtf8String(JSContext* context, const u8* data, usize size, bool fatal)
{
    if (isValidUtf8(data, size))
        return JS_NewStringLen(context, reinterpret_cast<const char*>(data), size);
    if (fatal)
        return JS_ThrowTypeError(context, "invalid UTF-8 data");
    if (size > ~static_cast<usize>(0) / 3)
        return JS_ThrowRangeError(context, "text buffer is too large");
    u8* sanitized = static_cast<u8*>(js_malloc(context, size * 3));
    if (!sanitized)
        return JS_EXCEPTION;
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
    JSValue result = JS_NewStringLen(context, reinterpret_cast<const char*>(sanitized), sink.size);
    js_free(context, sanitized);
    return result;
}

}
