#include "paint/compositor.h"

#include "platform/trace.h"

#include <math.h>
#include <string.h>

namespace mh::paint {

namespace {

constexpr u32 kPromotionChanges = 2;
constexpr u64 kMotionWindow = 2000;
constexpr u64 kIdleLifetime = 8000;
constexpr u64 kDenialPeriod = 5000;
constexpr u64 kReducedPeriod = 30000;
constexpr usize kMaximumSurfaces = 256;
constexpr float kPixelBudget = 3.0f * 1024 * 1024;
constexpr float kReducedPixelBudget = 0.75f * 1024 * 1024;
constexpr float kMaximumResolution = 3;
constexpr float kWindowMargin = 0.5f;
constexpr float kPricedTile = 256;
constexpr float kWorthwhileShare = 1.0f / 16;
constexpr u32 kRoleBits = 5;
constexpr u32 kContentRole = 1;
constexpr u32 kOverlayRole = 2;
constexpr u32 kFirstClipRole = 3;
constexpr u32 kMaximumClips = (1u << kRoleBits) - kFirstClipRole;

bool isFinite(const Rect& rect)
{
    return isfinite(rect.x) && isfinite(rect.y) && isfinite(rect.right()) && isfinite(rect.bottom());
}

bool isFinite(const PlaneTransform& transform)
{
    const float* values = &transform.a;
    for (unsigned index = 0; index < 9; ++index) {
        if (!isfinite(values[index]))
            return false;
    }
    return true;
}

Rect intersection(const Rect& a, const Rect& b)
{
    const float x = fmaxf(a.x, b.x), y = fmaxf(a.y, b.y);
    return { x, y, fmaxf(0, fminf(a.right(), b.right()) - x), fmaxf(0, fminf(a.bottom(), b.bottom()) - y) };
}

Rect united(const Rect& a, const Rect& b)
{
    if (a.isEmpty())
        return b;
    if (b.isEmpty())
        return a;
    const float x = fminf(a.x, b.x), y = fminf(a.y, b.y);
    return { x, y, fmaxf(a.right(), b.right()) - x, fmaxf(a.bottom(), b.bottom()) - y };
}

bool overlaps(const Rect& a, const Rect& b)
{
    return !a.isEmpty() && !b.isEmpty() && a.x < b.right() && b.x < a.right() && a.y < b.bottom() && b.y < a.bottom();
}

Rect mapped(const PlaneTransform& transform, const Rect& rect)
{
    const auto bounds = transform.bounds(rect.x, rect.y, rect.width, rect.height);
    return { bounds.x, bounds.y, bounds.width, bounds.height };
}

bool keepsAxes(const PlaneTransform& transform)
{
    return transform.affine() && transform.b == 0 && transform.c == 0 && transform.a > 0 && transform.d > 0;
}

bool contains(const Rect& outer, const Rect& inner)
{
    constexpr float tolerance = 0.01f;
    return !inner.isEmpty() && outer.x <= inner.x + tolerance && outer.y <= inner.y + tolerance
        && outer.right() >= inner.right() - tolerance && outer.bottom() >= inner.bottom() - tolerance;
}

template <class Entries> bool holds(const Entries& entries, const image::LiveSurface* surface)
{
    for (const auto& entry : entries) {
        if (&*entry == surface)
            return true;
    }
    return false;
}

struct SpaceState {
    PlaneTransform current;
    PlaneTransform base;
    Rect clip {};
    bool clipped { false };
    bool blocked { false };
    u32 clips { 0 };
    float spread { 0 };

    Rect clippedBounds(const Rect& rect) const
    {
        const Rect bounds = mapped(current, rect);
        return clipped ? intersection(bounds, clip) : bounds;
    }

    Rect spreadBounds(const Rect& bounds) const { return bounds.isEmpty() || !spread ? bounds : outset(bounds, spread, spread); }
    Rect visible(const Rect& rect) const { return spreadBounds(clippedBounds(rect)); }

    void addClip(const Rect& rect)
    {
        clip = clippedBounds(rect);
        clipped = true;
        ++clips;
        blocked |= !current.affine() || clips > kMaximumClips;
    }

    bool enter(Op op, const u8* payload, const PlaneTransform& viewport)
    {
        switch (op) {
        case Op::PushClip:
        case Op::PushRoundedClip: {
            Rect rect;
            memcpy(&rect, payload, sizeof(rect));
            addClip(rect);
            return true;
        }
        case Op::PushTransform:
        case Op::PushWorldTransform: {
            PlaneTransform next;
            memcpy(&next, payload, sizeof(next));
            current = (op == Op::PushTransform ? current : base) * next;
            return true;
        }
        case Op::BeginTransformSpace:
            base = current;
            return true;
        case Op::BeginFixed:
            current = base = viewport;
            return true;
        case Op::BeginLayer:
        case Op::BeginDepthGroup:
            blocked = true;
            return true;
        case Op::BeginFilter: {
            FilterCommand filter;
            memcpy(&filter, payload, sizeof(filter));
            const float reach = filter.reach * scaleOf(current);
            clip = outset(clip, reach, reach);
            spread += reach;
            blocked = true;
            return true;
        }
        default:
            return false;
        }
    }
};

bool leavesState(Op op)
{
    return op == Op::PopClip || op == Op::PopTransform || op == Op::EndTransformSpace || op == Op::EndFixed
        || op == Op::EndLayer || op == Op::EndFilter || op == Op::EndDepthGroup;
}

template <class Visit> void eachPosition(const SurfaceAnimation& animation, const PlaneTransform& motion, Visit visit)
{
    const Rect& reach = animation.shiftReach;
    const PlanePoint corners[] = { { reach.x, reach.y }, { reach.right(), reach.y }, { reach.x, reach.bottom() }, { reach.right(), reach.bottom() } };
    const usize count = animation.shifts.isEmpty() ? 1 : 4;
    for (usize index = 0; index < count; ++index) {
        const PlaneTransform placed = motion * PlaneTransform::translation(corners[index].x, corners[index].y);
        for (const PlaneTransform& sample : animation.transforms)
            visit(placed * sample);
    }
}

bool followsBottom(const u8* payload)
{
    FixedCommand command;
    memcpy(&command, payload, sizeof(command));
    return command.followsBottom;
}

class AnchorScan {
public:
    explicit AnchorScan(const DisplayList& list)
        : m_separate(list.hasFixedForeground())
    {
    }

