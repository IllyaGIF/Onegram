#include "paint/box_background.h"

#include "base/utility.h"
#include "css/color.h"
#include "css/path_data.h"

#include <math.h>

namespace mh::paint {

using css::Gradient;
using css::GradientKind;
using css::Unit;
using css::ValueKind;
using style::Keyword;
using style::Value;

namespace {

constexpr usize kMaximumEntries = 96;
constexpr usize kMaximumBytes = 4u << 20;
constexpr u32 kMaximumStops = 66;
constexpr u32 kRampSize = 512;
constexpr float kMaximumPlane = 256;
constexpr float kMaximumStrip = 1024;
constexpr float kMinimumTile = 128;
constexpr float kMaximumShadow = 512;
constexpr float kStretch = 4;
constexpr u32 kSubRows = 4;
constexpr u32 kRowCoverage = 1023;
constexpr u32 kFullCoverage = kSubRows * kRowCoverage;
constexpr float kPi = 3.14159265358979f;

float lengthOf(const Value& value, float basis)
{
    if (value.kind == ValueKind::Dimension)
        return value.unit == Unit::Percent ? basis * value.number / 100 : value.number;
    if (value.kind == ValueKind::Calc)
        return style::evaluateCalcNode(static_cast<const css::CalcValue*>(value.pointer)->root, basis);
    return value.kind == ValueKind::Number ? value.number : 0;
}

float degreesOf(const Value& value)
{
    if (value.kind == ValueKind::Dimension) {
        switch (value.unit) {
        case Unit::Rad:
            return value.number * 180 / kPi;
        case Unit::Grad:
            return value.number * 0.9f;
        case Unit::Turn:
            return value.number * 360;
        case Unit::Percent:
            return value.number * 3.6f;
        default:
            return value.number;
        }
    }
    return lengthOf(value, 360);
}

const Value* layerValue(const style::TreeRef& tree, u32 layer)
{
    const Value* root = tree.get();
    if (!root || root->kind != ValueKind::List || root->separator() != css::ListSeparator::Comma)
        return root;
    return root->count ? &root->items()[layer % root->count] : nullptr;
}

u32 layerCount(const style::TreeRef& tree)
{
    const Value* root = tree.get();
    if (!root)
        return 0;
    return root->kind == ValueKind::List && root->separator() == css::ListSeparator::Comma ? root->count : 1;
}

Keyword layerKeyword(const style::TreeRef& tree, u32 layer, Keyword fallback)
{
    const Value* value = layerValue(tree, layer);
    return value && value->isKeyword() ? value->keywordValue() : fallback;
}

Rect innerRect(const Rect& rect, const BoxEdges& edges)
{
    return { rect.x + edges.left, rect.y + edges.top, rect.width - edges.left - edges.right, rect.height - edges.top - edges.bottom };
}

Radii innerRadii(const Radii& radii, const BoxEdges& edges)
{
    return { fmaxf(0, radii.topLeftX - edges.left), fmaxf(0, radii.topLeftY - edges.top),
        fmaxf(0, radii.topRightX - edges.right), fmaxf(0, radii.topRightY - edges.top),
        fmaxf(0, radii.bottomRightX - edges.right), fmaxf(0, radii.bottomRightY - edges.bottom),
        fmaxf(0, radii.bottomLeftX - edges.left), fmaxf(0, radii.bottomLeftY - edges.bottom) };
}

Rect intersection(const Rect& a, const Rect& b)
{
    const float x = fmaxf(a.x, b.x);
    const float y = fmaxf(a.y, b.y);
    return { x, y, fminf(a.right(), b.right()) - x, fminf(a.bottom(), b.bottom()) - y };
}

struct Tint {
    float channel[4];
};

float toLinear(float value)
{
    return value <= 0.04045f ? value / 12.92f : powf((value + 0.055f) / 1.055f, 2.4f);
}

float fromLinear(float value)
{
    if (value <= 0)
        return 0;
    return value <= 0.0031308f ? value * 12.92f : 1.055f * powf(value, 1 / 2.4f) - 0.055f;
}

Tint toTint(u32 rgba, css::ColorSpace space)
{
    float r = (rgba >> 24) / 255.0f;
    float g = ((rgba >> 16) & 0xff) / 255.0f;
    float b = ((rgba >> 8) & 0xff) / 255.0f;
    const float alpha = (rgba & 0xff) / 255.0f;
    if (space != css::ColorSpace::Srgb) {
        r = toLinear(r);
        g = toLinear(g);
        b = toLinear(b);
        if (space != css::ColorSpace::SrgbLinear) {
            const float l = cbrtf(0.4122214708f * r + 0.5363325363f * g + 0.0514459929f * b);
            const float m = cbrtf(0.2119034982f * r + 0.6806995451f * g + 0.1073969566f * b);
            const float s = cbrtf(0.0883024619f * r + 0.2817188376f * g + 0.6299787005f * b);
            r = 0.2104542553f * l + 0.7936177850f * m - 0.0040720468f * s;
            g = 1.9779984951f * l - 2.4285922050f * m + 0.4505937099f * s;
            b = 0.0259040371f * l + 0.7827717662f * m - 0.8086757660f * s;
        }
    }
    return { { r * alpha, g * alpha, b * alpha, alpha } };
}

u32 fromTint(const Tint& tint, css::ColorSpace space)
{
    const float alpha = tint.channel[3];
    if (alpha <= 0)
        return 0;
    float r = tint.channel[0] / alpha;
    float g = tint.channel[1] / alpha;
    float b = tint.channel[2] / alpha;
    if (space != css::ColorSpace::Srgb) {
        if (space != css::ColorSpace::SrgbLinear) {
            float l = r + 0.3963377774f * g + 0.2158037573f * b;
            float m = r - 0.1055613458f * g - 0.0638541728f * b;
            float s = r - 0.0894841775f * g - 1.2914855480f * b;
            l = l * l * l;
            m = m * m * m;
            s = s * s * s;
            r = 4.0767416621f * l - 3.3077115913f * m + 0.2309699292f * s;
            g = -1.2684380046f * l + 2.6097574011f * m - 0.3413193965f * s;
            b = -0.0041960863f * l - 0.7034186147f * m + 1.7076147010f * s;
        }
        r = fromLinear(r);
        g = fromLinear(g);
        b = fromLinear(b);
    }
    const auto byte = [](float value) { return static_cast<u32>(fminf(fmaxf(value, 0), 1) * 255 + 0.5f); };
    return (byte(r) << 24) | (byte(g) << 16) | (byte(b) << 8) | byte(alpha);
}

struct Stop {
    float position;
    Tint tint;
    bool hint;
};

class GradientRamp {
public:
    GradientRamp(const Gradient& gradient, float length, u32 currentColor, Arena& scratch)
        : m_repeating(gradient.repeating)
    {
        const css::ColorSpace space = gradient.space;
        Stop stops[kMaximumStops];
        bool placed[kMaximumStops];
        const u32 count = min(gradient.stopCount, kMaximumStops);
        for (u32 index = 0; index < count; ++index) {
            const css::GradientStop& source = gradient.stops[index];
            stops[index].hint = source.color.isEmpty();
            stops[index].tint = stops[index].hint ? Tint {} : toTint(css::resolveColor(source.color, { currentColor, false }, scratch), space);
            placed[index] = !source.position.isEmpty();
            if (!placed[index])
                stops[index].position = 0;
            else if (gradient.kind == GradientKind::Conic)
                stops[index].position = degreesOf(source.position) / 360;
            else if (source.position.kind == ValueKind::Dimension && source.position.unit == Unit::Percent)
                stops[index].position = source.position.number / 100;
            else
                stops[index].position = length > 0 ? lengthOf(source.position, length) / length : 0;
        }
        placed[0] = true;
        if (!placed[count - 1]) {
            placed[count - 1] = true;
            stops[count - 1].position = 1;
        }
        float reached = stops[0].position;
        for (u32 index = 1; index < count; ++index) {
            if (!placed[index])
                continue;
            reached = fmaxf(reached, stops[index].position);
            stops[index].position = reached;
        }
        for (u32 index = 1; index < count; ++index) {
            if (placed[index])
                continue;
            u32 next = index;
            while (!placed[next])
                ++next;
            const float from = stops[index - 1].position;
            const float step = (stops[next].position - from) / (next - index + 1);
            for (u32 filled = index; filled < next; ++filled) {
                stops[filled].position = from + step * (filled - index + 1);
                placed[filled] = true;
            }
        }
        m_start = stops[0].position;
        m_span = stops[count - 1].position - m_start;
        m_first = fromTint(stops[0].tint, space);
        m_last = fromTint(stops[count - 1].tint, space);
        u32 segment = 0;
        u32 end = nextColor(stops, count, segment);
        for (u32 index = 0; index < kRampSize; ++index) {
            const float position = m_start + m_span * index / (kRampSize - 1);
            while (end + 1 < count && stops[end].position <= position) {
                segment = end;
                end = nextColor(stops, count, segment);
            }
            const Stop& from = stops[segment];
            const Stop& to = stops[end];
            const float distance = to.position - from.position;
            float ratio = distance > 0 ? fminf(fmaxf((position - from.position) / distance, 0), 1) : 1;
            if (end > segment + 1 && distance > 0) {
                const float middle = (stops[segment + 1].position - from.position) / distance;
                if (middle <= 0)
                    ratio = 1;
                else if (middle >= 1)
                    ratio = 0;
                else if (ratio > 0)
                    ratio = powf(ratio, logf(0.5f) / logf(middle));
            }
            Tint mixed;
            for (u32 channel = 0; channel < 4; ++channel)
                mixed.channel[channel] = from.tint.channel[channel] + (to.tint.channel[channel] - from.tint.channel[channel]) * ratio;
            m_colors[index] = fromTint(mixed, space);
        }
    }

