#include "dom/element.h"

#include "dom/document.h"

namespace mh::dom {

Node* shadowRoot(Element* element)
{
    const ElementData* entry = data(element);
    return entry ? entry->shadowRoot : nullptr;
}

Node* shadowIncludingParent(Node* node)
{
    if (Element* host = shadowHost(node))
        return asNode(host);
    return node->parent;
}

void noteLayoutChange(Node* node, u32 epoch)
{
    for (; node; node = shadowIncludingParent(node)) {
        auto* entry = isElement(node) ? data(asElement(node)) : nullptr;
        if (!entry)
            continue;
        if (entry->layoutEpoch == epoch)
            return;
        entry->layoutEpoch = epoch;
    }
}

void noteLayoutInsertion(Node* node, u32 epoch)
{
    noteLayoutChange(shadowIncludingParent(node), epoch);
    for (Node* descendant = node; descendant; descendant = nextInTree(node, descendant)) {
        if (auto* entry = isElement(descendant) ? data(asElement(descendant)) : nullptr)
            entry->layoutEpoch = epoch;
    }
}

Node* shadowIncludingRoot(Node* node)
{
    while (Element* host = shadowHost(node = treeRoot(node)))
        node = asNode(host);
    return node;
}

namespace {

bool isSlot(Node* node)
{
    return isElement(node) && isHtml(asElement(node)) && tagId(asElement(node)) == LXB_TAG_SLOT;
}

bool isSlottable(Node* node)
{
    return isElement(node) || node->type == LXB_DOM_NODE_TYPE_TEXT;
}

StringView slotName(Node* node)
{
    return isElement(node) ? attribute(asElement(node), "slot") : StringView();
}

Element* findSlot(Node* root, StringView name)
{
    for (Node* node = root->first_child; node; node = nextInTree(root, node)) {
        if (isSlot(node) && attribute(asElement(node), "name") == name)
            return asElement(node);
    }
    return nullptr;
}

Node* nextMatchingSlottable(Node* node, StringView name)
{
    for (; node; node = node->next) {
        if (isSlottable(node) && slotName(node) == name)
            return node;
    }
    return nullptr;
}

}

namespace {

bool manualShadow(Element* host)
{
    const auto* data = dom::data(host);
    return data && (data->shadowFlags & kShadowManual);
}

Node* nextManualSlottable(Element* slot, Element* host, Node* after)
{
    const auto* document = static_cast<const Document*>(slot->node.owner_document->user);
    const auto* nodes = document ? document->manualSlotNodes(slot) : nullptr;
    if (nodes) {
        for (Node* node : *nodes) {
            if (!after && node->parent == asNode(host))
                return node;
            if (node == after)
                after = nullptr;
        }
    }
    return nullptr;
}

}

Element* assignedSlot(Node* node)
{
    if (!isElement(node->parent) || !isSlottable(node))
        return nullptr;
    auto* host = asElement(node->parent);
    Node* root = shadowRoot(host);
    if (!root)
        return nullptr;
    if (!manualShadow(host))
        return findSlot(root, slotName(node));
    const auto* document = static_cast<const Document*>(node->owner_document->user);
    auto* slot = document ? document->manualSlot(node) : nullptr;
    return slot && treeRoot(asNode(slot)) == root ? slot : nullptr;
}

Node* firstAssignedNode(Element* slot)
{
    Node* root = treeRoot(asNode(slot));
    Element* host = shadowHost(root);
    if (!host)
        return nullptr;
    if (manualShadow(host))
        return nextManualSlottable(slot, host, nullptr);
    StringView name = attribute(slot, "name");
    return findSlot(root, name) == slot ? nextMatchingSlottable(host->node.first_child, name) : nullptr;
}

Node* firstRenderedChild(Node* parent)
{
    if (isElement(parent)) {
        if (Node* root = shadowRoot(asElement(parent)))
            return root->first_child;
        if (isSlot(parent)) {
            if (Node* assigned = firstAssignedNode(asElement(parent)))
                return assigned;
        }
    }
    return parent->first_child;
}

Node* nextRenderedChild(Node* parent, Node* child)
{
    if (isSlot(parent) && child->parent != parent) {
        auto* slot = asElement(parent);
        auto* host = shadowHost(treeRoot(parent));
        if (host && manualShadow(host))
            return nextManualSlottable(slot, host, child);
        return nextMatchingSlottable(child->next, attribute(slot, "name"));
    }
    return child->next;
}

static StringView nextPiece(StringView text, usize& position, bool (*separates)(char))
{
    while (position < text.length() && separates(text[position]))
        ++position;
    const usize start = position;
    while (position < text.length() && !separates(text[position]))
        ++position;
    return text.substring(start, position - start);
}

static bool separatesNames(char value)
{
    return isAsciiWhitespace(value);
}

static bool separatesMappings(char value)
{
    return value == ',';
}

static void addName(Vector<StringView, Pool::Dom>& names, StringView name)
{
    for (const StringView known : names) {
        if (known == name)
            return;
    }
    names.push(name);
}

static void forwardParts(Element* host, const Vector<StringView, Pool::Dom>& inner, Vector<StringView, Pool::Dom>& outer)
{
    const StringView mappings = attribute(host, "exportparts");
    for (usize position = 0; position < mappings.length();) {
        const StringView mapping = nextPiece(mappings, position, separatesMappings);
        const usize colon = mapping.find(':');
        const bool renames = colon != StringView::kNotFound;
        const StringView source = (renames ? mapping.substring(0, colon) : mapping).trimmedAsciiWhitespace();
        const StringView exposed = renames ? mapping.substring(colon + 1).trimmedAsciiWhitespace() : source;
        if (source.isEmpty() || exposed.isEmpty() || exposed.find(':') != StringView::kNotFound)
            continue;
        for (const StringView name : inner) {
            if (name == source) {
                addName(outer, exposed);
                break;
            }
        }
    }
}

bool exposesPart(Element* element, StringView name, const Element* outermost)
{
    Element* host = shadowHost(treeRoot(asNode(element)));
    if (!host)
        return false;
    Vector<StringView, Pool::Dom> names;
    const StringView own = attribute(element, "part");
    for (usize position = 0; position < own.length();) {
        const StringView piece = nextPiece(own, position, separatesNames);
        if (!piece.isEmpty())
            addName(names, piece);
    }
    while (host != outermost && !names.isEmpty()) {
        Vector<StringView, Pool::Dom> outer;
        forwardParts(host, names, outer);
        names = move(outer);
        host = shadowHost(treeRoot(asNode(host)));
        if (!host)
            return false;
    }
    for (const StringView exposed : names) {
        if (exposed == name)
            return true;
    }
    return false;
}

Element* parentElement(Element* element)
{
    Node* parent = element->node.parent;
    return isElement(parent) ? asElement(parent) : nullptr;
}

Element* firstElementChild(Node* node)
{
    for (Node* child = node->first_child; child; child = child->next) {
        if (child->type == LXB_DOM_NODE_TYPE_ELEMENT)
            return asElement(child);
    }
    return nullptr;
}

Element* lastElementChild(Node* node)
{
    for (Node* child = node->last_child; child; child = child->prev) {
        if (child->type == LXB_DOM_NODE_TYPE_ELEMENT)
            return asElement(child);
    }
    return nullptr;
}

Element* nextElementSibling(Element* element)
{
    for (Node* sibling = element->node.next; sibling; sibling = sibling->next) {
        if (sibling->type == LXB_DOM_NODE_TYPE_ELEMENT)
            return asElement(sibling);
    }
    return nullptr;
}

Element* detailsSummary(Element* details)
{
    for (Element* child = firstElementChild(asNode(details)); child; child = nextElementSibling(child)) {
        if (isHtml(child) && tagId(child) == LXB_TAG_SUMMARY)
            return child;
    }
    return nullptr;
}

static bool isDetails(const Element* element)
{
    return element && isHtml(element) && tagId(element) == LXB_TAG_DETAILS;
}

bool isDetailsSummary(Element* element)
{
    if (!isHtml(element) || tagId(element) != LXB_TAG_SUMMARY)
        return false;
    Element* parent = parentElement(element);
    return isDetails(parent) && detailsSummary(parent) == element;
}

bool hasImplicitSummary(Element* element)
{
    return isDetails(element) && !detailsSummary(element);
}

Element* previousElementSibling(Element* element)
{
    for (Node* sibling = element->node.prev; sibling; sibling = sibling->prev) {
        if (sibling->type == LXB_DOM_NODE_TYPE_ELEMENT)
            return asElement(sibling);
    }
    return nullptr;
}

lxb_dom_attr_t* attributeNamed(Element* element, StringView name)
{
    if (!element->first_attr)
        return nullptr;
    const auto* owner = element->node.owner_document;
    if (owner->type == LXB_DOM_DOCUMENT_DTYPE_XML)
        return lxb_dom_element_attr_by_name(element, reinterpret_cast<const lxb_char_t*>(name.data()), name.length());
    return lxb_dom_element_attr_matching(element, reinterpret_cast<const lxb_char_t*>(name.data()), name.length());
}

namespace {

lxb_dom_attr_t* lookupAttribute(Element* element, StringView name)
{
    auto* attribute = attributeNamed(element, name);
    if (!attribute || attribute->node.ns == LXB_NS__UNDEF || name.find(':') != StringView::kNotFound)
        return attribute;
    for (auto* candidate = attribute->next; candidate; candidate = candidate->next) {
        if (candidate->node.ns != LXB_NS__UNDEF)
            continue;
        size_t length = 0;
        const auto* bytes = lxb_dom_attr_qualified_name(candidate, &length);
        if (StringView(reinterpret_cast<const char*>(bytes), length) == name)
            return candidate;
    }
    return nullptr;
}

}

bool hasAttribute(Element* element, StringView name)
{
    return lookupAttribute(element, name) != nullptr;
}

StringView attribute(Element* element, StringView name)
{
    auto* attr = lookupAttribute(element, name);
    if (!attr)
        return StringView();
    size_t length = 0;
    const lxb_char_t* value = lxb_dom_attr_value(attr, &length);
    if (!value)
        return StringView("", 0);
    return StringView(reinterpret_cast<const char*>(value), length);
}

StringView localName(Element* element)
{
    size_t length = 0;
    const lxb_char_t* name = lxb_dom_element_local_name(element, &length);
    return StringView(reinterpret_cast<const char*>(name), length);
}

}