    bool begins(Op op, const u8* payload)
    {
        if (op != Op::BeginFixed)
            return false;
        m_open = !m_separate || followsBottom(payload);
        return m_open;
    }

    bool ends(Op op) const { return op == Op::EndFixed && m_open; }

private:
    const bool m_separate;
    bool m_open { false };
};

PlaneTransform fixedOrigin(const DisplayList& list, float scrollX, float scrollY)
{
    return list.hasFixedForeground() ? PlaneTransform {} : PlaneTransform::translation(scrollX, scrollY);
}

}

PlanePoint ScrollBinding::shift(float x, float y) const
{
    switch (kind) {
    case ScrollBindingKind::None:
    case ScrollBindingKind::Bottom:
        break;
    case ScrollBindingKind::Scroller:
        return { scrollX - x, scrollY - y };
    case ScrollBindingKind::Fixed:
        return { x - scrollX, y - scrollY };
    case ScrollBindingKind::Sticky:
        return { horizontal.offset(x) - horizontal.offset(scrollX), vertical.offset(y) - vertical.offset(scrollY) };
    }
    return { 0, 0 };
}

PixelRect ScenePlane::pixelBounds(float scale) const
{
    const float pixels = scale * resolution;
    return { static_cast<i32>(floorf(bounds.x * pixels)) - 1, static_cast<i32>(floorf(bounds.y * pixels)) - 1,
        static_cast<i32>(ceilf(bounds.right() * pixels)) + 1, static_cast<i32>(ceilf(bounds.bottom() * pixels)) + 1 };
}

PixelRect ScenePlane::tileArea(i32 column, i32 row, i32 size, float scale) const
{
    PixelRect area { column * size, row * size, (column + 1) * size, (row + 1) * size };
    if (tilesWholePage())
        return area;
    const PixelRect limit = pixelBounds(scale);
    area = { max(area.x0, limit.x0), max(area.y0, limit.y0), min(area.x1, limit.x1), min(area.y1, limit.y1) };
    return area.isEmpty() ? PixelRect {} : area;
}

Ref<Scene> Scene::create()
{
    return Ref<Scene>::adopt(constructAt<Scene>(memory::allocate(Pool::Raster, sizeof(Scene))));
}

void Scene::destroy(Scene* scene)
{
    destroyAt(scene);
    memory::deallocate(Pool::Raster, scene, sizeof(Scene));
}

const ScenePlane* Scene::plane(u32 id) const
{
    for (const ScenePlane& candidate : planes) {
        if (candidate.id == id)
            return &candidate;
    }
    return nullptr;
}

PlaneContent Scene::content(const ScenePlane& plane) const
{
    const bool separate = list->hasFixedForeground();
    return { plane.ranges.data(), plane.ranges.size(), {}, plane.base, separate ? 0 : scrollX, separate ? 0 : scrollY };
}

void Scene::compare(const ScenePlane& plane, const Scene& previous, PaintDamage& damage) const
{
    const ScenePlane* old = previous.plane(plane.id);
    if (!old || old->resolution != plane.resolution) {
        damage.invalidate();
        return;
    }
    list->compareContent(content(plane), *previous.list, previous.content(*old), damage);
}

struct Compositor::Builder {
    struct Cell {
        i32 column;
        i32 row;
    };

    struct Occupancy {
        Vector<Cell, Pool::Raster> cells;
        float pixels { 0 };
    };

    struct OpenCommand {
        usize offset;
        usize size;
        usize close;
        Op op;
        PlaneTransform transform;
    };

    struct Item {
        i32 plane;
        Rect reach;
        bool everything;
    };

    struct Mark {
        Rect bounds;
        u32 solidColor;
        bool everywhere;
    };

    struct Frame {
        i32 layer { -1 };
        bool fixed { false };
        bool draws { false };
        bool pinned { false };
        bool swept { false };
        bool solid { true };
        u32 contentId { 0 };
        u32 overlayId { 0 };
        float resolution { 1 };
        PlaneTransform base;
        PlaneTransform total;
        Rect window {};
        const SurfaceCommand* scroller { nullptr };
        usize sliceStart { 0 };
        Rect sliceBounds {};
        Vector<Rect, Pool::Raster> sliceDraws;
        Vector<u32, Pool::Raster> open;
        Vector<u32, Pool::Raster> sliceOpen;
        Vector<Item, Pool::Raster> items;
        Vector<Mark, Pool::Raster> marks;
        Mark trace {};
        PlaneTransform placement;
        Rect port {};
        bool ported { false };
        bool moves { false };
    };

    Compositor& owner;
    Scene& scene;
    const SceneView& view;
    const DisplayList& list;
    Vector<OpenCommand, Pool::Raster> commands;
    Vector<Frame, Pool::Raster> frames;
    Vector<SpaceState, Pool::Raster> states;
    Vector<Vector<u32, Pool::Raster>, Pool::Raster> planeOpen;
    Vector<Occupancy, Pool::Raster> occupancy;
    SpaceState state;
    usize coverStart { 0 };
    bool documentMarked { false };

    Builder(Compositor& compositor, Scene& target, const SceneView& sceneView)
        : owner(compositor)
        , scene(target)
        , view(sceneView)
        , list(*target.list)
    {
    }

    i32 addPlane(u32 id, const Frame& frame)
    {
        ScenePlane plane;
        plane.id = id;
        plane.fixed = frame.fixed;
        plane.swept = frame.pinned;
        plane.window = frame.window;
        plane.resolution = frame.resolution;
        plane.base = frame.base;
        plane.total = frame.total;
        scene.planes.push(move(plane));
        planeOpen.emplace();
        occupancy.emplace();
        return static_cast<i32>(scene.planes.size() - 1);
    }

    void addRootFrame(u32 id, usize start)
    {
        Frame frame;
        frame.fixed = frame.pinned = id == kFixedPlane;
        frame.window = { 0, 0, view.visible.width, view.visible.height };
        frame.contentId = id;
        frame.sliceStart = start;
        frame.items.push({ addPlane(id, frame), {}, true });
        frames.push(move(frame));
        state = SpaceState {};
    }

    Rect pricedWindow(const ScenePlane& plane) const
    {
        if (plane.swept)
            return plane.window;
        PlaneTransform inverse;
        if (!plane.total.affine() || !plane.total.inverse(inverse))
            return plane.bounds;
        const Rect visible = plane.fixed ? Rect { 0, 0, view.visible.width, view.visible.height } : view.visible;
        return mapped(inverse, outset(visible, visible.width * kWindowMargin, visible.height * kWindowMargin));
    }

