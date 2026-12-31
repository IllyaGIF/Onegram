#include "image/svg_image.h"

#include "base/string_view.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

namespace mh::image {

namespace {

constexpr float kMaximumCoordinate = 32768;
constexpr float kDefaultWidth = 300;
constexpr float kDefaultHeight = 150;

struct SvgRoot {
    usize attributes { 0 };
    usize end { 0 };
    StringView width;
    StringView height;
    StringView viewBox;
};

usize tagEnd(StringView source, usize position)
{
    char quote = 0;
    for (; position < source.length(); ++position) {
        const char c = source[position];
        if (quote) {
            if (c == quote)
                quote = 0;
        } else if (c == '"' || c == '\'') {
            quote = c;
        } else if (c == '>') {
            return position;
        }
    }
    return StringView::kNotFound;
}

template <class Visit> void visitAttributes(StringView source, usize position, usize end, Visit visit)
{
    const auto skipSpace = [&] {
        while (position < end && isAsciiWhitespace(source[position]))
            ++position;
    };
    while (position < end) {
        skipSpace();
        const usize start = position;
        while (position < end && !isAsciiWhitespace(source[position]) && source[position] != '=' && source[position] != '/')
            ++position;
        const StringView name = source.substring(start, position - start);
        skipSpace();
        if (name.isEmpty() || position >= end || source[position] != '=') {
            if (name.isEmpty())
                ++position;
            continue;
        }
        ++position;
        skipSpace();
        if (position >= end || (source[position] != '"' && source[position] != '\''))
            continue;
        const char quote = source[position++];
        const usize value = position;
        while (position < end && source[position] != quote)
            ++position;
        if (position >= end)
            return;
        ++position;
        visit(name, source.substring(value, position - 1 - value), source.substring(start, position - start));
    }
}

bool isTagBoundary(StringView source, usize position)
{
    return position >= source.length() || isAsciiWhitespace(source[position]) || source[position] == '>' || source[position] == '/';
}

usize skipDeclaration(StringView source, usize position)
{
    const StringView rest = source.substring(position);
    const auto after = [&](StringView terminator, usize from) {
        const usize found = source.find(terminator, from);
        return found == StringView::kNotFound ? found : found + terminator.length();
    };
    if (rest.startsWith("<!--"))
        return after("-->", position + 4);
    if (rest.startsWith("<?"))
        return after("?>", position + 2);
    const usize close = source.find('>', position);
    const usize subset = source.find('[', position);
    if (close == StringView::kNotFound)
        return close;
    if (subset == StringView::kNotFound || close < subset)
        return close + 1;
    const usize closed = source.find(']', subset);
    return closed == StringView::kNotFound ? closed : after(">", closed);
}

bool findRoot(StringView source, SvgRoot& root)
{
    usize position = source.startsWith("\xef\xbb\xbf") ? 3 : 0;
    while (true) {
        while (position < source.length() && isAsciiWhitespace(source[position]))
            ++position;
        const StringView rest = source.substring(position);
        if (!rest.startsWith("<!") && !rest.startsWith("<?")) {
            if (!rest.startsWith("<"))
                return false;
            usize name = position + 1, end = name;
            for (; !isTagBoundary(source, end); ++end) {
                if (source[end] == ':')
                    name = end + 1;
            }
            if (source.substring(name, end - name) != "svg")
                return false;
            position = end;
            break;
        }
        position = skipDeclaration(source, position);
        if (position == StringView::kNotFound)
            return false;
    }
    root.attributes = position;
    root.end = tagEnd(source, root.attributes);
    if (root.end == StringView::kNotFound)
        return false;
    visitAttributes(source, root.attributes, root.end, [&](StringView name, StringView value, StringView) {
        if (name == "width")
            root.width = value;
        else if (name == "height")
            root.height = value;
        else if (name == "viewBox")
            root.viewBox = value;
    });
    return true;
}

bool absoluteLength(StringView text, float& result)
{
    text = text.trimmedAsciiWhitespace();
    char buffer[64];
    if (text.isEmpty() || text.length() >= sizeof(buffer))
        return false;
    memcpy(buffer, text.data(), text.length());
    buffer[text.length()] = 0;
    char* end = nullptr;
    double value = strtod(buffer, &end);
    if (end == buffer || !isfinite(value))
        return false;
    const StringView unit = StringView::fromCString(end);
    if (unit == "in")
        value *= 96;
    else if (unit == "cm")
        value *= 96 / 2.54;
    else if (unit == "mm")
        value *= 96 / 25.4;
    else if (unit == "pt")
        value *= 96 / 72.0;
    else if (unit == "pc")
        value *= 16;
    else if (!unit.isEmpty() && unit != "px")
        return false;
    if (!(value > 0) || value > kMaximumCoordinate)
        return false;
    result = static_cast<float>(value);
    return true;
}

bool viewBoxSize(StringView text, float& width, float& height)
{
    char buffer[128];
    if (text.isEmpty() || text.length() >= sizeof(buffer))
        return false;
    memcpy(buffer, text.data(), text.length());
    buffer[text.length()] = 0;
    char* cursor = buffer;
    double values[4];
    for (double& value : values) {
        while (*cursor == ',' || isAsciiWhitespace(*cursor))
            ++cursor;
        char* end = nullptr;
        value = strtod(cursor, &end);
        if (end == cursor || !isfinite(value) || fabs(value) > kMaximumCoordinate)
            return false;
        cursor = end;
    }
    width = static_cast<float>(values[2]);
    height = static_cast<float>(values[3]);
    return width > 0 && height > 0;
}

SvgSize naturalSize(const SvgRoot& root)
{
    SvgSize size;
    float boxWidth = 0, boxHeight = 0;
    const bool hasWidth = absoluteLength(root.width, size.width);
    const bool hasHeight = absoluteLength(root.height, size.height);
    const bool hasBox = viewBoxSize(root.viewBox, boxWidth, boxHeight);
    size.fixed = hasWidth && hasHeight;
    size.specified = hasWidth || hasHeight;
    size.proportional = size.fixed || hasBox;
    if (size.fixed)
        return size;
    if (hasWidth) {
        size.height = hasBox ? size.width * boxHeight / boxWidth : kDefaultHeight;
    } else if (hasHeight) {
        size.width = hasBox ? size.height * boxWidth / boxHeight : kDefaultWidth;
    } else {
        const float scale = hasBox ? fminf(kDefaultWidth / boxWidth, kDefaultHeight / boxHeight) : 1;
        size.width = hasBox ? boxWidth * scale : kDefaultWidth;
        size.height = hasBox ? boxHeight * scale : kDefaultHeight;
    }
    return size;
}

}

bool isSvg(const u8* data, usize length)
{
    SvgRoot root;
    return findRoot(StringView(reinterpret_cast<const char*>(data), length), root);
}

bool readSvgSize(const u8* data, usize length, SvgSize& size)
{
    SvgRoot root;
    if (!findRoot(StringView(reinterpret_cast<const char*>(data), length), root))
        return false;
    size = naturalSize(root);
    return true;
}

bool readSvgInfo(const u8* data, usize length, ImageInfo& info)
{
    SvgSize size;
    if (!readSvgSize(data, length, size))
        return false;
    info.hasNaturalSize = size.specified;
    info.hasNaturalRatio = size.specified || size.proportional;
    info.width = static_cast<u32>(fminf(fmaxf(1, roundf(size.width)), kMaximumCoordinate));
    info.height = static_cast<u32>(fminf(fmaxf(1, roundf(size.height)), kMaximumCoordinate));
    return true;
}

}