    u32 at(float position) const
    {
        if (!(m_span > 1e-6f))
            return !m_repeating && position < m_start ? m_first : m_last;
        float offset = (position - m_start) / m_span;
        if (m_repeating)
            offset -= floorf(offset);
        else if (offset <= 0)
            return m_first;
        else if (offset >= 1)
            return m_last;
        return m_colors[static_cast<u32>(offset * (kRampSize - 1) + 0.5f)];
    }

private:
    static u32 nextColor(const Stop* stops, u32 count, u32 index)
    {
        if (index + 1 < count)
            ++index;
        while (index + 1 < count && stops[index].hint)
            ++index;
        return index;
    }

    u32 m_colors[kRampSize];
    u32 m_first;
    u32 m_last;
    float m_start;
    float m_span;
    bool m_repeating;
};

struct GradientShape {
    GradientKind kind;
    float centerX;
    float centerY;
    float directionX;
    float directionY;
    float radiusX;
    float radiusY;
    float length;
    float from;

    float at(float x, float y) const
    {
        x -= centerX;
        y -= centerY;
        if (kind == GradientKind::Linear)
            return length > 0 ? (x * directionX + y * directionY) / length + 0.5f : 0;
        if (kind == GradientKind::Conic) {
            const float turn = (atan2f(x, -y) * 180 / kPi - from) / 360;
            return turn - floorf(turn);
        }
        x /= radiusX;
        y /= radiusY;
        return sqrtf(x * x + y * y);
    }
};

GradientShape shapeOf(const Gradient& gradient, float width, float height)
{
    GradientShape shape {};
    shape.kind = gradient.kind;
    shape.centerX = width / 2;
    shape.centerY = height / 2;
    if (gradient.kind == GradientKind::Linear) {
        if (gradient.side) {
            const float horizontal = gradient.side & css::kSideRight ? 1 : gradient.side & css::kSideLeft ? -1 : 0;
            const float vertical = gradient.side & css::kSideBottom ? 1 : gradient.side & css::kSideTop ? -1 : 0;
            const bool corner = horizontal != 0 && vertical != 0;
            shape.directionX = corner ? horizontal * height : horizontal;
            shape.directionY = corner ? vertical * width : vertical;
            const float size = sqrtf(shape.directionX * shape.directionX + shape.directionY * shape.directionY);
            if (size > 0) {
                shape.directionX /= size;
                shape.directionY /= size;
            }
        } else {
            const float angle = (gradient.angle.isEmpty() ? 180 : degreesOf(gradient.angle)) * kPi / 180;
            shape.directionX = sinf(angle);
            shape.directionY = -cosf(angle);
        }
        if (fabsf(shape.directionX) < 1e-4f)
            shape.directionX = 0;
        if (fabsf(shape.directionY) < 1e-4f)
            shape.directionY = 0;
        shape.length = fabsf(shape.directionX) * width + fabsf(shape.directionY) * height;
        return shape;
    }
    if (!gradient.centerX.isEmpty())
        shape.centerX = lengthOf(gradient.centerX, width);
    if (!gradient.centerY.isEmpty())
        shape.centerY = lengthOf(gradient.centerY, height);
    if (gradient.kind == GradientKind::Conic) {
        shape.from = gradient.angle.isEmpty() ? 0 : degreesOf(gradient.angle);
        shape.length = 360;
        return shape;
    }
    const float left = fabsf(shape.centerX), right = fabsf(width - shape.centerX);
    const float top = fabsf(shape.centerY), bottom = fabsf(height - shape.centerY);
    const bool circle = gradient.shape == css::RadialShape::Circle;
    const bool closest = gradient.extent == css::RadialExtent::ClosestSide || gradient.extent == css::RadialExtent::ClosestCorner;
    const float sideX = closest ? fminf(left, right) : fmaxf(left, right);
    const float sideY = closest ? fminf(top, bottom) : fmaxf(top, bottom);
    switch (gradient.extent) {
    case css::RadialExtent::Explicit:
        shape.radiusX = lengthOf(gradient.size[0], width);
        shape.radiusY = circle ? shape.radiusX : lengthOf(gradient.size[1], height);
        break;
    case css::RadialExtent::ClosestSide:
    case css::RadialExtent::FarthestSide:
        shape.radiusX = circle ? (closest ? fminf(sideX, sideY) : fmaxf(sideX, sideY)) : sideX;
        shape.radiusY = circle ? shape.radiusX : sideY;
        break;
    case css::RadialExtent::ClosestCorner:
    case css::RadialExtent::FarthestCorner:
        shape.radiusX = circle ? sqrtf(sideX * sideX + sideY * sideY) : sideX * sqrtf(2);
        shape.radiusY = circle ? shape.radiusX : sideY * sqrtf(2);
        break;
    }
    shape.radiusX = fmaxf(shape.radiusX, 1e-3f);
    shape.radiusY = fmaxf(shape.radiusY, 1e-3f);
    shape.length = shape.radiusX;
    return shape;
}

u32 pixelCount(float length, float scale, float maximum)
{
    return static_cast<u32>(fminf(fmaxf(ceilf(length * scale - 0.01f), 1), maximum));
}

Ref<image::Image> renderGradient(const Gradient& gradient, const GradientShape& shape, float width, float height, u32 columns, u32 rows, u32 currentColor, float scale, Arena& scratch)
{
    const bool strip = shape.kind == GradientKind::Linear && (shape.directionX == 0 || shape.directionY == 0);
    const float totalWidth = width * columns;
    const float totalHeight = height * rows;
    u32 pixelWidth, pixelHeight;
    if (strip) {
        pixelWidth = shape.directionX == 0 ? 1 : pixelCount(totalWidth, scale, kMaximumStrip);
        pixelHeight = shape.directionY == 0 ? 1 : pixelCount(totalHeight, scale, kMaximumStrip);
    } else {
        const float longest = fmaxf(totalWidth, totalHeight) * scale;
        const float reduced = longest > kMaximumPlane ? scale * kMaximumPlane / longest : scale;
        pixelWidth = pixelCount(totalWidth, reduced, kMaximumPlane);
        pixelHeight = pixelCount(totalHeight, reduced, kMaximumPlane);
    }
    const GradientRamp ramp(gradient, shape.length, currentColor, scratch);
    Vector<u8, Pool::Image> bytes;
    u8* output = bytes.appendUninitialized(static_cast<usize>(pixelWidth) * pixelHeight * 4);
    for (u32 row = 0; row < pixelHeight; ++row) {
        const float y = fmodf((row + 0.5f) * totalHeight / pixelHeight, height);
        for (u32 column = 0; column < pixelWidth; ++column, output += 4) {
            const float x = fmodf((column + 0.5f) * totalWidth / pixelWidth, width);
            const u32 color = ramp.at(shape.at(x, y));
            output[0] = static_cast<u8>(color >> 24);
            output[1] = static_cast<u8>(color >> 16);
            output[2] = static_cast<u8>(color >> 8);
            output[3] = static_cast<u8>(color);
        }
    }
    return image::Image::createFromRgba(pixelWidth, pixelHeight, bytes.data());
}

struct TileAxis {
    float size;
    float clipStart;
    float clipEnd;
    float origin { 0 };
    float step { 0 };
    u32 copies { 1 };

