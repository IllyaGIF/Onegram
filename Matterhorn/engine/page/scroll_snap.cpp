#include "page/content.h"

#include "layout/box_model.h"
#include "layout/layout_engine.h"
#include "layout/writing_axes.h"

#include <float.h>
#include <math.h>

namespace mh::page {

namespace {

struct SnapPoint {
    dom::Element* element { nullptr };
    float position { 0 };
    float gap { FLT_MAX };
    float crossStart { 0 };
    float crossEnd { 0 };
};

struct SnapAxis {
    bool active { false };
    bool directed { false };
    float portStart { 0 };
    float portSize { 0 };
    float minimum { 0 };
    float maximum { 0 };
    float current { 0 };
    float requested { 0 };
    float below { -FLT_MAX };
    float above { FLT_MAX };
    bool ahead { false };
    SnapPoint best;
    SnapPoint cover;
    SnapPoint stop;

    float clamp(float value) const { return fmaxf(minimum, fminf(maximum, value)); }

    bool shows(float start, float end, float position) const
    {
        const float shift = position - current;
        return end - shift >= portStart && start - shift <= portStart + portSize;
    }

    void restart()
    {
        below = -FLT_MAX;
        above = FLT_MAX;
        ahead = false;
        best = cover = stop = {};
    }

    void offer(SnapPoint point, bool stops)
    {
        point.position = clamp(point.position);
        point.gap = fabsf(point.position - requested);
        const float moved = point.position - current, intended = requested - current;
        const bool forward = !directed || fabsf(intended) < 1 || moved * intended > 0;
        if (point.position <= requested)
            below = fmaxf(below, point.position);
        if (point.position >= requested)
            above = fminf(above, point.position);
        if (!best.element || (forward && !ahead) || (forward == ahead && point.gap < best.gap)) {
            best = point;
            ahead = forward;
        }
        if (directed && stops && forward && fabsf(intended) >= 1 && (!stop.element || fabsf(moved) < fabsf(stop.position - current)))
            stop = point;
    }

    void offerCover(SnapPoint point)
    {
        point.position = clamp(point.position);
        point.gap = fabsf(point.position - requested);
        const float moved = point.position - current, intended = requested - current;
        if (directed && fabsf(intended) >= 1 && moved * intended <= 0)
            return;
        if (point.gap < cover.gap)
            cover = point;
    }

