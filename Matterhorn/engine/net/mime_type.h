#pragma once

#include "base/string_view.h"
#include "base/vector.h"

namespace mh::net {

enum class MimeInput : u8 {
    HeaderBytes,
    Utf8String,
};

class MimeType {
public:
    static bool parse(StringView input, MimeType& result, MimeInput kind = MimeInput::HeaderBytes);

    StringView type() const { return slice(m_typeOffset, m_typeLength); }
    StringView subtype() const { return slice(m_subtypeOffset, m_subtypeLength); }
    StringView essence() const { return slice(m_typeOffset, m_typeLength + 1 + m_subtypeLength); }
    StringView parameter(StringView name) const;
    usize parameterCount() const { return m_parameters.size(); }
    void serialize(Vector<char>& output) const;

private:
    struct Parameter {
        u32 nameOffset;
        u32 nameLength;
        u32 valueOffset;
        u32 valueLength;
    };

    StringView slice(u32 offset, u32 length) const { return StringView(m_storage.data() + offset, length); }

    Vector<char> m_storage;
    Vector<Parameter> m_parameters;
    u32 m_typeOffset { 0 };
    u32 m_typeLength { 0 };
    u32 m_subtypeOffset { 0 };
    u32 m_subtypeLength { 0 };
};

bool forgivingBase64Decode(StringView input, Vector<u8>& output);
bool isJavaScriptMimeType(StringView essence);

}
