#pragma once

#include "base/string_view.h"
#include "base/vector.h"

#include <lexbor/encoding/encoding.h>

namespace mh::dom {

const lxb_encoding_data_t* encodingForLabel(StringView label);

class LegacyDecoder {
public:
    enum class Errors : u8 { Replace, Fail };

    bool begin(const lxb_encoding_data_t& encoding, Errors errors);
    bool decode(const u8* data, usize length, Vector<u8, Pool::Dom>& output);
    bool finish(Vector<u8, Pool::Dom>& output);

private:
    void setBuffer(lxb_codepoint_t* buffer, usize capacity);
    void appendDecoded(const lxb_codepoint_t* points, Vector<u8, Pool::Dom>& output) const;

    lxb_encoding_decode_t m_state {};
    Errors m_errors { Errors::Replace };
};

}
