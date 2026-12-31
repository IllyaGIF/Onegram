#pragma once

#include "base/vector.h"
#include "dom/element.h"

namespace mh::dom {

enum class NodeReleaseMode : u8 {
    Off,
    Batched,
    Immediate,
};

enum class NodeReleaseOwner : u8 {
    Script,
    Style,
    Layout,
    Page,
    Paint,
    Count,
};

class DetachedTree {
public:
    struct Storage {
        Vector<Node*, Pool::Dom> nodes;
        Vector<ElementData*, Pool::Dom> data;
    };

    DetachedTree(Node* root, Storage& storage);
    ~DetachedTree();

    DetachedTree(const DetachedTree&) = delete;
    DetachedTree& operator=(const DetachedTree&) = delete;

    Node* root() const { return m_nodes[0]; }
    const Vector<Node*, Pool::Dom>& nodes() const { return m_nodes; }
    const Vector<ElementData*, Pool::Dom>& data() const { return m_data; }
    void commit() { m_committed = true; }
    bool contains(const Node* node) const;
    bool contains(const Element* element) const { return element && contains(&element->node); }
    bool containsData(const ElementData* data) const { return data && data->releasing; }
    bool hasScriptWrapper() const { return m_hasScriptWrapper; }

private:
    void collect(Node* root);

    Vector<Node*, Pool::Dom>& m_nodes;
    Vector<ElementData*, Pool::Dom>& m_data;
    bool m_hasScriptWrapper { false };
    bool m_committed { false };
};

struct NodeReleaseHooks {
    void* context { nullptr };
    bool (*isBusy)(void* context, const DetachedTree& tree) { nullptr };
    void (*forget)(void* context, const DetachedTree& tree) { nullptr };
};

struct ReleaseQueue {
    Vector<Node*, Pool::Dom> noted;
    Vector<Node*, Pool::Dom> candidates;
    Vector<Node*, Pool::Dom> later;
    DetachedTree::Storage storage;
    usize releasedElements { 0 };
    bool treesHeldByScript { false };

    bool hasNodes() const { return !noted.isEmpty() || !candidates.isEmpty() || !later.isEmpty(); }
};

struct DetachedRoot {
    u32 delay { 0 };
    u32 remaining { 0 };
};

Node* releasableRoot(Node* node);
Node* templateContents(Node* node);

}
