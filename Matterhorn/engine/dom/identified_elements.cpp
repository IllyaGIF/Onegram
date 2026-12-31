#include "dom/identified_elements.h"

#include "base/hash.h"

#include <lexbor/dom/interfaces/attr.h>

namespace mh::dom {

static bool hasId(Element* element, StringView wanted)
{
    for (auto* attribute = element->first_attr; attribute; attribute = attribute->next) {
        if (attribute->node.local_name != LXB_DOM_ATTR_ID || attribute->node.ns != LXB_NS__UNDEF)
            continue;
        const auto* value = attribute->value;
        return StringView(value ? reinterpret_cast<const char*>(value->data) : "", value ? value->length : 0) == wanted;
    }
    return false;
}

static Element* firstWithId(Node* root, StringView wanted)
{
    const u32 mark = lxb_dom_attr_name_mark(reinterpret_cast<const lxb_char_t*>("id"), 2);
    for (Node* walk = root ? root->first_child : nullptr; walk;) {
        const bool mayHoldId = isElement(walk) && (asElement(walk)->subtree_attr_names & mark);
        if (mayHoldId && hasId(asElement(walk), wanted))
            return asElement(walk);
        if (walk->first_child && (mayHoldId || !isElement(walk))) {
            walk = walk->first_child;
            continue;
        }
        while (walk && walk != root && !walk->next)
            walk = walk->parent;
        walk = walk && walk != root ? walk->next : nullptr;
    }
    return nullptr;
}

Element* IdentifiedElements::find(Node* root, StringView id)
{
    if (!root)
        return nullptr;
    while (m_entries.size() < kEntries)
        m_entries.push(Entry());
    const u32 version = lxb_dom_id_version();
    Entry& entry = m_entries[hashBytes(id.data(), id.length()) % kEntries];
    if (entry.root == root && entry.version == version && StringView(entry.id.data(), entry.id.size()) == id)
        return entry.element;
    entry.element = firstWithId(root, id);
    entry.root = root;
    entry.version = version;
    entry.id.clear();
    entry.id.append(id.data(), id.length());
    return entry.element;
}

}
