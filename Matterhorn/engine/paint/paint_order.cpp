#include "paint/paint_order.h"
#include "layout/box_model.h"
#include "paint/box_background.h"

namespace mh::paint {

using layout::Box;
using layout::BoxKind;

namespace {

bool gridZIndex(const Box& box)
{
    return box.parent && box.parent->kind == BoxKind::Grid && !box.isOutOfFlow() && box.computed().box().zIndex != style::kIntegerAuto;
}

i32 zIndexOf(const Box& box)
{
    const style::ComputedStyle& style = box.computed();
    if (box.has(layout::kBoxOutOfFlow) || box.has(layout::kBoxRelative) || box.has(layout::kBoxSticky) || gridZIndex(box))
        return style.box().zIndex == style::kIntegerAuto ? 0 : style.box().zIndex;
    return 0;
}

void collectInto(Box& parent, float frameX, float frameY, PaintLists& lists, float scrollX, float scrollY)
{
    Vector<Box*, Pool::Raster> ordered;
    if (parent.kind == BoxKind::Grid) {
        for (Box* child = parent.firstChild; child; child = child->next) {
            ordered.push(child);
            usize index = ordered.size() - 1;
            while (index && ordered[index - 1]->computed().layout().order > child->computed().layout().order) {
                ordered[index] = ordered[index - 1];
                --index;
            }
            ordered[index] = child;
        }
    }
    usize next = 0;
    for (Box* child = parent.kind == BoxKind::Grid ? (ordered.isEmpty() ? nullptr : ordered[0]) : parent.firstChild;
         child; child = parent.kind == BoxKind::Grid ? (++next < ordered.size() ? ordered[next] : nullptr) : child->next) {
        if (child->has(layout::kBoxTopLayer | layout::kBoxCollapsedCell) || child->kind == BoxKind::Text || child->kind == BoxKind::LineBreak)
            continue;
        bool frame = child->kind != BoxKind::Inline;
        float x = frame ? frameX + child->x.toFloat() : frameX;
        float y = frame ? frameY + child->y.toFloat() : frameY;
        if (layout::isViewportFixed(*child)) {
            bool fixedAncestor = false;
            for (const Box* ancestor = child->parent; ancestor; ancestor = ancestor->parent)
                fixedAncestor = fixedAncestor || layout::isViewportFixed(*ancestor);
            if (!fixedAncestor) {
                x += scrollX;
                y += scrollY;
            }
        }
        if (child->kind != BoxKind::Inline && createsStackingContext(*child)) {
            lists.positioned.push({ child, x, y, zIndexOf(*child) });
            continue;
        }
        if (child->isFloating()) {
            lists.floats.push({ child, x, y, 0 });
            continue;
        }
        if (child->isAtomicInline() || child->has(layout::kBoxOutsideMarker))
            continue;
        if (child->kind == BoxKind::Inline) {
            collectInto(*child, frameX, frameY, lists, scrollX, scrollY);
            continue;
        }
        if (child->has(layout::kBoxClipsOverflow | layout::kBoxClippedTableSpan)) {
            lists.positioned.push({ child, x, y, 0 });
            continue;
        }
        lists.blocks.push({ child, x, y, 0 });
        collectInto(*child, x, y, lists, scrollX, scrollY);
    }
}

}

bool createsStackingContext(const Box& box)
{
    const style::ComputedStyle& style = box.computed();
    if (gridZIndex(box) || style.visual().opacity < 1 || layout::establishesTransformContext(box)
        || (box.kind != BoxKind::Inline && (style.visual().backfaceVisibility == style::Keyword::Hidden ||
            (box.parent && layout::preserves3D(*box.parent)))))
        return true;
    if (box.has(layout::kBoxOutOfFlow) || box.has(layout::kBoxRelative) || box.has(layout::kBoxSticky))
        return true;
    return box.kind != BoxKind::Inline && box.kind != BoxKind::Viewport && (hasMask(style) || hasClipPath(style));
}

void collectPaintOrder(Box& parent, float frameX, float frameY, PaintLists& lists, float scrollX, float scrollY)
{
    collectInto(parent, frameX, frameY, lists, scrollX, scrollY);
    PaintEntries& positioned = lists.positioned;
    for (usize index = 1; index < positioned.size(); ++index) {
        PaintEntry value = positioned[index];
        usize position = index;
        while (position && positioned[position - 1].z > value.z) {
            positioned[position] = positioned[position - 1];
            --position;
        }
        positioned[position] = value;
    }
}

}