    void arrange(Keyword repeat, float areaStart, float areaSize, const Value* position, bool uniform, bool batched)
    {
        if (repeat == Keyword::Round) {
            const float count = fmaxf(1, floorf(areaSize / size + 0.5f));
            size = areaSize / count;
        }
        origin = areaStart + (position ? lengthOf(*position, areaSize - size) : 0);
        if (repeat == Keyword::NoRepeat)
            return;
        if (repeat == Keyword::Space) {
            const float count = floorf(areaSize / size);
            if (count < 2)
                return;
            origin = areaStart;
            step = size + (areaSize - count * size) / (count - 1);
        } else if (uniform) {
            origin = clipStart;
            size = clipEnd - clipStart;
            return;
        } else {
            if (batched && size < kMinimumTile && clipEnd - clipStart > size)
                copies = static_cast<u32>(ceilf(fminf(kMinimumTile, clipEnd - clipStart) / size));
            step = size * copies;
        }
        origin -= ceilf((origin - clipStart) / step) * step;
    }
};

struct Shadow {
    float x;
    float y;
    float blur;
    float spread;
    u32 color;
};

bool readShadow(const Value& value, bool inset, u32 currentColor, Arena& scratch, Shadow& shadow)
{
    if (value.kind != ValueKind::List || value.count != 6)
        return false;
    const Value* parts = value.items();
    if (parts[5].isKeyword(Keyword::Inset) != inset)
        return false;
    shadow.x = lengthOf(parts[0], 0);
    shadow.y = lengthOf(parts[1], 0);
    shadow.blur = fmaxf(0, lengthOf(parts[2], 0));
    shadow.spread = lengthOf(parts[3], 0);
    shadow.color = parts[4].isEmpty() ? currentColor : css::resolveColor(parts[4], { currentColor, false }, scratch);
    if (!(shadow.color & 0xff))
        return false;
    return shadow.x != 0 || shadow.y != 0 || shadow.blur > 0 || shadow.spread > 0;
}

float expandedRadius(float radius, float spread)
{
    if (radius <= 0)
        return 0;
    if (spread > radius) {
        const float ratio = radius / spread - 1;
        spread *= 1 + ratio * ratio * ratio;
    }
    return fmaxf(0, radius + spread);
}

Radii expandedRadii(const Radii& radii, float spread)
{
    return { expandedRadius(radii.topLeftX, spread), expandedRadius(radii.topLeftY, spread),
        expandedRadius(radii.topRightX, spread), expandedRadius(radii.topRightY, spread),
        expandedRadius(radii.bottomRightX, spread), expandedRadius(radii.bottomRightY, spread),
        expandedRadius(radii.bottomLeftX, spread), expandedRadius(radii.bottomLeftY, spread) };
}

class ShadowMask {
public:
    ShadowMask(u32 width, u32 height, float scaleX, float scaleY)
        : m_width(width)
        , m_height(height)
        , m_scaleX(scaleX)
        , m_scaleY(scaleY)
    {
        m_coverage.appendUninitialized(static_cast<usize>(width) * height);
        m_line.appendUninitialized(max(width, height));
    }

    u32 at(usize index) const { return m_coverage[index]; }

    void fill(const Rect& rect, const Radii& source)
    {
        for (u16& value : m_coverage)
            value = 0;
        if (rect.isEmpty())
            return;
        const Radii radii = source.constrained(rect.width, rect.height);
        for (u32 row = 0; row < m_height; ++row) {
            u16* line = m_coverage.data() + static_cast<usize>(row) * m_width;
            for (u32 part = 0; part < kSubRows; ++part) {
                const float y = (row + (part + 0.5f) / kSubRows) / m_scaleY;
                if (y < rect.y || y >= rect.bottom())
                    continue;
                const float left = rect.x + fmaxf(indent(y - rect.y, radii.topLeftX, radii.topLeftY), indent(rect.bottom() - y, radii.bottomLeftX, radii.bottomLeftY));
                const float right = rect.right() - fmaxf(indent(y - rect.y, radii.topRightX, radii.topRightY), indent(rect.bottom() - y, radii.bottomRightX, radii.bottomRightY));
                addSpan(line, left * m_scaleX, right * m_scaleX);
            }
        }
    }

    void blur(float radius)
    {
        blurAxis(radius * m_scaleX / 2, m_height, m_width, m_width, 1);
        blurAxis(radius * m_scaleY / 2, m_width, m_height, 1, m_width);
    }

private:
    static float indent(float distance, float radiusX, float radiusY)
    {
        if (!(distance < radiusY) || !(radiusX > 0))
            return 0;
        const float y = 1 - distance / radiusY;
        return radiusX * (1 - sqrtf(fmaxf(0, 1 - y * y)));
    }

