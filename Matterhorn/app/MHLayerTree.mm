#import "MHLayerTree.h"
#import "MHSystemSupport.h"

#import <UIKit/UIKit.h>

#include "platform/clock.h"
#include "platform/trace.h"

#include <math.h>
#include <string.h>

using namespace mh;
using mh::paint::PixelRect;
using mh::paint::SceneLayer;
using mh::paint::SceneLayerKind;
using mh::paint::ScenePlane;

namespace {

NSString* const kMotionKey = @"motion";
NSString* const kShiftKey = @"shift";

NSArray* keyTimesOf(const Vector<float, Pool::Raster>& times)
{
    NSMutableArray* result = [NSMutableArray arrayWithCapacity:times.size()];
    for (const float time : times)
        [result addObject:[NSNumber numberWithFloat:time]];
    return result;
}

void applyTimeline(CAAnimation* animation, const paint::SurfaceTimeline& timeline)
{
    animation.duration = timeline.duration / 1000;
    animation.autoreverses = timeline.alternates;
    animation.repeatCount = isfinite(timeline.iterations) ? timeline.iterations / (timeline.alternates ? 2 : 1) : HUGE_VALF;
    animation.beginTime = CACurrentMediaTime() + (timeline.start - platform::monotonicMicroseconds() / 1000.0) / 1000;
    animation.fillMode = kCAFillModeForwards;
    animation.removedOnCompletion = NO;
}

constexpr double kScrollSettleTime = 0.5;
constexpr float kScrollLead = 1;

void releaseTilePixels(void*, const void* data, size_t)
{
    app::EngineHost::releaseTilePixels(static_cast<u32*>(const_cast<void*>(data)));
}

CGRect rectOf(const paint::Rect& rect)
{
    return CGRectMake(rect.x, rect.y, rect.width, rect.height);
}

CATransform3D transformOf(const PlaneTransform& transform)
{
    CATransform3D result = CATransform3DIdentity;
    result.m11 = transform.a;
    result.m12 = transform.b;
    result.m14 = transform.g;
    result.m21 = transform.c;
    result.m22 = transform.d;
    result.m24 = transform.h;
    result.m41 = transform.e;
    result.m42 = transform.f;
    result.m44 = transform.i;
    return result;
}

bool sameBytes(const void* a, const void* b, size_t size)
{
    return !memcmp(a, b, size);
}

bool sameArea(const PixelRect& a, const PixelRect& b)
{
    return a.x0 == b.x0 && a.y0 == b.y0 && a.x1 == b.x1 && a.y1 == b.y1;
}

bool uniform(const paint::Radii& radii)
{
    const float* values = &radii.topLeftX;
    for (unsigned index = 1; index < 8; ++index) {
        if (fabsf(values[index] - values[0]) > 0.01f)
            return false;
    }
    return true;
}

CGPathRef createRoundedPath(const paint::Rect& rect, const paint::Radii& radii)
{
    constexpr CGFloat handle = 1 - 0.5522847498f;
    const CGFloat left = rect.x, top = rect.y, right = rect.right(), bottom = rect.bottom();
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, left + radii.topLeftX, top);
    CGPathAddLineToPoint(path, NULL, right - radii.topRightX, top);
    CGPathAddCurveToPoint(path, NULL, right - radii.topRightX * handle, top, right, top + radii.topRightY * handle, right, top + radii.topRightY);
    CGPathAddLineToPoint(path, NULL, right, bottom - radii.bottomRightY);
    CGPathAddCurveToPoint(path, NULL, right, bottom - radii.bottomRightY * handle, right - radii.bottomRightX * handle, bottom, right - radii.bottomRightX, bottom);
    CGPathAddLineToPoint(path, NULL, left + radii.bottomLeftX, bottom);
    CGPathAddCurveToPoint(path, NULL, left + radii.bottomLeftX * handle, bottom, left, bottom - radii.bottomLeftY * handle, left, bottom - radii.bottomLeftY);
    CGPathAddLineToPoint(path, NULL, left, top + radii.topLeftY);
    CGPathAddCurveToPoint(path, NULL, left, top + radii.topLeftY * handle, left + radii.topLeftX * handle, top, left + radii.topLeftX, top);
    CGPathCloseSubpath(path);
    return path;
}

CALayer* createRoot(CALayer* parent)
{
    CALayer* root = [[CALayer alloc] init];
    root.anchorPoint = CGPointZero;
    root.zPosition = 1;
    [parent addSublayer:root];
    return root;
}

}

