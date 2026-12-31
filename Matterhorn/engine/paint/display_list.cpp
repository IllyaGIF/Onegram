#include "paint/display_list.h"

#include "platform/trace.h"

#include <math.h>
#include <string.h>

namespace mh::paint {

Radii Radii::constrained(float width, float height) const
{
    double scale = 1;
    const auto limit = [&](float first, float second, float side) {
        const double sum = static_cast<double>(first) + second;
        if (sum > side && sum > 0)
            scale = fmin(scale, fmax(0, side) / sum);
    };
    limit(topLeftX, topRightX, width);
    limit(bottomLeftX, bottomRightX, width);
    limit(topLeftY, bottomLeftY, height);
    limit(topRightY, bottomRightY, height);
    const auto scaled = [scale](float radius) { return static_cast<float>(radius * scale); };
    return { scaled(topLeftX), scaled(topLeftY), scaled(topRightX), scaled(topRightY),
        scaled(bottomRightX), scaled(bottomRightY), scaled(bottomLeftX), scaled(bottomLeftY) };
}


Ref<DisplayList> DisplayList::create()
{
    return Ref<DisplayList>::adopt(constructAt<DisplayList>(memory::allocate(Pool::Raster, sizeof(DisplayList))));
}

void DisplayList::destroy(DisplayList* list)
{
    destroyAt(list);
    memory::deallocate(Pool::Raster, list, sizeof(DisplayList));
}

Ref<SurfaceAnimation> SurfaceAnimation::create()
{
    return Ref<SurfaceAnimation>::adopt(constructAt<SurfaceAnimation>(memory::allocate(Pool::Raster, sizeof(SurfaceAnimation))));
}

void SurfaceAnimation::destroy(SurfaceAnimation* animation)
{
    destroyAt(animation);
    memory::deallocate(Pool::Raster, animation, sizeof(SurfaceAnimation));
}

void DisplayList::clear()
{
    m_fixedStart = static_cast<usize>(-1);
    m_separable = false;
    m_fixedBounds = {};
    m_bytes.clear();
    m_fonts.clear();
    m_images.clear();
    m_imageIndex.clear();
    m_animated.clear();
    m_sticky.clear();
    m_attachedSticky = false;
}

void DisplayList::appendRange(const DisplayList& source, usize start, usize end)
{
    MH_CHECK(this != &source && start < end && end <= source.size());
    const usize base = size();
    m_attachedSticky |= source.m_attachedSticky;
    m_bytes.append(source.data() + start, end - start);
    for (usize offset = base; offset < size();) {
        CommandHeader header;
        memcpy(&header, m_bytes.data() + offset, sizeof(header));
        u8* payload = m_bytes.data() + offset + sizeof(header);
        if (header.op == Op::Glyphs || header.op == Op::DrawImage) {
            const bool glyphs = header.op == Op::Glyphs;
            u8* field = payload + (glyphs ? offsetof(GlyphsCommand, font) : offsetof(DrawImageCommand, image));
            u32 index;
            memcpy(&index, field, sizeof(index));
            index = glyphs ? fontIndex(*source.font(index)) : imageIndex(*source.image(index));
            memcpy(field, &index, sizeof(index));
        } else if (header.op == Op::BeginFixed && m_fixedStart > offset) {
            m_fixedStart = offset;
        } else if (header.op == Op::BeginSurface) {
            SurfaceCommand command;
            memcpy(&command, payload, sizeof(command));
            if (const auto* animated = source.animatedSurface(command.identity()))
                animateSurface(animated->identity, animated->outer, animated->animation);
            if (const auto* sticky = (command.flags & kSurfaceSticky) ? source.stickySurface(command.identity()) : nullptr)
                m_sticky.push(*sticky);
        }
        offset += header.size;
    }
}

void DisplayList::appendTranslated(const DisplayList& source, float x, float y)
{
    append(Op::BeginTransformSpace, 0);
    const float baseX = x;
    const float baseY = y;
    auto translate = [&x, &y](Rect rect) -> Rect { return { rect.x + x, rect.y + y, rect.width, rect.height }; };
    for (usize offset = 0; offset < source.size();) {
        CommandHeader header;
        memcpy(&header, source.data() + offset, sizeof(header));
        const u8* payload = source.data() + offset + sizeof(header);
        offset += header.size;
        switch (header.op) {
        case Op::FillRect: {
            FillRectCommand command;
            memcpy(&command, payload, sizeof(command));
            fillRect(translate(command.rect), command.color);
            break;
        }
        case Op::FillRoundedRect: {
            FillRoundedRectCommand command;
            memcpy(&command, payload, sizeof(command));
            fillRoundedRect(translate(command.rect), command.radii, command.color);
            break;
        }
        case Op::FillRing: {
            FillRingCommand command;
            memcpy(&command, payload, sizeof(command));
            fillRing(translate(command.outer), command.outerRadii, translate(command.inner), command.innerRadii, command.color);
            break;
        }
        case Op::FillPolygon: {
            FillPolygonCommand command;
            memcpy(&command, payload, sizeof(command));
            const auto* original = reinterpret_cast<const PolygonPoint*>(payload + sizeof(command));
            u8* destination = append(Op::FillPolygon, sizeof(command) + command.count * sizeof(PolygonPoint));
            memcpy(destination, &command, sizeof(command));
            auto* points = reinterpret_cast<PolygonPoint*>(destination + sizeof(command));
            for (u32 index = 0; index < command.count; ++index)
                points[index] = { original[index].x + x, original[index].y + y };
            break;
        }
        case Op::Glyphs: {
            GlyphsCommand command;
            memcpy(&command, payload, sizeof(command));
            auto* positions = glyphs(*source.font(command.font), command.color, command.count, translate(command.bounds));
            const auto* original = reinterpret_cast<const GlyphPosition*>(payload + sizeof(command));
            for (u32 index = 0; index < command.count; ++index)
                positions[index] = { original[index].glyph, original[index].x + x, original[index].y + y };
            break;
        }
        case Op::PushClip: {
            ClipCommand command;
            memcpy(&command, payload, sizeof(command));
            pushClip(translate(command.rect));
            break;
        }
        case Op::PushRoundedClip: {
            RoundedClipCommand command;
            memcpy(&command, payload, sizeof(command));
            pushRoundedClip(translate(command.rect), command.radii);
            break;
        }
        case Op::PopClip:
            popClip();
            break;
        case Op::BeginLayer: {
            LayerCommand command;
            memcpy(&command, payload, sizeof(command));
            beginLayer(command.opacity, command.blend);
            break;
        }
        case Op::EndLayer:
            endLayer();
            break;
        case Op::BeginFilter: {
            FilterCommand command;
            memcpy(&command, payload, sizeof(command));
            command.bounds = translate(command.bounds);
            u8* destination = append(Op::BeginFilter, header.size - sizeof(header));
            memcpy(destination, payload, header.size - sizeof(header));
            memcpy(destination, &command, sizeof(command));
            break;
        }
        case Op::EndFilter:
            endFilter();
            break;
        case Op::BeginFixed:
            x = baseX + source.viewportX();
            y = baseY + source.viewportY();
            break;
        case Op::EndFixed:
            x = baseX;
            y = baseY;
            break;
        case Op::PushTransform:
        case Op::PushWorldTransform: {
            PlaneTransform transform;
            memcpy(&transform, payload, sizeof(transform));
            transform = PlaneTransform::translation(x, y) * transform * PlaneTransform::translation(-x, -y);
            if (header.op == Op::PushWorldTransform)
                pushWorldTransform(transform);
            else
                pushTransform(transform);
            break;
        }
        case Op::BeginSurface: {
            SurfaceCommand command;
            memcpy(&command, payload, sizeof(command));
            command.transform = PlaneTransform::translation(x, y) * command.transform * PlaneTransform::translation(-x, -y);
            command.flags &= ~static_cast<u32>(kSurfaceSticky);
            memcpy(append(Op::BeginSurface, sizeof(command)), &command, sizeof(command));
            break;
        }
        case Op::BeginTransformSpace:
        case Op::EndTransformSpace:
        case Op::BeginDepthGroup:
        case Op::EndDepthGroup:
        case Op::EndSurface:
            append(header.op, 0);
            break;
        case Op::DepthSurface: {
            DepthPlane plane;
            memcpy(&plane, payload, sizeof(plane));
            plane.offset -= plane.x * x + plane.y * y;
            depthSurface(plane);
            break;
        }
        case Op::PopTransform:
            popTransform();
            break;
        case Op::DrawImage: {
            DrawImageCommand command;
            memcpy(&command, payload, sizeof(command));
            drawImage(*source.image(command.image), translate(command.destination), translate(command.clip));
            break;
        }
        }
    }
    append(Op::EndTransformSpace, 0);
}

u8* DisplayList::append(Op op, usize payload)
{
    usize total = (sizeof(CommandHeader) + payload + 3) & ~static_cast<usize>(3);
    u8* bytes = m_bytes.appendUninitialized(total);
    CommandHeader header {};
    header.op = op;
    header.size = static_cast<u32>(total);
    memcpy(bytes, &header, sizeof(header));
    return bytes + sizeof(CommandHeader);
}

u32 DisplayList::fontIndex(text::RasterFont& font)
{
    for (usize index = m_fonts.size(); index > 0; --index) {
        if (m_fonts[index - 1].get() == &font)
            return static_cast<u32>(index - 1);
    }
    m_fonts.push(Ref<text::RasterFont>::retain(&font));
    return static_cast<u32>(m_fonts.size() - 1);
}

void DisplayList::beginFixed(u64 identity, bool followsBottom)
{
    if (m_fixedStart > size())
        m_fixedStart = size();
    FixedCommand command {};
    memcpy(command.key, &identity, sizeof(identity));
    command.followsBottom = followsBottom;
    memcpy(append(Op::BeginFixed, sizeof(command)), &command, sizeof(command));
}

void PixelRect::unite(const PixelRect& other)
{
    if (other.isEmpty())
        return;
    if (isEmpty()) {
        *this = other;
        return;
    }
    x0 = min(x0, other.x0);
    y0 = min(y0, other.y0);
    x1 = max(x1, other.x1);
    y1 = max(y1, other.y1);
}

void PaintDamage::add(Rect rect)
{
    if (m_full)
        return;
    if (!isfinite(rect.x) || !isfinite(rect.y) || !isfinite(rect.right()) || !isfinite(rect.bottom())) {
        invalidate();
        return;
    }
    for (auto& area : m_regions) {
        if (area.x > rect.right() || area.y > rect.bottom() || area.right() < rect.x || area.bottom() < rect.y)
            continue;
        float x = fminf(area.x, rect.x), y = fminf(area.y, rect.y);
        area = { x, y, fmaxf(area.right(), rect.right()) - x, fmaxf(area.bottom(), rect.bottom()) - y };
        return;
    }
    if (m_regions.size() >= 64)
        invalidate();
    else
        m_regions.push(rect);
}

void PaintDamage::merge(const PaintDamage& other)
{
    if (other.full()) {
        invalidate();
        return;
    }
    for (Rect rect : other.m_regions)
        add(rect);
}

PixelRect PaintDamage::tileRegion(i32 column, i32 row, i32 size, float scale) const
{
    if (m_full)
        return { 0, 0, size, size };
    const float x = static_cast<float>(column) * size, y = static_cast<float>(row) * size;
    const auto start = [size](float edge) { return static_cast<i32>(fmaxf(0, fminf(size, floorf(edge) - 1))); };
    const auto stop = [size](float edge) { return static_cast<i32>(fmaxf(0, fminf(size, ceilf(edge) + 1))); };
    PixelRect region;
    for (const Rect& rect : m_regions)
        region.unite({ start(rect.x * scale - x), start(rect.y * scale - y), stop(rect.right() * scale - x), stop(rect.bottom() * scale - y) });
    return region;
}

namespace {

constexpr float kClipRoundingReach = 8;
constexpr Rect kUnclipped { -1e9f, -1e9f, 2e9f, 2e9f };

Rect polygonBounds(const u8* payload)
{
    const auto* polygon = reinterpret_cast<const FillPolygonCommand*>(payload);
    const auto* points = reinterpret_cast<const PolygonPoint*>(polygon + 1);
    float left = points[0].x, right = left, top = points[0].y, bottom = top;
    for (u32 i = 1; i < polygon->count; ++i) {
        left = fminf(left, points[i].x);
        right = fmaxf(right, points[i].x);
        top = fminf(top, points[i].y);
        bottom = fmaxf(bottom, points[i].y);
    }
    return { left, top, right - left, bottom - top };
}

}

float scaleOf(const PlaneTransform& transform)
{
    if (!(transform.i > 0))
        return 1;
    return fmaxf(hypotf(transform.a, transform.b), hypotf(transform.c, transform.d)) / transform.i;
}

Rect outset(const Rect& rect, float x, float y)
{
    return { rect.x - x, rect.y - y, rect.width + 2 * x, rect.height + 2 * y };
}

float FilterStep::reach() const
{
    const float spread = ceilf(sigma() * 3);
    return kind == FilterKind::DropShadow ? spread + fmaxf(fabsf(values[1]), fabsf(values[2])) : spread;
}

bool drawsContent(Op op)
{
    return op == Op::FillRect || op == Op::FillRoundedRect || op == Op::FillRing || op == Op::FillPolygon
        || op == Op::Glyphs || op == Op::DrawImage;
}

Rect drawBounds(Op op, const u8* payload)
{
    if (op == Op::FillPolygon)
        return polygonBounds(payload);
    Rect rect;
    memcpy(&rect, payload, sizeof(rect));
    if (op == Op::DrawImage) {
        DrawImageCommand image;
        memcpy(&image, payload, sizeof(image));
        const float x = fmaxf(rect.x, image.clip.x), y = fmaxf(rect.y, image.clip.y);
        rect = { x, y, fmaxf(0, fminf(rect.right(), image.clip.right()) - x), fmaxf(0, fminf(rect.bottom(), image.clip.bottom()) - y) };
    }
    return rect;
}

namespace {

struct DamageCursor {
    struct Mapping {
        PlaneTransform transform;
        usize match { 1 };
    };