    void addSpan(u16* line, float left, float right) const
    {
        left = fmaxf(left, 0);
        right = fminf(right, static_cast<float>(m_width));
        if (!(left < right))
            return;
        const u32 first = static_cast<u32>(left);
        const u32 end = min(static_cast<u32>(ceilf(right)), m_width);
        for (u32 column = first; column < end; ++column) {
            const float covered = fminf(right, column + 1.0f) - fmaxf(left, static_cast<float>(column));
            line[column] = static_cast<u16>(line[column] + static_cast<u32>(covered * kRowCoverage + 0.5f));
        }
    }

    void blurAxis(float sigma, u32 lines, u32 length, usize lineStride, usize stride)
    {
        const u32 box = static_cast<u32>(sigma * 3 * sqrtf(2 * kPi) / 4 + 0.5f);
        if (box < 2)
            return;
        const u32 half = box / 2;
        const bool odd = box & 1;
        const u32 before[3] = { half, odd ? half : half - 1, half };
        const u32 after[3] = { odd ? half : half - 1, half, half };
        for (u32 line = 0; line < lines; ++line) {
            u16* values = m_coverage.data() + line * lineStride;
            for (u32 pass = 0; pass < 3; ++pass)
                average(values, length, stride, before[pass], after[pass]);
        }
    }

    void average(u16* values, u32 length, usize stride, u32 before, u32 after)
    {
        for (u32 index = 0; index < length; ++index)
            m_line[index] = values[index * stride];
        const u32 window = before + after + 1;
        const u64 reciprocal = ((1u << 24) + window / 2) / window;
        u32 sum = 0;
        for (u32 index = 0; index < after && index < length; ++index)
            sum += m_line[index];
        for (u32 index = 0; index < length; ++index) {
            if (index + after < length)
                sum += m_line[index + after];
            if (index > before)
                sum -= m_line[index - before - 1];
            values[index * stride] = static_cast<u16>((sum * reciprocal + (1u << 23)) >> 24);
        }
    }

    Vector<u16, Pool::Image> m_coverage;
    Vector<u16, Pool::Image> m_line;
    u32 m_width;
    u32 m_height;
    float m_scaleX;
    float m_scaleY;
};

Ref<image::Image> renderShadows(const Vector<Shadow, Pool::Image>& shadows, const Rect& box, const Radii& radii, bool inset, float width, float height, float scale, bool& hollow)
{
    const float longest = fmaxf(width, height) * scale;
    if (longest > kMaximumShadow)
        scale *= kMaximumShadow / longest;
    const u32 pixelWidth = pixelCount(width, scale, kMaximumShadow);
    const u32 pixelHeight = pixelCount(height, scale, kMaximumShadow);
    const usize count = static_cast<usize>(pixelWidth) * pixelHeight;
    ShadowMask bounds(pixelWidth, pixelHeight, pixelWidth / width, pixelHeight / height);
    bounds.fill(box, radii);
    ShadowMask mask(pixelWidth, pixelHeight, pixelWidth / width, pixelHeight / height);
    Vector<Tint, Pool::Image> pixels;
    pixels.resize(count);
    for (Tint& pixel : pixels)
        pixel = Tint {};
    for (usize index = shadows.size(); index > 0; --index) {
        const Shadow& shadow = shadows[index - 1];
        const float spread = inset ? -shadow.spread : shadow.spread;
        const Rect shape { box.x + shadow.x - spread, box.y + shadow.y - spread, box.width + spread * 2, box.height + spread * 2 };
        mask.fill(shape, expandedRadii(radii, spread));
        if (shadow.blur > 0)
            mask.blur(shadow.blur);
        const Tint tint = toTint(shadow.color, css::ColorSpace::Srgb);
        for (usize position = 0; position < count; ++position) {
            const u32 inside = min(bounds.at(position), kFullCoverage);
            const u32 cast = min(mask.at(position), kFullCoverage);
            const u32 visible = inset ? inside : kFullCoverage - inside;
            const u32 strength = inset ? kFullCoverage - cast : cast;
            if (!visible || !strength)
                continue;
            const float amount = static_cast<float>(visible) * strength / (static_cast<float>(kFullCoverage) * kFullCoverage);
            const float remaining = 1 - tint.channel[3] * amount;
            Tint& pixel = pixels[position];
            for (u32 channel = 0; channel < 4; ++channel)
                pixel.channel[channel] = tint.channel[channel] * amount + pixel.channel[channel] * remaining;
        }
    }
    Vector<u8, Pool::Image> bytes;
    u8* output = bytes.appendUninitialized(count * 4);
    for (const Tint& pixel : pixels) {
        const u32 color = fromTint(pixel, css::ColorSpace::Srgb);
        *output++ = static_cast<u8>(color >> 24);
        *output++ = static_cast<u8>(color >> 16);
        *output++ = static_cast<u8>(color >> 8);
        *output++ = static_cast<u8>(color);
    }
    hollow = bytes[(static_cast<usize>(pixelHeight / 2) * pixelWidth + pixelWidth / 2) * 4 + 3] == 0;
    return image::Image::createFromRgba(pixelWidth, pixelHeight, bytes.data());
}

struct SliceAxis {
    float length;
    u32 count { 1 };
    float source[3] {};
    float sourceSize[3] {};
    float target[3] {};
    float targetSize[3] {};

