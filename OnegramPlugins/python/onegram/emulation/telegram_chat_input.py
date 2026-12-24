import weakref

from onegram import jvm, ui_bridge
from onegram.emulation import android_text
from onegram.emulation.android_widget import EditText
from onegram.jvm import java_class, signature

EditTextBoldCursor = jvm.python_class('org.telegram.ui.Components.EditTextBoldCursor')


@java_class('org.telegram.ui.Components.EditTextCaption')
class EditTextCaption(EditTextBoldCursor):
    def __init__(self, context, resources_provider=None):
        EditTextBoldCursor.__init__(self, context)
        self.resourcesProvider = resources_provider

    @signature('int', returns='void')
    def setMaxLines(self, lines):
        EditText.setMaxLines(self, lines)


class ChatInputField(EditTextCaption):
    def __init__(self, enter_view):
        EditTextCaption.__init__(self, enter_view.getContext(), enter_view.resourcesProvider)
        self._enter_view = weakref.ref(enter_view)

    def _native_text(self):
        view = self._enter_view()
        text = view.getFieldText() if view is not None else None
        return '' if text is None else str(text)

    def getText(self):
        return android_text.Editable.Factory.getInstance().newEditable(self._native_text())

    def length(self):
        return len(self._native_text())

    def setText(self, text, *arguments):
        view = self._enter_view()
        if view is not None:
            view.setFieldText(text)

    def setMaxLines(self, lines):
        EditText.setMaxLines(self, lines)
        view = self._enter_view()
        controller = view._controller() if view is not None else None
        if controller is not None:
            port = ui_bridge.port()
            port.post_to_main(lambda: port.set_input_line_limit(controller, lines))

    def requestFocus(self, *arguments):
        view = self._enter_view()
        if view is None:
            return False
        view.openKeyboard()
        return True


ui_bridge.register_interest_members(EditTextCaption, ('setMaxLines',), ui_bridge.INTEREST_INPUT_LINES)
