#pragma once

#include "dom/text_decoder.h"

#include "js/js.h"

namespace mh::script {

js::Value encodeUtf8Buffer(js::Context* context, js::Value text);
js::Value decodeUtf8String(js::Context* context, const u8* data, usize size, bool fatal);

class TextDecoderState {
public:
    static js::ClassId registerClass(js::Runtime*);
    static js::Value create(js::Context*, js::ClassId, StringView label, bool fatal);
    static TextDecoderState* from(js::Value object, js::ClassId);
    static js::Value encodingName(js::Context*, StringView label);

    js::Value decode(js::Context*, const u8* data, usize size, bool stream);

private:
    bool restart();

    const lxb_encoding_data_t* m_encoding { nullptr };
    dom::LegacyDecoder m_decoder;
    bool m_fatal { false };
};

}
