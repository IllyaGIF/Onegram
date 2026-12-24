#pragma once

#include "dom/document.h"

namespace mh::dom {

enum class SelectionDirection : u8 { None, Forward, Backward };
enum FormState : u32 { FormValid = 1, FormInvalid = 2, FormInRange = 4, FormOutOfRange = 8 };

struct FormControlData {
    Vector<char, Pool::Dom> value;
    u32 selectionStart { 0 };
    u32 selectionEnd { 0 };
    SelectionDirection selectionDirection { SelectionDirection::None };
    bool dirtyValue { false };
    bool userValue { false };
    bool hasSelection { false };
};

bool isTextControl(Element* element);
bool isFormControl(Element* element);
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
void setFormControlSelection(Document& document, Element* element, u32 start, u32 end, SelectionDirection direction = SelectionDirection::None);

}