    struct Clip {
        Rect bounds {};
        usize match { 1 };
    };

    const DisplayList& list;
    const PlaneContent& content;
    usize range { 0 };
    usize offset { 0 };
    usize left { 0 };
    Mapping current;
    Mapping base;
    Clip clip;
    usize layer { 1 };
    usize maskDepth { 0 };
    Rect maskBounds {};
    Vector<Mapping, Pool::Raster> transforms;
    Vector<Mapping, Pool::Raster> spaces;
    Vector<Clip, Pool::Raster> clips;
    Vector<usize, Pool::Raster> layers;
    float spread { 0 };
    Vector<float, Pool::Raster> spreads;

    bool sameState(const DamageCursor& other) const
    {
        const Op op = header().op;
        const bool world = op == Op::PushWorldTransform || op == Op::BeginSurface;
        return current.match && current.match == other.current.match && (!world || (base.match && base.match == other.base.match))
            && clip.match && clip.match == other.clip.match && layer && layer == other.layer;
    }

    DamageCursor(const DisplayList& source, const PlaneContent& plane)
        : list(source)
        , content(plane)
    {
        current.transform = plane.current;
        base.transform = plane.base;
        for (usize index = 0; index < plane.count; ++index)
            left += plane.ranges[index].end - plane.ranges[index].start;
        if (plane.count)
            offset = plane.ranges[0].start;
        enterRange();
    }

