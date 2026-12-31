#include "style/presentational_hints.h"

#include "css/color.h"
#include "css/svg_transform.h"

#include <stdio.h>
#include <string.h>

namespace mh::style {

namespace {

class HintWriter {
public:
    explicit HintWriter(Vector<char, Pool::Style>& output)
        : m_output(output)
    {
    }

    void raw(StringView text)
    {
        m_output.append(text.data(), text.length());
    }

    void declaration(StringView property, StringView value)
    {
        raw(property);
        raw(":");
        raw(value);
        raw(";");
    }

    void pixels(StringView property, double value)
    {
        char number[48];
        int length = snprintf(number, sizeof(number), "%gpx", value);
        declaration(property, StringView(number, static_cast<usize>(length)));
    }

    void color(StringView property, u32 rgb)
    {
        char text[16];
        int length = snprintf(text, sizeof(text), "#%06x", rgb & 0xffffff);
        declaration(property, StringView(text, static_cast<usize>(length)));
    }

    void url(StringView property, StringView location)
    {
        raw(property);
        raw(":url(\"");
        for (char c : location) {
            if (c == '"' || c == '\\' || c == '\n' || c == '\r')
                continue;
            m_output.push(c);
        }
        raw("\");");
    }

private:
    Vector<char, Pool::Style>& m_output;
};

StringView trimmed(StringView value)
{
    usize start = 0;
    usize end = value.length();
    while (start < end && isAsciiWhitespace(value[start]))
        ++start;
    while (end > start && isAsciiWhitespace(value[end - 1]))
        --end;
    return value.substring(start, end - start);
}

struct Dimension {
    double value;
    bool percent;
};

bool parseDimension(StringView text, Dimension& result, bool allowZero)
{
    StringView value = trimmed(text);
    usize index = 0;
    double number = 0;
    bool digits = false;
    while (index < value.length() && isAsciiDigit(value[index])) {
        number = number * 10 + (value[index] - '0');
        ++index;
        digits = true;
    }
    if (index < value.length() && value[index] == '.') {
        ++index;
        double scale = 0.1;
        while (index < value.length() && isAsciiDigit(value[index])) {
            number += (value[index] - '0') * scale;
            scale /= 10;
            ++index;
            digits = true;
        }
    }
    if (!digits)
        return false;
    result.value = number;
    result.percent = index < value.length() && value[index] == '%';
    return allowZero || number > 0;
}

bool parseInteger(StringView text, i32& result)
{
    StringView value = trimmed(text);
    usize index = 0;
    bool negative = false;
    if (index < value.length() && (value[index] == '-' || value[index] == '+')) {
        negative = value[index] == '-';
        ++index;
    }
    if (index >= value.length() || !isAsciiDigit(value[index]))
        return false;
    i64 number = 0;
    while (index < value.length() && isAsciiDigit(value[index])) {
        number = number * 10 + (value[index] - '0');
        if (number > 2147483647)
            number = 2147483647;
        ++index;
    }
    result = static_cast<i32>(negative ? -number : number);
    return true;
}

void writeDimension(HintWriter& writer, StringView property, const Dimension& dimension)
{
    if (dimension.percent) {
        char text[48];
        int length = snprintf(text, sizeof(text), "%g%%", dimension.value);
        writer.declaration(property, StringView(text, static_cast<usize>(length)));
    } else {
        writer.pixels(property, dimension.value);
    }
}

void dimensionAttribute(dom::Element* element, HintWriter& writer, StringView attribute, StringView property, bool allowZero)
{
    StringView value = dom::attribute(element, attribute);
    if (value.isEmpty())
        return;
    Dimension dimension;
    if (parseDimension(value, dimension, allowZero))
        writeDimension(writer, property, dimension);
}

void colorAttribute(dom::Element* element, HintWriter& writer, StringView attribute, StringView property)
{
    StringView value = dom::attribute(element, attribute);
    u32 rgb;
    if (!value.isEmpty() && parseLegacyColor(value, rgb))
        writer.color(property, rgb);
}

void backgroundAttribute(dom::Element* element, HintWriter& writer)
{
    StringView value = trimmed(dom::attribute(element, "background"));
    if (!value.isEmpty())
        writer.url("background-image", value);
}

void alignText(dom::Element* element, HintWriter& writer, bool block)
{
    StringView value = trimmed(dom::attribute(element, "align"));
    if (value.isEmpty())
        return;
    if (value.equalsIgnoringAsciiCase("left"))
        writer.declaration("text-align", block ? StringView("-webkit-left") : StringView("left"));
    else if (value.equalsIgnoringAsciiCase("right"))
        writer.declaration("text-align", block ? StringView("-webkit-right") : StringView("right"));
    else if (value.equalsIgnoringAsciiCase("center") || value.equalsIgnoringAsciiCase("middle"))
        writer.declaration("text-align", block ? StringView("-webkit-center") : StringView("center"));
    else if (value.equalsIgnoringAsciiCase("justify"))
        writer.declaration("text-align", "justify");
}

void verticalAlign(dom::Element* element, HintWriter& writer)
{
    StringView value = trimmed(dom::attribute(element, "valign"));
    if (value.isEmpty())
        return;
    if (value.equalsIgnoringAsciiCase("top"))
        writer.declaration("vertical-align", "top");
    else if (value.equalsIgnoringAsciiCase("middle") || value.equalsIgnoringAsciiCase("center"))
        writer.declaration("vertical-align", "middle");
    else if (value.equalsIgnoringAsciiCase("bottom"))
        writer.declaration("vertical-align", "bottom");
    else if (value.equalsIgnoringAsciiCase("baseline"))
        writer.declaration("vertical-align", "baseline");
}

void replacedAlign(dom::Element* element, HintWriter& writer)
{
    StringView value = trimmed(dom::attribute(element, "align"));
    if (value.isEmpty())
        return;
    if (value.equalsIgnoringAsciiCase("left"))
        writer.declaration("float", "left");
    else if (value.equalsIgnoringAsciiCase("right"))
        writer.declaration("float", "right");
    else if (value.equalsIgnoringAsciiCase("top") || value.equalsIgnoringAsciiCase("texttop"))
        writer.declaration("vertical-align", "top");
    else if (value.equalsIgnoringAsciiCase("middle") || value.equalsIgnoringAsciiCase("absmiddle") || value.equalsIgnoringAsciiCase("center"))
        writer.declaration("vertical-align", "middle");
    else if (value.equalsIgnoringAsciiCase("bottom") || value.equalsIgnoringAsciiCase("baseline") || value.equalsIgnoringAsciiCase("absbottom"))
        writer.declaration("vertical-align", value.equalsIgnoringAsciiCase("absbottom") ? StringView("bottom") : StringView("baseline"));
}

void spaceAttributes(dom::Element* element, HintWriter& writer)
{
    Dimension dimension;
    StringView horizontal = dom::attribute(element, "hspace");
    if (!horizontal.isEmpty() && parseDimension(horizontal, dimension, true)) {
        writeDimension(writer, "margin-left", dimension);
        writeDimension(writer, "margin-right", dimension);
    }
    StringView vertical = dom::attribute(element, "vspace");
    if (!vertical.isEmpty() && parseDimension(vertical, dimension, true)) {
        writeDimension(writer, "margin-top", dimension);
        writeDimension(writer, "margin-bottom", dimension);
    }
}

dom::Element* ancestorTable(dom::Element* element)
{
    for (dom::Element* current = dom::parentElement(element); current; current = dom::parentElement(current)) {
        if (dom::isHtml(current) && dom::tagId(current) == LXB_TAG_TABLE)
            return current;
    }
    return nullptr;
}

i32 tableBorder(dom::Element* table)
{
    if (!dom::hasAttribute(table, "border"))
        return -1;
    i32 border = 1;
    StringView value = dom::attribute(table, "border");
    if (!trimmed(value).isEmpty() && !parseInteger(value, border))
        border = 1;
    return border < 0 ? 0 : border;
}

void tableHints(dom::Element* element, HintWriter& writer)
{
    colorAttribute(element, writer, "bgcolor", "background-color");
    backgroundAttribute(element, writer);
    dimensionAttribute(element, writer, "width", "width", false);
    dimensionAttribute(element, writer, "height", "height", true);
    StringView spacing = dom::attribute(element, "cellspacing");
    Dimension dimension;
    if (!spacing.isEmpty() && parseDimension(spacing, dimension, true) && !dimension.percent)
        writer.pixels("border-spacing", dimension.value);
    StringView align = trimmed(dom::attribute(element, "align"));
    if (align.equalsIgnoringAsciiCase("left"))
        writer.declaration("float", "left");
    else if (align.equalsIgnoringAsciiCase("right"))
        writer.declaration("float", "right");
    else if (align.equalsIgnoringAsciiCase("center"))
        writer.declaration("margin-inline", "auto");
    i32 border = tableBorder(element);
    if (border > 0) {
        writer.pixels("border-width", border);
        writer.declaration("border-style", "outset");
    }
    colorAttribute(element, writer, "bordercolor", "border-color");
}

void cellHints(dom::Element* element, HintWriter& writer)
{
    colorAttribute(element, writer, "bgcolor", "background-color");
    backgroundAttribute(element, writer);
    dimensionAttribute(element, writer, "width", "width", false);
    dimensionAttribute(element, writer, "height", "height", false);
    alignText(element, writer, true);
    verticalAlign(element, writer);
    if (dom::hasAttribute(element, "nowrap")) {
        Dimension width;
        StringView value = dom::attribute(element, "width");
        if (value.isEmpty() || !parseDimension(value, width, false) || width.percent)
            writer.declaration("white-space", "nowrap");
    }
    dom::Element* table = ancestorTable(element);
    if (!table)
        return;
    StringView padding = dom::attribute(table, "cellpadding");
    Dimension dimension;
    if (!padding.isEmpty() && parseDimension(padding, dimension, true))
        writeDimension(writer, "padding", dimension);
    i32 border = tableBorder(table);
    if (border > 0)
        writer.declaration("border", "1px inset");
}

void fontHints(dom::Element* element, HintWriter& writer)
{
    colorAttribute(element, writer, "color", "color");
    StringView face = trimmed(dom::attribute(element, "face"));
    if (!face.isEmpty()) {
        bool safe = true;
        for (char c : face) {
            if (c == ';' || c == '{' || c == '}' || c == '!' || c == '\\')
                safe = false;
        }
        if (safe)
            writer.declaration("font-family", face);
    }
    StringView size = trimmed(dom::attribute(element, "size"));
    if (size.isEmpty())
        return;
    bool relative = size[0] == '+' || size[0] == '-';
    i32 value;
    if (!parseInteger(size, value))
        return;
    if (relative)
        value = 3 + value;
    if (value < 1)
        value = 1;
    if (value > 7)
        value = 7;
    static constexpr StringView kSizes[] = { "x-small", "small", "medium", "large", "x-large", "xx-large", "xxx-large" };
    writer.declaration("font-size", kSizes[value - 1]);
}

void horizontalRuleHints(dom::Element* element, HintWriter& writer)
{
    StringView align = trimmed(dom::attribute(element, "align"));
    if (align.equalsIgnoringAsciiCase("left")) {
        writer.declaration("margin-left", "0");
        writer.declaration("margin-right", "auto");
    } else if (align.equalsIgnoringAsciiCase("right")) {
        writer.declaration("margin-left", "auto");
        writer.declaration("margin-right", "0");
    }
    dimensionAttribute(element, writer, "width", "width", false);
    StringView colorText = dom::attribute(element, "color");
    u32 rgb;
    bool hasColor = !colorText.isEmpty() && parseLegacyColor(colorText, rgb);
    bool noShade = dom::hasAttribute(element, "noshade");
    if (hasColor || noShade) {
        writer.declaration("border-style", "solid");
        if (hasColor) {
            writer.color("border-color", rgb);
            writer.color("background-color", rgb);
        } else {
            writer.declaration("border-color", "gray");
            writer.declaration("background-color", "gray");
        }
    }
    StringView sizeText = dom::attribute(element, "size");
    i32 size;
    if (!sizeText.isEmpty() && parseInteger(sizeText, size) && size >= 1) {
        if (size == 1 && !hasColor && !noShade)
            writer.declaration("border-bottom-width", "0");
        else
            writer.pixels("height", size - 2 > 0 ? size - 2 : 0);
    }
}

void listTypeHint(dom::Element* element, HintWriter& writer, bool ordered)
{
    StringView type = trimmed(dom::attribute(element, "type"));
    if (type.isEmpty())
        return;
    if (type == StringView("1"))
        writer.declaration("list-style-type", "decimal");
    else if (type == StringView("a"))
        writer.declaration("list-style-type", "lower-alpha");
    else if (type == StringView("A"))
        writer.declaration("list-style-type", "upper-alpha");
    else if (type == StringView("i"))
        writer.declaration("list-style-type", "lower-roman");
    else if (type == StringView("I"))
        writer.declaration("list-style-type", "upper-roman");
    else if (!ordered && type.equalsIgnoringAsciiCase("disc"))
        writer.declaration("list-style-type", "disc");
    else if (!ordered && type.equalsIgnoringAsciiCase("circle"))
        writer.declaration("list-style-type", "circle");
    else if (!ordered && (type.equalsIgnoringAsciiCase("square") || type.equalsIgnoringAsciiCase("none")))
        writer.declaration("list-style-type", type.equalsIgnoringAsciiCase("none") ? StringView("none") : StringView("square"));
}

bool isSvgPresentationAttribute(StringView name)
{
    static constexpr StringView kNames[] = {
        "x", "y", "width", "height", "cx", "cy", "r", "rx", "ry",
        "alignment-baseline", "baseline-shift", "clip-path", "clip-rule", "color", "color-interpolation", "color-interpolation-filters",
        "cursor", "direction", "display", "dominant-baseline", "fill", "fill-opacity", "fill-rule", "filter", "flood-color",
        "flood-opacity", "font-family", "font-size", "font-size-adjust", "font-stretch", "font-style", "font-variant", "font-weight",
        "image-rendering", "letter-spacing", "lighting-color", "marker-end", "marker-mid", "marker-start", "mask", "mask-type", "opacity",
        "overflow", "paint-order", "pointer-events", "shape-rendering", "stop-color", "stop-opacity", "stroke", "stroke-dasharray",
        "stroke-dashoffset", "stroke-linecap", "stroke-linejoin", "stroke-miterlimit", "stroke-opacity", "stroke-width", "text-anchor",
        "text-decoration", "text-overflow", "text-rendering", "transform-origin", "unicode-bidi", "vector-effect", "visibility",
        "white-space", "word-spacing", "writing-mode",
    };
    for (StringView candidate : kNames) {
        if (name == candidate)
            return true;
    }
    return false;
}

bool svgUnitlessLength(StringView text)
{
    usize offset = 0;
    auto sign = [&] {
        if (offset < text.length() && (text[offset] == '+' || text[offset] == '-'))
            ++offset;
    };
    auto digits = [&] {
        const usize start = offset;
        while (offset < text.length() && isAsciiDigit(text[offset]))
            ++offset;
        return offset != start;
    };
    sign();
    bool number = digits();
    if (offset < text.length() && text[offset] == '.') {
        ++offset;
        number = digits() || number;
    }
    if (number && offset < text.length() && asciiToLower(text[offset]) == 'e') {
        ++offset;
        sign();
        number = digits();
    }
    return number && offset == text.length();
}

bool acceptsSvgGeometry(StringView local)
{
    return local == StringView("svg") || local == StringView("rect") || local == StringView("image") || local == StringView("foreignObject") || local == StringView("use") || local == StringView("symbol") || local == StringView("pattern") || local == StringView("mask") || local == StringView("filter");
}

void svgHints(dom::Element* element, HintWriter& writer, HintWriter& geometryWriter)
{
    if (element->node.parent && element->node.parent->ns == LXB_NS_SVG) {
        writer.declaration("transform-origin", "0 0");
        if (dom::tagId(element) == LXB_TAG_SVG)
            writer.declaration("overflow", "hidden");
    }
    lxb_dom_attr_t* attribute = lxb_dom_element_first_attribute(element);
    while (attribute) {
        size_t nameLength = 0;
        const lxb_char_t* name = lxb_dom_attr_qualified_name(attribute, &nameLength);
        size_t valueLength = 0;
        const lxb_char_t* value = lxb_dom_attr_value(attribute, &valueLength);
        StringView attributeName(reinterpret_cast<const char*>(name), nameLength);
        if (name && value && attributeName == "transform" && valueLength) {
            PlaneTransform matrix;
            if (css::parseSvgTransform(StringView(reinterpret_cast<const char*>(value), valueLength), matrix)) {
                char text[160];
                const int length = snprintf(text, sizeof(text), "matrix(%.9g,%.9g,%.9g,%.9g,%.9g,%.9g)",
                    matrix.a, matrix.b, matrix.c, matrix.d, matrix.e, matrix.f);
                if (length > 0 && static_cast<usize>(length) < sizeof(text))
                    geometryWriter.declaration("transform", StringView(text, length));
            }
        }
        if (name && value && isSvgPresentationAttribute(attributeName)) {
            StringView text(reinterpret_cast<const char*>(value), valueLength);
            bool safe = true;
            for (char c : text) {
                if (c == ';' || c == '{' || c == '}' || c == '!')
                    safe = false;
            }
            bool geometry = attributeName == StringView("width") || attributeName == StringView("height") || attributeName == StringView("x") || attributeName == StringView("y");
            if (safe && (!geometry || acceptsSvgGeometry(dom::localName(element)))) {
                const auto unitless = text.trimmedAsciiWhitespace();
                const bool length = geometry || attributeName == "cx" || attributeName == "cy" || attributeName == "r" ||
                    attributeName == "rx" || attributeName == "ry";
                HintWriter& output = length ? geometryWriter : writer;
                if (length && svgUnitlessLength(unitless)) {
                    output.raw(attributeName);
                    output.raw(":");
                    output.raw(unitless);
                    output.raw("px;");
                } else {
                    output.declaration(attributeName, text);
                }
            }
        }
        attribute = lxb_dom_element_next_attribute(attribute);
    }
}

}

bool isSvgDrawingAttribute(StringView name)
{
    static constexpr StringView kShapeNames[] = { "d", "points", "transform", "x1", "y1", "x2", "y2", "offset" };
    for (StringView candidate : kShapeNames) {
        if (name == candidate)
            return true;
    }
    return isSvgPresentationAttribute(name);
}

bool parseLegacyColor(StringView input, u32& rgb)
{
    StringView value = trimmed(input);
    if (value.isEmpty() || value.equalsIgnoringAsciiCase("transparent"))
        return false;
    u32 named;
    if (css::namedColor(value, named)) {
        rgb = named >> 8;
        return true;
    }
    auto hex = [](char c) -> int {
        if (c >= '0' && c <= '9')
            return c - '0';
        char lower = asciiToLower(c);
        return lower >= 'a' && lower <= 'f' ? lower - 'a' + 10 : -1;
    };
    if (value.length() == 4 && value[0] == '#' && hex(value[1]) >= 0 && hex(value[2]) >= 0 && hex(value[3]) >= 0) {
        rgb = static_cast<u32>(hex(value[1]) * 17) << 16 | static_cast<u32>(hex(value[2]) * 17) << 8 | static_cast<u32>(hex(value[3]) * 17);
        return true;
    }
    char digits[132];
    usize length = 0;
    for (usize index = 0; index < value.length() && length < 128; ++index) {
        u8 c = static_cast<u8>(value[index]);
        if (c >= 0xf0) {
            digits[length++] = '0';
            if (length < 128)
                digits[length++] = '0';
            index += 3;
            continue;
        }
        if (c >= 0x80) {
            digits[length++] = '0';
            index += c >= 0xe0 ? 2 : 1;
            continue;
        }
        digits[length++] = static_cast<char>(c);
    }
    usize start = 0;
    if (length && digits[0] == '#')
        start = 1;
    char clean[132];
    usize count = 0;
    for (usize index = start; index < length; ++index)
        clean[count++] = hex(digits[index]) >= 0 ? digits[index] : '0';
    while (count == 0 || count % 3)
        clean[count++] = '0';
    usize part = count / 3;
    const char* components[3] = { clean, clean + part, clean + part * 2 };
    usize size = part;
    usize skip = 0;
    if (size > 8) {
        skip = size - 8;
        size = 8;
    }
    while (size > 2 && components[0][skip] == '0' && components[1][skip] == '0' && components[2][skip] == '0') {
        ++skip;
        --size;
    }
    if (size > 2)
        size = 2;
    u32 channels[3];
    for (u32 index = 0; index < 3; ++index) {
        u32 channel = 0;
        for (usize position = 0; position < size; ++position)
            channel = channel * 16 + static_cast<u32>(hex(components[index][skip + position]));
        channels[index] = channel;
    }
    rgb = channels[0] << 16 | channels[1] << 8 | channels[2];
    return true;
}

bool isSafeMetaColorScheme(StringView text)
{
    if (text.isEmpty() || text.length() > 128)
        return false;
    for (char c : text) {
        if (c == ';' || c == '{' || c == '}' || c == ':' || c == '\r' || c == '\n' || c == '\0')
            return false;
    }
    return true;
}

void htmlColorSchemeHint(dom::Element* root, HintWriter& writer)
{
    if (dom::parentElement(root))
        return;
    for (dom::Node* top = root->node.first_child; top; top = top->next) {
        if (!dom::isElement(top))
            continue;
        dom::Element* topEl = dom::asElement(top);
        if (!dom::isHtml(topEl))
            continue;
        u32 tag = dom::tagId(topEl);
        if (tag == LXB_TAG_META) {
            if (dom::attribute(topEl, "name").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("color-scheme")) {
                StringView content = dom::attribute(topEl, "content").trimmedAsciiWhitespace();
                if (isSafeMetaColorScheme(content)) {
                    writer.declaration("color-scheme", content);
                    return;
                }
            }
        } else if (tag == LXB_TAG_HEAD) {
            for (dom::Node* metaNode = top->first_child; metaNode; metaNode = metaNode->next) {
                if (!dom::isElement(metaNode))
                    continue;
                dom::Element* metaEl = dom::asElement(metaNode);
                if (dom::isHtml(metaEl) && dom::tagId(metaEl) == LXB_TAG_META
                    && dom::attribute(metaEl, "name").trimmedAsciiWhitespace().equalsIgnoringAsciiCase("color-scheme")) {
                    StringView content = dom::attribute(metaEl, "content").trimmedAsciiWhitespace();
                    if (isSafeMetaColorScheme(content)) {
                        writer.declaration("color-scheme", content);
                        return;
                    }
                }
            }
        }
    }
}

void buildPresentationalHints(dom::Element* element, Vector<char, Pool::Style>& hints, Vector<char, Pool::Style>& geometryHints)
{
    HintWriter writer(hints);
    if (element->node.ns == LXB_NS_SVG) {
        HintWriter geometryWriter(geometryHints);
        svgHints(element, writer, geometryWriter);
        return;
    }
    if (!dom::isHtml(element))
        return;
    switch (dom::tagId(element)) {
    case LXB_TAG_HTML:
        htmlColorSchemeHint(element, writer);
        break;
    case LXB_TAG_BODY:
        colorAttribute(element, writer, "bgcolor", "background-color");
        colorAttribute(element, writer, "text", "color");
        backgroundAttribute(element, writer);
        break;
    case LXB_TAG_TABLE:
        tableHints(element, writer);
        break;
    case LXB_TAG_TD:
    case LXB_TAG_TH:
        cellHints(element, writer);
        break;
    case LXB_TAG_TR:
    case LXB_TAG_THEAD:
    case LXB_TAG_TBODY:
    case LXB_TAG_TFOOT:
        colorAttribute(element, writer, "bgcolor", "background-color");
        backgroundAttribute(element, writer);
        dimensionAttribute(element, writer, "height", "height", false);
        alignText(element, writer, true);
        verticalAlign(element, writer);
        break;
    case LXB_TAG_COL:
    case LXB_TAG_COLGROUP:
        dimensionAttribute(element, writer, "width", "width", false);
        break;
    case LXB_TAG_CAPTION: {
        StringView align = trimmed(dom::attribute(element, "align"));
        if (align.equalsIgnoringAsciiCase("bottom"))
            writer.declaration("caption-side", "bottom");
        else
            alignText(element, writer, false);
        break;
    }
    case LXB_TAG_IMG:
    case LXB_TAG_OBJECT:
    case LXB_TAG_EMBED:
    case LXB_TAG_IFRAME:
    case LXB_TAG_VIDEO:
    case LXB_TAG_INPUT: {
        u32 tag = dom::tagId(element);
        if (tag == LXB_TAG_INPUT && !dom::attribute(element, "type").equalsIgnoringAsciiCase("image"))
            break;
        dimensionAttribute(element, writer, "width", "width", true);
        dimensionAttribute(element, writer, "height", "height", true);
        if (tag != LXB_TAG_VIDEO) {
            spaceAttributes(element, writer);
            replacedAlign(element, writer);
        }
        if (tag == LXB_TAG_IMG || tag == LXB_TAG_OBJECT) {
            StringView border = dom::attribute(element, "border");
            Dimension dimension;
            if (!border.isEmpty() && parseDimension(border, dimension, true) && !dimension.percent) {
                writer.pixels("border-width", dimension.value);
                writer.declaration("border-style", "solid");
            }
        }
        if (tag == LXB_TAG_IFRAME) {
            StringView frame = trimmed(dom::attribute(element, "frameborder"));
            if (frame == StringView("0") || frame.equalsIgnoringAsciiCase("no"))
                writer.declaration("border", "none");
        }
        break;
    }
    case LXB_TAG_FONT:
        fontHints(element, writer);
        break;
    case LXB_TAG_HR:
        horizontalRuleHints(element, writer);
        break;
    case LXB_TAG_DIV:
    case LXB_TAG_P:
    case LXB_TAG_H1:
    case LXB_TAG_H2:
    case LXB_TAG_H3:
    case LXB_TAG_H4:
    case LXB_TAG_H5:
    case LXB_TAG_H6:
    case LXB_TAG_LEGEND:
        alignText(element, writer, true);
        break;
    case LXB_TAG_OL:
        listTypeHint(element, writer, true);
        break;
    case LXB_TAG_UL:
    case LXB_TAG_LI:
        listTypeHint(element, writer, false);
        break;
    case LXB_TAG_PRE:
        if (dom::hasAttribute(element, "wrap"))
            writer.declaration("white-space", "pre-wrap");
        break;
    case LXB_TAG_TEXTAREA: {
        StringView wrap = trimmed(dom::attribute(element, "wrap"));
        if (wrap.equalsIgnoringAsciiCase("off"))
            writer.declaration("white-space", "pre");
        break;
    }
    case LXB_TAG_MARQUEE:
        colorAttribute(element, writer, "bgcolor", "background-color");
        dimensionAttribute(element, writer, "width", "width", false);
        dimensionAttribute(element, writer, "height", "height", false);
        spaceAttributes(element, writer);
        break;
    default:
        break;
    }
}

}
