#include "paint/text_selection.h"

namespace mh::paint {

namespace {

bool isText(dom::Node* node)
{
    return node->type == LXB_DOM_NODE_TYPE_TEXT || node->type == LXB_DOM_NODE_TYPE_CDATA_SECTION;
}

dom::Node* nextAfterSubtree(dom::Node* root, dom::Node* node)
{
    for (; node != root && !node->next; node = node->parent) {}
    return node == root ? nullptr : node->next;
}

dom::Node* selectionPosition(dom::Node* root, const TextSelection::Boundary& boundary)
{
    if (isText(boundary.node))
        return boundary.node;
    auto* node = boundary.node->first_child;
    for (u32 index = 0; node && index < boundary.offset; ++index)
        node = node->next;
    return node ? node : nextAfterSubtree(root, boundary.node);
}

}

SelectedText selectedText(const TextSelection& selection)
{
    SelectedText result;
    if (!selection.start.node || !selection.end.node)
        return result;
    auto* root = dom::treeRoot(selection.start.node);
    if (root != dom::treeRoot(selection.end.node))
        return result;
    auto* stop = selectionPosition(root, selection.end);
    const bool includeStop = isText(selection.end.node) && selection.end.offset;
    for (auto* node = selectionPosition(root, selection.start); node; node = dom::nextInTree(root, node)) {
        if (node == stop && !includeStop)
            break;
        if (isText(node)) {
            const u32 first = node == selection.start.node ? selection.start.offset : 0;
            const u32 last = node == selection.end.node ? selection.end.offset : ~0u;
            if (first < last)
                result.set(node, TextSelectionOffsets { first, last });
        }
        if (node == stop)
            break;
    }
    return result;
}

}
