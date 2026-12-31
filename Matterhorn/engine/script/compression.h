#pragma once

#include "base/string_view.h"

#include "js/js.h"

#include <zlib.h>

namespace mh::script {

class CompressionState {
public:
    static js::ClassId registerClass(js::Runtime*);
    static js::Value create(js::Context*, js::ClassId, StringView format, bool decompresses);
    static CompressionState* from(js::Value object, js::ClassId);

    ~CompressionState();

    js::Value process(js::Context*, const u8* data, usize size, bool finish);

private:
    void end();

    z_stream m_stream {};
    bool m_decompresses { false };
    bool m_open { false };
    bool m_failed { false };
};

}