    void occupy(usize index, const Vector<Rect, Pool::Raster>& draws)
    {
        const ScenePlane& plane = scene.planes[index];
        if (plane.tilesWholePage())
            return;
        const float scale = view.scale * plane.resolution;
        const Rect window = pricedWindow(plane);
        auto& cells = occupancy[index].cells;
        for (const Rect& draw : draws) {
            const Rect visible = intersection(draw, window);
            if (visible.isEmpty() || !isFinite(visible))
                continue;
            const i32 lastColumn = static_cast<i32>(floorf(visible.right() * scale / kPricedTile));
            const i32 lastRow = static_cast<i32>(floorf(visible.bottom() * scale / kPricedTile));
            for (i32 row = static_cast<i32>(floorf(visible.y * scale / kPricedTile)); row <= lastRow; ++row) {
                for (i32 column = static_cast<i32>(floorf(visible.x * scale / kPricedTile)); column <= lastColumn; ++column) {
                    bool known = false;
                    for (usize cell = cells.size(); cell > 0 && !known; --cell)
                        known = cells[cell - 1].column == column && cells[cell - 1].row == row;
                    if (!known)
                        cells.push({ column, row });
                }
            }
        }
    }

    float price(usize index) const
    {
        const ScenePlane& plane = scene.planes[index];
        float pixels = 0;
        for (const Cell& cell : occupancy[index].cells) {
            const PixelRect area = plane.tileArea(cell.column, cell.row, static_cast<i32>(kPricedTile), view.scale);
            pixels += static_cast<float>(area.x1 - area.x0) * static_cast<float>(area.y1 - area.y0);
        }
        return pixels;
    }

    static void addRange(ScenePlane& plane, usize start, usize end)
    {
        if (!plane.ranges.isEmpty() && plane.ranges.last().end == start)
            plane.ranges.last().end = end;
        else
            plane.ranges.push({ start, end });
    }

    void flush(usize end)
    {
        Frame& frame = frames.last();
        if (frame.draws) {
            i32 target = -1;
            for (usize index = frame.items.size(); index > 0; --index) {
                const Item& item = frame.items[index - 1];
                if (item.plane >= 0)
                    target = item.plane;
                if (item.everything || overlaps(item.reach, frame.sliceBounds))
                    break;
            }
            if (target < 0) {
                target = addPlane(frame.items.isEmpty() ? frame.contentId : frame.overlayId, frame);
                SceneLayer layer;
                layer.id = scene.planes.last().id;
                layer.parent = frame.layer;
                layer.plane = target;
                layer.fixed = frame.fixed;
                scene.layers.push(layer);
                frame.items.push({ target, {}, false });
            }
            ScenePlane& plane = scene.planes[static_cast<usize>(target)];
            plane.bounds = united(plane.bounds, frame.sliceBounds);
            occupy(static_cast<usize>(target), frame.sliceDraws);
            for (Item& item : frame.items) {
                if (item.plane == target)
                    item.reach = plane.bounds;
            }
            auto& opened = planeOpen[static_cast<usize>(target)];
            usize common = 0;
            while (common < opened.size() && common < frame.sliceOpen.size() && opened[common] == frame.sliceOpen[common])
                ++common;
            for (usize index = opened.size(); index > common; --index) {
                const OpenCommand& command = commands[opened[index - 1]];
                addRange(plane, command.close, command.close + sizeof(CommandHeader));
            }
            for (usize index = common; index < frame.sliceOpen.size(); ++index) {
                const OpenCommand& command = commands[frame.sliceOpen[index]];
                addRange(plane, command.offset, command.offset + command.size);
            }
            addRange(plane, frame.sliceStart, end);
            opened.clear();
            opened.append(frame.open.data(), frame.open.size());
        }
        frame.draws = false;
        frame.sliceBounds = {};
        frame.sliceDraws.clear();
    }

    void beginSlice(usize start)
    {
        Frame& frame = frames.last();
        frame.sliceStart = start;
        frame.sliceOpen.clear();
        frame.sliceOpen.append(frame.open.data(), frame.open.size());
    }

    i32 addClips(const Frame& frame, u32 serial, PlaneTransform& space, Rect& clip, bool& clipped, const Rect* own = nullptr)
    {
        i32 parent = frame.layer;
        u32 role = kFirstClipRole;
        const auto addClip = [&](const PlaneTransform& transform, const Rect& rect, const Radii& radii) {
            SceneLayer layer;
            PlaneTransform inverse;
            layer.id = serial << kRoleBits | role++;
            layer.parent = parent;
            layer.kind = SceneLayerKind::Clip;
            layer.fixed = frame.fixed;
            layer.transform = space.inverse(inverse) ? inverse * transform : transform;
            layer.clip = rect;
            layer.radii = radii.constrained(rect.width, rect.height);
            parent = static_cast<i32>(scene.layers.size());
            scene.layers.push(layer);
            space = transform;
        };
        const auto plain = [](const OpenCommand& command) { return command.op == Op::PushClip && keepsAxes(command.transform); };
        for (const u32 index : frame.open) {
            const OpenCommand& command = commands[index];
            if (command.op != Op::PushClip && command.op != Op::PushRoundedClip)
                continue;
            Rect rect;
            memcpy(&rect, list.data() + command.offset + sizeof(CommandHeader), sizeof(rect));
            const Rect bounds = mapped(command.transform, rect);
            clip = clipped ? intersection(clip, bounds) : bounds;
            clipped = true;
        }
        Rect common {};
        bool hasCommon = false;
        for (const u32 index : frame.open) {
            const OpenCommand& command = commands[index];
            if (!plain(command))
                continue;
            Rect rect;
            memcpy(&rect, list.data() + command.offset + sizeof(CommandHeader), sizeof(rect));
            rect = mapped(command.transform, rect);
            common = hasCommon ? intersection(common, rect) : rect;
            hasCommon = true;
        }
        if (hasCommon)
            addClip({}, common, {});
        for (const u32 index : frame.open) {
            const OpenCommand& command = commands[index];
            if ((command.op != Op::PushClip && command.op != Op::PushRoundedClip) || plain(command))
                continue;
            RoundedClipCommand rounded {};
            memcpy(&rounded, list.data() + command.offset + sizeof(CommandHeader),
                command.op == Op::PushClip ? sizeof(ClipCommand) : sizeof(RoundedClipCommand));
            addClip(command.transform, rounded.rect, rounded.radii);
        }
        if (own)
            addClip(state.current, *own, {});
        return parent;
    }

