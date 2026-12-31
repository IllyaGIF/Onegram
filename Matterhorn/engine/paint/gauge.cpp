#include "paint/gauge.h"

#include "dom/form_control.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

namespace mh::paint {

using style::Keyword;

namespace {

constexpr u32 kAccent = 0x0075ffff;
constexpr u32 kTrack = 0xefefefff;
constexpr u32 kEdge = 0xb2b2b2ff;
constexpr u32 kGood = 0x107c10ff;
constexpr u32 kAverage = 0xffb900ff;
constexpr u32 kPoor = 0xd83b01ff;
constexpr u32 kDisabled = 0xcbcbcbff;
constexpr u32 kFaded = 0xd2d2d2ff;
constexpr float kThumb = 16;
constexpr float kSliderTrack = 8;

double numberFrom(StringView text, double fallback)
{
    char digits[64];
    if (text.isEmpty() || text.length() >= sizeof(digits))
        return fallback;
    memcpy(digits, text.data(), text.length());
    digits[text.length()] = 0;
    char* end = digits;
    const double value = strtod(digits, &end);
    return end == digits || !isfinite(value) ? fallback : value;
}

double numberOf(dom::Element* element, StringView name, double fallback)
{
    return numberFrom(dom::attribute(element, name), fallback);
}

double fractionOf(double value, double low, double high)
{
    return high > low ? clamp((value - low) / (high - low), 0.0, 1.0) : 0;
}

struct Bar {
    DisplayList& list;
    Rect rect;
    bool vertical;
    bool reversed;
    float line;

    float length() const { return vertical ? rect.height : rect.width; }
    float breadth() const { return vertical ? rect.width : rect.height; }

    Rect part(float amount) const
    {
        const float start = reversed ? length() - amount : 0;
        return vertical ? Rect { rect.x, rect.y + start, rect.width, amount } : Rect { rect.x + start, rect.y, amount, rect.height };
    }

    void draw(float amount, u32 fill, u32 edge) const
    {
        const float radius = breadth() / 2, inside = fmaxf(0, radius - line);
        const Radii outer { radius, radius, radius, radius, radius, radius, radius, radius };
        const Radii inner { inside, inside, inside, inside, inside, inside, inside, inside };
        list.fillRoundedRect(rect, outer, kTrack);
        if (amount > 0) {
            list.pushClip(part(amount));
            list.fillRoundedRect(rect, outer, fill);
            list.popClip();
        }
        list.fillRing(rect, outer, outset(rect, -line, -line), inner, edge);
    }
};

Rect centered(const Rect& content, float breadth, bool vertical)
{
    return vertical ? Rect { content.x + (content.width - breadth) / 2, content.y, breadth, content.height }
        : Rect { content.x, content.y + (content.height - breadth) / 2, content.width, breadth };
}

double sliderFraction(dom::Element* element)
{
    const double low = numberOf(element, "min", 0);
    const double high = fmax(low, numberOf(element, "max", 100));
    Vector<char> text;
    dom::formControlValue(element, text);
    double value = clamp(numberFrom({ text.data(), text.size() }, (low + high) / 2), low, high);
    if (!dom::attribute(element, "step").equalsIgnoringAsciiCase("any")) {
        const double requested = numberOf(element, "step", 1), step = requested > 0 ? requested : 1;
        value = low + floor((value - low) / step + 0.5) * step;
        if (value > high)
            value -= step;
    }
    return fractionOf(value, low, high);
}

bool isRestyled(const style::ComputedStyle& style)
{
    const style::Value* image = style.background().backgroundImage.get();
    return (style.background().backgroundColor.resolve(style.color()) & 0xff) || (image && !image->isKeyword());
}

u32 meterColor(double value, double low, double high, double optimum)
{
    if (optimum >= low && optimum <= high)
        return value >= low && value <= high ? kGood : kAverage;
    if (optimum < low)
        return value <= low ? kGood : value <= high ? kAverage : kPoor;
    return value >= high ? kGood : value >= low ? kAverage : kPoor;
}

}

bool isGauge(dom::Element* element)
{
    if (!dom::isHtml(element))
        return false;
    const u32 tag = dom::tagId(element);
    return tag == LXB_TAG_PROGRESS || tag == LXB_TAG_METER
        || (tag == LXB_TAG_INPUT && dom::attribute(element, "type").equalsIgnoringAsciiCase("range"));
}

void paintGauge(DisplayList& list, dom::Element* element, const style::ComputedStyle& style, const Rect& content, float deviceScale)
{
    if (content.isEmpty())
        return;
    const Keyword mode = style.text().writingMode;
    const bool vertical = mode != Keyword::HorizontalTb && mode != Keyword::Invalid;
    const u32 tag = dom::tagId(element);
    const bool plain = style.rare().appearance == Keyword::None || (tag != LXB_TAG_INPUT && isRestyled(style));
    const float line = fmaxf(1, floorf(deviceScale)) / deviceScale;
    const style::StyleColor& chosen = style.text().accentColor;
    const u32 accent = chosen.kind == style::ColorKind::Auto ? kAccent : chosen.resolve(style.color());
    if (tag == LXB_TAG_INPUT) {
        const bool disabled = dom::formControlDisabled(element);
        const Bar bar { list, centered(content, kSliderTrack, vertical), vertical, style.rightToLeft(), line };
        const float travel = fmaxf(0, bar.length() - kThumb);
        const float position = kThumb / 2 + travel * static_cast<float>(sliderFraction(element));
        const u32 fill = disabled ? kDisabled : accent;
        if (!plain)
            bar.draw(position, fill, disabled ? kFaded : kEdge);
        const float along = bar.reversed ? bar.length() - position : position;
        const float x = vertical ? content.x + content.width / 2 : content.x + along;
        const float y = vertical ? content.y + along : content.y + content.height / 2;
        const float radius = kThumb / 2;
        list.fillRoundedRect({ x - radius, y - radius, kThumb, kThumb }, { radius, radius, radius, radius, radius, radius, radius, radius }, fill);
        return;
    }
    double fraction = 0.2;
    u32 fill = accent;
    if (tag == LXB_TAG_PROGRESS) {
        const double requested = numberOf(element, "max", 1), high = requested > 0 ? requested : 1;
        if (dom::hasAttribute(element, "value"))
            fraction = fractionOf(numberOf(element, "value", 0), 0, high);
    } else {
        const double minimum = numberOf(element, "min", 0), maximum = fmax(minimum, numberOf(element, "max", 1));
        const double value = clamp(numberOf(element, "value", 0), minimum, maximum);
        const double low = clamp(numberOf(element, "low", minimum), minimum, maximum);
        const double high = clamp(numberOf(element, "high", maximum), low, maximum);
        fraction = fractionOf(value, minimum, maximum);
        fill = meterColor(value, low, high, clamp(numberOf(element, "optimum", (minimum + maximum) / 2), minimum, maximum));
    }
    if (plain) {
        const Bar bar { list, content, vertical, style.rightToLeft(), line };
        list.fillRect(content, 0x808080ff);
        list.fillRect(bar.part(bar.length() * static_cast<float>(fraction)), tag == LXB_TAG_PROGRESS ? 0x008000ff : fill);
        return;
    }
    const float breadth = (vertical ? content.width : content.height) / 2;
    const Bar bar { list, centered(content, breadth, vertical), vertical, style.rightToLeft(), line };
    bar.draw(bar.length() * static_cast<float>(fraction), fill, tag == LXB_TAG_PROGRESS ? kEdge : kDisabled);
}

}
