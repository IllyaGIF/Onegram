#pragma once

#include "base/string_view.h"

#include <lexbor/encoding/encoding.h>

namespace mh::dom {

class MetaCharsetScanner {
public:
    bool scan(const u8* bytes, usize size);
    const lxb_encoding_data_t* encoding() const { return m_encoding; }

    static constexpr usize kPrescanLength = 1024;

private:
    bool finish();

    usize m_position { 0 };
    bool m_prescanned { false };
    bool m_done { false };
    const lxb_encoding_data_t* m_encoding { nullptr };
};

}
