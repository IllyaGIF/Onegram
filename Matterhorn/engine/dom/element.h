#pragma once

#include "base/atom.h"
#include "base/string_view.h"

#include <lexbor/dom/interfaces/attr.h>
#include <lexbor/dom/interfaces/document.h>
#include <lexbor/dom/interfaces/element.h>
#include <lexbor/dom/interfaces/node.h>
#include <lexbor/ns/const.h>
#include <lexbor/tag/const.h>

namespace mh::dom {

struct FormControlData;

using Node = lxb_dom_node_t;
using Element = lxb_dom_element_t;

enum ElementState : u32 {
    kStateHover = 1u << 0,
    kStateActive = 1u << 1,
    kStateFocus = 1u << 2,
    kStateFocusVisible = 1u << 3,
    kStateFocusWithin = 1u << 4,
    kStateVisited = 1u << 5,
    kStateTarget = 1u << 6,
    kStateChecked = 1u << 7,
    kStateDisabled = 1u << 8,
    kStateIndeterminate = 1u << 9,
    kStateInvalid = 1u << 10,
    kStateAutofill = 1u << 11,
    kStateFullscreen = 1u << 12,
    kStatePlaying = 1u << 13,
    kStateModal = 1u << 14,
    kStatePopoverOpen = 1u << 15,
    kStateCheckedOverride = 1u << 16,
    kStateOptionDirty = 1u << 17,
    kStateFullscreenAncestor = 1u << 18,
    kStateFullscreenFrame = 1u << 19,
};

enum ShadowFlags : u8 {
    kShadowClosed = 1,
    kShadowDelegatesFocus = 2,
    kShadowClonable = 4,
    kShadowSerializable = 8,
    kShadowDeclarative = 16,
    kShadowManual = 32,
    kShadowCaptions = 64,
};

enum StyleChange : u8 {
    kStyleChangeSelf = 1,
    kStyleChangeSubtree = 2,
    kStyleChangeAnimation = 4,
};

enum CustomElementFlags : u8 {
    kCustomDefined = 1,
    kCustomPending = 2,
    kCustomFormAssociated = 4,
    kCustomStates = 8,
};

struct ElementData {
    Atom tag;
    Atom id;
    const Atom* classes;
    u32 classCount;
    Atom inlineClass;
    u32 state;
    const void* style;
    void* box;
    void* inlineStyle;
    FormControlData* control;
    Node* shadowRoot;
    float scrollX;
    float scrollY;
    bool inertScript;
    bool releasing;
    u8 shadowFlags;
    u8 styleChange;
    u8 formState;
    bool formStateDeferred;
    bool animationTarget : 1;
    bool generatedStyle : 1;
    u8 customFlags;
    u32 styleGeneration;
    u32 layoutEpoch;
};

MH_ALWAYS_INLINE Node* asNode(Element* element)
{
    return &element->node;
}

MH_ALWAYS_INLINE bool isElement(const Node* node)
{
    return node && node->type == LXB_DOM_NODE_TYPE_ELEMENT;
}

MH_ALWAYS_INLINE Element* asElement(Node* node)
{
    return reinterpret_cast<Element*>(node);
}

MH_ALWAYS_INLINE ElementData* data(Element* element)
{
    return static_cast<ElementData*>(element->node.user);
}

MH_ALWAYS_INLINE u32 classMark(Atom name) { return 1u << (name.id() * 2654435769u >> 27); }

MH_ALWAYS_INLINE const ElementData* data(const Element* element)
{
    return static_cast<const ElementData*>(element->node.user);
}

MH_ALWAYS_INLINE u32 tagId(const Element* element)
{
    return static_cast<u32>(element->node.local_name);
}

MH_ALWAYS_INLINE bool isHtml(const Element* element)
{
    return element->node.ns == LXB_NS_HTML;
}

inline Node* treeRoot(Node* node)
{
    while (node && node->parent)
        node = node->parent;
    return node;
}

inline Element* shadowHost(Node* node)
{
    return node && node->type == LXB_DOM_NODE_TYPE_DOCUMENT_FRAGMENT ? static_cast<Element*>(node->user) : nullptr;
}

inline Node* nextOutsideSubtree(Node* root, Node* node)
{
    while (node != root && !node->next)
        node = node->parent;
    return node == root ? nullptr : node->next;
}

inline Node* nextInTree(Node* root, Node* node)
{
    return node->first_child ? node->first_child : nextOutsideSubtree(root, node);
}

Element* parentElement(Element* element);
Node* shadowRoot(Element* element);
Node* shadowIncludingParent(Node* node);
Node* shadowIncludingRoot(Node* node);
void noteLayoutChange(Node* node, u32 epoch);
void noteLayoutInsertion(Node* node, u32 epoch);
Element* assignedSlot(Node* node);
Node* firstAssignedNode(Element* slot);
Node* firstRenderedChild(Node* parent);
Node* nextRenderedChild(Node* parent, Node* child);
Element* firstElementChild(Node* node);
Element* lastElementChild(Node* node);
Element* nextElementSibling(Element* element);
Element* previousElementSibling(Element* element);
bool exposesPart(Element* element, StringView name, const Element* host);
Element* detailsSummary(Element* details);
bool isDetailsSummary(Element* element);
bool hasImplicitSummary(Element* element);
lxb_dom_attr_t* attributeNamed(Element* element, StringView name);
bool hasAttribute(Element* element, StringView name);
StringView attribute(Element* element, StringView name);
StringView localName(Element* element);

}
