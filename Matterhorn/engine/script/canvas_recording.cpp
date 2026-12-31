#include "script/canvas_recording.h"

#include "canvas_accelerator.h"

#include <math.h>
#include <string.h>

namespace mh::script {

namespace {

constexpr double kPi = 3.14159265358979323846;
constexpr double kThinnestDisc = 0.5;
constexpr usize kMaximumImageBytes = 16u << 20;

namespace processor {

constexpr double kDisc = 4;
constexpr double kDiscEdgePixel = 0.45;
constexpr double kBox = 12;
constexpr double kBoxRow = 0.95;
constexpr double kFilledPixel = 0.008;
constexpr double kMask = 5;
constexpr double kMaskPixel = 0.1;

}

namespace accelerator {

constexpr double kStartup = 55000;
constexpr double kFrame = 2500;
constexpr double kFramePixel = 0.04;
constexpr double kQuad = 6.5;
constexpr double kFilledPixel = 0.008;
constexpr double kMask = 12;
constexpr double kMaskPixel = 0.02;
constexpr double kPreparedPixel = 0.045;
constexpr double kRequiredGain = 2;

}

template <typename T> usize bytesOf(const Vector<T, Pool::Raster>& values)
{
    return values.size() * sizeof(T);
}

bool isSamePattern(const paint::CanvasPattern& first, const paint::CanvasPattern& second)
{
    return first.image.pixels == second.image.pixels && first.image.width == second.image.width && first.repeatsX == second.repeatsX
        && first.repeatsY == second.repeatsY && first.smooth == second.smooth && !memcmp(first.inverse, second.inverse, sizeof(first.inverse));
}

bool isSamePen(const paint::CanvasStroke& first, const paint::CanvasStroke& second)
{
    return first.width == second.width && first.miterLimit == second.miterLimit && first.cap == second.cap && first.join == second.join
        && !memcmp(first.matrix, second.matrix, sizeof(first.matrix));
}

}

CanvasRecording::CanvasRecording(u32 width, u32 height, bool opaque)
    : m_width(width)
    , m_height(height)
    , m_opaque(opaque)
{
}

void CanvasRecording::castShadow(const paint::CanvasPaint& paint, const paint::CanvasShadow& shadow)
{
    paint::CanvasPaint tinted = paint;
    tinted.color = shadow.color;
    const double geometry[] = { shadow.blur, shadow.x, shadow.y };
    append(Kind::Shadow, tinted).geometry = keep({ geometry, sizeof(geometry) / sizeof(double) }, {});
}

void CanvasRecording::blendNext(const paint::CanvasPaint& paint)
{
    append(Kind::Blend, paint);
}

void CanvasRecording::fill(const paint::CanvasPaint& paint, const CanvasPath& path, CanvasPath::Rule rule)
{
    if (coversSurface(paint, path.commands()))
        discard();
    if (recordDisc(paint, path, nullptr))
        return;
    Command& command = append(Kind::Fill, paint);
    command.rule = rule;
    command.geometry = m_lastGeometry = keep(path.commands(), m_lastGeometry);
}

void CanvasRecording::stroke(const paint::CanvasPaint& paint, const CanvasPath& path, const CanvasPath::Stroke& stroke)
{
    if (recordDisc(paint, path, &stroke))
        return;
    Command& command = append(Kind::Stroke, paint);
    command.geometry = m_lastGeometry = keep(path.commands(), m_lastGeometry);
    command.resource = keepPen(stroke);
}

void CanvasRecording::drawMask(const paint::CanvasPaint& paint, const paint::CanvasBitmap& mask, const paint::CanvasPlacement& placement)
{
    Command& command = append(Kind::Mask, paint);
    paint::CanvasPlacement aligned = placement;
    paint::alignMaskToPixels(aligned);
    command.geometry = keep({ aligned.matrix, sizeof(aligned) / sizeof(double) }, {});
    command.resource = static_cast<u32>(m_masks.size());
    command.width = mask.width;
    command.height = mask.height;
    m_masks.append(mask.pixels, static_cast<usize>(mask.width) * mask.height);
}

void CanvasRecording::drawImage(const paint::CanvasPaint& paint, js::Value buffer, const paint::CanvasBitmap& image, bool smooth, const paint::CanvasPlacement& placement)
{
    Command& command = append(Kind::Image, paint);
    command.geometry = keep({ placement.matrix, sizeof(placement) / sizeof(double) }, {});
    command.smooth = smooth;
    command.width = image.width;
    command.height = image.height;
    command.resource = holdImage(buffer, image);
}

u32 CanvasRecording::holdImage(js::Value buffer, const paint::CanvasBitmap& image)
{
    if (m_images.isEmpty() || m_images.last().pixels != image.pixels) {
        m_images.push({ buffer, image.pixels });
        m_imageBytes += static_cast<usize>(image.width) * image.height * 4;
    }
    return static_cast<u32>(m_images.size() - 1);
}

usize CanvasRecording::bytes() const
{
    return bytesOf(m_commands) + bytesOf(m_numbers) + bytesOf(m_masks) + bytesOf(m_pens) + bytesOf(m_patterns);
}

bool CanvasRecording::isFull() const
{
    return bytes() >= kMaximumBytes || m_imageBytes >= kMaximumImageBytes;
}

bool CanvasRecording::recordDisc(const paint::CanvasPaint& paint, const CanvasPath& path, const CanvasPath::Stroke* stroke)
{
    CanvasPath::Circle circle;
    if (!CanvasPath::singleCircle(path.commands(), circle))
        return false;
    paint::CanvasDisc disc { circle.x, circle.y, circle.radius, 0 };
    if (stroke) {
        const double* m = stroke->pen.matrix;
        if (!stroke->transformed || !stroke->dash.isEmpty() || !CanvasPath::preservesCircles(m))
            return false;
        const double halfWidth = stroke->pen.width * hypot(m[0], m[1]) / 2;
        disc.outerRadius += halfWidth;
        disc.innerRadius = circle.radius - halfWidth;
    }
    if (!(disc.outerRadius >= kThinnestDisc))
        return false;
    append(Kind::Disc, paint).geometry = keep({ &disc.x, sizeof(disc) / sizeof(double) }, {});
    return true;
}

template <typename T> T CanvasRecording::structure(const Command& command) const
{
    T value;
    memcpy(&value, numbers(command.geometry).data(), sizeof(value));
    return value;
}

bool CanvasRecording::startsEmpty() const
{
    if (m_commands.isEmpty() || m_commands[0].kind != Kind::Fill || m_commands[0].operation != paint::CanvasOperation::Clear)
        return false;
    const Command& first = m_commands[0];
    return coversSurface(paintOf(first), numbers(first.geometry));
}

bool CanvasRecording::findStraightLine(const Command& command, StraightLine& line) const
{
    const Pen& pen = m_pens[command.resource];
    const double* m = pen.shape.matrix;
    if (!pen.transformed || pen.dash.count || pen.shape.cap == paint::StrokeCap::Round || !CanvasPath::preservesCircles(m))
        return false;
    line.ends = CanvasPath::singleLine(numbers(command.geometry));
    if (!line.ends)
        return false;
    line.length = hypot(line.ends[4] - line.ends[1], line.ends[5] - line.ends[2]);
    line.halfWidth = pen.shape.width * hypot(m[0], m[1]) / 2;
    line.halfLength = line.length / 2 + (pen.shape.cap == paint::StrokeCap::Square ? line.halfWidth : 0);
    return line.length > 0 && isfinite(line.length);
}

double CanvasRecording::coveredPixels(const CanvasPath::Extent& extent) const
{
    const double width = min<double>(m_width, extent.right) - max(0.0, extent.left), height = min<double>(m_height, extent.bottom) - max(0.0, extent.top);
    return width > 0 && height > 0 ? width * height : 0;
}

double CanvasRecording::boxSaving(double width, double height, double area) const
{
    const double rows = min<double>(m_height, height);
    area = min(area, rows * min<double>(m_width, width));
    return processor::kBox + processor::kBoxRow * rows - accelerator::kQuad + (processor::kFilledPixel - accelerator::kFilledPixel) * area;
}

double CanvasRecording::discSaving(const paint::CanvasDisc& disc) const
{
    const double box = coveredPixels({ disc.x - disc.outerRadius, disc.y - disc.outerRadius, disc.x + disc.outerRadius, disc.y + disc.outerRadius });
    if (!box)
        return 0;
    const double inner = max(0.0, disc.innerRadius), radii = disc.outerRadius + inner, whole = 4 * disc.outerRadius * disc.outerRadius;
    const double drawing = kPi * radii * (2 * processor::kDiscEdgePixel + processor::kFilledPixel * (disc.outerRadius - inner));
    return processor::kDisc - accelerator::kQuad - accelerator::kFilledPixel * box + (box < whole ? drawing * box / whole : drawing);
}

double CanvasRecording::savingFor(const Command& command) const
{
    const Span<const double> geometry = numbers(command.geometry);
    if (command.kind == Kind::Mask) {
        const auto placement = structure<paint::CanvasPlacement>(command);
        const double* m = placement.matrix;
        const double area = min(fabs(m[0] * m[3] - m[1] * m[2]) * placement.width * placement.height, static_cast<double>(m_width) * m_height);
        if (m[1] != 0 || m[2] != 0)
            return -accelerator::kPreparedPixel * area;
        return processor::kMask - accelerator::kMask + (processor::kMaskPixel - accelerator::kMaskPixel) * area;
    }
    if (command.kind == Kind::Disc)
        return discSaving(structure<paint::CanvasDisc>(command));
    CanvasPath::Extent extent;
    if (!CanvasPath::extent(geometry, extent))
        return 0;
    StraightLine line;
    const double* corners = command.kind == Kind::Fill ? CanvasPath::singleRectangle(geometry) : nullptr;
    if (corners && ((corners[1] == corners[3] && corners[2] == corners[4]) || (corners[0] == corners[2] && corners[3] == corners[5])))
        return coveredPixels(extent) > 0 ? boxSaving(extent.right - extent.left, extent.bottom - extent.top, coveredPixels(extent)) : 0;
    if (command.kind == Kind::Stroke && findStraightLine(command, line)) {
        const double reach = line.halfWidth;
        extent = { extent.left - reach, extent.top - reach, extent.right + reach, extent.bottom + reach };
        return coveredPixels(extent) > 0 ? boxSaving(extent.right - extent.left, extent.bottom - extent.top, 4 * line.halfLength * line.halfWidth) : 0;
    }
    return -accelerator::kPreparedPixel * coveredPixels(extent);
}

bool CanvasRecording::estimateSaving(double& microseconds) const
{
    microseconds = 0;
    for (usize index = 1; index < m_commands.size(); ++index) {
        const Command& command = m_commands[index];
        if (command.kind >= Kind::Image || command.operation != paint::CanvasOperation::SourceOver || command.gradient.count || command.pattern)
            return false;
        microseconds += savingFor(command);
    }
    return true;
}

bool CanvasRecording::isWorthAccelerating(double& missedSaving) const
{
    const paint::CanvasAcceleration state = paint::canvasAcceleration();
    double saving = 0;
    if (state == paint::CanvasAcceleration::Unavailable || !startsEmpty() || !estimateSaving(saving))
        return false;
    const double frame = accelerator::kFrame + accelerator::kFramePixel * m_width * m_height;
    if (!(saving >= frame * accelerator::kRequiredGain))
        return false;
    missedSaving += saving - frame;
    if (state == paint::CanvasAcceleration::Cold && missedSaving < accelerator::kStartup)
        return false;
    missedSaving = 0;
    return true;
}

bool CanvasRecording::accelerate(u8* pixels) const
{
    paint::CanvasBatch batch(m_width, m_height, m_opaque);
    CanvasPath path;
    CanvasPath::Shape shape;
    Range clips;
    for (usize index = 1; index < m_commands.size(); ++index) {
        const Command& command = m_commands[index];
        if (!(command.clips == clips) && !batch.setClips(numbers(command.clips)))
            return false;
        clips = command.clips;
        batch.setColor(command.color, command.opacity);
        if (!addToBatch(command, path, shape, batch))
            return false;
    }
    return paint::drawCanvasBatch(batch, pixels);
}

bool CanvasRecording::addToBatch(const Command& command, CanvasPath& path, CanvasPath::Shape& shape, paint::CanvasBatch& batch) const
{
    const Span<const double> geometry = numbers(command.geometry);
    if (command.kind == Kind::Mask)
        return batch.addMask({ m_masks.data() + command.resource, command.width, command.height }, structure<paint::CanvasPlacement>(command));
    if (command.kind == Kind::Disc) {
        const auto disc = structure<paint::CanvasDisc>(command);
        batch.addDisc(disc.x, disc.y, disc.outerRadius, disc.innerRadius);
        return true;
    }
    if (command.kind == Kind::Fill) {
        path.assign(geometry);
        path.pack(command.rule, shape);
        return batch.addShape(shape);
    }
    StraightLine line;
    if (findStraightLine(command, line)) {
        const double* ends = line.ends;
        batch.addBox((ends[1] + ends[4]) / 2, (ends[2] + ends[5]) / 2, (ends[4] - ends[1]) / line.length, (ends[5] - ends[2]) / line.length, line.halfLength, line.halfWidth);
        return true;
    }
    const Pen& pen = m_pens[command.resource];
    path.assign(geometry);
    path.packStroke({ pen.shape, pen.dashOffset, numbers(pen.dash), pen.transformed }, shape);
    return batch.addShape(shape);
}

void CanvasRecording::rasterize(u8* pixels) const
{
    const paint::CanvasSurface surface { pixels, m_width, m_height, m_opaque };
    Tracing tracing;
    const Command* const end = m_commands.data() + m_commands.size();
    for (const Command* next = m_commands.data(); next < end; ++next) {
        const Command& command = *next;
        const paint::CanvasPaint paint = paintOf(command);
        if (command.kind >= Kind::Mask) {
            if (command.kind == Kind::Shadow) {
                rasterizeShadow(surface, command, next[next[1].kind == Kind::Blend ? 2 : 1], tracing);
                continue;
            }
            if (command.kind == Kind::Blend) {
                rasterizeBlended(surface, *++next, tracing);
                continue;
            }
            const auto placement = structure<paint::CanvasPlacement>(command);
            if (command.kind == Kind::Mask)
                paint::paintCanvasMask(surface, paint, { m_masks.data() + command.resource, command.width, command.height }, placement);
            else
                paint::paintCanvasImage(surface, paint, { m_images[command.resource].pixels, command.width, command.height }, command.smooth, placement);
            continue;
        }
        if (command.kind == Kind::Disc) {
            paint::paintCanvasDisc(surface, paint, structure<paint::CanvasDisc>(command));
            continue;
        }
        trace(command, tracing);
        paint::paintCanvasShape(surface, paint, { tracing.shape.data(), tracing.shape.size() });
    }
}

void CanvasRecording::trace(const Command& command, Tracing& tracing) const
{
    if (!(command.geometry == tracing.flattened)) {
        tracing.path.assign(numbers(command.geometry));
        tracing.flattened = command.geometry;
    }
    if (command.kind == Kind::Fill) {
        tracing.path.pack(command.rule, tracing.shape);
        return;
    }
    const Pen& pen = m_pens[command.resource];
    tracing.path.packStroke({ pen.shape, pen.dashOffset, numbers(pen.dash), pen.transformed }, tracing.shape);
}

paint::CanvasArea CanvasRecording::areaOf(const Command& command, Tracing& tracing) const
{
    if (command.kind == Kind::Mask || command.kind == Kind::Image)
        return paint::canvasPlacementArea(structure<paint::CanvasPlacement>(command));
    if (command.kind == Kind::Disc)
        return paint::canvasDiscArea(structure<paint::CanvasDisc>(command));
    trace(command, tracing);
    return paint::canvasShapeArea({ tracing.shape.data(), tracing.shape.size() });
}

void CanvasRecording::paintInto(paint::CanvasLayer& layer, const Command& command, float opacity, Tracing& tracing) const
{
    const paint::CanvasSurface surface = layer.surface();
    const bool isStencil = command.operation == paint::CanvasOperation::Empty;
    const paint::CanvasPaint paint = isStencil ? paint::CanvasPaint { paint::CanvasOperation::SourceOver, 0xff, 1, {}, {} } : layer.paintOf(paintOf(command), opacity);
    if (command.kind == Kind::Mask || command.kind == Kind::Image) {
        auto placement = structure<paint::CanvasPlacement>(command);
        layer.place(placement);
        if (isStencil && command.kind == Kind::Image)
            paint::paintCanvasStencil(surface, paint, placement);
        else if (command.kind == Kind::Mask)
            paint::paintCanvasMask(surface, paint, { m_masks.data() + command.resource, command.width, command.height }, placement);
        else
            paint::paintCanvasImage(surface, paint, { m_images[command.resource].pixels, command.width, command.height }, command.smooth, placement);
        return;
    }
    if (command.kind == Kind::Disc) {
        auto disc = structure<paint::CanvasDisc>(command);
        layer.place(disc);
        paint::paintCanvasDisc(surface, paint, disc);
        return;
    }
    layer.place({ tracing.shape.data(), tracing.shape.size() });
    paint::paintCanvasShape(surface, paint, { tracing.shape.data(), tracing.shape.size() });
}

void CanvasRecording::rasterizeShadow(const paint::CanvasSurface& surface, const Command& command, const Command& caster, Tracing& tracing) const
{
    const paint::CanvasArea area = areaOf(caster, tracing);
    if (area.isEmpty())
        return;
    const Span<const double> geometry = numbers(command.geometry);
    const paint::CanvasPaint paint = paintOf(command);
    paint::CanvasShadowLayer layer(surface, paint, { command.color, geometry[0], geometry[1], geometry[2] }, area);
    if (!layer.isEmpty())
        paintInto(layer, caster, 1, tracing);
    layer.cast(surface, paint);
}

void CanvasRecording::rasterizeBlended(const paint::CanvasSurface& surface, const Command& command, Tracing& tracing) const
{
    const paint::CanvasArea area = areaOf(command, tracing);
    if (area.isEmpty())
        return;
    const paint::CanvasPaint paint = paintOf(command);
    paint::CanvasBlendLayer layer(surface, paint, area);
    if (!layer.isEmpty())
        paintInto(layer, command, command.opacity, tracing);
    layer.blend(surface, paint);
}

CanvasRecording::Command& CanvasRecording::append(Kind kind, const paint::CanvasPaint& paint)
{
    Command command {};
    command.kind = kind;
    command.operation = paint.operation;
    command.color = paint.color;
    command.opacity = paint.opacity;
    command.clips = m_lastClips = keep(paint.clips, m_lastClips);
    command.gradient = m_lastGradient = keep(paint.gradient, m_lastGradient);
    command.pattern = paint.pattern ? keepPattern(*paint.pattern) : 0;
    m_commands.push(command);
    return m_commands.last();
}

paint::CanvasPaint CanvasRecording::paintOf(const Command& command) const
{
    return { command.operation, command.color, command.opacity, numbers(command.gradient), numbers(command.clips),
        command.pattern ? &m_patterns[command.pattern - 1] : nullptr };
}

u32 CanvasRecording::keepPattern(const paint::CanvasPattern& pattern)
{
    if (m_patterns.isEmpty() || !isSamePattern(m_patterns.last(), pattern))
        m_patterns.push(pattern);
    return static_cast<u32>(m_patterns.size());
}

CanvasRecording::Range CanvasRecording::keep(Span<const double> values, const Range& previous)
{
    if (values.isEmpty())
        return {};
    const usize bytes = values.size() * sizeof(double);
    if (previous.count == values.size() && !memcmp(m_numbers.data() + previous.start, values.data(), bytes))
        return previous;
    const Range range { static_cast<u32>(m_numbers.size()), static_cast<u32>(values.size()) };
    m_numbers.append(values.data(), values.size());
    return range;
}

u32 CanvasRecording::keepPen(const CanvasPath::Stroke& stroke)
{
    const Range last = m_pens.isEmpty() ? Range {} : m_pens.last().dash;
    const Range dash = keep(stroke.dash, last);
    if (m_pens.isEmpty() || !(dash == last) || m_pens.last().dashOffset != stroke.dashOffset || m_pens.last().transformed != stroke.transformed
        || !isSamePen(m_pens.last().shape, stroke.pen))
        m_pens.push({ stroke.pen, stroke.dashOffset, stroke.transformed, dash });
    return static_cast<u32>(m_pens.size() - 1);
}

bool CanvasRecording::coversSurface(const paint::CanvasPaint& paint, Span<const double> commands) const
{
    const bool replaces = paint.operation == paint::CanvasOperation::Clear
        || (paint.operation == paint::CanvasOperation::SourceOver && paint.gradient.isEmpty() && !paint.pattern && (paint.color & 0xff) == 0xff && paint.opacity == 1);
    if (!replaces || !paint.clips.isEmpty())
        return false;
    const double* corners = CanvasPath::singleRectangle(commands);
    if (!corners)
        return false;
    const bool upright = corners[1] == corners[3] && corners[2] == corners[4] && corners[5] == corners[7] && corners[6] == corners[0];
    const bool turned = corners[0] == corners[2] && corners[3] == corners[5] && corners[4] == corners[6] && corners[7] == corners[1];
    return (upright || turned) && min(corners[0], corners[4]) <= 0 && max(corners[0], corners[4]) >= m_width
        && min(corners[1], corners[5]) <= 0 && max(corners[1], corners[5]) >= m_height;
}

void CanvasRecording::discard()
{
    m_commands.clear();
    m_numbers.clear();
    m_masks.clear();
    m_pens.clear();
    m_images.clear();
    m_patterns.clear();
    m_imageBytes = 0;
    m_lastClips = {};
    m_lastGradient = {};
    m_lastGeometry = {};
}

}
