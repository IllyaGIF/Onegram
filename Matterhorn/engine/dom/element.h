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
};

enum ShadowFlags : u8 {
    kShadowClosed = 1,
    kShadowDelegatesFocus = 2,
    kShadowClonable = 4,
    kShadowSerializable = 8,
    kShadowDeclarative = 16,
    kShadowManual = 32,
};

enum StyleChange : u8 {
    kStyleChangeSelf = 1,
    kStyleChangeSubtree = 2,
    kStyleChangeAnimation = 4,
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
    u8 shadowFlags;
    u8 styleChange;
    u8 formState;
    bool formStateDeferred;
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

Element* parentElement(Element* element);
Node* treeRoot(Node* node);
Element* shadowHost(Node* node);
Node* shadowRoot(Element* element);
Node* shadowIncludingParent(Node* node);
Node* shadowIncludingRoot(Node* node);
void noteLayoutChange(Node* node, u32 epoch);
void noteLayoutInsertion(Node* node, u32 epoch);
Node* nextInTree(Node* root, Node* node);
Element* assignedSlot(Node* node);
Node* firstAssignedNode(Element* slot);
Node* firstRenderedChild(Node* parent);
Node* nextRenderedChild(Node* parent, Node* child);
Element* firstElementChild(Node* node);
Element* lastElementChild(Node* node);
Element* nextElementSibling(Element* element);
Element* previousElementSibling(Element* element);
lxb_dom_attr_t* attributeNamed(Element* element, StringView name);
bool hasAttribute(Element* element, StringView name);
StringView attribute(Element* element, StringView name);
StringView localName(Element* element);

}