CGImageRef MHCreateTileImage(app::TileImage& tile, CGColorSpaceRef colorSpace, bool opaque)
{
    const size_t stride = static_cast<size_t>(tile.width()) * sizeof(u32);
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, tile.pixels, stride * tile.height(), &releaseTilePixels);
    if (!provider) {
        app::EngineHost::releaseTile(tile);
        return NULL;
    }
    tile.pixels = nullptr;
    CGImageRef image = CGImageCreate(tile.width(), tile.height(), 8, 32, stride, colorSpace,
        static_cast<CGBitmapInfo>(opaque ? kCGImageAlphaNoneSkipFirst : kCGImageAlphaPremultipliedFirst) | kCGBitmapByteOrder32Little,
        provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    return image;
}

MHLayerTree::MHLayerTree(CALayer* documentPlane, CALayer* fixedPlane, CGColorSpaceRef colorSpace)
    : m_documentRoot(createRoot(documentPlane))
    , m_fixedRoot(createRoot(fixedPlane))
    , m_colorSpace(CGColorSpaceRetain(colorSpace))
{
}

MHLayerTree::~MHLayerTree()
{
    clear();
    [m_documentRoot removeFromSuperlayer];
    [m_fixedRoot removeFromSuperlayer];
    [m_documentRoot release];
    [m_fixedRoot release];
    CGColorSpaceRelease(m_colorSpace);
}

MHLayerTree::Node* MHLayerTree::node(u32 id)
{
    for (Node& candidate : m_nodes) {
        if (candidate.id == id)
            return &candidate;
    }
    return nullptr;
}

const MHLayerTree::Node* MHLayerTree::node(u32 id) const
{
    return const_cast<MHLayerTree*>(this)->node(id);
}

void MHLayerTree::retire(Tile& tile)
{
    if (tile.layer.hidden) {
        [tile.layer removeFromSuperlayer];
        [tile.layer release];
    } else if (tile.layer) {
        m_stale.push(tile.layer);
    }
    tile.layer = nil;
}

void MHLayerTree::discard(Node& node)
{
    for (Tile& tile : node.tiles) {
        [tile.layer removeFromSuperlayer];
        [tile.layer release];
    }
    node.tiles.clear();
    if (node.live)
        node.live->setAttached(false);
    [node.layer removeFromSuperlayer];
    [node.layer release];
    node.layer = nil;
}

void MHLayerTree::clear()
{
    for (CALayer* layer : m_stale) {
        [layer removeFromSuperlayer];
        [layer release];
    }
    m_stale.clear();
    for (Node& node : m_nodes)
        discard(node);
    m_nodes.clear();
    m_placements.clear();
    m_scrolls.clear();
    m_viewportKnown = false;
    m_scene.reset();
    m_touchMap.reset();
    m_nextTouchMap.reset();
    m_pending = false;
}

void MHLayerTree::update(const app::PageState& state, bool incremental, float scale, int tileSize)
{
    m_scene = state.scene;
    m_nextTouchMap = state.touchMap;
    m_finishedPan = state.finishedPan;
    m_scale = scale;
    m_tileSize = tileSize;
    m_pending = true;
    if (!m_scene)
        return;
    platform::trace::Scope timing("ui.scene.update", platform::trace::navigation());
    for (Node& node : m_nodes) {
        const ScenePlane* plane = node.kind == SceneLayerKind::Plane ? m_scene->plane(node.id) : nullptr;
        if (!plane)
            continue;
        const paint::PaintDamage* damage = state.damageFor(node.id);
        for (usize index = node.tiles.size(); index > 0; --index) {
            Tile& tile = node.tiles[index - 1];
            if (incremental && sameArea(tile.area, plane->tileArea(tile.column, tile.row, tileSize, scale))
                && (!damage || !damage->intersects(tile.column, tile.row, tileSize, scale * plane->resolution)))
                continue;
            retire(tile);
            node.tiles.removeUnordered(index - 1);
        }
    }
    for (const SceneLayer& layer : m_scene->layers) {
        if (node(layer.id))
            continue;
        Node created;
        created.id = layer.id;
        created.kind = layer.kind;
        if (layer.kind == SceneLayerKind::Live) {
            created.live = Ref<image::LiveSurface>::retain(layer.live);
            created.layer = [static_cast<CALayer*>(layer.live->layer()) retain];
        } else {
            created.layer = [[CALayer alloc] init];
            created.layer.anchorPoint = CGPointZero;
        }
        m_nodes.push(move(created));
    }
}

