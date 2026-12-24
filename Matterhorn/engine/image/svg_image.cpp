#include "image/svg_image.h"

#include "base/memory.h"
#include "base/string_view.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "nanosvg/nanosvg.h"
#include "nanosvg/nanosvgrast.h"

namespace mh::image {

namespace {

constexpr float kMaximumCoordinate = 32768;
constexpr usize kMaximumPoints = 8192;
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
        if (rest.startsWith("<svg") && isTagBoundary(source, position + 4))
            break;
        if (!rest.startsWith("<!") && !rest.startsWith("<?"))
            return false;
        position = skipDeclaration(source, position);
        if (position == StringView::kNotFound)
            return false;
    }
    root.attributes = position + 4;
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

void naturalSize(const SvgRoot& root, float& width, float& height)
{
    float boxWidth = 0, boxHeight = 0;
    const bool hasWidth = absoluteLength(root.width, width);
    const bool hasHeight = absoluteLength(root.height, height);
    if (hasWidth && hasHeight)
        return;
    const bool hasBox = viewBoxSize(root.viewBox, boxWidth, boxHeight);
    if (hasWidth) {
        height = hasBox ? width * boxHeight / boxWidth : kDefaultHeight;
    } else if (hasHeight) {
        width = hasBox ? height * boxWidth / boxHeight : kDefaultWidth;
    } else {
        const float scale = hasBox ? fminf(kDefaultWidth / boxWidth, kDefaultHeight / boxHeight) : 1;
        width = hasBox ? boxWidth * scale : kDefaultWidth;
        height = hasBox ? boxHeight * scale : kDefaultHeight;
    }
}

void append(Vector<char>& output, StringView text)
{
    output.append(text.data(), text.length());
}

void appendResolvingColor(Vector<char>& output, StringView text)
{
    const StringView keyword("currentColor");
    usize position = 0;
    while (true) {
        const usize found = text.find(keyword, position);
        append(output, text.substring(position, found == StringView::kNotFound ? found : found - position));
        if (found == StringView::kNotFound)
            return;
        append(output, "#000000");
        position = found + keyword.length();
    }
}

bool definesContent(StringView name)
{
    return name == "defs" || name == "clipPath" || name == "mask" || name == "symbol" || name == "pattern" || name == "marker";
}

void appendContent(Vector<char>& output, StringView source, usize position)
{
    u32 definitions = 0;
    while (position < source.length()) {
        const usize start = source.find('<', position);
        appendResolvingColor(output, source.substring(position, start == StringView::kNotFound ? start : start - position));
        if (start == StringView::kNotFound)
            return;
        const StringView rest = source.substring(start);
        if (rest.startsWith("<![CDATA[")) {
            const usize content = start + 9;
            const usize close = source.find("]]>", content);
            if (close == StringView::kNotFound)
                return;
            append(output, source.substring(content, close - content));
            position = close + 3;
            continue;
        }
        if (rest.startsWith("<!") || rest.startsWith("<?")) {
            position = skipDeclaration(source, start);
            continue;
        }
        const usize end = tagEnd(source, start);
        if (end == StringView::kNotFound)
            return;
        position = end + 1;
        const bool closing = rest.startsWith("</");
        const usize nameStart = start + (closing ? 2 : 1);
        usize nameEnd = nameStart;
        while (!isTagBoundary(source, nameEnd))
            ++nameEnd;
        if (!definesContent(source.substring(nameStart, nameEnd - nameStart))) {
            appendResolvingColor(output, source.substring(start, position - start));
            continue;
        }
        if (closing) {
            if (definitions && !--definitions)
                append(output, "</defs>");
        } else if (source[end - 1] != '/' && !definitions++) {
            append(output, "<defs>");
        }
    }
}

}

bool isSvg(const u8* data, usize length)
{
    SvgRoot root;
    return findRoot(StringView(reinterpret_cast<const char*>(data), length), root);
}