    void enterRange()
    {
        while (range < content.count && offset >= content.ranges[range].end) {
            if (++range < content.count)
                offset = content.ranges[range].start;
        }
    }

    usize remaining() const { return left; }
    const CommandHeader& header() const { return *reinterpret_cast<const CommandHeader*>(list.data() + offset); }
    const u8* payload() const { return list.data() + offset + sizeof(CommandHeader); }

    bool equals(const DamageCursor& other) const
    {
        const Op op = header().op;
        if (header().size != other.header().size || op != other.header().op)
            return false;
        const usize length = header().size - sizeof(CommandHeader);
        if (op == Op::BeginFixed)
            return content.viewportX == other.content.viewportX && content.viewportY == other.content.viewportY;
        if (op == Op::BeginSurface)
            return !memcmp(payload() + sizeof(SurfaceCommand::key), other.payload() + sizeof(SurfaceCommand::key), length - sizeof(SurfaceCommand::key));
        if (op != Op::Glyphs && op != Op::DrawImage)
            return !memcmp(payload(), other.payload(), length);
        const bool glyphs = op == Op::Glyphs;
        const usize field = glyphs ? offsetof(GlyphsCommand, font) : offsetof(DrawImageCommand, image);
        const usize tail = field + sizeof(u32);
        if (memcmp(payload(), other.payload(), field)
            || memcmp(payload() + tail, other.payload() + tail, length - tail))
            return false;
        u32 first, second;
        memcpy(&first, payload() + field, sizeof(first));
        memcpy(&second, other.payload() + field, sizeof(second));
        return glyphs ? list.font(first) == other.list.font(second) : list.image(first) == other.list.image(second);
    }