    void sweep(const Surface& surface, const Frame& parent, const PlaneTransform& relative, Frame& frame) const
    {
        const SurfaceCommand& command = surface.command;
        const bool fixed = command.flags & kSurfaceFixed;
        frame.pinned = fixed || (parent.pinned && !(command.flags & kSurfaceScrolls));
        if (!frame.pinned)
            return;
        PlaneTransform inverse;
        Rect source = parent.window;
        PlaneTransform placed = relative;
        if (fixed) {
            source = parent.fixed ? Rect { 0, 0, view.visible.width, view.visible.height } : view.visible;
            placed = frame.total;
        }
        frame.swept = !fixed && (parent.swept || surface.animated);
        if (placed.affine() && placed.inverse(inverse))
            frame.window = mapped(inverse, source);
        else if (!surface.animated)
            frame.pinned = frame.swept = false;
        if (!surface.animated)
            return;
        const PlaneTransform motion = state.base * surface.animated->outer;
        eachPosition(*surface.animated->animation, motion, [&](const PlaneTransform& position) {
            if (position.affine() && position.inverse(inverse))
                frame.window = united(frame.window, mapped(inverse, source));
        });
    }

    bool clipsPlainly(const Frame& frame) const
    {
        for (const u32 index : frame.open) {
            const OpenCommand& command = commands[index];
            if (command.op == Op::PushRoundedClip || (command.op == Op::PushClip && !keepsAxes(command.transform)))
                return false;
        }
        return true;
    }

    bool drawsOpaquely(const Frame& frame) const { return frame.solid && keepsOpacity(frame); }

    bool keepsOpacity(const Frame& frame) const
    {
        if (state.blocked)
            return false;
        for (const u32 index : frame.open) {
            const OpenCommand& command = commands[index];
            if (command.op != Op::BeginSurface)
                continue;
            SurfaceCommand surface;
            memcpy(&surface, list.data() + command.offset + sizeof(CommandHeader), sizeof(surface));
            if (surface.opacity < 1)
                return false;
        }
        return true;
    }

    void noteCover(const FillRectCommand& fill, usize offset)
    {
        const Frame& frame = frames.last();
        if (owner.m_reportPlanes && fill.rect.width >= 300 && fill.rect.height >= 380) {
            const Rect shown = state.visible(fill.rect);
            platform::trace::event("composite.fill", platform::trace::navigation(), "color=%08x pinned=%d swept=%d axes=%d plain=%d solid=%d blocked=%d shown=%.1f,%.1f,%.1f,%.1f window=%.1f,%.1f,%.1f,%.1f",
                fill.color, frame.pinned, frame.swept, keepsAxes(state.current), clipsPlainly(frame), frame.solid, state.blocked,
                static_cast<double>(shown.x), static_cast<double>(shown.y), static_cast<double>(shown.width), static_cast<double>(shown.height),
                static_cast<double>(frame.window.x), static_cast<double>(frame.window.y), static_cast<double>(frame.window.width), static_cast<double>(frame.window.height));
        }
        if ((fill.color & 0xff) != 0xff || !frame.pinned || frame.swept || !keepsAxes(state.current))
            return;
        if (contains(state.visible(fill.rect), frame.window) && clipsPlainly(frame) && drawsOpaquely(frame))
            coverStart = offset;
    }

    void mark(const Mark& trace)
    {
        if (!owner.m_drawnSurfaces.isEmpty())
            frames.last().marks.push(trace);
    }

    void markDraw(Op op, const u8* payload, const Rect& bounds)
    {
        u32 solidColor = 0;
        if (op == Op::FillRect) {
            FillRectCommand fill;
            memcpy(&fill, payload, sizeof(fill));
            const Frame& frame = frames.last();
            if ((fill.color & 0xff) == 0xff && keepsAxes(state.current) && clipsPlainly(frame) && keepsOpacity(frame))
                solidColor = fill.color;
        }
        mark({ bounds, solidColor, false });
    }

    u32 backdropUnder(Rect area) const
    {
        bool everywhere = false;
        u32 color = 0;
        for (usize depth = frames.size(); depth > 0; --depth) {
            const Frame& frame = frames[depth - 1];
            for (usize index = frame.marks.size(); index > 0; --index) {
                const Mark& below = frame.marks[index - 1];
                if (everywhere || below.everywhere)
                    return 0;
                if (intersection(below.bounds, area).isEmpty())
                    continue;
                if (!below.solidColor || (color && color != below.solidColor))
                    return 0;
                color = below.solidColor;
                if (contains(below.bounds, area))
                    return color;
            }
            if (depth == 1)
                break;
            if (frame.moves) {
                everywhere = !frame.ported;
                area = frame.port;
            } else if (!everywhere) {
                area = mapped(frame.placement, area);
                if (frame.ported)
                    area = intersection(area, frame.port);
            }
        }
        const bool coversDocument = frames[0].fixed && documentMarked;
        if (coversDocument || (view.canvasColor & 0xff) != 0xff || (color && color != view.canvasColor))
            return 0;
        return view.canvasColor;
    }