    bool finish(bool mandatory)
    {
        if (cover.element && cover.gap < best.gap && above - below > portSize)
            best = cover;
        if (stop.element && fabsf(stop.position - current) < fabsf(best.position - current))
            best = stop;
        return best.element && (mandatory || best.gap <= portSize / 3);
    }
};

float usedLength(const style::Length& length, float basis)
{
    return layout::isAutoSize(length) ? 0 : layout::resolveLength(length, layout::LayoutUnit::fromFloat(basis)).toFloat();
}

float alignedPosition(css::Keyword align, bool reverse, float start, float end, const SnapAxis& axis)
{
    if (align == css::Keyword::Center)
        return axis.current + (start + end - axis.portSize) / 2 - axis.portStart;
    const bool toEnd = (align == css::Keyword::End) != reverse;
    return axis.current + (toEnd ? end - axis.portSize : start) - axis.portStart;
}

}

bool Content::snapScroll(dom::Element* container, float& x, float& y, bool directed, const SnapTarget* follow)
{
    auto* element = container ? container : m_document.documentElement();
    const auto* data = element ? dom::data(element) : nullptr;
    const auto* style = data ? static_cast<const style::ComputedStyle*>(data->style) : nullptr;
    const auto* type = style ? style->rare().scrollSnapType.get() : nullptr;
    const auto* scroller = container && data ? static_cast<const layout::Box*>(data->box) : m_layout.root();
    if (!follow)
        forgetSnapTarget(container);
    if (!type || !scroller || type->isKeyword(css::Keyword::None))
        return false;
    const bool paired = type->kind == css::ValueKind::List;
    const auto direction = (paired ? type->items()[0] : *type).keywordValue();
    const bool mandatory = paired && type->items()[1].isKeyword(css::Keyword::Mandatory);
    const layout::WritingAxes axes(*style);

    SnapAxis horizontal, vertical;
    const bool both = direction == css::Keyword::Both;
    horizontal.active = both || direction == css::Keyword::X || direction == (axes.vertical ? css::Keyword::Block : css::Keyword::Inline);
    vertical.active = both || direction == css::Keyword::Y || direction == (axes.vertical ? css::Keyword::Inline : css::Keyword::Block);
    PlaneTransform toContainer;
    float width, height;
    if (container) {
        if (!layout::LayoutEngine::absoluteTransform(*scroller, m_scrollX, m_scrollY).inverse(toContainer))
            return false;
        horizontal.minimum = vertical.minimum = -FLT_MAX;
        horizontal.maximum = vertical.maximum = FLT_MAX;
        clampScrollPosition(scroller, horizontal.minimum, vertical.minimum);
        clampScrollPosition(scroller, horizontal.maximum, vertical.maximum);
        horizontal.current = data->scrollX;
        vertical.current = data->scrollY;
        horizontal.portStart = scroller->border.left.toFloat();
        vertical.portStart = scroller->border.top.toFloat();
        width = (scroller->width - scroller->border.horizontal()).toFloat();
        height = (scroller->height - scroller->border.vertical()).toFloat();
    } else {
        const auto environment = mediaEnvironment();
        width = environment.viewportWidth;
        height = environment.viewportHeight;
        toContainer = PlaneTransform::translation(-m_scrollX, -m_scrollY);
        horizontal.current = m_scrollX;
        vertical.current = m_scrollY;
        horizontal.maximum = fmaxf(0, contentWidth() - width);
        vertical.maximum = fmaxf(0, contentHeight() - height);
    }
    const auto& padding = style->rare();
    const float left = usedLength(padding.scrollPaddingLeft, width), top = usedLength(padding.scrollPaddingTop, height);
    horizontal.portStart += left;
    vertical.portStart += top;
    horizontal.portSize = fmaxf(0, width - left - usedLength(padding.scrollPaddingRight, width));
    vertical.portSize = fmaxf(0, height - top - usedLength(padding.scrollPaddingBottom, height));
    horizontal.requested = horizontal.clamp(x);
    vertical.requested = vertical.clamp(y);
    horizontal.directed = vertical.directed = directed;

    const auto visit = [&](const layout::Box& box) {
        const auto* align = box.computed().rare().scrollSnapAlign.get();
        if (!align || align->isKeyword(css::Keyword::None) || !dom::isElement(box.node) || snapScrollerFor(box) != scroller)
            return;
        auto* target = dom::asElement(box.node);
        if (follow && follow->x != target && follow->y != target)
            return;
        const bool separate = align->kind == css::ValueKind::List;
        const auto block = (separate ? align->items()[0] : *align).keywordValue();
        const auto line = (separate ? align->items()[1] : *align).keywordValue();
        const auto alignX = axes.vertical ? block : line, alignY = axes.vertical ? line : block;
        const auto transform = toContainer * layout::LayoutEngine::absoluteTransform(box, m_scrollX, m_scrollY);
        const auto bounds = transform.bounds(0, 0, box.width.toFloat(), box.height.toFloat());
        const auto& rare = box.computed().rare();
        const float startX = bounds.x - usedLength(rare.scrollMarginLeft, 0), endX = bounds.x + bounds.width + usedLength(rare.scrollMarginRight, 0);
        const float startY = bounds.y - usedLength(rare.scrollMarginTop, 0), endY = bounds.y + bounds.height + usedLength(rare.scrollMarginBottom, 0);
        const bool stops = rare.scrollSnapStop == css::Keyword::Always;
        const auto offer = [&](SnapAxis& axis, const SnapAxis& other, css::Keyword mode, bool reverse, float start, float end, float otherStart, float otherEnd, const dom::Element* followed) {
            if (!axis.active || mode == css::Keyword::None || (follow ? followed != target : !other.shows(otherStart, otherEnd, other.requested)))
                return;
            SnapPoint point { target, alignedPosition(mode, reverse, start, end, axis), 0, otherStart, otherEnd };
            axis.offer(point, stops);
            if (end - start <= axis.portSize)
                return;
            const float first = axis.current + start - axis.portStart, last = axis.current + end - axis.portSize - axis.portStart;
            point.position = fmaxf(first, fminf(last, axis.requested));
            axis.offerCover(point);
        };
        offer(horizontal, vertical, alignX, axes.xReverse(), startX, endX, startY, endY, follow ? follow->x : nullptr);
        offer(vertical, horizontal, alignY, axes.yReverse(), startY, endY, startX, endX, follow ? follow->y : nullptr);
    };
    const auto collect = [&] {
        for (const layout::Box* box = scroller->firstChild; box;) {
            const bool own = !layout::isViewportFixed(*box);
            if (own && box->style && box->node && box->kind != layout::BoxKind::Inline)
                visit(*box);
            if (own && box->firstChild ) {
                box = box->firstChild;
                continue;
            }
            while (box != scroller && !box->next)
                box = box->parent;
            box = box == scroller ? nullptr : box->next;
        }
    };
    collect();

    bool snapsX = horizontal.finish(mandatory || follow), snapsY = vertical.finish(mandatory || follow);
    const bool apart = snapsX && snapsY && (!vertical.shows(horizontal.best.crossStart, horizontal.best.crossEnd, vertical.best.position)
        || !horizontal.shows(vertical.best.crossStart, vertical.best.crossEnd, horizontal.best.position));
    if (!follow && horizontal.active && vertical.active && (apart || snapsX != snapsY)) {
        const bool keepsX = apart ? horizontal.best.gap <= vertical.best.gap : snapsX;
        SnapAxis& kept = keepsX ? horizontal : vertical;
        SnapAxis& other = keepsX ? vertical : horizontal;
        kept.requested = kept.best.position;
        kept.active = false;
        other.restart();
        collect();
        (keepsX ? snapsY : snapsX) = other.finish(mandatory);
    }
    if (!snapsX && !snapsY)
        return false;
    x = snapsX ? horizontal.best.position : horizontal.requested;
    y = snapsY ? vertical.best.position : vertical.requested;
    if (!follow)
        m_snapTargets.push({ container, snapsX ? horizontal.best.element : nullptr, snapsY ? vertical.best.element : nullptr, x, y });
    return true;
}

const layout::Box* Content::snapScrollerFor(const layout::Box& box) const
{
    const dom::Node* root = m_document.documentElement() ? dom::asNode(m_document.documentElement()) : nullptr;
    for (const layout::Box* current = &box;;) {
        if (layout::isViewportFixed(*current))
            return nullptr;
        current = current->isOutOfFlow() ? layout::containingBlockFor(*current) : current->parent;
        if (!current || current->kind == layout::BoxKind::Viewport || current->node == root)
            return m_layout.root();
        if (scrollsContent(*current))
            return current;
    }
}

bool Content::scrollsContent(const layout::Box& box)
{
    if (!box.has(layout::kBoxClipsOverflow))
        return false;
    const auto& overflow = box.computed().box();
    const auto scrolls = [](css::Keyword value) { return value != css::Keyword::Visible && value != css::Keyword::Clip; };
    return scrolls(overflow.overflowX) || scrolls(overflow.overflowY);
}

void Content::forgetSnapTarget(const dom::Element* container)
{
    for (usize index = 0; index < m_snapTargets.size(); ++index) {
        if (m_snapTargets[index].container == container) {
            m_snapTargets.removeUnordered(index);
            return;
        }
    }
}

void Content::restoreSnapPositions()
{
    if (m_snapTargets.isEmpty())
        return;
    const bool dragged = m_touchPan.scrolling || m_touchMomentum.timer.isValid();
    auto targets = move(m_snapTargets);
    m_snapTargets.clear();
    for (const SnapTarget& target : targets) {
        const auto* data = target.container ? dom::data(target.container) : nullptr;
        bool busy = dragged || (m_delegatedScroller.moved && m_delegatedScroller.element == target.container) || (target.container && (!data || !data->box));
        for (const ScrollAnimation& animation : m_scrollAnimations)
            busy = busy || animation.element == target.container;
        if (busy) {
            m_snapTargets.push(target);
            continue;
        }
        const float currentX = data ? data->scrollX : m_scrollX, currentY = data ? data->scrollY : m_scrollY;
        float x = currentX, y = currentY;
        if (currentX == target.positionX && currentY == target.positionY && snapScroll(target.container, x, y, false, &target))
            m_snapTargets.push({ target.container, target.x, target.y, x, y });
        else if (!snapScroll(target.container, x, y))
            continue;
        if (x == currentX && y == currentY)
            continue;
        if (target.container)
            applyElementScroll(target.container, x, y);
        else
            applyViewportScroll(x, y);
        queueScrollEnd(target.container);
    }
}

bool Content::settleScroll(dom::Element* element, float dx, float dy)
{
    ensureLayout();
    const auto* data = element ? dom::data(element) : nullptr;
    if (element && (!data || !data->box))
        return false;
    const float currentX = data ? data->scrollX : m_scrollX, currentY = data ? data->scrollY : m_scrollY;
    float x = currentX + dx, y = currentY + dy;
    return snapScroll(element, x, y, true) && scheduleSmoothScroll(element, currentX, currentY, x, y, script::ScrollBehavior::Smooth);
}

}