void MHLayerTree::setPageScale(float pageScale, float scale)
{
    const CATransform3D transform = CATransform3DMakeScale(pageScale, pageScale, 1);
    m_documentRoot.transform = transform;
    m_fixedRoot.transform = transform;
    if (scale == m_scale)
        return;
    m_scale = scale;
    for (Node& node : m_nodes) {
        for (Tile& tile : node.tiles)
            retire(tile);
        node.tiles.clear();
    }
    m_pending |= !m_nodes.isEmpty();
}

const MHLayerTree::ScrollOverride* MHLayerTree::scrollOverride(u64 scroller) const
{
    for (const ScrollOverride& candidate : m_scrolls) {
        if (scroller && candidate.scroller == scroller)
            return &candidate;
    }
    return nullptr;
}

PlaneTransform MHLayerTree::placedTransform(const PlaneTransform& transform, const paint::ScrollBinding& binding) const
{
    float x = binding.scrollX, y = binding.scrollY;
    if (const ScrollOverride* active = scrollOverride(binding.port)) {
        x = active->x;
        y = active->y;
    } else if (!binding.port && m_viewportKnown) {
        x = m_viewportScroll.x;
        y = m_viewportScroll.y;
    }
    PlanePoint shift = binding.shift(x, y);
    if (const ScrollOverride* active = scrollOverride(binding.container)) {
        shift.x += active->x - binding.containerX;
        shift.y += active->y - binding.containerY;
    }
    if (binding.followsBottom)
        shift.y += m_revealedHeight - binding.revealedHeight;
    return shift.x || shift.y ? transform * PlaneTransform::translation(shift.x, shift.y) : transform;
}

void MHLayerTree::placeBound(u64 port)
{
    for (Node& node : m_nodes) {
        if (node.attached && node.binding.follows(port))
            node.layer.transform = transformOf(placedTransform(node.transform, node.binding));
    }
}

void MHLayerTree::setViewportScroll(float x, float y)
{
    if (m_viewportKnown && m_viewportScroll.x == x && m_viewportScroll.y == y)
        return;
    m_viewportScroll = { x, y };
    m_viewportKnown = true;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    placeBound(0);
    [CATransaction commit];
}

void MHLayerTree::setRevealedHeight(float height)
{
    if (m_revealedHeight == height)
        return;
    m_revealedHeight = height;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    placeBound(0);
    [CATransaction commit];
}

bool MHLayerTree::setScrollOffset(u64 scroller, float x, float y)
{
    bool known = false;
    x = roundf(x * m_scale) / m_scale;
    y = roundf(y * m_scale) / m_scale;
    for (const Node& node : m_nodes)
        known |= node.attached && node.binding.kind == paint::ScrollBindingKind::Scroller && node.binding.port == scroller;
    if (!scroller || !known)
        return false;
    bool updated = false;
    for (ScrollOverride& active : m_scrolls) {
        if (active.scroller != scroller)
            continue;
        const auto heading = [](float from, float to, float previous) { return to > from ? 1.0f : to < from ? -1.0f : previous; };
        active = { scroller, x, y, 0, 0, heading(active.x, x, active.directionX), heading(active.y, y, active.directionY) };
        updated = true;
    }
    if (!updated)
        m_scrolls.push({ scroller, x, y, 0, 0, 0, 0 });
    placeBound(scroller);
    return true;
}

bool MHLayerTree::scrollPosition(u64 scroller, float& x, float& y) const
{
    for (const Node& node : m_nodes) {
        if (!node.attached || node.binding.kind != paint::ScrollBindingKind::Scroller || node.binding.port != scroller)
            continue;
        const ScrollOverride* active = scrollOverride(scroller);
        x = active ? active->x : node.binding.scrollX;
        y = active ? active->y : node.binding.scrollY;
        return true;
    }
    return false;
}

page::TouchDecision MHLayerTree::decidePan(const page::TouchQuery& query) const
{
    if (m_touchMap)
        return m_touchMap->decide(query, *this);
    page::TouchDecision decision;
    decision.refusal = "no-map";
    return decision;
}

void MHLayerTree::finishScroll(u64 scroller, u32 pan)
{
    for (ScrollOverride& active : m_scrolls) {
        if (active.scroller == scroller)
            active.finishedPan = pan;
    }
}