    Rect clippedBounds(Rect rect) const
    {
        const auto mapped = current.transform.bounds(rect.x, rect.y, rect.width, rect.height);
        Rect bounds { mapped.x, mapped.y, mapped.width, mapped.height };
        if (clips.isEmpty())
            return bounds;
        const float x = fmaxf(bounds.x, clip.bounds.x), y = fmaxf(bounds.y, clip.bounds.y);
        const float right = fminf(bounds.right(), clip.bounds.right()), bottom = fminf(bounds.bottom(), clip.bounds.bottom());
        return { x, y, fmaxf(0, right - x), fmaxf(0, bottom - y) };
    }

    bool clippedOut(const Rect& rect) const
    {
        if (clips.isEmpty())
            return false;
        const auto bounds = current.transform.bounds(rect.x, rect.y, rect.width, rect.height);
        return bounds.x > clip.bounds.right() + kClipRoundingReach || bounds.x + bounds.width < clip.bounds.x - kClipRoundingReach
            || bounds.y > clip.bounds.bottom() + kClipRoundingReach || bounds.y + bounds.height < clip.bounds.y - kClipRoundingReach;
    }

    void damageMask(PaintDamage& damage) const
    {
        if (clips.isEmpty())
            damage.invalidate();
        else
            damage.add(outset(maskBounds, spread, spread));
    }