    SliceAxis(float start, float size, float corner, float reach)
    {
        const float full = size + reach * 2;
        const float slice = corner + reach * 2;
        target[0] = start - reach;
        if (full <= slice * 2 + kStretch) {
            length = full;
            sourceSize[0] = targetSize[0] = full;
            return;
        }
        length = slice * 2 + kStretch;
        count = 3;
        sourceSize[0] = targetSize[0] = slice;
        source[1] = slice + kStretch / 4;
        sourceSize[1] = kStretch / 2;
        target[1] = target[0] + slice;
        targetSize[1] = full - slice * 2;
        source[2] = slice + kStretch;
        sourceSize[2] = targetSize[2] = slice;
        target[2] = target[1] + targetSize[1];
    }
};

}

bool BoxImageKey::operator==(const BoxImageKey& other) const
{
    if (layer != other.layer || color != other.color)
        return false;
    for (u32 index = 0; index < sizeof(geometry) / sizeof(geometry[0]); ++index) {
        if (geometry[index] != other.geometry[index])
            return false;
    }
    return tree == other.tree;
}

const BoxImageCache::Entry* BoxImageCache::find(const BoxImageKey& key)
{
    for (Entry& entry : m_entries) {
        if (entry.key == key) {
            entry.used = ++m_clock;
            return &entry;
        }
    }
    return nullptr;
}

const BoxImageCache::Entry* BoxImageCache::insert(BoxImageKey&& key, Ref<image::Image>&& image, bool hollow)
{
    const usize bytes = static_cast<usize>(image->info().width) * image->info().height * sizeof(u32);
    while (!m_entries.isEmpty() && (m_entries.size() >= kMaximumEntries || m_bytes + bytes > kMaximumBytes)) {
        usize oldest = 0;
        for (usize index = 1; index < m_entries.size(); ++index) {
            if (m_entries[index].used < m_entries[oldest].used)
                oldest = index;
        }
        m_bytes -= m_entries[oldest].bytes;
        m_entries.removeUnordered(oldest);
    }
    m_bytes += bytes;
    m_entries.push(Entry { move(key), move(image), bytes, ++m_clock, hollow });
    return &m_entries.last();
}

void paintBoxShadows(DisplayList& list, BoxImageCache& cache, const ComputedStyle& style, const BoxFrame& frame, bool inset, float deviceScale, Arena& scratch)
{
    const style::TreeRef& tree = style.background().boxShadow;
    const Value* root = tree.get();
    if (!root || root->isKeyword())
        return;
    const u32 count = layerCount(tree);
    Vector<Shadow, Pool::Image> shadows;
    float reach = 0;
    for (u32 index = 0; index < count; ++index) {
        Shadow shadow;
        if (!readShadow(*layerValue(tree, index), inset, style.color(), scratch, shadow))
            continue;
        shadows.push(shadow);
        reach = fmaxf(reach, fmaxf(fabsf(shadow.x), fabsf(shadow.y)) + fabsf(shadow.spread) + shadow.blur * 1.5f + 2);
    }
    const Rect box = inset ? innerRect(frame.rect, frame.border) : frame.rect;
    if (shadows.isEmpty() || (inset && box.isEmpty()))
        return;
    reach = ceilf(reach);
    const Radii radii = inset ? innerRadii(frame.radii, frame.border) : frame.radii;
    const float cornerX = ceilf(fmaxf(fmaxf(radii.topLeftX, radii.topRightX), fmaxf(radii.bottomLeftX, radii.bottomRightX)));
    const float cornerY = ceilf(fmaxf(fmaxf(radii.topLeftY, radii.topRightY), fmaxf(radii.bottomLeftY, radii.bottomRightY)));
    const SliceAxis horizontal(box.x, box.width, cornerX, reach);
    const SliceAxis vertical(box.y, box.height, cornerY, reach);
    BoxImageKey key { tree, inset ? 1u : 0u, style.color(),
        { radii.topLeftX, radii.topLeftY, radii.topRightX, radii.topRightY, radii.bottomRightX, radii.bottomRightY,
            radii.bottomLeftX, radii.bottomLeftY, horizontal.length, vertical.length, deviceScale } };
    const BoxImageCache::Entry* entry = cache.find(key);
    if (!entry) {
        const Rect shape { reach, reach, horizontal.length - reach * 2, vertical.length - reach * 2 };
        bool hollow = false;
        Ref<image::Image> image = renderShadows(shadows, shape, radii, inset, horizontal.length, vertical.length, deviceScale, hollow);
        if (!image)
            return;
        entry = cache.insert(move(key), move(image), hollow);
    }
    for (u32 row = 0; row < vertical.count; ++row) {
        for (u32 column = 0; column < horizontal.count; ++column) {
            if (entry->hollow && row == 1 && column == 1)
                continue;
            const Rect clip { horizontal.target[column], vertical.target[row], horizontal.targetSize[column], vertical.targetSize[row] };
            const float scaleX = clip.width / horizontal.sourceSize[column];
            const float scaleY = clip.height / vertical.sourceSize[row];
            list.drawImage(*entry->image, { clip.x - horizontal.source[column] * scaleX, clip.y - vertical.source[row] * scaleY, horizontal.length * scaleX, vertical.length * scaleY }, clip);
        }
    }
}

namespace {

constexpr u32 kMaximumBatchedImage = 256;
constexpr usize kMaximumRepeatedPixels = 1u << 20;

struct ImageLayers {
    const style::TreeRef& image;
    const style::TreeRef& size;
    const style::TreeRef& repeat;
    const style::TreeRef& positionX;
    const style::TreeRef& positionY;
    const style::TreeRef& clip;
    const style::TreeRef& origin;
    Keyword initialOrigin;
    bool mask;
};

const Value* selectImage(const Value* value, float deviceScale, float& resolution)
{
    resolution = 1;
    if (!value || value->kind != ValueKind::ImageSet)
        return value;
    const css::ImageSet& set = *static_cast<const css::ImageSet*>(value->pointer);
    const css::ImageSetOption* best = nullptr;
    for (u32 index = 0; index < set.count; ++index) {
        const css::ImageSetOption& option = set.options[index];
        if (!(option.resolution > 0))
            continue;
        const bool closer = !best || (best->resolution < deviceScale ? option.resolution > best->resolution
            : option.resolution >= deviceScale && option.resolution < best->resolution);
        if (closer)
            best = &option;
    }
    if (!best)
        return nullptr;
    resolution = best->resolution;
    return &best->image;
}

void resolveSize(const Value* size, const Rect& area, float naturalWidth, float naturalHeight, float& width, float& height)
{
    const bool natural = naturalWidth > 0 && naturalHeight > 0;
    width = natural ? naturalWidth : area.width;
    height = natural ? naturalHeight : area.height;
    if (!size)
        return;
    if (size->isKeyword(Keyword::Cover) || size->isKeyword(Keyword::Contain)) {
        if (!natural)
            return;
        const float x = area.width / naturalWidth, y = area.height / naturalHeight;
        const float scale = size->isKeyword(Keyword::Cover) ? fmaxf(x, y) : fminf(x, y);
        width = naturalWidth * scale;
        height = naturalHeight * scale;
        return;
    }
    if (size->kind != ValueKind::List || size->count != 2)
        return;
    const Value* parts = size->items();
    const bool fixedWidth = !parts[0].isKeyword(), fixedHeight = !parts[1].isKeyword();
    if (fixedWidth)
        width = lengthOf(parts[0], area.width);
    if (fixedHeight)
        height = lengthOf(parts[1], area.height);
    if (natural && fixedWidth && !fixedHeight)
        height = width * naturalHeight / naturalWidth;
    else if (natural && fixedHeight && !fixedWidth)
        width = height * naturalWidth / naturalHeight;
}

Ref<image::Image> repeatImage(const image::Image& picture, const TileAxis& horizontal, const TileAxis& vertical, float deviceScale)
{
    u32 level = 0;
    while (level < image::kMaximumLevel && image::scaledDimension(picture.info().width, level + 1) >= horizontal.size * deviceScale
        && image::scaledDimension(picture.info().height, level + 1) >= vertical.size * deviceScale)
        ++level;
    image::ImageCache cache(kMaximumRepeatedPixels * sizeof(u32));
    const image::Bitmap* bitmap = picture.decoded(level, cache);
    if (!bitmap)
        return {};
    const usize width = static_cast<usize>(bitmap->width) * horizontal.copies;
    const usize height = static_cast<usize>(bitmap->height) * vertical.copies;
    if (width > kMaximumRepeatedPixels / height)
        return {};
    Vector<u8, Pool::Image> bytes;
    bytes.resize(width * height * 4);
    u8* output = bytes.data();
    for (usize y = 0; y < height; ++y) {
        const u32* row = bitmap->pixels + (y % bitmap->height) * bitmap->width;
        for (usize x = 0; x < width; ++x, output += 4) {
            const u32 pixel = row[x % bitmap->width];
            const u32 alpha = pixel >> 24;
            const auto channel = [alpha](u32 value) { return static_cast<u8>(alpha ? min((value * 255 + alpha / 2) / alpha, 255u) : 0u); };
            output[0] = channel((pixel >> 16) & 0xff);
            output[1] = channel((pixel >> 8) & 0xff);
            output[2] = channel(pixel & 0xff);
            output[3] = static_cast<u8>(alpha);
        }
    }
    return image::Image::createFromRgba(static_cast<u32>(width), static_cast<u32>(height), bytes.data());
}

void paintImageLayer(DisplayList& list, const BoxImageSources& sources, const ImageLayers& layers, u32 index, u32 currentColor, const BoxFrame& frame)
{
    float resolution;
    const Value* value = selectImage(layerValue(layers.image, index), sources.deviceScale, resolution);
    if (!value || (value->kind != ValueKind::Gradient && value->kind != ValueKind::Url))
        return;
    image::Image* picture = nullptr;
    if (value->kind == ValueKind::Url) {
        picture = sources.content && !value->text().isEmpty() ? sources.content->styleImage(value->text(), layers.mask) : nullptr;
        if (!picture || !picture->isDecodable())
            return;
    }
    const Rect paddingBox = innerRect(frame.rect, frame.border);
    const Rect contentBox = innerRect(paddingBox, frame.padding);
    const Keyword clipping = layerKeyword(layers.clip, index, Keyword::BorderBox);
    if (clipping == Keyword::Text)
        return;
    Rect clip = frame.rect;
    Radii radii = frame.radii;
    if (frame.coversCanvas) {
        clip = frame.canvas;
        radii = {};
    } else if (clipping == Keyword::PaddingBox || clipping == Keyword::ContentBox) {
        clip = paddingBox;
        radii = innerRadii(radii, frame.border);
        if (clipping == Keyword::ContentBox) {
            clip = contentBox;
            radii = innerRadii(radii, frame.padding);
        }
    }
    const Keyword positioning = layerKeyword(layers.origin, index, layers.initialOrigin);
    const Rect area = positioning == Keyword::PaddingBox ? paddingBox : positioning == Keyword::ContentBox ? contentBox : frame.rect;
    if (clip.isEmpty() || area.isEmpty())
        return;
    TileAxis horizontal { area.width, clip.x, clip.right() };
    TileAxis vertical { area.height, clip.y, clip.bottom() };
    resolveSize(layerValue(layers.size, index), area, picture ? picture->info().width / resolution : 0,
        picture ? picture->info().height / resolution : 0, horizontal.size, vertical.size);
    if (!(horizontal.size > 0) || !(vertical.size > 0))
        return;
    Keyword repeatX = Keyword::Repeat, repeatY = Keyword::Repeat;
    const Value* repeat = layerValue(layers.repeat, index);
    if (repeat && repeat->kind == ValueKind::List && repeat->count == 2) {
        repeatX = repeat->items()[0].keywordValue();
        repeatY = repeat->items()[1].keywordValue();
    } else if (repeat && repeat->isKeyword()) {
        repeatX = repeatY = repeat->keywordValue();
    }
    GradientShape initial {};
    if (!picture)
        initial = shapeOf(*static_cast<const Gradient*>(value->pointer), horizontal.size, vertical.size);
    const bool linear = !picture && initial.kind == GradientKind::Linear;
    const bool vector = picture && picture->info().format == image::ImageFormat::Svg;
    const bool batched = !picture || vector || (picture->info().width <= kMaximumBatchedImage && picture->info().height <= kMaximumBatchedImage);
    const bool uniformX = picture ? !vector && picture->info().width == 1 : linear && initial.directionX == 0;
    const bool uniformY = picture ? !vector && picture->info().height == 1 : linear && initial.directionY == 0;
    horizontal.arrange(repeatX, area.x, area.width, layerValue(layers.positionX, index), uniformX, batched);
    vertical.arrange(repeatY, area.y, area.height, layerValue(layers.positionY, index), uniformY, batched);
    Ref<image::Image> image;
    if (picture && horizontal.copies == 1 && vertical.copies == 1) {
        image = vector ? rasterizeSvgImage(*picture, horizontal.size, vertical.size, sources.deviceScale, sources.vectors)
            : Ref<image::Image>::retain(picture);
    } else {
        BoxImageKey key { layers.image, index + 2, currentColor,
            { horizontal.size, vertical.size, static_cast<float>(horizontal.copies), static_cast<float>(vertical.copies), sources.deviceScale } };
        const BoxImageCache::Entry* entry = sources.cache.find(key);
        if (!entry) {
            Ref<image::Image> rendered;
            if (picture) {
                rendered = vector ? rasterizeSvgImage(*picture, horizontal.size, vertical.size, sources.deviceScale, sources.vectors)
                    : Ref<image::Image>::retain(picture);
                if (rendered)
                    rendered = repeatImage(*rendered, horizontal, vertical, sources.deviceScale);
            } else {
                const Gradient& gradient = *static_cast<const Gradient*>(value->pointer);
                rendered = renderGradient(gradient, shapeOf(gradient, horizontal.size, vertical.size), horizontal.size, vertical.size, horizontal.copies, vertical.copies, currentColor, sources.deviceScale, sources.scratch);
            }
            if (!rendered)
                return;
            entry = sources.cache.insert(move(key), move(rendered), false);
        }
        image = entry->image;
    }
    if (!image)
        return;
    const bool rounded = !radii.isZero();
    if (rounded)
        list.pushRoundedClip(clip, radii);
    const float width = horizontal.size * horizontal.copies;
    const float height = vertical.size * vertical.copies;
    for (float y = vertical.origin; y < clip.bottom(); y += vertical.step) {
        for (float x = horizontal.origin; x < clip.right(); x += horizontal.step) {
            const Rect tile { x, y, width, height };
            list.drawImage(*image, tile, intersection(tile, clip));
            if (!(horizontal.step > 0))
                break;
        }
        if (!(vertical.step > 0))
            break;
    }
    if (rounded)
        list.popClip();
}

LayerBlend maskBlend(Keyword composite)
{
    switch (composite) {
    case Keyword::Subtract:
        return LayerBlend::SourceOut;
    case Keyword::Intersect:
        return LayerBlend::SourceIn;
    case Keyword::Exclude:
        return LayerBlend::Exclude;
    default:
        return LayerBlend::SourceOver;
    }
}

}

void paintBackgroundImages(DisplayList& list, const BoxImageSources& sources, const ComputedStyle& style, const BoxFrame& frame)
{
    const style::StyleBackgroundData& background = style.background();
    const Value* root = background.backgroundImage.get();
    if (!root || root->isKeyword())
        return;
    const ImageLayers layers { background.backgroundImage, background.backgroundSize, background.backgroundRepeat,
        background.backgroundPositionX, background.backgroundPositionY, background.backgroundClip, background.backgroundOrigin,
        Keyword::PaddingBox, false };
    for (u32 layer = layerCount(layers.image); layer > 0; --layer)
        paintImageLayer(list, sources, layers, layer - 1, style.color(), frame);
}

namespace {

constexpr u32 kCurveSteps = 16;
constexpr usize kMaximumShapePoints = 16384;

bool scrollsItself(const ComputedStyle& style)
{
    const auto scrolls = [](Keyword value) { return value == Keyword::Scroll || value == Keyword::Auto || value == Keyword::Overlay; };
    return scrolls(style.box().overflowX) || scrolls(style.box().overflowY);
}

const Value* clipShape(const Value* root, Keyword& reference)
{
    reference = Keyword::BorderBox;
    if (!root)
        return nullptr;
    if (root->kind == ValueKind::Function)
        return root;
    if (root->isKeyword()) {
        reference = root->keywordValue();
        return nullptr;
    }
    if (root->kind != ValueKind::List || root->count != 2 || root->items()[0].kind != ValueKind::Function || !root->items()[1].isKeyword())
        return nullptr;
    reference = root->items()[1].keywordValue();
    return &root->items()[0];
}

Radii shapeRadii(const Value& value, const Rect& reference)
{
    if (value.kind != ValueKind::List || value.count != 2)
        return {};
    float corners[2][4] {};
    for (u32 axis = 0; axis < 2; ++axis) {
        const Value& list = value.items()[axis];
        if (list.kind != ValueKind::List || !list.count)
            return {};
        const float basis = axis ? reference.height : reference.width;
        const u32 count = list.count;
        const u32 sources[4] { 0, count > 1 ? 1u : 0u, count > 2 ? 2u : 0u, count > 3 ? 3u : count > 1 ? 1u : 0u };
        for (u32 index = 0; index < 4; ++index)
            corners[axis][index] = fmaxf(0, lengthOf(list.items()[sources[index]], basis));
    }
    return { corners[0][0], corners[1][0], corners[0][1], corners[1][1], corners[0][2], corners[1][2], corners[0][3], corners[1][3] };
}

void shapeEllipse(const Value* arguments, bool ellipse, const Rect& reference, Rect& rect, Radii& radii)
{
    const Value* center = arguments + (ellipse ? 2 : 1);
    const float x = lengthOf(center[0], reference.width), y = lengthOf(center[1], reference.height);
    const float nearX = fminf(fabsf(x), fabsf(reference.width - x)), farX = fmaxf(fabsf(x), fabsf(reference.width - x));
    const float nearY = fminf(fabsf(y), fabsf(reference.height - y)), farY = fmaxf(fabsf(y), fabsf(reference.height - y));
    float radius[2];
    for (u32 axis = 0; axis < 2; ++axis) {
        const Value& value = arguments[ellipse ? axis : 0];
        const float nearest = ellipse ? (axis ? nearY : nearX) : fminf(nearX, nearY);
        const float farthest = ellipse ? (axis ? farY : farX) : fmaxf(farX, farY);
        const float basis = ellipse ? (axis ? reference.height : reference.width)
            : sqrtf((reference.width * reference.width + reference.height * reference.height) / 2);
        if (value.isKeyword(Keyword::ClosestSide))
            radius[axis] = nearest;
        else if (value.isKeyword(Keyword::FarthestSide))
            radius[axis] = farthest;
        else if (value.isKeyword(Keyword::ClosestCorner))
            radius[axis] = ellipse ? nearest * sqrtf(2) : hypotf(nearX, nearY);
        else if (value.isKeyword(Keyword::FarthestCorner))
            radius[axis] = ellipse ? farthest * sqrtf(2) : hypotf(farX, farY);
        else
            radius[axis] = fmaxf(0, lengthOf(value, basis));
    }
    rect = { reference.x + x - radius[0], reference.y + y - radius[1], radius[0] * 2, radius[1] * 2 };
    radii = { radius[0], radius[1], radius[0], radius[1], radius[0], radius[1], radius[0], radius[1] };
}

class ShapeOutline {
public:
    ShapeOutline(Vector<PolygonPoint, Pool::Raster>& points, const Rect& reference) : m_points(points), m_x(reference.x), m_y(reference.y) {}