void MHLayerTree::settleScrolls()
{
    const double now = CACurrentMediaTime();
    for (usize index = m_scrolls.size(); index > 0; --index) {
        ScrollOverride& active = m_scrolls[index - 1];
        const SceneLayer* source = nullptr;
        if (m_scene) {
            for (const SceneLayer& layer : m_scene->layers) {
                if (layer.binding.kind == paint::ScrollBindingKind::Scroller && layer.binding.port == active.scroller)
                    source = &layer;
            }
        }
        const bool settled = source && fabsf(source->binding.scrollX - active.x) < 1 && fabsf(source->binding.scrollY - active.y) < 1;
        if (!active.settlingAt && active.finishedPan && m_finishedPan >= active.finishedPan)
            active.settlingAt = now;
        if (!source || (active.finishedPan && settled) || (active.settlingAt && now - active.settlingAt > kScrollSettleTime))
            m_scrolls.remove(index - 1);
    }
}

bool MHLayerTree::visibleWindow(const ScenePlane& plane, const paint::Rect& visible, float margin, paint::Rect& window) const
{
    window = plane.bounds;
    if (plane.covered)
        return false;
    if (plane.swept) {
        const float x = fmaxf(window.x, plane.window.x), y = fmaxf(window.y, plane.window.y);
        window = { x, y, fminf(window.right(), plane.window.right()) - x, fminf(window.bottom(), plane.window.bottom()) - y };
        return !window.isEmpty();
    }
    const auto& layers = m_scene->layers;
    Vector<const SceneLayer*> chain;
    for (const SceneLayer& layer : layers) {
        if (layer.plane < 0 || m_scene->planes[static_cast<usize>(layer.plane)].id != plane.id)
            continue;
        for (i32 parent = layer.parent; parent >= 0; parent = layers[static_cast<usize>(parent)].parent)
            chain.push(&layers[static_cast<usize>(parent)]);
        break;
    }
    paint::Rect region { (plane.fixed ? 0 : visible.x) - visible.width * margin, (plane.fixed ? 0 : visible.y) - visible.height * margin,
        visible.width * (1 + 2 * margin), visible.height * (1 + 2 * margin) };
    const auto limit = [&region](const paint::Rect& bounds) {
        const float x = fmaxf(region.x, bounds.x), y = fmaxf(region.y, bounds.y);
        region = { x, y, fminf(region.right(), bounds.right()) - x, fminf(region.bottom(), bounds.bottom()) - y };
        return !region.isEmpty();
    };
    float unitX = 1, unitY = 1;
    bool clipped = false;
    for (usize index = chain.size(); index > 0; --index) {
        const SceneLayer& layer = *chain[index - 1];
        const PlaneTransform transform = placedTransform(layer.transform, layer.binding);
        PlaneTransform inverse;
        if (!transform.affine() || !transform.inverse(inverse))
            return true;
        const auto area = inverse.bounds(region.x, region.y, region.width, region.height);
        region = { area.x, area.y, area.width, area.height };
        unitX *= hypotf(inverse.a, inverse.c);
        unitY *= hypotf(inverse.b, inverse.d);
        if (layer.kind == SceneLayerKind::Clip) {
            clipped = true;
            if (!limit(layer.clip))
                return false;
        }
    }
    if (clipped && margin > 0) {
        const float x = visible.width * margin * unitX, y = visible.height * margin * unitY;
        region = { region.x - x, region.y - y, region.width + 2 * x, region.height + 2 * y };
        if (margin < kScrollLead) {
            for (const SceneLayer* layer : chain) {
                const ScrollOverride* active = layer->binding.kind == paint::ScrollBindingKind::Scroller ? scrollOverride(layer->binding.port) : nullptr;
                if (!active || active->finishedPan)
                    continue;
                const float leadX = active->directionX * visible.width * kScrollLead * unitX;
                const float leadY = active->directionY * visible.height * kScrollLead * unitY;
                region = { region.x + fminf(0, leadX), region.y + fminf(0, leadY), region.width + fabsf(leadX), region.height + fabsf(leadY) };
                break;
            }
        }
    }
    if (!limit(plane.bounds))
        return false;
    window = region;
    return true;
}