    void advance(usize match, PaintDamage& damage)
    {
        const Op op = header().op;
        switch (op) {
        case Op::PushTransform:
        case Op::PushWorldTransform: {
            PlaneTransform next;
            memcpy(&next, payload(), sizeof(next));
            transforms.push(current);
            current = { (op == Op::PushTransform ? current.transform : base.transform) * next, match };
            break;
        }
        case Op::PopTransform:
            current = transforms.takeLast();
            break;
        case Op::BeginTransformSpace:
            spaces.push(base);
            base = { current.transform, match };
            break;
        case Op::EndTransformSpace:
            base = spaces.takeLast();
            break;
        case Op::PushClip:
        case Op::PushRoundedClip: {
            if (!current.transform.affine()) {
                damage.invalidate();
                break;
            }
            Rect rect;
            memcpy(&rect, payload(), sizeof(rect));
            const Rect bounds = clippedBounds(rect);
            clips.push(clip);
            clip = { bounds, match };
            break;
        }
        case Op::PopClip:
            clip = clips.takeLast();
            break;
        case Op::BeginLayer: {
            LayerCommand command;
            memcpy(&command, payload(), sizeof(command));
            layers.push(layer);
            layer = match;
            if (command.blend != LayerBlend::SourceOver && !maskDepth) {
                maskDepth = layers.size();
                maskBounds = clip.bounds;
                if (!match)
                    damageMask(damage);
            }
            break;
        }
        case Op::EndLayer:
            if (layers.size() == maskDepth)
                maskDepth = 0;
            layer = layers.takeLast();
            break;
        case Op::BeginFilter: {
            if (!current.transform.affine()) {
                damage.invalidate();
                break;
            }
            FilterCommand command;
            memcpy(&command, payload(), sizeof(command));
            const float reach = command.reach * scaleOf(current.transform);
            const Rect bounds = clips.isEmpty() ? kUnclipped : outset(clip.bounds, reach, reach);
            clips.push(clip);
            clip = { bounds, match };
            spreads.push(spread);
            spread += reach;
            break;
        }
        case Op::EndFilter:
            clip = clips.takeLast();
            spread = spreads.takeLast();
            break;
        case Op::BeginSurface: {
            SurfaceCommand command;
            memcpy(&command, payload(), sizeof(command));
            transforms.push(current);
            spaces.push(base);
            layers.push(layer);
            current = { base.transform * command.transform, match };
            if (command.local())
                base = current;
            if (command.opacity < 1)
                layer = match;
            break;
        }
        case Op::EndSurface:
            current = transforms.takeLast();
            base = spaces.takeLast();
            layer = layers.takeLast();
            break;
        case Op::BeginFixed:
            transforms.push(current);
            spaces.push(base);
            current = base = Mapping { PlaneTransform::translation(content.viewportX, content.viewportY), match };
            break;
        case Op::EndFixed:
            current = transforms.takeLast();
            base = spaces.takeLast();
            break;
        case Op::BeginDepthGroup:
        case Op::DepthSurface:
        case Op::EndDepthGroup:
            if (!match)
                damage.invalidate();
            break;
        case Op::FillRect:
        case Op::FillRoundedRect:
        case Op::FillRing:
        case Op::Glyphs:
        case Op::DrawImage:
        case Op::FillPolygon:
            if (!match) {
                if (maskDepth) {
                    damageMask(damage);
                    break;
                }
                if (!current.transform.affine()) {
                    damage.invalidate();
                    break;
                }
                const Rect rect = drawBounds(op, payload());
                if (!clippedOut(rect))
                    damage.add(outset(clippedBounds(rect), spread, spread));
            }
            break;
        }
        left -= header().size;
        offset += header().size;
        enterRange();
    }
};

}

void DisplayList::compareContent(const PlaneContent& content, const DisplayList& previous, const PlaneContent& previousContent, PaintDamage& damage) const
{
    DamageCursor before(previous, previousContent), after(*this, content);
    u32 reported = 0;
    if (!(content.base == previousContent.base))
        after.base.match = 0;
    while (!damage.full() && (before.remaining() || after.remaining())) {
        if (before.remaining() && after.remaining() && before.equals(after)) {
            const usize match = before.sameState(after) ? before.offset + 2 : 0;
            if (!match && reported < 4) {
                ++reported;
                platform::trace::event("damage.state", platform::trace::navigation(), "op=%u at=%zu current=%d base=%d clip=%d layer=%d before=%.3f,%.3f,%.2f,%.2f after=%.3f,%.3f,%.2f,%.2f",
                    static_cast<u32>(after.header().op), after.offset, before.current.match && before.current.match == after.current.match, before.base.match && before.base.match == after.base.match,
                    before.clip.match && before.clip.match == after.clip.match, before.layer && before.layer == after.layer,
                    static_cast<double>(before.current.transform.a), static_cast<double>(before.current.transform.d), static_cast<double>(before.current.transform.e), static_cast<double>(before.current.transform.f),
                    static_cast<double>(after.current.transform.a), static_cast<double>(after.current.transform.d), static_cast<double>(after.current.transform.e), static_cast<double>(after.current.transform.f));
            }
            before.advance(match, damage);
            after.advance(match, damage);
        } else {
            const usize left = before.remaining(), right = after.remaining();
            const bool paired = left && right && before.header().op == after.header().op
                && left - before.header().size == right - after.header().size;
            if (reported < 4) {
                ++reported;
                SurfaceCommand was {}, now {};
                if (left && before.header().op == Op::BeginSurface)
                    memcpy(&was, before.payload(), sizeof(was));
                if (right && after.header().op == Op::BeginSurface)
                    memcpy(&now, after.payload(), sizeof(now));
                platform::trace::event("damage.op", platform::trace::navigation(), "op=%d/%d left=%zu right=%zu paired=%d opacity=%.3f/%.3f flags=%u/%u was=%.3f,%.3f,%.2f,%.2f now=%.3f,%.3f,%.2f,%.2f",
                    left ? static_cast<i32>(before.header().op) : -1, right ? static_cast<i32>(after.header().op) : -1, left, right, paired,
                    static_cast<double>(was.opacity), static_cast<double>(now.opacity), was.flags, now.flags,
                    static_cast<double>(was.transform.a), static_cast<double>(was.transform.d), static_cast<double>(was.transform.e), static_cast<double>(was.transform.f),
                    static_cast<double>(now.transform.a), static_cast<double>(now.transform.d), static_cast<double>(now.transform.e), static_cast<double>(now.transform.f));
            }
            if (paired || left >= right)
                before.advance(0, damage);
            if (paired || right >= left)
                after.advance(0, damage);
        }
    }
}

void DisplayList::comparePlane(const DisplayList& previous, bool fixed, PaintDamage& damage) const
{
    if (this == &previous || damage.full())
        return;
    if (fixed && (!hasFixedForeground() || !previous.hasFixedForeground())) {
        if (hasFixedForeground() != previous.hasFixedForeground())
            damage.invalidate();
        return;
    }
    const bool interleaved = !hasFixedForeground() && fixedStart() < size();
    const bool previouslyInterleaved = !previous.hasFixedForeground() && previous.fixedStart() < previous.size();
    if (!fixed && (interleaved != previouslyInterleaved
        || (interleaved && (viewportX() != previous.viewportX() || viewportY() != previous.viewportY())))) {
        damage.invalidate();
        return;
    }
    const auto content = [fixed](const DisplayList& list, PlaneRange& range) -> PlaneContent {
        range = { fixed ? list.fixedStart() : 0, !fixed && list.hasFixedForeground() ? list.fixedStart() : list.size() };
        const bool separate = list.hasFixedForeground();
        return { &range, 1, {}, {}, separate ? 0 : list.viewportX(), separate ? 0 : list.viewportY() };
    };
    PlaneRange range, previousRange;
    const PlaneContent current = content(*this, range);
    const PlaneContent old = content(previous, previousRange);
    compareContent(current, previous, old, damage);
}

void DisplayList::finishFixedForeground()
{
    if (m_fixedStart >= size())
        return;
    unsigned depth = 0;
    bool fixed = false;
    PlaneTransform transform;
    Vector<PlaneTransform, Pool::Raster> spaces;
    Vector<PlaneTransform, Pool::Raster> transforms;
    float spread = 0;
    Vector<float, Pool::Raster> spreads;
    for (usize offset = 0; offset < size();) {
        const auto* header = reinterpret_cast<const CommandHeader*>(data() + offset);
        const u8* payload = data() + offset + sizeof(CommandHeader);
        if (offset == m_fixedStart && depth)
            return;
        offset += header->size;
        if (header->op == Op::BeginFixed) {
            fixed = true;
            continue;
        }
        if (header->op == Op::EndFixed) {
            fixed = false;
            continue;
        }
        if (offset > m_fixedStart && !fixed && drawsContent(header->op))
            return;
        Rect bounds {};
        switch (header->op) {
        case Op::PushTransform:
        case Op::PushWorldTransform: {
            PlaneTransform next;
            memcpy(&next, payload, sizeof(next));
            transforms.push(transform);
            const PlaneTransform base = spaces.isEmpty() ? PlaneTransform {} : spaces.last();
            transform = (header->op == Op::PushTransform ? transform : base) * next;
            ++depth;
            break;
        }
        case Op::PopTransform:
            transform = transforms.takeLast();
            --depth;
            break;
        case Op::BeginTransformSpace:
            spaces.push(transform);
            ++depth;
            break;
        case Op::EndTransformSpace:
            spaces.takeLast();
            --depth;
            break;
        case Op::BeginSurface: {
            SurfaceCommand command;
            memcpy(&command, payload, sizeof(command));
            const PlaneTransform base = spaces.isEmpty() ? PlaneTransform {} : spaces.last();
            transforms.push(transform);
            transform = base * command.transform;
            spaces.push(command.local() ? transform : base);
            ++depth;
            break;
        }
        case Op::EndSurface:
            transform = transforms.takeLast();
            spaces.takeLast();
            --depth;
            break;
        case Op::BeginFilter: {
            FilterCommand command;
            memcpy(&command, payload, sizeof(command));
            spreads.push(spread);
            spread += command.reach * scaleOf(transform);
            ++depth;
            break;
        }
        case Op::EndFilter:
            spread = spreads.takeLast();
            --depth;
            break;
        case Op::PushClip:
        case Op::PushRoundedClip:
        case Op::BeginLayer:
        case Op::BeginDepthGroup:
            ++depth;
            break;
        case Op::PopClip:
        case Op::EndLayer:
        case Op::EndDepthGroup:
            --depth;
            break;
        case Op::FillPolygon:
            if (fixed)
                bounds = polygonBounds(payload);
            break;
        case Op::FillRect:
        case Op::FillRoundedRect:
        case Op::FillRing:
        case Op::Glyphs:
        case Op::DrawImage:
            if (fixed)
                memcpy(&bounds, payload, sizeof(bounds));
            break;
        default:
            break;
        }
        if (bounds.isEmpty())
            continue;
        const auto mapped = transform.bounds(bounds.x, bounds.y, bounds.width, bounds.height);
        bounds = outset({ mapped.x, mapped.y, mapped.width, mapped.height }, spread, spread);
        if (m_fixedBounds.isEmpty()) {
            m_fixedBounds = bounds;
        } else {
            float left = fminf(bounds.x, m_fixedBounds.x);
            float top = fminf(bounds.y, m_fixedBounds.y);
            m_fixedBounds = { left, top, fmaxf(bounds.right(), m_fixedBounds.right()) - left, fmaxf(bounds.bottom(), m_fixedBounds.bottom()) - top };
        }
    }
    m_separable = !depth && !fixed;
}

void DisplayList::beginSurface(u64 identity, const PlaneTransform& transform, float opacity, bool local)
{
    const SurfaceCommand command { { static_cast<u32>(identity), static_cast<u32>(identity >> 32) }, transform, opacity, local ? kSurfaceLocal : 0u, 0, 0 };
    memcpy(append(Op::BeginSurface, sizeof(command)), &command, sizeof(command));
}

void DisplayList::beginScroller(u64 identity, const PlaneTransform& transform, float scrollX, float scrollY, bool scrollable)
{
    const SurfaceCommand command { { static_cast<u32>(identity), static_cast<u32>(identity >> 32) },
        transform * PlaneTransform::translation(-scrollX, -scrollY), 1,
        kSurfaceLocal | kSurfaceScrolls | (scrollable ? kSurfaceScrollable : 0u), scrollX, scrollY };
    memcpy(append(Op::BeginSurface, sizeof(command)), &command, sizeof(command));
}

void DisplayList::endSurface()
{
    append(Op::EndSurface, 0);
}

void DisplayList::animateSurface(u64 identity, const PlaneTransform& outer, const Ref<SurfaceAnimation>& animation)
{
    m_animated.push({ identity, outer, animation });
}

const AnimatedSurface* DisplayList::animatedSurface(u64 identity) const
{
    for (const AnimatedSurface& animated : m_animated) {
        if (animated.identity == identity)
            return &animated;
    }
    return nullptr;
}

float StickyRange::offset(float scroll) const
{
    float offset = 0;
    if (hasEnd)
        offset = fminf(offset, scroll + end);
    if (hasStart)
        offset = fmaxf(offset, scroll + start);
    return fmaxf(minimum, fminf(maximum, offset));
}

void DisplayList::beginSticky(const StickySurface& sticky, float scrollX, float scrollY)
{
    const SurfaceCommand command { { static_cast<u32>(sticky.identity), static_cast<u32>(sticky.identity >> 32) },
        PlaneTransform::translation(sticky.horizontal.offset(scrollX), sticky.vertical.offset(scrollY)), 1,
        kSurfaceLocal | kSurfaceSticky, scrollX, scrollY };
    m_sticky.push(sticky);
    memcpy(append(Op::BeginSurface, sizeof(command)), &command, sizeof(command));
}

const StickySurface* DisplayList::stickySurface(u64 identity) const
{
    for (const StickySurface& sticky : m_sticky) {
        if (sticky.identity == identity)
            return &sticky;
    }
    return nullptr;
}

void DisplayList::endFixed()
{
    append(Op::EndFixed, 0);
}

void DisplayList::pushTransform(const PlaneTransform& transform)
{
    memcpy(append(Op::PushTransform, sizeof(transform)), &transform, sizeof(transform));
}

void DisplayList::pushWorldTransform(const PlaneTransform& transform)
{
    memcpy(append(Op::PushWorldTransform, sizeof(transform)), &transform, sizeof(transform));
}

void DisplayList::popTransform()
{
    append(Op::PopTransform, 0);
}
void DisplayList::fillRect(const Rect& rect, u32 color)
{
    if (rect.isEmpty() || !(color & 0xff))
        return;
    FillRectCommand command { rect, color };
    memcpy(append(Op::FillRect, sizeof(command)), &command, sizeof(command));
}

void DisplayList::beginDepthGroup()
{
    append(Op::BeginDepthGroup, 0);
}

void DisplayList::depthSurface(DepthPlane plane)
{
    memcpy(append(Op::DepthSurface, sizeof(plane)), &plane, sizeof(plane));
}

void DisplayList::endDepthGroup()
{
    append(Op::EndDepthGroup, 0);
}

void DisplayList::fillRoundedRect(const Rect& rect, const Radii& radii, u32 color)
{
    if (rect.isEmpty() || !(color & 0xff))
        return;
    if (radii.isZero()) {
        fillRect(rect, color);
        return;
    }
    FillRoundedRectCommand command { rect, radii, color };
    memcpy(append(Op::FillRoundedRect, sizeof(command)), &command, sizeof(command));
}

void DisplayList::fillRing(const Rect& outer, const Radii& outerRadii, const Rect& inner, const Radii& innerRadii, u32 color)
{
    if (outer.isEmpty() || !(color & 0xff))
        return;
    FillRingCommand command { outer, outerRadii, inner, innerRadii, color };
    memcpy(append(Op::FillRing, sizeof(command)), &command, sizeof(command));
}

void DisplayList::fillPolygon(const PolygonPoint* points, u32 count, u32 color, bool evenOdd)
{
    if (count < 3 || !(color & 0xff))
        return;
    FillPolygonCommand command { color, count, evenOdd };
    u8* payload = append(Op::FillPolygon, sizeof(command) + count * sizeof(PolygonPoint));
    memcpy(payload, &command, sizeof(command));
    memcpy(payload + sizeof(command), points, count * sizeof(PolygonPoint));
}

GlyphPosition* DisplayList::glyphs(text::RasterFont& font, u32 color, u32 count, const Rect& bounds)
{
    GlyphsCommand command { bounds, fontIndex(font), color, count };
    u8* payload = append(Op::Glyphs, sizeof(command) + count * sizeof(GlyphPosition));
    memcpy(payload, &command, sizeof(command));
    return reinterpret_cast<GlyphPosition*>(payload + sizeof(command));
}

void DisplayList::pushClip(const Rect& rect)
{
    ClipCommand command { rect };
    memcpy(append(Op::PushClip, sizeof(command)), &command, sizeof(command));
}

void DisplayList::pushRoundedClip(const Rect& rect, const Radii& radii)
{
    if (radii.isZero()) {
        pushClip(rect);
        return;
    }
    RoundedClipCommand command { rect, radii };
    memcpy(append(Op::PushRoundedClip, sizeof(command)), &command, sizeof(command));
}

void DisplayList::popClip()
{
    append(Op::PopClip, 0);
}

void DisplayList::beginLayer(float opacity, LayerBlend blend)
{
    LayerCommand command { opacity, blend };
    memcpy(append(Op::BeginLayer, sizeof(command)), &command, sizeof(command));
}

void DisplayList::endLayer()
{
    append(Op::EndLayer, 0);
}

void DisplayList::beginFilter(const FilterStep* steps, u32 count, const Rect* bounds)
{
    FilterCommand command { bounds ? *bounds : Rect {}, 1, bounds != nullptr, count };
    for (u32 index = 0; index < count; ++index)
        command.reach += steps[index].reach();
    u8* payload = append(Op::BeginFilter, sizeof(command) + count * sizeof(FilterStep));
    memcpy(payload, &command, sizeof(command));
    memcpy(payload + sizeof(command), steps, count * sizeof(FilterStep));
}

void DisplayList::endFilter()
{
    append(Op::EndFilter, 0);
}

u32 DisplayList::imageIndex(image::Image& image)
{
    if (const u32* existing = m_imageIndex.find(&image))
        return *existing;
    const u32 index = static_cast<u32>(m_images.size());
    m_images.push(Ref<image::Image>::retain(&image));
    m_imageIndex.add(&image, index);
    return index;
}

void DisplayList::drawImage(image::Image& image, const Rect& destination, const Rect& clip, bool joined)
{
    if (destination.isEmpty() || clip.isEmpty())
        return;
    DrawImageCommand command { destination, clip, imageIndex(image), joined };
    memcpy(append(Op::DrawImage, sizeof(command)), &command, sizeof(command));
}

}
