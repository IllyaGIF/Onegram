#include "script/web_data.h"

#include "dom/document.h"
#include "dom/xml.h"
#include "net/cors.h"
#include "net/integrity.h"
#include "net/url.h"
#include "net/text_encoder.h"
#include "platform/entropy.h"
#include "script/prelude.h"
#include "script/compression.h"
#include "script/text_codec.h"

#include <string.h>

namespace mh::script {

namespace {

js::Value string(js::Context* context, StringView text)
{
    return js::newStringLen(context, text.data(), text.length());
}

const u8* bytesOf(const Vector<char>& text)
{
    return reinterpret_cast<const u8*>(text.data());
}

js::Value urlParts(js::Context* context, const net::Url& url)
{
    const StringView parts[] { url.href(), url.scheme(), url.username(), url.password(), url.hostname(), url.pathname(), url.search(), url.hash(), url.host() };
    js::Value result = js::newArray(context);
    u32 index = 0;
    for (StringView part : parts)
        js::setElement(context, result, index++, string(context, part));
    js::setElement(context, result, index++, url.hasPort() ? js::newInt32(context, url.port()) : js::newString(context, ""));
    if (url.scheme() == "blob") {
        net::Url inner;
        Vector<char, Pool::Network> origin;
        const bool nested = net::Url::parse(url.pathname(), nullptr, inner) && (inner.scheme() == "http" || inner.scheme() == "https");
        if (nested)
            net::serializeOrigin(inner, origin);
        js::setElement(context, result, index, nested ? string(context, StringView(origin.data(), origin.size())) : js::newString(context, "null"));
    }
    return result;
}

StringView declaredXmlEncoding(StringView source)
{
    if (!source.startsWith("<?xml"))
        return {};
    const usize end = source.find('>');
    const StringView declaration = source.substring(0, end == StringView::kNotFound ? 0 : end);
    usize position = declaration.find("encoding");
    if (position == StringView::kNotFound)
        return {};
    position += 8;
    while (position < declaration.length() && (isAsciiWhitespace(declaration[position]) || declaration[position] == '='))
        ++position;
    if (position == declaration.length() || (declaration[position] != '"' && declaration[position] != '\''))
        return {};
    const usize close = declaration.find(declaration[position], position + 1);
    return close == StringView::kNotFound ? StringView() : declaration.substring(position + 1, close - position - 1);
}

}

bool ResponseFormat::read(js::Context* context, js::Value contentType, js::Value overrideType)
{
    Vector<char> type;
    Vector<char> replacement;
    if (!js::appendText(context, contentType, type) || !js::appendText(context, overrideType, replacement))
        return false;
    const bool valid = net::MimeType::parse(StringView(type.data(), type.size()), m_mime);
    essence = valid ? m_mime.essence() : StringView("text/xml");
    charset = valid ? m_mime.parameter("charset") : StringView();
    if (!replacement.isEmpty()) {
        const bool validOverride = net::MimeType::parse(StringView(replacement.data(), replacement.size()), m_override);
        essence = validOverride ? m_override.essence() : StringView("application/octet-stream");
        if (validOverride && !m_override.parameter("charset").isEmpty())
            charset = m_override.parameter("charset");
    }
    xml = dom::isXmlMimeType(essence);
    return true;
}

js::Value webData(js::Context* context, js::ClassId stateClass, WebDataOperation operation, int count, js::Value* arguments)
{
    const js::Value first = count ? arguments[0] : js::kUndefined;
    switch (operation) {
    case WebDataOperation::UrlParts: {
        Vector<char> value;
        if (!js::appendText(context, first, value))
            return js::kException;
        net::Url base;
        const net::Url* baseUrl = nullptr;
        if (count > 1 && !js::isUndefined(arguments[1]) && !js::isNull(arguments[1])) {
            Vector<char> baseText;
            if (!js::appendText(context, arguments[1], baseText) || !net::Url::parse(StringView(baseText.data(), baseText.size()), nullptr, base))
                return js::kNull;
            baseUrl = &base;
        }
        net::Url url;
        if (!net::Url::parse(StringView(value.data(), value.size()), baseUrl, url))
            return js::kNull;
        return urlParts(context, url);
    }

    case WebDataOperation::SetUrlPart: {
        Vector<char> address, value;
        u32 part = 0;
        if (count < 3 || !js::appendText(context, first, address) || js::toUint32(context, &part, arguments[1]) < 0 || !js::appendText(context, arguments[2], value))
            return js::kException;
        net::Url url;
        if (part >= static_cast<u32>(net::UrlPart::Count) || !net::Url::parse(StringView(address.data(), address.size()), nullptr, url)
            || !url.set(static_cast<net::UrlPart>(part), StringView(value.data(), value.size())))
            return js::kNull;
        return urlParts(context, url);
    }

    case WebDataOperation::ParseForm: {
        Vector<char> source;
        if (!js::appendText(context, first, source))
            return js::kException;
        const StringView form(source.data(), source.size());
        js::Value result = js::newArray(context);
        u32 index = 0;
        auto decoded = [&](StringView encoded) {
            Vector<char> bytes;
            net::decodeFormComponent(encoded, bytes);
            return decodeUtf8String(context, bytesOf(bytes), bytes.size(), false);
        };
        for (usize start = 0; start < form.length();) {
            usize end = form.find('&', start);
            if (end == StringView::kNotFound)
                end = form.length();
            if (end > start) {
                const StringView pair = form.substring(start, end - start);
                const usize equals = pair.find('=');
                const bool valued = equals != StringView::kNotFound;
                js::setElement(context, result, index++, decoded(valued ? pair.substring(0, equals) : pair));
                js::setElement(context, result, index++, decoded(valued ? pair.substring(equals + 1) : StringView()));
            }
            start = end + 1;
        }
        return result;
    }

    case WebDataOperation::MimeType: {
        Vector<char> value;
        net::MimeType mime;
        if (!js::appendText(context, first, value))
            return js::kException;
        if (!net::MimeType::parse(StringView(value.data(), value.size()), mime, net::MimeInput::Utf8String))
            return js::kNull;
        js::Value result = js::newArray(context);
        js::setElement(context, result, 0, string(context, mime.essence()));
        for (usize index = 0; index < mime.parameterCount(); ++index) {
            js::setElement(context, result, static_cast<u32>(index * 2 + 1), string(context, mime.parameterName(index)));
            js::setElement(context, result, static_cast<u32>(index * 2 + 2), string(context, mime.parameterValue(index)));
        }
        return result;
    }

    case WebDataOperation::ExtractMimeType: {
        Vector<char> value;
        net::MimeType mime;
        if (!js::appendText(context, first, value))
            return js::kException;
        const bool found = net::MimeType::extract(StringView(value.data(), value.size()), mime, net::MimeInput::Utf8String);
        value.clear();
        if (found)
            mime.serialize(value);
        return string(context, StringView(value.data(), value.size()));
    }

    case WebDataOperation::EncodeUtf8:
        return encodeUtf8Buffer(context, first);

    case WebDataOperation::DecodeUtf8:
    case WebDataOperation::EncodeUtf8Into: {
        bool encode = operation == WebDataOperation::EncodeUtf8Into;
        js::Value source = encode && count > 1 ? arguments[1] : first;
        size_t length = 0;
        u8* data = js::arrayBufferBytes(context, &length, source);
        if (!data)
            return js::kException;
        u64 offset = 0;
        u64 size = length;
        int offsetIndex = encode ? 2 : 1;
        if (count > offsetIndex && js::toIndex(context, &offset, arguments[offsetIndex]) < 0)
            return js::kException;
        if (count > offsetIndex + 1 && js::toIndex(context, &size, arguments[offsetIndex + 1]) < 0)
            return js::kException;
        if (offset > length || size > length - offset)
            return js::throwRangeError(context, "invalid text buffer range");
        data += static_cast<usize>(offset);
        if (!encode) {
            bool keepBOM = count > 3 && js::toBool(context, arguments[3]) > 0;
            if (!keepBOM && size >= 3 && data[0] == 0xef && data[1] == 0xbb && data[2] == 0xbf) {
                data += 3;
                size -= 3;
            }
            return decodeUtf8String(context, data, static_cast<usize>(size), count > 4 && js::toBool(context, arguments[4]) > 0);
        }
        size_t sourceLength = 0;
        const char* text = js::toCStringLen(context, &sourceLength, first);
        if (!text)
            return js::kException;
        usize read = 0;
        usize written = 0;
        while (written < sourceLength) {
            u8 lead = static_cast<u8>(text[written]);
            usize bytes = lead < 0x80 ? 1 : lead < 0xe0 ? 2 : lead < 0xf0 ? 3 : 4;
            if (bytes > size - written)
                break;
            if (bytes == 3 && lead == 0xed && static_cast<u8>(text[written + 1]) >= 0xa0) {
                data[written] = 0xef;
                data[written + 1] = 0xbf;
                data[written + 2] = 0xbd;
            } else {
                memcpy(data + written, text + written, bytes);
            }
            written += bytes;
            read += bytes == 4 ? 2 : 1;
        }
        js::freeCString(context, text);
        js::Value result = js::newObject(context);
        if (js::isException(result))
            return result;
        js::setProperty(context, result, "read", js::newInt64(context, static_cast<i64>(read)));
        js::setProperty(context, result, "written", js::newInt64(context, static_cast<i64>(written)));
        return result;
    }

    case WebDataOperation::TextEncoding:
    case WebDataOperation::TextDecoder: {
        Vector<char> label;
        if (!js::appendText(context, first, label))
            return js::kException;
        const StringView name(label.data(), label.size());
        if (operation == WebDataOperation::TextEncoding)
            return TextDecoderState::encodingName(context, name);
        return TextDecoderState::create(context, stateClass, name, count > 1 && js::toBool(context, arguments[1]) > 0);
    }

    case WebDataOperation::DecodeLegacyText: {
        auto* decoder = TextDecoderState::from(first, stateClass);
        if (!decoder || count < 5)
            return js::throwTypeError(context, "invalid text decoder");
        size_t length = 0;
        const u8* data = js::arrayBufferBytes(context, &length, arguments[1]);
        u64 offset = 0, size = 0;
        if ((!data && js::hasException(context)) || js::toIndex(context, &offset, arguments[2]) < 0 || js::toIndex(context, &size, arguments[3]) < 0)
            return js::kException;
        if (offset > length || size > length - offset)
            return js::throwRangeError(context, "invalid text buffer range");
        return decoder->decode(context, data + static_cast<usize>(offset), static_cast<usize>(size), js::toBool(context, arguments[4]) > 0);
    }

    case WebDataOperation::DecodeResponseText: {
        ResponseFormat format;
        if (count < 3 || !format.read(context, arguments[1], arguments[2]))
            return js::kException;
        size_t length = 0;
        const u8* bytes = js::arrayBufferBytes(context, &length, first);
        if (!bytes && js::hasException(context))
            return js::kException;
        StringView charset = format.charset;
        if (format.xml && charset.isEmpty() && count > 3 && js::toBool(context, arguments[3]) > 0)
            charset = declaredXmlEncoding(StringView(reinterpret_cast<const char*>(bytes), length));
        Vector<u8, Pool::Dom> decoded;
        if (!dom::Document::decodeText(bytes, length, charset, decoded))
            return js::throwInternalError(context, "Unable to decode the response");
        return js::newStringLen(context, reinterpret_cast<const char*>(decoded.data()), decoded.size());
    }
    case WebDataOperation::RandomValues: {
        size_t length = 0;
        u8* data = js::arrayBufferBytes(context, &length, first);
        if (!data)
            return js::kException;
        u64 offset = 0;
        u64 size = 0;
        if (count < 3 || js::toIndex(context, &offset, arguments[1]) < 0 || js::toIndex(context, &size, arguments[2]) < 0)
            return js::kException;
        if (size > 65536 || offset > length || size > length - offset)
            return js::throwRangeError(context, "invalid random buffer range");
        if (size && !platform::fillRandom(data + static_cast<usize>(offset), static_cast<usize>(size)))
            return js::throwInternalError(context, "system entropy unavailable");
        return js::kUndefined;
    }
    case WebDataOperation::EncodeText: {
        Vector<char> value, label, output;
        if (count < 2 || !js::appendText(context, first, value) || !js::appendText(context, arguments[1], label))
            return js::kException;
        const StringView input(value.data(), value.size());
        if (!net::encodeText(input, StringView(label.data(), label.size()), net::Unmappable::Markup, output))
            output.append(input.data(), input.length());
        return js::newArrayBufferCopy(context, reinterpret_cast<const u8*>(output.data()), output.size());
    }
    case WebDataOperation::Compressor: {
        Vector<char> format;
        if (!js::appendText(context, first, format))
            return js::kException;
        return CompressionState::create(context, stateClass, StringView(format.data(), format.size()), count > 1 && js::toBool(context, arguments[1]) > 0);
    }
    case WebDataOperation::Compress: {
        auto* state = CompressionState::from(first, stateClass);
        if (!state || count < 5)
            return js::throwTypeError(context, "invalid compression state");
        size_t length = 0;
        const u8* data = js::arrayBufferBytes(context, &length, arguments[1]);
        u64 offset = 0, size = 0;
        if ((!data && js::hasException(context)) || js::toIndex(context, &offset, arguments[2]) < 0 || js::toIndex(context, &size, arguments[3]) < 0)
            return js::kException;
        if (offset > length || size > length - offset)
            return js::throwRangeError(context, "invalid buffer range");
        return state->process(context, data + static_cast<usize>(offset), static_cast<usize>(size), js::toBool(context, arguments[4]) > 0);
    }
    case WebDataOperation::StreamLibrary:
        return js::evaluate(context, kStreamLibrary, strlen(kStreamLibrary), "matterhorn:streams", true);
    case WebDataOperation::DefineLazy: {
        if (count < 3)
            return js::kUndefined;
        const js::Key name = js::valueToKey(context, arguments[1]);
        const int defined = js::defineLazyValue(context, first, name, arguments[2], js::kConfigurable | js::kWritable);
        return defined < 0 ? js::kException : js::kUndefined;
    }
    case WebDataOperation::RunMicrotasks: {
        js::Runtime* runtime = js::runtimeOf(context);
        if (!js::hasPendingJobs(runtime))
            return js::kFalse;
        if (js::isRunningScript(runtime))
            return js::kTrue;
        js::runMicrotasks(runtime);
        return js::kFalse;
    }
    case WebDataOperation::MatchesIntegrity: {
        Vector<char> metadata;
        size_t length = 0;
        const u8* bytes = count > 1 ? js::arrayBufferBytes(context, &length, arguments[1]) : nullptr;
        if (!js::appendText(context, first, metadata))
            return js::kException;
        return js::newBool(context, (bytes || !length) && net::matchesIntegrity(StringView(metadata.data(), metadata.size()), bytes, length));
    }

    case WebDataOperation::ErrorSite: {
        js::ErrorSite site;
        js::locateError(context, first, site);
        const js::Value values[] { js::newStringLen(context, site.message.data(), site.message.size()),
            js::newStringLen(context, site.file.data(), site.file.size()),
            js::newUint32(context, site.line), js::newUint32(context, site.column) };
        return js::newArrayFrom(context, 4, values);
    }

    case WebDataOperation::CopyEvent:
        return js::copyObject(context, first);

    case WebDataOperation::DefineTrusted: {
        if (count < 2)
            return js::kUndefined;
        const js::Key name = js::newKey(context, "isTrusted");
        const int defined = js::defineAccessor(context, first, name, arguments[1], js::kUndefined, js::kEnumerable);
        return defined < 0 ? js::kException : js::kUndefined;
    }

    case WebDataOperation::IsBuffer:
        return js::newBool(context, js::isArrayBuffer(first));

    case WebDataOperation::DetachBuffer:
        if (count > 1)
            return js::newBool(context, js::canTransferArrayBuffer(first));
        if (!js::canTransferArrayBuffer(first))
            return js::throwDOMException(context, "DataCloneError", "The ArrayBuffer cannot be transferred");
        js::detachArrayBuffer(context, first);
        return js::kUndefined;

    }
    return js::kUndefined;
}

}
