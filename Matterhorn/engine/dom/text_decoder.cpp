#include "dom/text_decoder.h"

#include "base/utf8.h"

namespace mh::dom {

namespace {

constexpr usize kDecodeBatch = 1024;
constexpr usize kFinalBatch = 4;
const lxb_codepoint_t kReplacement[] = { 0xfffd };

}

const lxb_encoding_data_t* encodingForLabel(StringView label)
{
    label = label.trimmedAsciiWhitespace();
    if (label.isEmpty())
        return nullptr;
    const lxb_encoding_data_t* data = lxb_encoding_data_by_pre_name(reinterpret_cast<const lxb_char_t*>(label.data()), label.length());
    if (!data || data->encoding == LXB_ENCODING_DEFAULT || data->encoding == LXB_ENCODING_AUTO || data->encoding == LXB_ENCODING_UNDEFINED)
        return nullptr;
    return data;
}

bool LegacyDecoder::begin(const lxb_encoding_data_t& encoding, Errors errors)
{
    m_errors = errors;
    return lxb_encoding_decode_init(&m_state, &encoding, nullptr, 0) == LXB_STATUS_OK;
}

void LegacyDecoder::setBuffer(lxb_codepoint_t* buffer, usize capacity)
{
    lxb_encoding_decode_buf_set(&m_state, buffer, capacity);
    if (m_errors == Errors::Replace)
        lxb_encoding_decode_replace_set(&m_state, kReplacement, 1);
}

void LegacyDecoder::appendDecoded(const lxb_codepoint_t* points, Vector<u8, Pool::Dom>& output) const
{
    for (usize index = 0; index < m_state.buffer_used; ++index) {
        u8 encoded[4];
        output.append(encoded, encodeUtf8(points[index], encoded));
    }
}

bool LegacyDecoder::decode(const u8* data, usize length, Vector<u8, Pool::Dom>& output)
{
    if (!length)
        return true;
    lxb_codepoint_t buffer[kDecodeBatch];
    const lxb_char_t* cursor = data;
    lxb_status_t status;
    do {
        setBuffer(buffer, kDecodeBatch);
        status = m_state.encoding_data->decode(&m_state, &cursor, data + length);
        appendDecoded(buffer, output);
    } while (status == LXB_STATUS_SMALL_BUFFER);
    return status == LXB_STATUS_OK || status == LXB_STATUS_CONTINUE;
}

bool LegacyDecoder::finish(Vector<u8, Pool::Dom>& output)
{
    lxb_codepoint_t buffer[kFinalBatch];
    setBuffer(buffer, kFinalBatch);
    const lxb_status_t status = lxb_encoding_decode_finish(&m_state);
    appendDecoded(buffer, output);
    return status == LXB_STATUS_OK;
}

}
