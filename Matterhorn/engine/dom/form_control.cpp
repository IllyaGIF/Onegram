#include "dom/form_control.h"

#include <lexbor/dom/interfaces/character_data.h>

namespace mh::dom {

namespace {

void appendText(Node* root, Vector<char>& output)
{
    for (Node* child = root->first_child; child; child = child->next) {
        if (child->type == LXB_DOM_NODE_TYPE_TEXT) {
            const auto* text = reinterpret_cast<const lxb_dom_character_data_t*>(child);
            output.append(reinterpret_cast<const char*>(text->data.data), text->data.length);
        } else {
            appendText(child, output);
        }
    }
}

u32 valueLength(Element* element)
{
    Vector<char> value;
    formControlValue(element, value);
    struct Sink {
        u32 length { 0 };
        void appendAscii(const char*, usize count) { length += static_cast<u32>(count); }
        void appendCodePoint(u32 point) { length += point > 0xffff ? 2 : 1; }
    } sink;
    Utf8Decoder decoder;
    decoder.decode(reinterpret_cast<const u8*>(value.data()), value.size(), sink);
    decoder.finish(sink);
    return sink.length;
}

FormControlData& ensureControl(Document& document, Element* element)
{
    ElementData& data = *document.ensureData(element);
    if (!data.control)
        data.control = constructAt<FormControlData>(memory::allocate(Pool::Dom, sizeof(FormControlData)));
    return *data.control;
}

bool checkedState(Element* element)
{
    const ElementData* state = dom::data(element);
    if (state && (state->state & kStateCheckedOverride))
        return state->state & kStateChecked;
    return hasAttribute(element, tagId(element) == LXB_TAG_OPTION ? StringView("selected") : StringView("checked"));
}

Element* selectedOption(Element* select)
{
    Element* selected = nullptr;
    Element* fallback = nullptr;
    bool dirty = false;
    Node* root = asNode(select);
    for (Node* node = root->first_child; node;) {
        if (isElement(node) && tagId(asElement(node)) == LXB_TAG_OPTION) {
            Element* option = asElement(node);
            const ElementData* state = dom::data(option);
            dirty = dirty || (state && (state->state & kStateCheckedOverride));
            bool disabled = hasAttribute(option, "disabled");
            if (isElement(node->parent) && tagId(asElement(node->parent)) == LXB_TAG_OPTGROUP)
                disabled = disabled || hasAttribute(asElement(node->parent), "disabled");
            if (!fallback && !disabled)
                fallback = option;
            if (checkedState(option))
                selected = option;
        }
        if (node->first_child) {
            node = node->first_child;
            continue;
        }
        while (node && node != root && !node->next)
            node = node->parent;
        node = node && node != root ? node->next : nullptr;
    }
    StringView size = attribute(select, "size").trimmedAsciiWhitespace();
    bool singleRow = size.isEmpty() || size == "0" || size == "1";
    return selected ? selected : !dirty && singleRow ? fallback : nullptr;
}

}

bool isFormControl(Element* element)
{
    if (!isHtml(element))
        return false;
    u32 tag = tagId(element);
    return tag == LXB_TAG_INPUT || tag == LXB_TAG_TEXTAREA || tag == LXB_TAG_SELECT || tag == LXB_TAG_BUTTON;
}

bool canBeDisabled(Element* element)
{
    if (!isHtml(element))
        return false;
    switch (tagId(element)) {
    case LXB_TAG_INPUT:
    case LXB_TAG_TEXTAREA:
    case LXB_TAG_SELECT:
    case LXB_TAG_BUTTON:
    case LXB_TAG_FIELDSET:
    case LXB_TAG_OPTION:
    case LXB_TAG_OPTGROUP:
        return true;
    default:
        return false;
    }
}

bool formControlDisabled(Element* element)
{
    if (!canBeDisabled(element))
        return false;
    const ElementData* state = data(element);
    if ((state && (state->state & kStateDisabled)) || hasAttribute(element, "disabled"))
        return true;
    u32 tag = tagId(element);
    if (tag == LXB_TAG_OPTION) {
        Element* parent = parentElement(element);
        return parent && isHtml(parent) && tagId(parent) == LXB_TAG_OPTGROUP && hasAttribute(parent, "disabled");
    }
    if (tag == LXB_TAG_OPTGROUP)
        return false;
    Element* child = element;
    for (Element* parent = parentElement(element); parent; child = parent, parent = parentElement(parent)) {
        if (!isHtml(parent) || tagId(parent) != LXB_TAG_FIELDSET || !hasAttribute(parent, "disabled"))
            continue;
        Element* legend = firstElementChild(asNode(parent));
        while (legend && (!isHtml(legend) || tagId(legend) != LXB_TAG_LEGEND))
            legend = nextElementSibling(legend);
        if (child != legend)
            return true;
    }
    return false;
}

bool isTextControl(Element* element)
{
    if (!isHtml(element))
        return false;
    if (tagId(element) == LXB_TAG_TEXTAREA)
        return true;
    if (tagId(element) != LXB_TAG_INPUT)
        return false;
    StringView type = attribute(element, "type");
    static constexpr StringView excluded[] = { "hidden", "date", "month", "week", "time", "datetime-local", "range", "color", "checkbox", "radio", "file", "submit", "image", "reset", "button" };
    for (StringView name : excluded) {
        if (type.equalsIgnoringAsciiCase(name))
            return false;
    }
    return true;
}

void formControlValue(Element* element, Vector<char>& output)
{
    output.clear();
    const ElementData* data = dom::data(element);
    if (data && data->control && data->control->dirtyValue) {
        output.append(data->control->value.data(), data->control->value.size());
        return;
    }
    if (tagId(element) == LXB_TAG_TEXTAREA || tagId(element) == LXB_TAG_OPTION) {
        appendText(asNode(element), output);
        return;
    }
    if (tagId(element) == LXB_TAG_SELECT) {
        Element* fallback = nullptr;
        Node* node = asNode(element)->first_child;
        while (node) {
            if (isElement(node) && tagId(asElement(node)) == LXB_TAG_OPTION) {
                Element* option = asElement(node);
                if (formControlChecked(option)) {
                    fallback = option;
                    break;
                }
            }
            if (node->first_child) {
                node = node->first_child;
                continue;
            }
            while (node && node != asNode(element) && !node->next)
                node = node->parent;
            node = node && node != asNode(element) ? node->next : nullptr;
        }
        if (fallback)
            formControlValue(fallback, output);
        return;
    }
    StringView value = attribute(element, "value");
    if (tagId(element) == LXB_TAG_INPUT && attribute(element, "type").equalsIgnoringAsciiCase("file"))
        return;
    if (!hasAttribute(element, "value")) {
        StringView type = attribute(element, "type");
        if (type.equalsIgnoringAsciiCase("checkbox") || type.equalsIgnoringAsciiCase("radio"))
            value = "on";
    }
    output.append(value.data(), value.length());
}

void setFormControlValue(Document& document, Element* element, StringView value, bool userValue)
{
    FormControlData& control = ensureControl(document, element);
    Vector<char> previous;
    formControlValue(element, previous);
    Vector<char, Pool::Dom> sanitized;
    bool multiline = tagId(element) == LXB_TAG_TEXTAREA;
    for (usize index = 0; index < value.length(); ++index) {
        char c = value[index];
        if (c == '\r') {
            if (multiline) {
                sanitized.push('\n');
                if (index + 1 < value.length() && value[index + 1] == '\n')
                    ++index;
            }
        } else if (c != '\n' || multiline) {
            sanitized.push(c);
        }
    }
    bool changed = StringView(previous.data(), previous.size()) != StringView(sanitized.data(), sanitized.size());
    control.value = move(sanitized);
    control.dirtyValue = true;
    control.userValue = userValue;
    if (changed) {
        control.selectionStart = control.selectionEnd = valueLength(element);
        control.selectionDirection = SelectionDirection::None;
        control.hasSelection = true;
    }
}

bool formControlChecked(Element* element)
{
    if (tagId(element) == LXB_TAG_OPTION) {
        for (Node* parent = asNode(element)->parent; parent; parent = parent->parent) {
            if (!isElement(parent) || tagId(asElement(parent)) != LXB_TAG_SELECT)
                continue;
            Element* select = asElement(parent);
            return hasAttribute(select, "multiple") ? checkedState(element) : selectedOption(select) == element;
        }
    }
    return checkedState(element);
}

void setFormControlChecked(Document& document, Element* element, bool checked)
{
    ElementData& data = *document.ensureData(element);
    data.state |= kStateCheckedOverride;
    if (checked)
        data.state |= kStateChecked;
    else
        data.state &= ~kStateChecked;
}

void resetFormControlValue(Element* element)
{
    ElementData* data = dom::data(element);
    if (!data)
        return;
    if (data->control) {
        data->control->value = Vector<char, Pool::Dom>();
        data->control->dirtyValue = false;
        data->control->userValue = false;
        data->control->hasSelection = false;
    }
}

void resetFormControl(Element* element)
{
    if (auto* data = dom::data(element))
        data->state &= ~(kStateChecked | kStateCheckedOverride);
    resetFormControlValue(element);
}

void releaseFormControl(ElementData& data)
{
    if (!data.control)
        return;
    destroyAt(data.control);
    memory::deallocate(Pool::Dom, data.control, sizeof(FormControlData));
    data.control = nullptr;
}

SelectionDirection formControlSelection(Element* element, u32& start, u32& end)
{
    const ElementData* data = dom::data(element);
    if (!data || !data->control || !data->control->hasSelection) {
        start = end = 0;
        return SelectionDirection::None;
    }
    const FormControlData& control = *data->control;
    start = control.selectionStart;
    end = control.selectionEnd;
    if (!control.dirtyValue) {
        u32 length = valueLength(element);
        end = end < length ? end : length;
        start = start < end ? start : end;
    }
    return control.selectionDirection;
}

void setFormControlSelection(Document& document, Element* element, u32 start, u32 end, SelectionDirection direction)
{
    FormControlData& control = ensureControl(document, element);
    u32 length = valueLength(element);
    control.selectionEnd = end < length ? end : length;
    control.selectionStart = start < control.selectionEnd ? start : control.selectionEnd;
    control.selectionDirection = direction;
    control.hasSelection = true;
}

}
