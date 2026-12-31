#include "net/text_encoder.h"

#include "base/utf8.h"

#include <lexbor/encoding/encoding.h>

#include <stdio.h>

namespace mh::net {

static const lxb_encoding_data_t* legacyEncoding(StringView label)
{
    const auto* encoding = label.isEmpty() ? nullptr
        : lxb_encoding_data_by_pre_name(reinterpret_cast<const lxb_char_t*>(label.data()), label.length());
    if (!encoding)
        return nullptr;
    switch (encoding->encoding) {
    case LXB_ENCODING_DEFAULT:
    case LXB_ENCODING_AUTO:
    case LXB_ENCODING_UNDEFINED:
    case LXB_ENCODING_UTF_8:
    case LXB_ENCODING_UTF_16BE:
    case LXB_ENCODING_UTF_16LE:
    case LXB_ENCODING_REPLACEMENT:
        return nullptr;
    default:
        return encoding;
    }
}

StringView outputEncodingName(StringView label)
{
    const auto* encoding = legacyEncoding(label);
    return encoding ? StringView::fromCString(reinterpret_cast<const char*>(encoding->name)) : StringView("UTF-8");
}

namespace {

class EncoderSink {
public:
    EncoderSink(const lxb_encoding_data_t* encoding, Unmappable unmappable, Vector<char>& output)
        : m_unmappable(unmappable)
        , m_output(output)
    {
        lxb_encoding_encode_init(&m_context, encoding, m_buffer, sizeof(m_buffer));
    }

    void appendAscii(const char* data, usize length)
    {
        for (usize index = 0; index < length; ++index)
            appendCodePoint(static_cast<u8>(data[index]));
    }

    void appendCodePoint(u32 codePoint)
    {
        const lxb_codepoint_t value = codePoint;
        const lxb_codepoint_t* cursor = &value;
        const auto status = m_context.encoding_data->encode(&m_context, &cursor, cursor + 1);
        flush();
        if (status == LXB_STATUS_OK)
            return;
        char reference[24];
        const int length = snprintf(reference, sizeof(reference),
            m_unmappable == Unmappable::Markup ? "&#%u;" : "%%26%%23%u%%3B", static_cast<unsigned>(codePoint));
        m_output.append(reference, static_cast<usize>(length));
    }

    void finish()
    {
        lxb_encoding_encode_finish(&m_context);
        flush();
    }

private:
    void flush()
    {
        m_output.append(reinterpret_cast<const char*>(m_buffer), lxb_encoding_encode_buf_used(&m_context));
        lxb_encoding_encode_buf_used_set(&m_context, 0);
    }

    lxb_encoding_encode_t m_context;
    lxb_char_t m_buffer[32];
    Unmappable m_unmappable;
    Vector<char>& m_output;
};

}

bool encodeText(StringView text, StringView label, Unmappable unmappable, Vector<char>& output)
{
    const auto* encoding = legacyEncoding(label);
    if (!encoding)
        return false;
    EncoderSink sink(encoding, unmappable, output);
    Utf8Decoder decoder;
    decoder.decode(reinterpret_cast<const u8*>(text.data()), text.length(), sink);
    decoder.finish(sink);
    sink.finish();
    return true;
}

}