template <class Visit> void MHLayerTree::visitTiles(const ScenePlane& plane, const paint::Rect& visible, float margin, Visit visit) const
{
    paint::Rect window;
    if (!visibleWindow(plane, visible, margin, window))
        return;
    if (window.isEmpty())
        return;
    const float cell = m_tileSize / (m_scale * plane.resolution);
    const int firstColumn = static_cast<int>(floorf(window.x / cell)), lastColumn = static_cast<int>(ceilf(window.right() / cell)) - 1;
    const int firstRow = static_cast<int>(floorf(window.y / cell)), lastRow = static_cast<int>(ceilf(window.bottom() / cell)) - 1;
    for (int row = firstRow; row <= lastRow; ++row) {
        for (int column = firstColumn; column <= lastColumn; ++column)
            visit(column, row);
    }
}

void MHLayerTree::collectMissing(const paint::Rect& visible, float margin, Vector<app::TileCoordinate>& missing) const
{
    if (!m_scene)
        return;
    const usize required = missing.size();
    Vector<float> distances;
    for (const ScenePlane& plane : m_scene->planes) {
        if (plane.tilesWholePage())
            continue;
        const Node* owner = node(plane.id);
        paint::Rect near;
        if (margin > 0 && !visibleWindow(plane, visible, 0, near))
            near = {};
        const float cell = m_tileSize / (m_scale * plane.resolution);
        visitTiles(plane, visible, margin, [&](int column, int row) {
            for (const Tile& tile : owner->tiles) {
                if (tile.column == column && tile.row == row)
                    return;
            }
            const app::TileCoordinate coordinate { column, row, false, plane.id };
            for (const app::TileCoordinate& known : missing) {
                if (known == coordinate)
                    return;
            }
            const auto gap = [](float start, float end, float first, float last) { return fmaxf(0, fmaxf(start - last, first - end)); };
            const float distance = margin > 0 && !near.isEmpty()
                ? gap(near.x, near.right(), column * cell, (column + 1) * cell) + gap(near.y, near.bottom(), row * cell, (row + 1) * cell) : 0;
            usize position = missing.size();
            missing.push(coordinate);
            distances.push(distance);
            while (position > required && distances[position - required - 1] > distance) {
                missing[position] = missing[position - 1];
                distances[position - required] = distances[position - required - 1];
                --position;
            }
            missing[position] = coordinate;
            distances[position - required] = distance;
        });
    }
}

void MHLayerTree::evict(const paint::Rect& visible, float margin)
{
    if (!m_scene || m_pending)
        return;
    for (Node& owner : m_nodes) {
        if (owner.tiles.isEmpty())
            continue;
        const ScenePlane* plane = m_scene->plane(owner.id);
        Vector<bool> kept;
        kept.resize(owner.tiles.size());
        if (plane) {
            visitTiles(*plane, visible, margin, [&](int column, int row) {
                for (usize index = 0; index < owner.tiles.size(); ++index)
                    kept[index] |= owner.tiles[index].column == column && owner.tiles[index].row == row;
            });
        }
        for (usize index = owner.tiles.size(); index > 0; --index) {
            if (kept[index - 1])
                continue;
            [owner.tiles[index - 1].layer removeFromSuperlayer];
            [owner.tiles[index - 1].layer release];
            owner.tiles.remove(index - 1);
        }
    }
}

bool MHLayerTree::addTile(app::TileImage& tile)
{
    const ScenePlane* plane = m_scene ? m_scene->plane(tile.plane) : nullptr;
    Node* owner = plane ? node(tile.plane) : nullptr;
    const PixelRect area = plane ? plane->tileArea(tile.column, tile.row, tile.size, tile.scale) : PixelRect {};
    if (!owner || tile.scale != m_scale || !sameArea(area, tile.area)) {
        app::EngineHost::releaseTile(tile);
        return false;
    }
    for (const Tile& existing : owner->tiles) {
        if (existing.column == tile.column && existing.row == tile.row) {
            app::EngineHost::releaseTile(tile);
            return false;
        }
    }
    CALayer* layer = nil;
    if (tile.pixels) {
        CGImageRef image = MHCreateTileImage(tile, m_colorSpace, false);
        const CGFloat scale = m_scale * plane->resolution;
        layer = [[CALayer alloc] init];
        layer.frame = CGRectMake(area.x0 / scale, area.y0 / scale, (area.x1 - area.x0) / scale, (area.y1 - area.y0) / scale);
        layer.contents = (id)image;
        layer.hidden = m_pending && !owner->attached;
        for (CALayer* stale : m_stale) {
            if (stale.superlayer == owner->layer && CGRectIntersectsRect(stale.frame, layer.frame))
                layer.hidden = YES;
        }
        [owner->layer addSublayer:layer];
        CGImageRelease(image);
    }
    owner->tiles.push({ tile.column, tile.row, area, layer });
    return true;
}

