#include "page/viewport.h"

namespace mh::page {

namespace {

bool isSeparator(char c)
{
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' || c == ',' || c == ';' || c == '=';
}

bool isPairSeparator(char c)
{
    return c == ',' || c == ';';
}

float parseNumber(StringView value, bool& valid)
{
    usize index = 0;
    bool negative = false;
    if (index < value.length() && (value[index] == '-' || value[index] == '+'))
        negative = value[index++] == '-';
    float result = 0;
    bool digits = false;
    while (index < value.length() && value[index] >= '0' && value[index] <= '9') {
        result = result * 10 + static_cast<float>(value[index++] - '0');
        digits = true;
    }
    if (index < value.length() && value[index] == '.') {
        ++index;
        float scale = 0.1f;
        while (index < value.length() && value[index] >= '0' && value[index] <= '9') {
            result += static_cast<float>(value[index++] - '0') * scale;
            scale *= 0.1f;
            digits = true;
        }
    }
    valid = digits;
    return negative ? -result : result;
}

float clampScale(float value)
{
    if (value < 0.1f)
        return 0.1f;
    if (value > 10)
        return 10;
    return value;
}

float scaleValue(StringView value)
{
    if (value.equalsIgnoringAsciiCase("yes"))
        return 1;
    if (value.equalsIgnoringAsciiCase("no"))
        return 0.1f;
    if (value.equalsIgnoringAsciiCase("device-width") || value.equalsIgnoringAsciiCase("device-height"))
        return 10;
    bool valid = false;
    float number = parseNumber(value, valid);
    if (!valid || number < 0)
        return 0;
    return clampScale(number);
}

void apply(StringView key, StringView value, ViewportDescription& description)
{
    if (key.equalsIgnoringAsciiCase("width")) {
        if (value.equalsIgnoringAsciiCase("device-width")) {
            description.deviceWidth = true;
            description.width = 0;
            return;
        }
        if (value.equalsIgnoringAsciiCase("device-height"))
            return;
        bool valid = false;
        float number = parseNumber(value, valid);
        if (valid && number > 0) {
            description.deviceWidth = false;
            description.width = number < 1 ? 1 : (number > 10000 ? 10000 : number);
        }
        return;
    }
    if (key.equalsIgnoringAsciiCase("initial-scale")) {
        description.initialScale = scaleValue(value);
        return;
    }
    if (key.equalsIgnoringAsciiCase("minimum-scale")) {
        description.minimumScale = scaleValue(value);
        return;
    }
    if (key.equalsIgnoringAsciiCase("maximum-scale")) {
        description.maximumScale = scaleValue(value);
        return;
    }
    if (key.equalsIgnoringAsciiCase("user-scalable")) {
        if (value.equalsIgnoringAsciiCase("no") || value.equalsIgnoringAsciiCase("0")) {
            description.userScalable = false;
            return;
        }
        bool valid = false;
        float number = parseNumber(value, valid);
        description.userScalable = !valid || number >= 1 || number <= -1;
    }
}

}

void parseViewportContent(StringView content, ViewportDescription& description)
{
    description.present = true;
    usize index = 0;
    usize length = content.length();
    while (index < length) {
        while (index < length && isSeparator(content[index]))
            ++index;
        usize keyStart = index;
        while (index < length && !isSeparator(content[index]))
            ++index;
        StringView key = content.substring(keyStart, index - keyStart);
        while (index < length && !isPairSeparator(content[index]) && content[index] != '=' && isSeparator(content[index]))
            ++index;
        StringView value;
        if (index < length && content[index] == '=') {
            ++index;
            while (index < length && isSeparator(content[index]) && !isPairSeparator(content[index]))
                ++index;
            usize valueStart = index;
            while (index < length && !isSeparator(content[index]))
                ++index;
            value = content.substring(valueStart, index - valueStart);
        }
        if (!key.isEmpty())
            apply(key, value, description);
    }
}

float viewportLayoutWidth(const ViewportDescription& description, const Screen& screen)
{
    if (!description.present)
        return kDesktopLayoutWidth;
    float width = 0;
    if (description.deviceWidth)
        width = screen.width;
    else if (description.width > 0)
        width = description.width;
    if (description.initialScale > 0) {
        float fromScale = screen.width / description.initialScale;
        if (width < fromScale)
            width = fromScale;
    }
    if (width <= 0)
        width = kDesktopLayoutWidth;
    return width;
}

ViewportGeometry resolveViewport(const ViewportDescription& description, const Screen& screen, float contentWidth)
{
    ViewportGeometry geometry {};
    geometry.layoutWidth = viewportLayoutWidth(description, screen);
    float fitWidth = contentWidth > geometry.layoutWidth ? contentWidth : geometry.layoutWidth;
    float fit = screen.width / fitWidth;
    geometry.minimumScale = description.minimumScale > fit ? description.minimumScale : fit;
    geometry.maximumScale = description.maximumScale > 0 ? description.maximumScale : 5;
    if (geometry.maximumScale < geometry.minimumScale)
        geometry.maximumScale = geometry.minimumScale;
    float initial = description.initialScale > 0 ? description.initialScale : fit;
    if (initial < geometry.minimumScale)
        initial = geometry.minimumScale;
    if (initial > geometry.maximumScale)
        initial = geometry.maximumScale;
    geometry.initialScale = initial;
    if (!description.userScalable)
        geometry.minimumScale = geometry.maximumScale = initial;
    geometry.layoutHeight = screen.height / (screen.width / geometry.layoutWidth);
    return geometry;
}

}
