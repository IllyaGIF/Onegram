#include "layout/box.h"

#include "base/memory.h"
#include "layout/inline_content.h"

#include <string.h>

namespace mh::layout {

namespace {

usize storageSize(BoxKind kind)
{
    if (kind == BoxKind::Table)
        return sizeof(TableBox);
    if (kind == BoxKind::Text)
        return sizeof(TextBox);
    if (kind == BoxKind::Replaced)
        return sizeof(ReplacedBox);
    if (kind == BoxKind::Grid)
        return sizeof(GridBox);
    if (kind == BoxKind::Flex)
        return sizeof(FlowBox);
    if (hasBlockContainerStorage(kind))
        return sizeof(BlockBox);
    return sizeof(Box);
}

}

bool hasBlockContainerStorage(BoxKind kind)
{
    return kind == BoxKind::Viewport || kind == BoxKind::Block || kind == BoxKind::TableCell || kind == BoxKind::TableCaption || kind == BoxKind::ListMarker;
}

void Box::invalidatePaint()
{
    for (Box* box = this; box; box = box->parent) {
        if (box->supportsPaintRecords())
            static_cast<PaintRecordBox*>(box)->clearPaintRecords();
    }
}

void Box::invalidateGeometry()
{
    flags |= kBoxNeedsLayout;
    forgetIntrinsicSizes();
    for (Box* ancestor = parent; ancestor; ancestor = ancestor->parent) {
        ancestor->flags |= kBoxChildNeedsLayout;
        ancestor->forgetIntrinsicSizes();
    }
}

void Box::appendChild(Box* child)
{
    child->parent = this;
    child->previous = lastChild;
    child->next = nullptr;
    if (lastChild)
        lastChild->next = child;
    else
        firstChild = child;
    lastChild = child;
}

void Box::insertBefore(Box* child, Box* reference)
{
    if (!reference) {
        appendChild(child);
        return;
    }
    child->parent = this;
    child->next = reference;
    child->previous = reference->previous;
    if (reference->previous)
        reference->previous->next = child;
    else
        firstChild = child;
    reference->previous = child;
}

void Box::removeChild(Box* child)
{
    if (child->previous)
        child->previous->next = child->next;
    else
        firstChild = child->next;
    if (child->next)
        child->next->previous = child->previous;
    else
        lastChild = child->previous;
    child->parent = nullptr;
    child->previous = nullptr;
    child->next = nullptr;
}

Box* createBox(BoxKind kind, StyleRef style, dom::Node* node)
{
    usize size = storageSize(kind);
    void* storage = memory::allocate(Pool::Layout, size);
    memset(storage, 0, size);
    Box* box = static_cast<Box*>(storage);
    constructAt<StyleRef>(&box->style, move(style));
    box->kind = kind;
    if (kind == BoxKind::Table)
        constructAt<Vector<CollapsedBorderSegment, Pool::Layout>>(&static_cast<TableBox*>(box)->collapsedBorders);
    if (kind == BoxKind::Grid) {
        constructAt<Vector<LayoutUnit, Pool::Layout>>(&static_cast<GridBox*>(box)->columnSizes);
        constructAt<Vector<LayoutUnit, Pool::Layout>>(&static_cast<GridBox*>(box)->rowSizes);
        constructAt<InheritedTracks>(&static_cast<GridBox*>(box)->inheritedWidths);
        constructAt<InheritedTracks>(&static_cast<GridBox*>(box)->inheritedHeights);
        constructAt<Vector<GridRowItem, Pool::Layout>>(&static_cast<GridBox*>(box)->rowItems);
    }
    if (kind == BoxKind::Replaced) {
        constructAt<style::TreeRef>(&asReplaced(box)->generatedTree);
        constructAt<Ref<image::Image>>(&asReplaced(box)->picture);
    }
    box->node = node;
    box->flags = kBoxNeedsLayout;
    return box;
}

void setText(TextBox& box, StringView text)
{
    if (box.owned)
        memory::deallocate(Pool::Layout, const_cast<char*>(box.text), box.length);
    char* copy = text.isEmpty() ? nullptr : static_cast<char*>(memory::allocate(Pool::Layout, text.length()));
    if (copy)
        memcpy(copy, text.data(), text.length());
    box.text = copy;
    box.length = static_cast<u32>(text.length());
    box.owned = copy != nullptr;
}

void destroyBox(Box* box)
{
    if (box->kind == BoxKind::Table)
        destroyAt(&static_cast<TableBox*>(box)->collapsedBorders);
    if (box->kind == BoxKind::Grid) {
        destroyAt(&static_cast<GridBox*>(box)->columnSizes);
        destroyAt(&static_cast<GridBox*>(box)->rowSizes);
        destroyAt(&static_cast<GridBox*>(box)->inheritedWidths);
        destroyAt(&static_cast<GridBox*>(box)->inheritedHeights);
        destroyAt(&static_cast<GridBox*>(box)->rowItems);
    }
    if (box->kind == BoxKind::Replaced) {
        destroyAt(&asReplaced(box)->generatedTree);
        destroyAt(&asReplaced(box)->picture);
    }
    if (hasBlockContainerStorage(box->kind) && asBlock(box)->inlineContent)
        destroyInlineContent(asBlock(box)->inlineContent);
    if (box->kind == BoxKind::Text) {
        if (asText(box)->owned)
            memory::deallocate(Pool::Layout, const_cast<char*>(asText(box)->text), asText(box)->length);
        if (!box->has(kBoxGenerated) && box->node && box->node->user == box)
            box->node->user = nullptr;
    }
    if (box->node && dom::isElement(box->node) && !box->has(kBoxAnonymous) && !box->has(kBoxGenerated)) {
        dom::ElementData* data = dom::data(dom::asElement(box->node));
        if (data && data->box == box)
            data->box = nullptr;
    }
    destroyAt(&box->style);
    memory::deallocate(Pool::Layout, box, storageSize(box->kind));
}

void destroyTree(Box* root)
{
    Box* box = root;
    while (box) {
        if (box->firstChild) {
            box = box->firstChild;
            continue;
        }
        Box* parent = box->parent;
        if (parent && box != root)
            parent->removeChild(box);
        bool last = box == root;
        destroyBox(box);
        if (last)
            break;
        box = parent;
    }
}

}
