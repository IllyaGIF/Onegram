#pragma once

#include "base/vector.h"

namespace mh::page {

struct TextInputState {
    Vector<char> value;
    Vector<char> type;
    u32 documentId { 0 };
    u32 session { 0 };
    u32 revision { 0 };
    u32 selectionStart { 0 };
    u32 selectionEnd { 0 };
    float x { 0 };
    float y { 0 };
    float width { 0 };
    float height { 0 };
    float fontSize { 13.333f };
    u32 color { 0x000000ffu };
    u32 background { 0xffffffffu };
    bool active { false };
    bool multiline { false };
    bool readOnly { false };
};

}