    void enterSurface(const Surface& surface, Track& track, usize offset, usize contentStart)
    {
        flush(offset);
        const SurfaceCommand& command = surface.command;
        Frame& parent = frames.last();
        const bool fixed = command.flags & kSurfaceFixed;
        PlaneTransform root = state.base;
        if (fixed && !parent.total.inverse(root))
            root = state.base;
        const PlaneTransform relative = root * command.transform;
        PlaneTransform space;
        Rect clip {};
        bool clipped = false;
        SceneLayer layer;
        layer.parent = fixed ? parent.layer : addClips(parent, track.serial, space, clip, clipped);
        PlaneTransform inverse;
        layer.id = track.serial << kRoleBits;
        layer.kind = SceneLayerKind::Surface;
        layer.fixed = parent.fixed;
        layer.opacity = command.opacity;
        if (command.flags & kSurfaceScrolls) {
            layer.binding = { ScrollBindingKind::Scroller, command.identity(), command.scrollX, command.scrollY, {}, {}, 0, 0, 0 };
        } else if (fixed) {
            const bool separate = scene.list->hasFixedForeground();
            layer.binding = { separate ? ScrollBindingKind::Bottom : ScrollBindingKind::Fixed, 0, command.scrollX, command.scrollY, {}, {}, 0, 0, 0,
                surface.followsBottom, scene.list->revealedHeight() };
            if (parent.scroller) {
                layer.binding.container = parent.scroller->identity();
                layer.binding.containerX = parent.scroller->scrollX;
                layer.binding.containerY = parent.scroller->scrollY;
            }
        } else if (surface.sticky) {
            layer.binding = { ScrollBindingKind::Sticky, surface.sticky->port, command.scrollX, command.scrollY,
                surface.sticky->horizontal, surface.sticky->vertical, 0, 0, 0 };
        }
        const PlaneTransform outer = space.inverse(inverse) ? inverse : PlaneTransform {};
        layer.transform = outer * relative;
        Rect reach = mapped(relative, surface.bounds);
        if (surface.animated) {
            const PlaneTransform motion = state.base * surface.animated->outer;
            layer.motion = outer * motion;
            layer.animation = surface.animated->animation.get();
            eachPosition(*layer.animation, motion, [&](const PlaneTransform& position) { reach = united(reach, mapped(position, surface.bounds)); });
        }
        if (surface.sticky) {
            const auto& horizontal = surface.sticky->horizontal;
            const auto& vertical = surface.sticky->vertical;
            const PlaneTransform origin = relative * PlaneTransform::translation(-horizontal.offset(command.scrollX), -vertical.offset(command.scrollY));
            reach = united(mapped(origin * PlaneTransform::translation(horizontal.lowest(), vertical.lowest()), surface.bounds),
                mapped(origin * PlaneTransform::translation(horizontal.highest(), vertical.highest()), surface.bounds));
        }
        if (clipped)
            reach = intersection(reach, clip);
        track.reach = united(track.reach, reach);
        parent.items.push({ -1, track.reach, fixed });
        parent.overlayId = track.serial << kRoleBits | kOverlayRole;
        const bool scrolls = layer.binding.kind == ScrollBindingKind::Scroller;

        Frame frame;
        frame.trace = { scrolls ? state.clip : track.reach, 0, fixed || (scrolls && !state.clipped) };
        frame.placement = relative;
        frame.port = state.clip;
        frame.ported = state.clipped && !fixed;
        frame.moves = surface.animated || layer.binding.kind != ScrollBindingKind::None;
        frame.layer = static_cast<i32>(scene.layers.size());
        frame.fixed = parent.fixed;
        frame.contentId = track.serial << kRoleBits | kContentRole;
        frame.total = parent.total * relative;
        frame.scroller = (command.flags & kSurfaceScrolls) ? &command : parent.scroller;
        const float scale = frame.total.affine() ? scaleOf(frame.total) : 1;
        track.resolution = fmaxf(track.resolution, scale <= 1.05f ? 1 : fminf(kMaximumResolution, ceilf(scale * 2) / 2));
        frame.resolution = track.resolution;
        sweep(surface, parent, relative, frame);
        frame.solid = drawsOpaquely(parent) && command.opacity >= 1 && !surface.animated
            && (!clipped || (parent.pinned && clipsPlainly(parent) && contains(clip, parent.window)));
        if (owner.m_reportPlanes && parent.solid && !frame.solid && surface.bounds.width >= 300 && surface.bounds.height >= 380)
            platform::trace::event("composite.solid", platform::trace::navigation(), "serial=%u opaque=%d opacity=%.3f animated=%d clipped=%d pinned=%d plain=%d flags=%u clip=%.1f,%.1f,%.1f,%.1f window=%.1f,%.1f,%.1f,%.1f",
                track.serial, drawsOpaquely(parent), static_cast<double>(command.opacity), surface.animated != nullptr, clipped, parent.pinned, clipsPlainly(parent), command.flags,
                static_cast<double>(clip.x), static_cast<double>(clip.y), static_cast<double>(clip.width), static_cast<double>(clip.height),
                static_cast<double>(parent.window.x), static_cast<double>(parent.window.y), static_cast<double>(parent.window.width), static_cast<double>(parent.window.height));
        if (!command.local() && command.transform.inverse(inverse))
            frame.base = inverse;
        frame.sliceStart = contentStart;
        scene.layers.push(layer);
        states.push(state);
        state = SpaceState {};
        state.base = frame.base;
        frames.push(move(frame));
    }

    bool showLive(const u8* payload, const Rect& bounds, usize offset)
    {
        DrawImageCommand command;
        memcpy(&command, payload, sizeof(command));
        image::LiveSurface* const surface = list.image(command.image)->liveSurface();
        Frame& frame = frames.last();
        if (!surface || holds(owner.m_repeatedSurfaces, surface) || !keepsOpacity(frame) || !state.current.affine() || !isFinite(state.current)
            || !isFinite(command.destination) || !isFinite(command.clip))
            return false;
        owner.m_requestedSurfaces.push(Ref<image::LiveSurface>::retain(surface));
        if (!surface->place())
            return false;
        if (!surface->serial)
            surface->serial = ++owner.m_nextSerial;
        flush(offset);
        PlaneTransform space, inverse;
        Rect clip {};
        bool clipped = false;
        SceneLayer layer;
        layer.parent = addClips(frame, surface->serial, space, clip, clipped, contains(command.clip, command.destination) ? nullptr : &command.clip);
        layer.id = surface->serial << kRoleBits;
        layer.kind = SceneLayerKind::Live;
        layer.fixed = frame.fixed;
        layer.live = surface;
        layer.backdrop = surface->isOpaque() ? 0 : backdropUnder(bounds);
        PlaneTransform placement = PlaneTransform::translation(command.destination.x, command.destination.y);
        placement.a = command.destination.width / static_cast<float>(surface->width());
        placement.d = command.destination.height / static_cast<float>(surface->height());
        layer.transform = (space.inverse(inverse) ? inverse : PlaneTransform {}) * state.current * placement;
        scene.layers.push(layer);
        frame.items.push({ -1, bounds, false });
        frame.overlayId = surface->serial << kRoleBits | kOverlayRole;
        return true;
    }

    void leaveSurface(usize offset, usize next)
    {
        flush(offset);
        const Mark trace = frames.last().trace;
        frames.pop();
        state = states.takeLast();
        mark(trace);
        beginSlice(next);
    }

