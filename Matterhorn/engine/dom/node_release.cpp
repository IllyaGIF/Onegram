#include "dom/node_release.h"

#include "dom/document.h"
#include "dom/form_control.h"
#include "platform/clock.h"

#include <lexbor/core/mraw.h>
#include <lexbor/dom/interfaces/document_type.h>
#include <lexbor/html/interfaces/document.h>
#include <lexbor/html/interfaces/template_element.h>

#if defined(__has_feature)
#if __has_feature(address_sanitizer)
#include <sanitizer/asan_interface.h>
#define MH_POISON_RELEASED_DATA 1
#endif
#endif

namespace mh::dom {

namespace {

constexpr u32 kLongestRetryDelay = 64;
constexpr u32 kReleaseClockInterval = 16;
constexpr usize kPrefetchedTrees = 4;
constexpr usize kMostNotedNodes = 1u << 18;

NodeReleaseMode g_defaultMode = NodeReleaseMode::Batched;

}

Node* templateContents(Node* node)
{
    if (!isElement(node) || node->ns != LXB_NS_HTML || node->local_name != LXB_TAG_TEMPLATE)
        return nullptr;
    auto* content = lxb_html_interface_template(node)->content;
    return content ? &content->node : nullptr;
}

Node* releasableRoot(Node* node)
{
    for (;;) {
        node = shadowIncludingRoot(node);
        if (!node || node->type != LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT)
            return node;
        auto* host = lxb_dom_interface_document_fragment(node)->host;
        if (!host || templateContents(&host->node) != node)
            return node;
        node = &host->node;
    }
}

DetachedTree::DetachedTree(Node* root, Storage& storage)
    : m_nodes(storage.nodes)
    , m_data(storage.data)
{
    m_nodes.clear();
    m_data.clear();
    collect(root);
}

DetachedTree::~DetachedTree()
{
    if (m_committed)
        return;
    for (ElementData* entry : m_data)
        entry->releasing = false;
}

bool DetachedTree::contains(const Node* node) const
{
    if (node && node->type == LXB_DOM_NODE_TYPE_ATTRIBUTE) {
        const auto* owner = reinterpret_cast<const lxb_dom_attr_t*>(node)->owner;
        node = owner ? &owner->node : nullptr;
    }
    if (isElement(node)) {
        if (const auto* entry = dom::data(lxb_dom_interface_element(const_cast<Node*>(node))))
            return entry->releasing;
    }
    return node && releasableRoot(const_cast<Node*>(node)) == root();
}

void DetachedTree::collect(Node* root)
{
    for (Node* node = root; node && !m_hasScriptWrapper; node = nextInTree(root, node)) {
        __builtin_prefetch(node->next);
        m_nodes.push(node);
        m_hasScriptWrapper = node->script != nullptr;
        if (!isElement(node))
            continue;
        auto* element = asElement(node);
        __builtin_prefetch(element->first_attr);
        __builtin_prefetch(node->user);
        for (auto* attribute = element->first_attr; attribute; attribute = attribute->next)
            m_hasScriptWrapper |= attribute->node.script != nullptr;
        if (auto* entry = dom::data(element)) {
            entry->releasing = true;
            m_data.push(entry);
        }
        if (Node* shadow = shadowRoot(element))
            collect(shadow);
        if (Node* content = templateContents(node))
            collect(content);
    }
}

void Document::setDefaultNodeReleaseMode(NodeReleaseMode mode)
{
    g_defaultMode = mode;
}

NodeReleaseMode Document::defaultNodeReleaseMode()
{
    return g_defaultMode;
}

void Document::setNodeReleaseMode(NodeReleaseMode mode)
{
    m_releaseMode = mode;
    if (mode == NodeReleaseMode::Off) {
        m_detachedRoots.clear();
        destroyReleaseQueue();
    }
}

void Document::setNodeReleaseHooks(NodeReleaseOwner owner, const NodeReleaseHooks& hooks)
{
    MH_CHECK(!m_releasingNodes);
    m_releaseHooks[static_cast<usize>(owner)] = hooks;
}

bool Document::nodeReleaseReady() const
{
    if (m_releaseMode == NodeReleaseMode::Off || m_releasingNodes || !m_ownsDocument || !m_document || !m_parserEnded)
        return false;
    for (const auto& hooks : m_releaseHooks) {
        if (!hooks.isBusy || !hooks.forget)
            return false;
    }
    return true;
}

void Document::noteDetached(Node* node)
{
    if (m_releaseMode == NodeReleaseMode::Off || !node)
        return;
    ReleaseQueue& queue = releaseQueue();
    queue.noted.push(node);
    if (queue.noted.size() >= kMostNotedNodes)
        sortNotedNodes();
}

void Document::noteDetachedRoot(Node* root)
{
    if (m_releaseMode != NodeReleaseMode::Off && m_detachedRoots.add(root, DetachedRoot {}).isNew)
        releaseQueue().later.push(root);
}

ReleaseQueue& Document::releaseQueue()
{
    if (!m_releaseQueue)
        m_releaseQueue = constructAt<ReleaseQueue>(memory::allocate(Pool::Dom, sizeof(ReleaseQueue)));
    return *m_releaseQueue;
}

void Document::destroyReleaseQueue()
{
    if (!m_releaseQueue)
        return;
    destroyAt(m_releaseQueue);
    memory::deallocate(Pool::Dom, m_releaseQueue, sizeof(ReleaseQueue));
    m_releaseQueue = nullptr;
}

void Document::sortNotedNodes()
{
    ReleaseQueue& queue = releaseQueue();
    const Node* visitedParent = nullptr;
    Node* visitedRoot = nullptr;
    for (usize index = 0; index < queue.noted.size(); ++index) {
        if (index + kPrefetchedTrees < queue.noted.size())
            __builtin_prefetch(queue.noted[index + kPrefetchedTrees]);
        Node* const node = queue.noted[index];
        const bool sharesParent = node->parent && node->parent == visitedParent;
        Node* const root = sharesParent ? visitedRoot : releasableRoot(node);
        visitedParent = node->parent;
        visitedRoot = root;
        if (!sharesParent && root != this->root())
            noteDetachedRoot(root);
    }
    queue.noted.clear();
}

usize Document::liveMemory() const
{
    if (!m_document)
        return 0;
    return m_document->dom_document.mraw->live_size + m_document->dom_document.text->live_size + m_elementData.size() * sizeof(ElementData);
}

bool Document::releaseDetached(u64 deadline)
{
    if (!m_releaseQueue || !nodeReleaseReady())
        return false;
    ReleaseQueue& queue = *m_releaseQueue;
    sortNotedNodes();
    if (queue.candidates.isEmpty())
        swap(queue.candidates, queue.later);
    if (queue.candidates.isEmpty())
        return false;
    m_releasingNodes = true;
    for (u32 visited = 1; !queue.candidates.isEmpty(); ++visited) {
        if (!(visited % kReleaseClockInterval) && platform::monotonicMicroseconds() >= deadline)
            break;
        Node* const candidate = queue.candidates.last();
        queue.candidates.pop();
        if (queue.candidates.size() >= kPrefetchedTrees)
            __builtin_prefetch(queue.candidates[queue.candidates.size() - kPrefetchedTrees]);
        auto* entry = m_detachedRoots.find(candidate);
        if (!entry)
            continue;
        if (m_releaseMode != NodeReleaseMode::Immediate && entry->remaining) {
            --entry->remaining;
            queue.later.push(candidate);
            continue;
        }
        Node* root = releasableRoot(candidate);
        if (root == this->root() || root->type == LXB_DOM_NODE_TYPE_ATTRIBUTE || (root->type == LXB_DOM_NODE_TYPE_DOCUMENT && root != candidate)) {
            m_detachedRoots.remove(candidate);
            continue;
        }
        DetachedTree tree(root, queue.storage);
        if (tree.hasScriptWrapper()) {
            queue.treesHeldByScript = true;
            m_detachedRoots.remove(candidate);
            continue;
        }
        if (detachedTreeBusy(tree)) {
            entry->delay = entry->delay ? (entry->delay < kLongestRetryDelay ? entry->delay * 2 : kLongestRetryDelay) : 1;
            entry->remaining = entry->delay;
            queue.later.push(candidate);
            continue;
        }
        for (Node* node : tree.nodes())
            m_detachedRoots.prefetch(node);
        releaseTree(tree);
    }
    const bool unfinished = !queue.candidates.isEmpty();
    if (queue.releasedElements && (!unfinished || queue.releasedElements >= m_elementData.size() / 4))
        recycleElementData();
    m_releasingNodes = false;
    return unfinished;
}

void Document::releaseTree(DetachedTree& tree)
{
    for (const auto& hooks : m_releaseHooks)
        hooks.forget(hooks.context, tree);
    lxb_dom_nodes_released();
    m_releaseQueue->releasedElements += tree.data().size();
    tree.commit();
    forgetDetachedTree(tree);
    destroyDetachedTree(tree);
}

bool Document::detachedTreeBusy(const DetachedTree& tree) const
{
    for (const auto& hooks : m_releaseHooks) {
        if (hooks.isBusy(hooks.context, tree))
            return true;
    }
    return false;
}

void Document::forgetDetachedTree(const DetachedTree& tree)
{
    for (Node* node : tree.nodes()) {
        if (m_detachedRoots.isEmpty())
            break;
        m_detachedRoots.remove(node);
    }
    for (usize position = m_topLayer.size(); position-- > 0;) {
        if (tree.contains(m_topLayer[position]))
            m_topLayer.remove(position);
    }
    for (usize position = m_parserElements.size(); position-- > 0;) {
        if (tree.contains(m_parserElements[position]))
            m_parserElements.remove(position);
    }
    for (usize position = m_parserMoves.size(); position-- > 0;) {
        ParserMove& move = m_parserMoves[position];
        if (tree.contains(move.target) || tree.contains(move.node)) {
            m_parserMoves.remove(position);
            continue;
        }
        if (tree.contains(move.previous))
            move.previous = nullptr;
        if (tree.contains(move.next))
            move.next = nullptr;
    }
    Vector<Element*, Pool::Dom> dropped;
    m_formLinks.forEach([&](Element* control, Element* form) {
        if (tree.contains(asNode(control)) || tree.contains(asNode(form)))
            dropped.push(control);
    });
    for (Element* control : dropped)
        m_formLinks.remove(control);
    if (!m_customStates.isEmpty()) {
        for (Node* node : tree.nodes()) {
            if (isElement(node))
                m_customStates.remove(asElement(node));
        }
    }
    if (tree.contains(m_pausedScript))
        m_pausedScript = nullptr;
    if (!m_manualSlots.isEmpty()) {
        for (Node* node : tree.nodes()) {
            if (isElement(node))
                assignSlotNodes(asElement(node), {});
            if (Element* slot = manualSlot(node)) {
                Vector<Node*, Pool::Dom> remaining;
                for (Node* assigned : *manualSlotNodes(slot)) {
                    if (assigned != node)
                        remaining.push(assigned);
                }
                assignSlotNodes(slot, move(remaining));
            }
        }
    }

    auto& document = m_document->dom_document;
    if (tree.contains(document.element))
        document.element = nullptr;
    if (document.doctype && tree.contains(&document.doctype->node))
        document.doctype = nullptr;
    if (m_document->head && tree.contains(lxb_dom_interface_node(m_document->head)))
        m_document->head = nullptr;
    if (m_document->body && tree.contains(lxb_dom_interface_node(m_document->body)))
        m_document->body = nullptr;
}

void Document::destroyDetachedTree(const DetachedTree& tree)
{
    for (ElementData* entry : tree.data()) {
        releaseClasses(*entry);
        releaseFormControl(*entry);
        if (m_releaser)
            m_releaser(*entry, m_releaserContext);
    }
    if (m_releaseMode == NodeReleaseMode::Immediate)
        lexbor_mraw_quarantine(true);
    lxb_html_document_t* const document = tree.root()->type == LXB_DOM_NODE_TYPE_DOCUMENT ? lxb_html_interface_document(tree.root()) : nullptr;
    for (usize index = tree.nodes().size(); index-- > 0;) {
        Node* const node = tree.nodes()[index];
        const bool ownedByTemplate = node->type == LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT
            && lxb_dom_interface_document_fragment(node)->host
            && templateContents(&lxb_dom_interface_document_fragment(node)->host->node) == node;
        if (!ownedByTemplate && node->type != LXB_DOM_NODE_TYPE_DOCUMENT)
            lxb_dom_document_destroy_interface(node);
    }
    if (document)
        lxb_html_document_destroy(document);
    lexbor_mraw_quarantine(false);
}

void Document::recycleElementData()
{
    m_releaseQueue->releasedElements = 0;
    usize kept = 0;
    for (ElementData* entry : m_elementData) {
        if (!entry->releasing) {
            m_elementData[kept++] = entry;
            continue;
        }
#if defined(MH_POISON_RELEASED_DATA)
        if (m_releaseMode == NodeReleaseMode::Immediate) {
            __asan_poison_memory_region(entry, sizeof(*entry));
            continue;
        }
#endif
        m_spareElementData.push(entry);
    }
    while (m_elementData.size() > kept)
        m_elementData.pop();
}

}