bool readSvgInfo(const u8* data, usize length, ImageInfo& info)
{
    SvgRoot root;
    if (!findRoot(StringView(reinterpret_cast<const char*>(data), length), root))
        return false;
    float width = 0, height = 0;
    naturalSize(root, width, height);
    info.width = static_cast<u32>(fminf(fmaxf(1, roundf(width)), kMaximumCoordinate));
    info.height = static_cast<u32>(fminf(fmaxf(1, roundf(height)), kMaximumCoordinate));
    return true;
}

Vector<char> svgMarkup(const u8* data, usize length, float width, float height)
{
    const StringView source(reinterpret_cast<const char*>(data), length);
    Vector<char> output;
    SvgRoot root;
    if (!findRoot(source, root))
        return output;
    char buffer[96];
    snprintf(buffer, sizeof(buffer), "<svg width=\"%.8g\" height=\"%.8g\"", static_cast<double>(width), static_cast<double>(height));
    append(output, StringView::fromCString(buffer));
    float boxWidth = 0, boxHeight = 0;
    const bool hasBox = viewBoxSize(root.viewBox, boxWidth, boxHeight);
    if (!hasBox) {
        naturalSize(root, boxWidth, boxHeight);
        snprintf(buffer, sizeof(buffer), " viewBox=\"0 0 %.8g %.8g\" preserveAspectRatio=\"none\"", static_cast<double>(boxWidth), static_cast<double>(boxHeight));
        append(output, StringView::fromCString(buffer));
    }
    visitAttributes(source, root.attributes, root.end, [&](StringView name, StringView, StringView whole) {
        if (name == "width" || name == "height" || (!hasBox && (name == "viewBox" || name == "preserveAspectRatio")))
            return;
        output.push(' ');
        appendResolvingColor(output, whole);
    });
    output.push('>');
    if (source[root.end - 1] != '/')
        appendContent(output, source, root.end + 1);
    else
        append(output, "</svg>");
    output.push(0);
    return output;
}

bool hasSvgRasterBounds(const NSVGimage& scene)
{
    usize points = 0;
    for (const NSVGshape* shape = scene.shapes; shape; shape = shape->next) {
        if (!isfinite(shape->strokeWidth) || fabsf(shape->strokeWidth) > kMaximumCoordinate)
            return false;
        for (const NSVGpath* path = shape->paths; path; path = path->next) {
            if (path->npts < 0 || static_cast<usize>(path->npts) > kMaximumPoints - points)
                return false;
            points += static_cast<usize>(path->npts);
            for (int index = 0; index < path->npts * 2; ++index) {
                if (!isfinite(path->pts[index]) || fabsf(path->pts[index]) > kMaximumCoordinate)
                    return false;
            }
        }
    }
    return points != 0;
}

bool decodeSvg(const u8* data, usize length, const ImageInfo& info, u32 level, Bitmap& bitmap)
{
    const u32 width = scaledDimension(info.width, level);
    const u32 height = scaledDimension(info.height, level);
    Vector<char> markup = svgMarkup(data, length, static_cast<float>(width), static_cast<float>(height));
    if (markup.isEmpty())
        return false;
    NSVGimage* scene = nsvgParse(markup.data(), "px", 96);
    if (!scene)
        return false;
    const usize count = static_cast<usize>(width) * height;
    NSVGrasterizer* rasterizer = hasSvgRasterBounds(*scene) ? nsvgCreateRasterizer() : nullptr;
    auto* pixels = rasterizer ? static_cast<u32*>(memory::tryAllocate(Pool::Image, count * sizeof(u32))) : nullptr;
    if (pixels) {
        auto* bytes = reinterpret_cast<u8*>(pixels);
        nsvgRasterize(rasterizer, scene, 0, 0, 1, bytes, static_cast<int>(width), static_cast<int>(height), static_cast<int>(width * 4));
        for (usize index = 0; index < count; ++index, bytes += 4) {
            const u32 alpha = bytes[3];
            const auto channel = [alpha](u32 value) { return (value * alpha + 127) / 255; };
            pixels[index] = (alpha << 24) | (channel(bytes[0]) << 16) | (channel(bytes[1]) << 8) | channel(bytes[2]);
        }
        bitmap = { pixels, width, height };
    }
    if (rasterizer)
        nsvgDeleteRasterizer(rasterizer);
    nsvgDelete(scene);
    return pixels != nullptr;
}

}
