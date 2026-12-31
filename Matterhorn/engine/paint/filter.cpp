#include "paint/filter.h"

#include "css/color.h"
#include "paint/style_values.h"

#include <math.h>

namespace mh::paint {

using css::ValueKind;
using style::Keyword;
using style::Value;

namespace {

constexpr float kMaximumFactor = 1000;

float amountOf(const Value& value)
{
    if (value.kind == ValueKind::Dimension && value.unit == css::Unit::Percent)
        return value.number / 100;
    return lengthOf(value, 1);
}

bool readShadow(const Value& value, u32 currentColor, Arena& scratch, TextShadow& shadow)
{
    if (value.kind != ValueKind::List || value.count != 4)
        return false;
    const Value* parts = value.items();
    shadow = { lengthOf(parts[0], 0), lengthOf(parts[1], 0), fmaxf(0, lengthOf(parts[2], 0)) / 2,
        parts[3].isEmpty() ? currentColor : css::resolveColor(parts[3], { currentColor, false }, scratch) };
    return shadow.color & 0xff;
}

FilterStep tone(float scale, float offset)
{
    scale = fminf(scale, kMaximumFactor);
    return { FilterKind::Color, 0, { scale, 0, 0, offset, 0, scale, 0, offset, 0, 0, scale, offset, 1 } };
}

FilterStep mixture(const float (&base)[9], const float (&varied)[9], float amount)
{
    FilterStep step { FilterKind::Color, 0, {} };
    for (u32 index = 0; index < 9; ++index)
        step.values[index + index / 3] = base[index] + varied[index] * amount;
    step.values[12] = 1;
    return step;
}

FilterStep hueRotation(float degrees)
{
    const float angle = degrees * kPi / 180, c = cosf(angle), s = sinf(angle);
    return { FilterKind::Color, 0, {
        0.213f + c * 0.787f - s * 0.213f, 0.715f - c * 0.715f - s * 0.715f, 0.072f - c * 0.072f + s * 0.928f, 0,
        0.213f - c * 0.213f + s * 0.143f, 0.715f + c * 0.285f + s * 0.140f, 0.072f - c * 0.072f - s * 0.283f, 0,
        0.213f - c * 0.213f - s * 0.787f, 0.715f - c * 0.715f + s * 0.715f, 0.072f + c * 0.928f + s * 0.072f, 0, 1 } };
}

bool readStep(const Value& function, u32 currentColor, Arena& scratch, FilterStep& step)
{
    static constexpr float identity[9] = { 1, 0, 0, 0, 1, 0, 0, 0, 1 };
    static constexpr float gray[9] = { 0.2126f - 1, 0.7152f, 0.0722f, 0.2126f, 0.7152f - 1, 0.0722f, 0.2126f, 0.7152f, 0.0722f - 1 };
    static constexpr float sepia[9] = { 0.393f - 1, 0.769f, 0.189f, 0.349f, 0.686f - 1, 0.168f, 0.272f, 0.534f, 0.131f - 1 };
    static constexpr float luminance[9] = { 0.213f, 0.715f, 0.072f, 0.213f, 0.715f, 0.072f, 0.213f, 0.715f, 0.072f };
    static constexpr float chroma[9] = { 0.787f, -0.715f, -0.072f, -0.213f, 0.285f, -0.072f, -0.213f, -0.715f, 0.928f };
    if (function.kind != ValueKind::Function || function.count != 1)
        return false;
    const Value& argument = function.items()[0];
    const float amount = amountOf(argument);
    switch (function.functionName()) {
    case Keyword::Blur:
        step = { FilterKind::Blur, 0, { fmaxf(0, lengthOf(argument, 0)) } };
        return step.values[0] > 0;
    case Keyword::Brightness:
        step = tone(amount, 0);
        return amount != 1;
    case Keyword::Contrast:
        step = tone(amount, (1 - fminf(amount, kMaximumFactor)) / 2);
        return amount != 1;
    case Keyword::Invert:
        step = tone(1 - 2 * fminf(amount, 1), fminf(amount, 1));
        return amount > 0;
    case Keyword::Grayscale:
        step = mixture(identity, gray, fminf(amount, 1));
        return amount > 0;
    case Keyword::Sepia:
        step = mixture(identity, sepia, fminf(amount, 1));
        return amount > 0;
    case Keyword::Saturate:
        step = mixture(luminance, chroma, fminf(amount, kMaximumFactor));
        return amount != 1;
    case Keyword::HueRotate:
        step = hueRotation(degreesOf(argument));
        return degreesOf(argument) != 0;
    case Keyword::Opacity:
        step = tone(1, 0);
        step.values[12] = fminf(amount, 1);
        return amount < 1;
    case Keyword::DropShadow: {
        TextShadow shadow;
        if (!readShadow(argument, currentColor, scratch, shadow))
            return false;
        step = { FilterKind::DropShadow, shadow.color, { shadow.sigma * 2, shadow.x, shadow.y } };
        return true;
    }
    default:
        return false;
    }
}

}

void collectFilterSteps(const style::ComputedStyle& style, Arena& scratch, FilterSteps& steps)
{
    const Value* root = style.visual().filter.get();
    if (!root || root->isKeyword())
        return;
    const u32 count = root->kind == ValueKind::List ? root->count : 1;
    const Value* functions = root->kind == ValueKind::List ? root->items() : root;
    for (u32 index = 0; index < count; ++index) {
        FilterStep step;
        if (readStep(functions[index], style.color(), scratch, step))
            steps.push(step);
    }
}

void collectTextShadows(const style::ComputedStyle& style, Arena& scratch, Vector<TextShadow, Pool::Raster>& shadows)
{
    const style::TreeRef& tree = style.text().textShadow;
    const Value* root = tree.get();
    if (!root || root->isKeyword())
        return;
    for (u32 index = layerCount(tree); index > 0; --index) {
        TextShadow shadow;
        if (readShadow(*layerValue(tree, index - 1), style.color(), scratch, shadow))
            shadows.push(shadow);
    }
}

}
