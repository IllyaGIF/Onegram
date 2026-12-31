#pragma once

#include "dom/document.h"
#include "dom/interface_language.h"

namespace mh::dom {

enum class SelectionDirection : u8 { None, Forward, Backward };
enum FormState : u32 { FormValid = 1, FormInvalid = 2, FormInRange = 4, FormOutOfRange = 8 };

struct FormControlData {
    Vector<char, Pool::Dom> value;
    Vector<char, Pool::Dom> fileName;
    u32 fileCount { 0 };
    u32 selectionStart { 0 };
    u32 selectionEnd { 0 };
    SelectionDirection selectionDirection { SelectionDirection::None };
    bool dirtyValue { false };
    bool userValue { false };
    bool hasSelection { false };
};

bool isTextControl(Element* element);
bool isFormControl(Element* element);
void fieldLines(Element* element, Vector<char>& output);
bool isFileInput(Element* element);
void setInterfaceLanguage(InterfaceLanguage language);
StringView buttonLabel(Element* element);
StringView fileButtonLabel(Element* element);
void fileLabel(const Element* element, Vector<char>& output);
void setChosenFiles(Document& document, Element* element, u32 count, StringView name);
bool isListedControl(Element* element);
bool isFormAssociatedCustomElement(const Element* element);
Element* nextOption(Element* select, Element* previous);
Element* selectedOption(Element* select);
Element* optionListOwner(Node* parent);
void optionsInserted(Document& document, Element* select, Node* inserted);
void optionsRemoved(Document& document, Element* select);
void selectOptionByScript(Document& document, Element* option, bool selected);
void selectedAttributeChanged(Document& document, Element* option);
Element* formOwner(const Document& document, Element* element);
bool canBeDisabled(Element* element);
bool formControlDisabled(Element* element);
void formControlValue(Element* element, Vector<char>& output);
void setFormControlValue(Document& document, Element* element, StringView value, bool userValue = false);
void resetFormControlValue(Element* element);
bool formControlChecked(Element* element);
void setFormControlChecked(Document& document, Element* element, bool checked);
void resetFormControl(Element* element);
void releaseFormControl(ElementData& data);
SelectionDirection formControlSelection(Element* element, u32& start, u32& end);
StringView inputValue(Element* element);
void setFormControlSelection(Document& document, Element* element, u32 start, u32 end, SelectionDirection direction = SelectionDirection::None);

}