    void moveTo(float x, float y)
    {
        close();
        m_start = m_points.size();
        m_startX = x;
        m_startY = y;
        m_currentX = x;
        m_currentY = y;
        add(x, y);
    }

    void lineTo(float x, float y)
    {
        if (m_start == m_points.size())
            add(m_currentX, m_currentY);
        add(x, y);
        m_currentX = x;
        m_currentY = y;
    }

    void cubicTo(float x1, float y1, float x2, float y2, float x, float y)
    {
        const float fromX = m_currentX, fromY = m_currentY;
        for (u32 step = 1; step <= kCurveSteps; ++step) {
            const float t = static_cast<float>(step) / kCurveSteps, u = 1 - t;
            const float a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t;
            lineTo(a * fromX + b * x1 + c * x2 + d * x, a * fromY + b * y1 + c * y2 + d * y);
        }
    }

    void arcTo(float radiusX, float radiusY, float rotation, bool large, bool sweep, float x, float y)
    {
        const float fromX = m_currentX, fromY = m_currentY;
        radiusX = fabsf(radiusX);
        radiusY = fabsf(radiusY);
        if (fromX == x && fromY == y)
            return;
        if (!(radiusX > 0) || !(radiusY > 0)) {
            lineTo(x, y);
            return;
        }
        const float angle = rotation * kPi / 180, cosine = cosf(angle), sine = sinf(angle);
        const float halfX = (fromX - x) / 2, halfY = (fromY - y) / 2;
        const float px = cosine * halfX + sine * halfY, py = cosine * halfY - sine * halfX;
        const float overflow = px * px / (radiusX * radiusX) + py * py / (radiusY * radiusY);
        if (overflow > 1) {
            radiusX *= sqrtf(overflow);
            radiusY *= sqrtf(overflow);
        }
        const float weight = radiusX * radiusX * py * py + radiusY * radiusY * px * px;
        const float scale = sqrtf(fmaxf(0, radiusX * radiusX * radiusY * radiusY / weight - 1)) * (large == sweep ? -1 : 1);
        const float cx = scale * radiusX * py / radiusY, cy = -scale * radiusY * px / radiusX;
        const float centerX = cosine * cx - sine * cy + (fromX + x) / 2, centerY = sine * cx + cosine * cy + (fromY + y) / 2;
        const float start = atan2f((py - cy) / radiusY, (px - cx) / radiusX);
        float extent = atan2f((-py - cy) / radiusY, (-px - cx) / radiusX) - start;
        if (sweep && extent < 0)
            extent += 2 * kPi;
        else if (!sweep && extent > 0)
            extent -= 2 * kPi;
        const u32 steps = static_cast<u32>(fmaxf(1, ceilf(fabsf(extent) * kCurveSteps / kPi)));
        for (u32 step = 1; step < steps; ++step) {
            const float at = start + extent * static_cast<float>(step) / static_cast<float>(steps);
            const float ex = radiusX * cosf(at), ey = radiusY * sinf(at);
            lineTo(centerX + cosine * ex - sine * ey, centerY + sine * ex + cosine * ey);
        }
        lineTo(x, y);
    }

