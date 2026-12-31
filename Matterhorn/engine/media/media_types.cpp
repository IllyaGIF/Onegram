#include "media/media_types.h"

namespace mh::media {

namespace {

bool contains(Span<const StringView> names, StringView name)
{
    for (const StringView& candidate : names) {
        if (candidate.equalsIgnoringAsciiCase(name))
            return true;
    }
    return false;
}

}

bool matchesMediaType(Span<const StringView> types, Span<const StringView> codecFamilies, StringView type, StringView codecs)
{
    if (!contains(types, type))
        return false;
    for (usize start = 0; start < codecs.length();) {
        usize end = start;
        while (end < codecs.length() && codecs[end] != ',')
            ++end;
        const StringView codec = codecs.substring(start, end - start).trimmedAsciiWhitespace();
        usize family = 0;
        while (family < codec.length() && codec[family] != '.')
            ++family;
        if (!contains(codecFamilies, codec.substring(0, family)))
            return false;
        start = end + 1;
    }
    return true;
}

}