    void run()
    {
        const PlaneTransform viewport = fixedOrigin(list, scene.scrollX, scene.scrollY);
        addRootFrame(kDocumentPlane, 0);
        usize surfaceIndex = 0;
        AnchorScan anchors(list);
        for (usize offset = 0; offset < list.size();) {
            CommandHeader header;
            memcpy(&header, list.data() + offset, sizeof(header));
            const u8* payload = list.data() + offset + sizeof(header);
            const usize next = offset + header.size;
            if (offset == list.fixedStart() && list.hasFixedForeground()) {
                flush(offset);
                documentMarked = !frames[0].marks.isEmpty();
                frames.clear();
                addRootFrame(kFixedPlane, offset);
            }
            Frame& frame = frames.last();
            const bool anchor = anchors.begins(header.op, payload);
            if (drawsContent(header.op)) {
                const Rect bounds = state.visible(drawBounds(header.op, payload));
                if (header.op == Op::DrawImage && !bounds.isEmpty() && showLive(payload, bounds, offset)) {
                    beginSlice(next);
                } else if (!bounds.isEmpty()) {
                    frame.draws = true;
                    frame.sliceBounds = united(frame.sliceBounds, bounds);
                    if (frame.sliceDraws.isEmpty() || !contains(frame.sliceDraws.last(), bounds))
                        frame.sliceDraws.push(bounds);
                }
                if (!bounds.isEmpty())
                    markDraw(header.op, payload, bounds);
                if (header.op == Op::FillRect) {
                    FillRectCommand fill;
                    memcpy(&fill, payload, sizeof(fill));
                    noteCover(fill, offset);
                }
            } else if (header.op == Op::BeginSurface || anchor) {
                const Surface& surface = owner.m_surfaces[surfaceIndex++];
                if (surface.wanted) {
                    enterSurface(surface, *owner.m_tracks.find(surface.command.identity()), offset, next);
                } else {
                    states.push(state);
                    state.current = anchor ? viewport : state.base * surface.command.transform;
                    if (surface.command.local())
                        state.base = state.current;
                    frame.open.push(static_cast<u32>(commands.size()));
                    commands.push({ offset, header.size, 0, header.op, {} });
                }
            } else if (header.op == Op::EndSurface || anchors.ends(header.op)) {
                if (frame.open.isEmpty()) {
                    leaveSurface(offset, next);
                } else {
                    commands[frame.open.takeLast()].close = offset;
                    state = states.takeLast();
                }
            } else if (leavesState(header.op)) {
                commands[frame.open.takeLast()].close = offset;
                state = states.takeLast();
            } else {
                const SpaceState saved = state;
                if (state.enter(header.op, payload, viewport)) {
                    states.push(saved);
                    frame.open.push(static_cast<u32>(commands.size()));
                    commands.push({ offset, header.size, 0, header.op, saved.current });
                }
            }
            offset = next;
        }
        flush(list.size());
        for (ScenePlane& plane : scene.planes)
            plane.covered = !plane.tilesWholePage() && !plane.ranges.isEmpty() && plane.ranges.last().end <= coverStart;
        if (!scene.plane(kFixedPlane)) {
            Frame frame;
            frame.fixed = true;
            addPlane(kFixedPlane, frame);
        }
    }
};

void Compositor::reset()
{
    m_tracks.clear();
    m_surfaces.clear();
    for (const auto& surface : m_liveSurfaces)
        surface->withdraw();
    m_liveSurfaces.clear();
    m_nextExpiry = 0;
    m_nextSweep = 0;
}

void Compositor::reduceMemory(u64 now)
{
    m_reducedUntil = now + kReducedPeriod;
    m_tracks.forEach([&](u64, Track& track) {
        track.promoted = false;
        track.changes = 0;
        track.deniedUntil = now + kDenialPeriod;
    });
}

void Compositor::collect(const DisplayList& list, float scrollX, float scrollY)
{
    m_surfaces.clear();
    m_drawnSurfaces.clear();
    m_repeatedSurfaces.clear();
    const PlaneTransform viewport = fixedOrigin(list, scrollX, scrollY);
    SpaceState state;
    Vector<SpaceState, Pool::Raster> states;
    Vector<i32, Pool::Raster> parents;
    AnchorScan anchors(list);
    for (usize offset = 0; offset < list.size();) {
        CommandHeader header;
        memcpy(&header, list.data() + offset, sizeof(header));
        const u8* payload = list.data() + offset + sizeof(header);
        offset += header.size;
        if (header.op == Op::DrawImage) {
            DrawImageCommand command;
            memcpy(&command, payload, sizeof(command));
            countLiveSurface(list.image(command.image));
        }
        if (drawsContent(header.op)) {
            if (!parents.isEmpty()) {
                Surface& surface = m_surfaces[static_cast<usize>(parents.last())];
                const Rect bounds = state.visible(drawBounds(header.op, payload));
                surface.finite &= isFinite(bounds);
                surface.bounds = united(surface.bounds, bounds);
            }
        } else if (header.op == Op::BeginSurface || anchors.begins(header.op, payload)) {
            Surface surface {};
            if (header.op == Op::BeginFixed) {
                memcpy(surface.command.key, payload, sizeof(surface.command.key));
                surface.followsBottom = followsBottom(payload);
                surface.command.transform = viewport;
                surface.command.opacity = 1;
                surface.command.flags = kSurfaceLocal | kSurfaceFixed;
                surface.command.scrollX = scrollX;
                surface.command.scrollY = scrollY;
            } else {
                memcpy(&surface.command, payload, sizeof(surface.command));
            }
            SurfaceCommand& command = surface.command;
            surface.sticky = (command.flags & kSurfaceSticky) ? list.stickySurface(command.identity()) : nullptr;
            surface.parent = parents.isEmpty() ? -1 : parents.last();
            float portX = scrollX, portY = scrollY;
            if (surface.sticky && surface.sticky->port) {
                i32 port = surface.parent;
                while (port >= 0 && m_surfaces[static_cast<usize>(port)].command.identity() != surface.sticky->port)
                    port = m_surfaces[static_cast<usize>(port)].parent;
                surface.attached = port < 0;
                portX = port >= 0 ? m_surfaces[static_cast<usize>(port)].command.scrollX : command.scrollX;
                portY = port >= 0 ? m_surfaces[static_cast<usize>(port)].command.scrollY : command.scrollY;
            }
            if (surface.sticky) {
                const auto& horizontal = surface.sticky->horizontal;
                const auto& vertical = surface.sticky->vertical;
                command.transform = command.transform * PlaneTransform::translation(horizontal.offset(portX) - horizontal.offset(command.scrollX),
                    vertical.offset(portY) - vertical.offset(command.scrollY));
                command.scrollX = portX;
                command.scrollY = portY;
            }
            PlaneTransform inverse;
            surface.finite = isFinite(surface.command.transform);
            surface.animated = list.animatedSurface(surface.command.identity());
            surface.blocked = state.blocked || !surface.finite || (!surface.command.transform.inverse(inverse) && !surface.animated);
            parents.push(static_cast<i32>(m_surfaces.size()));
            m_surfaces.push(surface);
            const bool blocked = state.blocked;
            const u32 clips = state.clips;
            states.push(state);
            state = SpaceState {};
            state.blocked = blocked;
            state.clips = clips;
            if (!surface.command.local())
                state.base = inverse;
        } else if (header.op == Op::EndSurface || anchors.ends(header.op)) {
            Surface& surface = m_surfaces[static_cast<usize>(parents.takeLast())];
            state = states.takeLast();
            if ((surface.command.flags & kSurfaceScrollable) && state.clipped) {
                const Rect content = mapped(state.base * surface.command.transform, surface.bounds);
                surface.overflows = content.x < state.clip.x - 1 || content.y < state.clip.y - 1
                    || content.right() > state.clip.right() + 1 || content.bottom() > state.clip.bottom() + 1;
            }
            bool escapes = false;
            for (i32 parent = surface.parent; (surface.command.flags & kSurfaceFixed) && parent >= 0; parent = m_surfaces[static_cast<usize>(parent)].parent)
                escapes |= (m_surfaces[static_cast<usize>(parent)].command.flags & kSurfaceScrolls) != 0;
            if (surface.parent >= 0 && !escapes) {
                Surface& parent = m_surfaces[static_cast<usize>(surface.parent)];
                Rect bounds = mapped(state.base * surface.command.transform, surface.bounds);
                if (state.clipped)
                    bounds = intersection(bounds, state.clip);
                bounds = state.spreadBounds(bounds);
                parent.finite &= surface.finite && isFinite(bounds);
                parent.bounds = united(parent.bounds, bounds);
            }
        } else if (leavesState(header.op)) {
            state = states.takeLast();
        } else {
            const SpaceState saved = state;
            if (state.enter(header.op, payload, viewport))
                states.push(saved);
        }
    }
}

void Compositor::countLiveSurface(image::Image* image)
{
    const image::LiveSurface* const surface = image->liveSurface();
    if (!surface)
        return;
    auto& surfaces = holds(m_drawnSurfaces, surface) ? m_repeatedSurfaces : m_drawnSurfaces;
    surfaces.push(surface);
}

void Compositor::settleLiveSurfaces()
{
    for (const auto& surface : m_liveSurfaces) {
        if (holds(m_requestedSurfaces, surface.get()))
            continue;
        m_withdrawnSurfaces |= surface->isComposited();
        surface->withdraw();
    }
    m_liveSurfaces = move(m_requestedSurfaces);
    m_requestedSurfaces.clear();
}

bool Compositor::takeWithdrawnSurfaces()
{
    const bool withdrawn = m_withdrawnSurfaces;
    m_withdrawnSurfaces = false;
    return withdrawn;
}

void Compositor::observe(u64 now)
{
    ++m_pass;
    m_nextExpiry = 0;
    usize promoted = 0;
    for (Surface& surface : m_surfaces) {
        const u64 identity = surface.command.identity();
        auto result = m_tracks.add(identity);
        Track& track = *result.value;
        if (track.pass == m_pass) {
            surface.blocked = true;
            continue;
        }
        const u64 parent = surface.parent >= 0 ? m_surfaces[static_cast<usize>(surface.parent)].command.identity() : 0;
        if (result.isNew) {
            track.serial = ++m_nextSerial;
        } else if (!(track.transform == surface.command.transform) || track.opacity != surface.command.opacity) {
            track.changes = now - track.changedAt > kMotionWindow ? 1 : track.changes + 1;
            track.changedAt = now;
        }
        if (track.parent != parent)
            track.reach = {};
        track.parent = parent;
        track.pass = m_pass;
        surface.blocked |= !surface.anchored() && now < track.deniedUntil;
        track.transform = surface.command.transform;
        track.opacity = surface.command.opacity;
        const bool moving = surface.animated || surface.overflows || surface.anchored() || (track.promoted ? now - track.changedAt < kIdleLifetime
            : track.changes >= kPromotionChanges && now - track.changedAt <= kMotionWindow);
        surface.active = surface.animated || (track.changes >= kPromotionChanges && now - track.changedAt <= kMotionWindow);
        surface.wanted = moving && !surface.blocked && surface.finite && (surface.anchored() || promoted < kMaximumSurfaces);
        if (surface.wanted) {
            if (surface.anchored())
                continue;
            ++promoted;
            const u64 expiry = (surface.animated || surface.overflows ? now : track.changedAt) + kIdleLifetime;
            m_nextExpiry = m_nextExpiry ? min(m_nextExpiry, expiry) : expiry;
        }
    }
    if (now >= m_nextSweep) {
        m_nextSweep = now + kIdleLifetime;
        Vector<u64, Pool::Raster> expired;
        m_tracks.forEach([&](u64 identity, const Track& track) {
            if (track.pass != m_pass && now - track.changedAt > kIdleLifetime)
                expired.push(identity);
        });
        for (const u64 identity : expired)
            m_tracks.remove(identity);
    }
}

void Compositor::selectSurfaces()
{
    for (usize index = m_surfaces.size(); index > 0; --index) {
        Surface& surface = m_surfaces[index - 1];
        if (!surface.wanted)
            continue;
        bool supported = true;
        for (i32 parent = surface.parent; parent >= 0 && supported; parent = m_surfaces[static_cast<usize>(parent)].parent) {
            const Surface& ancestor = m_surfaces[static_cast<usize>(parent)];
            if (!ancestor.wanted && (ancestor.command.opacity < 1 || !ancestor.command.transform.affine()))
                supported = !ancestor.blocked && ancestor.finite;
        }
        if (!supported) {
            surface.wanted = false;
            continue;
        }
        for (i32 parent = surface.parent; parent >= 0; parent = m_surfaces[static_cast<usize>(parent)].parent) {
            Surface& ancestor = m_surfaces[static_cast<usize>(parent)];
            if (ancestor.command.opacity < 1 || !ancestor.command.transform.affine())
                ancestor.wanted = true;
        }
    }
    for (const Surface& surface : m_surfaces) {
        if (!(surface.command.flags & kSurfaceFixed) || (surface.wanted && !surface.blocked))
            continue;
        for (i32 parent = surface.parent; parent >= 0; parent = m_surfaces[static_cast<usize>(parent)].parent) {
            Surface& ancestor = m_surfaces[static_cast<usize>(parent)];
            if (ancestor.command.flags & kSurfaceScrolls)
                ancestor.wanted = false;
        }
    }
    for (Surface& surface : m_surfaces)
        surface.carries = false;
    for (usize index = m_surfaces.size(); index > 0; --index) {
        const Surface& surface = m_surfaces[index - 1];
        if (surface.parent >= 0 && (surface.carries || (surface.wanted && surface.active)))
            m_surfaces[static_cast<usize>(surface.parent)].carries = true;
    }
    for (const Surface& surface : m_surfaces) {
        if (surface.blocked)
            continue;
        Track& track = *m_tracks.find(surface.command.identity());
        if (track.promoted != surface.wanted) {
            track.promoted = surface.wanted;
            track.reach = {};
            track.resolution = 1;
        }
    }
}

Ref<Scene> Compositor::build(const Ref<DisplayList>& list, float scrollX, float scrollY, const SceneView& view, float& cost, float& anchoredCost)
{
    Ref<Scene> scene = Scene::create();
    scene->list = list;
    scene->scrollX = scrollX;
    scene->scrollY = scrollY;
    m_requestedSurfaces.clear();
    Builder builder(*this, *scene, view);
    builder.run();
    cost = anchoredCost = 0;
    for (Surface& surface : m_surfaces) {
        surface.pixels = 0;
        surface.swept = false;
    }
    for (usize position = 0; position < scene->planes.size(); ++position) {
        const ScenePlane& plane = scene->planes[position];
        if (plane.tilesWholePage() || plane.covered)
            continue;
        const float pixels = builder.price(position);
        const u32 serial = plane.id >> kRoleBits;
        if (m_reportPlanes && pixels > 30000)
            platform::trace::event("composite.plane", platform::trace::navigation(), "plane=%u width=%.0f height=%.0f pixels=%.0f tiles=%zu swept=%d fixed=%d",
                plane.id, static_cast<double>(plane.bounds.width), static_cast<double>(plane.bounds.height), static_cast<double>(pixels),
                builder.occupancy[position].cells.size(), plane.swept, plane.fixed);
        bool anchored = false;
        for (Surface& surface : m_surfaces) {
            if (!surface.wanted || m_tracks.find(surface.command.identity())->serial != serial)
                continue;
            surface.pixels += pixels;
            surface.swept = plane.swept;
            anchored = surface.anchored();
            break;
        }
        (anchored ? anchoredCost : cost) += pixels;
    }
    return scene;
}

i32 Compositor::dearestSurface(float excess) const
{
    i32 dearest = -1;
    u32 lowest = 0;
    const float floors[] = { excess * kWorthwhileShare, 0 };
    for (const float floor : floors) {
        for (usize index = 0; index < m_surfaces.size(); ++index) {
            const Surface& surface = m_surfaces[index];
            if (!surface.wanted || surface.anchored() || surface.pixels <= floor)
                continue;
            const u32 importance = surface.overflows ? 3 : surface.carries ? 2 : surface.active ? 1 : 0;
            if (dearest < 0 || importance < lowest || (importance == lowest && surface.pixels > m_surfaces[static_cast<usize>(dearest)].pixels)) {
                dearest = static_cast<i32>(index);
                lowest = importance;
            }
        }
        if (dearest >= 0)
            break;
    }
    return dearest;
}

void Compositor::reportAnimations()
{
    for (const Surface& surface : m_surfaces) {
        if (!surface.animated)
            continue;
        bool& composited = surface.animated->animation->composited;
        m_withdrawn |= composited && !surface.wanted;
        composited = surface.wanted;
    }
}

bool Compositor::takeWithdrawnAnimations()
{
    const bool withdrawn = m_withdrawn;
    m_withdrawn = false;
    return withdrawn;
}

Ref<Scene> Compositor::compose(const Ref<DisplayList>& list, float scrollX, float scrollY, const SceneView& view, u64 now)
{
    collect(*list, scrollX, scrollY);
    observe(now);
    m_reportPlanes = now >= m_nextPlaneReport;
    if (m_reportPlanes)
        m_nextPlaneReport = now + 4000;
    const float budget = now < m_reducedUntil ? kReducedPixelBudget : kPixelBudget;
    for (;;) {
        selectSurfaces();
        float cost, anchoredCost;
        Ref<Scene> scene = build(list, scrollX, scrollY, view, cost, anchoredCost);
        const float limit = fmaxf(budget - anchoredCost, budget / 2);
        const i32 dearest = cost > limit ? dearestSurface(cost - limit) : -1;
        m_reportPlanes = false;
        if (dearest < 0) {
            reportAnimations();
            settleLiveSurfaces();
            m_anchorsDetached = !list->hasAttachedSticky();
            for (const Surface& surface : m_surfaces)
                m_anchorsDetached &= (surface.wanted && !surface.attached) || !surface.anchored();
            return scene;
        }
        Surface& surface = m_surfaces[static_cast<usize>(dearest)];
        m_tracks.find(surface.command.identity())->deniedUntil = now + kDenialPeriod;
        platform::trace::event("composite.deny", platform::trace::navigation(), "pixels=%.0f anchored=%.0f width=%.0f height=%.0f own=%.0f animated=%d active=%d carries=%d overflows=%d swept=%d opacity=%.2f",
            static_cast<double>(cost), static_cast<double>(anchoredCost), static_cast<double>(surface.bounds.width), static_cast<double>(surface.bounds.height),
            static_cast<double>(surface.pixels), surface.animated != nullptr, surface.active, surface.carries, surface.overflows, surface.swept,
            static_cast<double>(surface.command.opacity));
        surface.wanted = false;
        surface.blocked = true;
        m_tracks.find(surface.command.identity())->promoted = false;
    }
}

}