    void close()
    {
        if (m_start == m_points.size())
            return;
        const PolygonPoint first = m_points[m_start];
        m_points.push(first);
        if (m_start) {
            const PolygonPoint anchor = m_points[0];
            m_points.push(anchor);
        }
        m_start = m_points.size();
        m_currentX = m_startX;
        m_currentY = m_startY;
    }

private:
    void add(float x, float y) { m_points.push({ m_x + x, m_y + y }); }

    Vector<PolygonPoint, Pool::Raster>& m_points;
    usize m_start { 0 };
    float m_x;
    float m_y;
    float m_startX { 0 };
    float m_startY { 0 };
    float m_currentX { 0 };
    float m_currentY { 0 };
};

void outlinePath(StringView data, ShapeOutline& outline)
{
    css::PathDataParser parser(data);
    css::PathSegment segment;
    float x = 0, y = 0, startX = 0, startY = 0;
    while (parser.next(segment)) {
        const float* v = segment.values;
        switch (segment.command) {
        case css::PathCommand::MoveTo:
            outline.moveTo(v[0], v[1]);
            startX = x = v[0];
            startY = y = v[1];
            break;
        case css::PathCommand::LineTo:
            outline.lineTo(v[0], v[1]);
            x = v[0];
            y = v[1];
            break;
        case css::PathCommand::CubicTo:
            outline.cubicTo(v[0], v[1], v[2], v[3], v[4], v[5]);
            x = v[4];
            y = v[5];
            break;
        case css::PathCommand::QuadTo:
            outline.cubicTo(x + (v[0] - x) * 2 / 3, y + (v[1] - y) * 2 / 3, v[2] + (v[0] - v[2]) * 2 / 3, v[3] + (v[1] - v[3]) * 2 / 3, v[2], v[3]);
            x = v[2];
            y = v[3];
            break;
        case css::PathCommand::ArcTo:
            outline.arcTo(v[0], v[1], v[2], v[3] != 0, v[4] != 0, v[5], v[6]);
            x = v[5];
            y = v[6];
            break;
        case css::PathCommand::Close:
            outline.close();
            x = startX;
            y = startY;
            break;
        }
    }
    outline.close();
}

}

bool hasClipPath(const ComputedStyle& style)
{
    const Value* root = style.visual().clipPath.get();
    if (!root || root->isKeyword(Keyword::None))
        return false;
    Keyword reference;
    const Value* shape = clipShape(root, reference);
    if (!shape)
        return root->isKeyword();
    const Keyword name = shape->functionName();
    return (name != Keyword::Polygon && name != Keyword::Path) || !scrollsItself(style);
}

void beginClipPath(DisplayList& list, const ComputedStyle& style, const BoxFrame& frame, ClipShape& shape)
{
    Keyword referenceBox;
    const Value* function = clipShape(style.visual().clipPath.get(), referenceBox);
    Rect reference = frame.rect;
    Radii radii = frame.radii;
    if (referenceBox == Keyword::PaddingBox || referenceBox == Keyword::ContentBox || referenceBox == Keyword::FillBox) {
        reference = innerRect(reference, frame.border);
        radii = innerRadii(radii, frame.border);
        if (referenceBox != Keyword::PaddingBox) {
            reference = innerRect(reference, frame.padding);
            radii = innerRadii(radii, frame.padding);
        }
    } else if (referenceBox == Keyword::MarginBox) {
        reference = { reference.x - frame.margin.left, reference.y - frame.margin.top,
            fmaxf(0, reference.width + frame.margin.left + frame.margin.right), fmaxf(0, reference.height + frame.margin.top + frame.margin.bottom) };
    }
    if (!function) {
        list.pushRoundedClip(reference, radii);
        return;
    }
    const Value* arguments = function->items();
    const Keyword name = function->functionName();
    if (name == Keyword::Polygon || name == Keyword::Path) {
        shape.evenOdd = arguments[0].isKeyword(Keyword::Evenodd);
        ShapeOutline outline(shape.points, reference);
        if (name == Keyword::Path) {
            outlinePath(arguments[1].text(), outline);
        } else {
            for (u32 index = 2; index + 1 < function->count; index += 2) {
                const float x = lengthOf(arguments[index], reference.width), y = lengthOf(arguments[index + 1], reference.height);
                if (index == 2)
                    outline.moveTo(x, y);
                else
                    outline.lineTo(x, y);
            }
            outline.close();
        }
        if (shape.points.size() < 3 || shape.points.size() > kMaximumShapePoints) {
            shape.points.clear();
            list.pushClip({ reference.x, reference.y, 0, 0 });
            return;
        }
        float left = shape.points[0].x, right = left, top = shape.points[0].y, bottom = top;
        for (const PolygonPoint& point : shape.points) {
            left = fminf(left, point.x);
            right = fmaxf(right, point.x);
            top = fminf(top, point.y);
            bottom = fmaxf(bottom, point.y);
        }
        list.pushClip({ left, top, right - left, bottom - top });
        list.beginLayer(1);
        return;
    }
    Rect rect;
    if (name == Keyword::Circle || name == Keyword::Ellipse) {
        shapeEllipse(arguments, name == Keyword::Ellipse, reference, rect, radii);
    } else {
        const auto edge = [&](u32 index, float basis, float automatic) {
            return arguments[index].isKeyword() ? automatic : lengthOf(arguments[index], basis);
        };
        float left, top, right, bottom;
        if (name == Keyword::Xywh) {
            left = edge(0, reference.width, 0);
            top = edge(1, reference.height, 0);
            right = left + edge(2, reference.width, 0);
            bottom = top + edge(3, reference.height, 0);
        } else {
            top = edge(0, reference.height, 0);
            right = edge(1, reference.width, reference.width);
            bottom = edge(2, reference.height, reference.height);
            left = edge(3, reference.width, 0);
            if (name == Keyword::Inset) {
                right = reference.width - right;
                bottom = reference.height - bottom;
            }
        }
        rect = { reference.x + left, reference.y + top, fmaxf(0, right - left), fmaxf(0, bottom - top) };
        radii = shapeRadii(arguments[4], reference).constrained(rect.width, rect.height);
    }
    if (rect.isEmpty())
        list.pushClip({ rect.x, rect.y, 0, 0 });
    else
        list.pushRoundedClip(rect, radii);
}

void endClipPath(DisplayList& list, const ClipShape& shape)
{
    if (!shape.points.isEmpty()) {
        list.beginLayer(1, LayerBlend::DestinationIn);
        list.fillPolygon(shape.points.data(), static_cast<u32>(shape.points.size()), 0xffffffff, shape.evenOdd);
        list.endLayer();
        list.endLayer();
    }
    list.popClip();
}

bool hasMask(const ComputedStyle& style)
{
    const style::TreeRef& image = style.visual().maskImage;
    const Value* root = image.get();
    if (!root || root->isKeyword() || scrollsItself(style))
        return false;
    bool masked = false;
    for (u32 index = 0; index < layerCount(image); ++index) {
        const Value* value = layerValue(image, index);
        if (!value || value->isKeyword())
            continue;
        if (value->kind == ValueKind::Url && value->text().startsWith("#"))
            return false;
        masked = true;
    }
    return masked;
}

void beginMask(DisplayList& list, const BoxFrame& frame)
{
    list.pushClip(frame.rect);
    list.beginLayer(1);
}

void endMask(DisplayList& list, const BoxImageSources& sources, const ComputedStyle& style, const BoxFrame& frame)
{
    const style::StyleVisualData& visual = style.visual();
    const ImageLayers layers { visual.maskImage, visual.maskSize, visual.maskRepeat, visual.maskPositionX, visual.maskPositionY,
        visual.maskClip, visual.maskOrigin, Keyword::BorderBox, true };
    list.beginLayer(1, LayerBlend::DestinationIn);
    const u32 count = layerCount(layers.image);
    for (u32 layer = count; layer > 0; --layer) {
        const LayerBlend blend = layer < count ? maskBlend(layerKeyword(visual.maskComposite, layer - 1, Keyword::Add)) : LayerBlend::SourceOver;
        if (blend != LayerBlend::SourceOver)
            list.beginLayer(1, blend);
        paintImageLayer(list, sources, layers, layer - 1, style.color(), frame);
        if (blend != LayerBlend::SourceOver)
            list.endLayer();
    }
    list.endLayer();
    list.endLayer();
    list.popClip();
}

}
