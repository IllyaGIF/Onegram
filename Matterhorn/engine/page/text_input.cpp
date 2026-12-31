#include "page/text_input.h"

#include "base/hash.h"

namespace mh::page {

static bool continuesCharacter(char byte)
{
    return (static_cast<u8>(byte) & 0xc0) == 0x80;
}

static u32 unitsAt(char byte)
{
    return continuesCharacter(byte) ? 0 : static_cast<u8>(byte) >= 0xf0 ? 2 : 1;
}

u32 textInputLength(StringView text)
{
    u32 length = 0;
    for (usize index = 0; index < text.length(); ++index)
        length += unitsAt(text[index]);
    return length;
}

usize textInputOffset(StringView text, u32 position)
{
    usize offset = 0;
    for (u32 passed = 0; offset < text.length() && (passed < position || continuesCharacter(text[offset])); ++offset)
        passed += unitsAt(text[offset]);
    return offset;
}

u32 textInputHash(StringView text)
{
    return hashBytes(text.data(), text.length());
}

StringView describeTextInput(StringView previous, StringView value, TextInputEdit& edit)
{
    edit.previousText = textInputHash(previous);
    edit.changed = previous != value;
    if (!edit.changed)
        return {};
    const usize shorter = previous.length() < value.length() ? previous.length() : value.length();
    const usize afterCaret = value.length() - textInputOffset(value, edit.selectionEnd);
    const usize longestSuffix = afterCaret < shorter ? afterCaret : shorter;
    usize suffix = 0;
    while (suffix < longestSuffix && previous[previous.length() - suffix - 1] == value[value.length() - suffix - 1])
        ++suffix;
    while (suffix && continuesCharacter(value[value.length() - suffix]))
        --suffix;
    usize prefix = 0;
    while (prefix < shorter - suffix && previous[prefix] == value[prefix])
        ++prefix;
    while (prefix && ((prefix < value.length() && continuesCharacter(value[prefix])) || (prefix < previous.length() && continuesCharacter(previous[prefix]))))
        --prefix;
    edit.start = textInputLength(previous.substring(0, prefix));
    edit.end = edit.start + textInputLength(previous.substring(prefix, previous.length() - suffix - prefix));
    return value.substring(prefix, value.length() - suffix - prefix);
}

}