void MHLayerTree::applyGeometry(Node& node, const SceneLayer& source, bool grouped)
{
    if (source.kind == SceneLayerKind::Plane)
        return;
    const bool moved = !node.attached || !(node.transform == source.transform) || node.binding.kind != source.binding.kind
        || source.binding.kind != paint::ScrollBindingKind::None;
    node.transform = source.transform;
    node.binding = source.binding;
    if (source.kind == SceneLayerKind::Live) {
        if (moved)
            node.layer.transform = transformOf(source.transform);
        if (!node.attached || node.backdrop != source.backdrop)
            node.live->setBackdrop(source.backdrop);
        node.backdrop = source.backdrop;
        return;
    }
    if (source.kind == SceneLayerKind::Surface) {
        if (moved)
            node.layer.transform = transformOf(placedTransform(source.transform, source.binding));
        if (!node.attached || node.opacity != source.opacity)
            node.layer.opacity = source.opacity;
        node.opacity = source.opacity;
        if ([node.layer respondsToSelector:@selector(setAllowsGroupOpacity:)]) {
            [node.layer setValue:[NSNumber numberWithBool:grouped] forKey:@"allowsGroupOpacity"];
        } else if ([node.layer respondsToSelector:@selector(setShouldRasterize:)]) {
            node.layer.shouldRasterize = grouped && source.opacity < 1;
            node.layer.rasterizationScale = m_scale;
        }
        return;
    }
    const bool resized = !node.attached || !sameBytes(&node.clip, &source.clip, sizeof(node.clip))
        || !sameBytes(&node.radii, &source.radii, sizeof(node.radii));
    if (!moved && !resized)
        return;
    node.clip = source.clip;
    node.radii = source.radii;
    const PlanePoint origin = source.transform.map(source.clip.x, source.clip.y);
    PlaneTransform linear = source.transform;
    linear.e = linear.f = 0;
    node.layer.bounds = rectOf(source.clip);
    node.layer.position = CGPointMake(origin.x, origin.y);
    node.layer.transform = transformOf(linear);
    node.layer.masksToBounds = YES;
    if (!resized)
        return;
    const bool simple = uniform(source.radii);
    roundCorners(node.layer, simple ? source.radii.topLeftX : 0);
    if (!layersHaveMasks())
        return;
    if (simple) {
        node.layer.mask = nil;
        return;
    }
    CAShapeLayer* mask = [[CAShapeLayer alloc] init];
    CGPathRef path = createRoundedPath(source.clip, source.radii);
    mask.anchorPoint = CGPointZero;
    mask.bounds = rectOf(source.clip);
    mask.position = CGPointMake(source.clip.x, source.clip.y);
    mask.path = path;
    CGPathRelease(path);
    node.layer.mask = mask;
    [mask release];
}

