#pragma once

#include "base/string_view.h"
#include "base/vector.h"

namespace mh::page {

enum class TextInputAlignment : u8 { Left, Center, Right };

struct TextInputState {
    Vector<char> value;
    Vector<char> type;
    Vector<char> enterKeyHint;
    Vector<char> capitalization;
    Vector<char> fontName;
    Vector<char> fallbackFonts;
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
    float lineHeight { 0 };
    float baseline { 0 };
    float letterSpacing { 0 };
    float scrollY { 0 };
    TextInputAlignment alignment { TextInputAlignment::Left };
    u32 color { 0x000000ffu };
    u32 background { 0xffffffffu };
    bool active { false };
    bool multiline { false };
    bool wraps { true };
    bool readOnly { false };
    bool corrects { false };
    bool fixed { false };
};

enum class TextInputKey : u8 { None, Enter, Backspace };

struct TextInputEdit {
    u32 session { 0 };
    u32 revision { 0 };
    u32 previousText { 0 };
    u32 start { 0 };
    u32 end { 0 };
    u32 selectionStart { 0 };
    u32 selectionEnd { 0 };
    float scrollY { -1 };
    TextInputKey key { TextInputKey::None };
    bool changed { false };
    bool composing { false };
    bool finish { false };
};

u32 textInputLength(StringView text);
usize textInputOffset(StringView text, u32 position);
u32 textInputHash(StringView text);
StringView describeTextInput(StringView previous, StringView value, TextInputEdit& edit);

}
