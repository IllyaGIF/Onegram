#include "dom/form_control.h"

#include <stdio.h>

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

void appendChildText(Node* root, Vector<char>& output)
{
    for (Node* child = root->first_child; child; child = child->next) {
        if (child->type != LXB_DOM_NODE_TYPE_TEXT && child->type != LXB_DOM_NODE_TYPE_CDATA_SECTION)
            continue;
        const auto* text = reinterpret_cast<const lxb_dom_character_data_t*>(child);
        output.append(reinterpret_cast<const char*>(text->data.data), text->data.length);
    }
}

template <Pool P> void normalizeNewlines(StringView value, Vector<char, P>& output)
{
    for (usize index = 0; index < value.length(); ++index) {
        const char c = value[index];
        output.push(c == '\r' ? '\n' : c);
        if (c == '\r' && index + 1 < value.length() && value[index + 1] == '\n')
            ++index;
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

}

static bool displaysSingleRow(Element* select)
{
    const StringView size = attribute(select, "size").trimmedAsciiWhitespace();
    return size.isEmpty() || size == "0" || size == "1";
}

Element* nextOption(Element* select, Element* previous)
{
    Node* root = asNode(select);
    const auto advance = [&](Node* node) {
        while (node != root && !node->next)
            node = node->parent;
        return node == root ? nullptr : node->next;
    };
    for (Node* node = previous ? advance(asNode(previous)) : root->first_child; node;) {
        const u32 tag = isElement(node) && isHtml(asElement(node)) ? tagId(asElement(node)) : 0;
        if (tag == LXB_TAG_OPTION)
            return asElement(node);
        const bool skipped = tag == LXB_TAG_SELECT || tag == LXB_TAG_DATALIST || tag == LXB_TAG_HR;
        node = node->first_child && !skipped ? node->first_child : advance(node);
    }
    return nullptr;
}

Element* selectedOption(Element* select)
{
    const bool multiple = hasAttribute(select, "multiple");
    Element* selected = nullptr;
    Element* fallback = nullptr;
    bool dirty = false;
    for (Element* option = nextOption(select, nullptr); option; option = nextOption(select, option)) {
        const ElementData* state = dom::data(option);
        dirty = dirty || (state && (state->state & kStateCheckedOverride));
        if (!fallback && !formControlDisabled(option))
            fallback = option;
        if (checkedState(option)) {
            selected = option;
            if (multiple)
                return selected;
        }
    }
    return selected ? selected : !multiple && !dirty && displaysSingleRow(select) ? fallback : nullptr;
}

Element* optionListOwner(Node* parent)
{
    for (Node* node = parent; node; node = node->parent) {
        if (!isElement(node) || !isHtml(asElement(node)))
            continue;
        const u32 tag = tagId(asElement(node));
        if (tag == LXB_TAG_SELECT)
            return asElement(node);
        if (tag == LXB_TAG_OPTION || tag == LXB_TAG_DATALIST || tag == LXB_TAG_HR)
            return nullptr;
    }
    return nullptr;
}

void optionsInserted(Document& document, Element* select, Node* inserted)
{
    if (hasAttribute(select, "multiple"))
        return;
    Element* chosen = nullptr;
    if (tagId(asElement(inserted)) == LXB_TAG_OPTION) {
        chosen = checkedState(asElement(inserted)) ? asElement(inserted) : nullptr;
    } else {
        for (Element* option = nextOption(asElement(inserted), nullptr); option; option = nextOption(asElement(inserted), option)) {
            if (checkedState(option))
                chosen = option;
        }
    }
    if (!chosen) {
        optionsRemoved(document, select);
        return;
    }
    for (Element* option = nextOption(select, nullptr); option; option = nextOption(select, option)) {
        if (option != chosen && checkedState(option))
            setFormControlChecked(document, option, false);
    }
}

void optionsRemoved(Document& document, Element* select)
{
    if (hasAttribute(select, "multiple") || !displaysSingleRow(select))
        return;
    Element* first = nullptr;
    for (Element* option = nextOption(select, nullptr); option; option = nextOption(select, option)) {
        if (checkedState(option))
            return;
        if (!first && !formControlDisabled(option))
            first = option;
    }
    if (first)
        setFormControlChecked(document, first, true);
}

void selectOptionByScript(Document& document, Element* option, bool selected)
{
    setFormControlChecked(document, option, selected);
    document.ensureData(option)->state |= kStateOptionDirty;
}

void selectedAttributeChanged(Document& document, Element* option)
{
    ElementData* data = dom::data(option);
    if (data && (data->state & kStateOptionDirty))
        return;
    const bool selected = hasAttribute(option, "selected");
    Element* select = optionListOwner(asNode(option)->parent);
    if (data)
        data->state &= ~(kStateChecked | kStateCheckedOverride);
    if (!select)
        return;
    if (selected)
        optionsInserted(document, select, asNode(option));
    else
        optionsRemoved(document, select);
}

bool isFormControl(Element* element)
{
    if (!isHtml(element))
        return false;
    u32 tag = tagId(element);
    return tag == LXB_TAG_INPUT || tag == LXB_TAG_TEXTAREA || tag == LXB_TAG_SELECT || tag == LXB_TAG_BUTTON;
}

bool isFormAssociatedCustomElement(const Element* element)
{
    const ElementData* data = dom::data(element);
    return data && (data->customFlags & kCustomFormAssociated);
}

bool isListedControl(Element* element)
{
    if (!isHtml(element))
        return false;
    if (isFormAssociatedCustomElement(element))
        return true;
    switch (tagId(element)) {
    case LXB_TAG_BUTTON:
    case LXB_TAG_FIELDSET:
    case LXB_TAG_INPUT:
    case LXB_TAG_OBJECT:
    case LXB_TAG_OUTPUT:
    case LXB_TAG_SELECT:
    case LXB_TAG_TEXTAREA:
        return true;
    default:
        return false;
    }
}

Element* formOwner(const Document& document, Element* element)
{
    const auto isForm = [](Node* node) { return isElement(node) && isHtml(asElement(node)) && tagId(asElement(node)) == LXB_TAG_FORM; };
    if (hasAttribute(element, "form") && isListedControl(element)) {
        Node* root = treeRoot(asNode(element));
        if (root->type == LXB_DOM_NODE_TYPE_DOCUMENT || shadowHost(root)) {
            const StringView id = attribute(element, "form");
            for (Node* node = root; node && !id.isEmpty(); node = nextInTree(root, node)) {
                if (isElement(node) && attribute(asElement(node), "id") == id)
                    return isForm(node) ? asElement(node) : nullptr;
            }
            return nullptr;
        }
    }
    for (Node* node = element->node.parent; node; node = node->parent) {
        if (isForm(node))
            return asElement(node);
    }
    return document.linkedForm(element);
}

bool canBeDisabled(Element* element)
{
    if (!isHtml(element))
        return false;
    if (isFormAssociatedCustomElement(element))
        return true;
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
        for (Element* parent = parentElement(element); parent; parent = parentElement(parent)) {
            const u32 container = isHtml(parent) ? tagId(parent) : 0;
            if (container == LXB_TAG_SELECT || container == LXB_TAG_OPTION || container == LXB_TAG_DATALIST || container == LXB_TAG_HR)
                return false;
            if (container == LXB_TAG_OPTGROUP) {
                Element* outer = parentElement(parent);
                return hasAttribute(parent, "disabled") && !(outer && isHtml(outer) && tagId(outer) == LXB_TAG_OPTGROUP);
            }
        }
        return false;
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

void fieldLines(Element* element, Vector<char>& output)
{
    formControlValue(element, output);
    if (!output.isEmpty() && output.last() == '\n')
        output.push('\n');
}

bool isFileInput(Element* element)
{
    return isHtml(element) && tagId(element) == LXB_TAG_INPUT && attribute(element, "type").equalsIgnoringAsciiCase("file");
}

static InterfaceLanguage interfaceLanguage;

static StringView chooseText(StringView english, StringView russian, StringView ukrainian)
{
    return interfaceLanguage == InterfaceLanguage::Russian ? russian : interfaceLanguage == InterfaceLanguage::Ukrainian ? ukrainian : english;
}

void setInterfaceLanguage(InterfaceLanguage language)
{
    interfaceLanguage = language;
}

StringView buttonLabel(Element* element)
{
    const StringView type = attribute(element, "type");
    if (type.equalsIgnoringAsciiCase("submit"))
        return chooseText("Submit", "Отправить", "Надіслати");
    if (type.equalsIgnoringAsciiCase("reset"))
        return chooseText("Reset", "Сбросить", "Скинути");
    return {};
}

StringView fileButtonLabel(Element* element)
{
    return hasAttribute(element, "multiple") ? chooseText("Choose Files", "Выбрать файлы", "Вибрати файли")
        : chooseText("Choose File", "Выбрать файл", "Вибрати файл");
}

void fileLabel(const Element* element, Vector<char>& output)
{
    const auto append = [&](StringView text) { output.append(text.data(), text.length()); };
    const ElementData* data = dom::data(element);
    const FormControlData* control = data ? data->control : nullptr;
    if (!control || !control->fileCount) {
        append(chooseText("No file chosen", "Файл не выбран", "Файл не вибрано"));
    } else if (control->fileCount == 1) {
        append(StringView(control->fileName.data(), control->fileName.size()));
    } else {
        char number[12];
        const int length = snprintf(number, sizeof(number), "%u", control->fileCount);
        append(chooseText("", "Файлов: ", "Файлів: "));
        append(StringView(number, static_cast<usize>(length)));
        append(chooseText(" files", "", ""));
    }
}

void setChosenFiles(Document& document, Element* element, u32 count, StringView name)
{
    FormControlData& control = ensureControl(document, element);
    control.fileCount = count;
    control.fileName.clear();
    control.fileName.append(name.data(), name.length());
}

StringView inputValue(Element* element)
{
    const ElementData* data = dom::data(element);
    if (data && data->control && data->control->dirtyValue)
        return StringView(data->control->value.data(), data->control->value.size());
    if (hasAttribute(element, "value"))
        return attribute(element, "value");
    const StringView type = attribute(element, "type");
    return type.equalsIgnoringAsciiCase("checkbox") || type.equalsIgnoringAsciiCase("radio") ? StringView("on") : StringView("", 0);
}

void formControlValue(Element* element, Vector<char>& output)
{
    output.clear();
    const ElementData* data = dom::data(element);
    if (data && data->control && data->control->dirtyValue) {
        output.append(data->control->value.data(), data->control->value.size());
        return;
    }
    if (tagId(element) == LXB_TAG_TEXTAREA) {
        Vector<char> text;
        appendChildText(asNode(element), text);
        normalizeNewlines(StringView(text.data(), text.size()), output);
        return;
    }
    if (tagId(element) == LXB_TAG_OPTION) {
        appendText(asNode(element), output);
        return;
    }
    if (tagId(element) == LXB_TAG_SELECT) {
        if (Element* option = selectedOption(element))
            formControlValue(option, output);
        return;
    }
    StringView value = attribute(element, "value");
    if (isFileInput(element))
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
    if (tagId(element) == LXB_TAG_TEXTAREA) {
        normalizeNewlines(value, sanitized);
    } else {
        for (usize index = 0; index < value.length(); ++index) {
            if (value[index] != '\r' && value[index] != '\n')
                sanitized.push(value[index]);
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
        data->state &= ~(kStateChecked | kStateCheckedOverride | kStateOptionDirty);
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