void MHLayerTree::applyMotion(Node& node, const SceneLayer& source)
{
    const auto* animation = source.animation;
    if (!animation && !node.animation)
        return;
    if (node.animation.get() == animation && node.motion == source.motion && [node.layer animationForKey:kMotionKey])
        return;
    [node.layer removeAnimationForKey:kMotionKey];
    [node.layer removeAnimationForKey:kShiftKey];
    node.animation = animation ? Ref<paint::SurfaceAnimation>::retain(const_cast<paint::SurfaceAnimation*>(animation)) : Ref<paint::SurfaceAnimation>();
    node.motion = source.motion;
    if (!animation)
        return;
    const auto& shape = animation->shape;
    NSMutableArray* transforms = [[NSMutableArray alloc] initWithCapacity:animation->transforms.size()];
    NSMutableArray* opacities = [[NSMutableArray alloc] initWithCapacity:animation->opacities.size()];
    for (usize index = 0; index < animation->transforms.size(); ++index) {
        [transforms addObject:[NSValue valueWithCATransform3D:transformOf(source.motion * animation->transforms[index])]];
        [opacities addObject:[NSNumber numberWithFloat:animation->opacities[index]]];
    }
    CAKeyframeAnimation* movement = [CAKeyframeAnimation animationWithKeyPath:@"transform"];
    movement.values = transforms;
    CAKeyframeAnimation* fade = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    fade.values = opacities;
    movement.keyTimes = fade.keyTimes = keyTimesOf(animation->times);
    movement.duration = fade.duration = shape.duration / 1000;
    movement.fillMode = fade.fillMode = kCAFillModeBoth;
    [transforms release];
    [opacities release];
    CAAnimationGroup* group = [CAAnimationGroup animation];
    group.animations = [NSArray arrayWithObjects:movement, fade, nil];
    applyTimeline(group, shape);
    [node.layer addAnimation:group forKey:kMotionKey];
    if (!animation->shifts.isEmpty()) {
        const PlanePoint origin = source.motion.map(0, 0);
        NSMutableArray* offsets = [[NSMutableArray alloc] initWithCapacity:animation->shifts.size()];
        for (const PlanePoint& shift : animation->shifts) {
            const PlanePoint point = source.motion.map(shift.x, shift.y);
            [offsets addObject:[NSValue valueWithCGPoint:CGPointMake(point.x - origin.x, point.y - origin.y)]];
        }
        CAKeyframeAnimation* drift = [CAKeyframeAnimation animationWithKeyPath:@"position"];
        drift.values = offsets;
        drift.keyTimes = keyTimesOf(animation->shiftTimes);
        drift.additive = YES;
        applyTimeline(drift, animation->shift);
        [offsets release];
        [node.layer addAnimation:drift forKey:kShiftKey];
    }
    platform::trace::event("ui.motion", platform::trace::navigation(), "samples=%zu duration_ms=%.0f repeat=%.1f shift_samples=%zu shift_ms=%.0f",
        animation->times.size(), shape.duration, shape.iterations, animation->shifts.size(), animation->shift.duration);
}

void MHLayerTree::present()
{
    if (!m_pending)
        return;
    platform::trace::Scope timing("ui.scene.present", platform::trace::navigation());
    m_pending = false;
    m_touchMap = m_nextTouchMap;
    settleScrolls();
    for (CALayer* layer : m_stale) {
        [layer removeFromSuperlayer];
        [layer release];
    }
    m_stale.clear();
    Vector<Placement> placements;
    Vector<u32> planes;
    if (m_scene) {
        const auto& layers = m_scene->layers;
        planes.resize(layers.size());
        for (usize index = 0; index < layers.size(); ++index) {
            const SceneLayer& layer = layers[index];
            placements.push({ layer.id, layer.parent >= 0 ? layers[static_cast<usize>(layer.parent)].id : layer.fixed });
            for (i32 parent = layer.parent; (layer.kind == SceneLayerKind::Plane || layer.kind == SceneLayerKind::Live) && parent >= 0; parent = layers[static_cast<usize>(parent)].parent)
                ++planes[static_cast<usize>(parent)];
        }
        for (usize index = 0; index < layers.size(); ++index)
            applyGeometry(*node(layers[index].id), layers[index], planes[index] > 1);
    }
    bool same = placements.size() == m_placements.size();
    for (usize index = 0; same && index < placements.size(); ++index)
        same = placements[index] == m_placements[index];
    if (!same) {
        for (usize index = m_nodes.size(); index > 0; --index) {
            bool used = false;
            for (const Placement& placement : placements)
                used |= placement.id == m_nodes[index - 1].id;
            if (used)
                continue;
            discard(m_nodes[index - 1]);
            m_nodes.removeUnordered(index - 1);
        }
        for (const Placement& placement : placements) {
            Node& child = *node(placement.id);
            CALayer* parent = placement.parent > 1 ? node(placement.parent)->layer : placement.parent ? m_fixedRoot : m_documentRoot;
            [parent addSublayer:child.layer];
            if (child.live && !child.attached)
                child.live->setAttached(true);
            child.attached = true;
        }
        m_placements = move(placements);
        platform::trace::event("ui.layer_tree", platform::trace::navigation(), "layers=%zu", m_placements.size());
    }
    if (m_scene) {
        for (const SceneLayer& layer : m_scene->layers) {
            if (layer.kind == SceneLayerKind::Surface)
                applyMotion(*node(layer.id), layer);
        }
    }
    for (Node& node : m_nodes) {
        for (Tile& tile : node.tiles) {
            if (tile.layer.hidden)
                tile.layer.hidden = NO;
        }
    }
}
