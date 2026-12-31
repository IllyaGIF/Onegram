#pragma once

#include "base/atom.h"
#include "base/vector.h"
#include "css/property_data.h"
#include "js/js.h"

namespace mh::script {

class StyleValueCache {
public:
    enum class Outcome : u8 { Unknown, Written, Rejected };

    Outcome find(css::PropertyId property, StringView written, bool quirks, StringView& result);

private:
    static constexpr u32 kEntryShift = 26;
    static constexpr usize kMaximumLength = 22;
    struct Entry {
        u16 property;
        u8 writtenLength;
        u8 resultLength;
        Outcome outcome;
        bool quirks;
        char written[kMaximumLength];
        char result[kMaximumLength];
    };

    Entry m_entries[1u << (32 - kEntryShift)] {};
    Vector<char> m_longResult;
};

enum class StyleEdit : u8 { Declined, Unchanged, Changed };

StyleEdit editSerializedStyle(StringView text, css::PropertyId property, StringView value, Vector<char>& output);
bool readSerializedStyle(StringView text, css::PropertyId property, StringView& value);

js::Value styleDeclarations(js::Context* context, AtomTable& atoms, StringView text, bool quirks);
js::Value styleValue(js::Context* context, StringView name, js::Value written, bool quirks);
js::Value styleProperty(js::Context* context, StringView name);
js::Value styleCustomValue(js::Context* context, StringView value);
js::Value styleNames(js::Context* context);
js::Value styleShorthand(js::Context* context, StringView name, int count, const js::Value* values);

}
