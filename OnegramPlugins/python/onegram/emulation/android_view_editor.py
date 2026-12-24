from onegram.jvm import JavaObject, java_class


@java_class('android.view.inputmethod.EditorInfo')
class EditorInfo(JavaObject):
    IME_NULL = 0
    IME_MASK_ACTION = 0xff
    IME_ACTION_UNSPECIFIED = 0
    IME_ACTION_NONE = 1
    IME_ACTION_GO = 2
    IME_ACTION_SEARCH = 3
    IME_ACTION_SEND = 4
    IME_ACTION_NEXT = 5
    IME_ACTION_DONE = 6
    IME_ACTION_PREVIOUS = 7
    IME_FLAG_NO_FULLSCREEN = 0x02000000
    IME_FLAG_NO_EXTRACT_UI = 0x10000000
    IME_FLAG_NO_PERSONALIZED_LEARNING = 0x01000000
    IME_FLAG_NO_ENTER_ACTION = 0x40000000

    def __init__(self):
        self.imeOptions = self.IME_NULL
        self.inputType = 0
        self.actionId = 0
        self.actionLabel = None
        self.initialSelStart = -1
        self.initialSelEnd = -1
        self.hintText = None
        self.label = None
        self.packageName = None
        self.fieldId = 0
        self.fieldName = None
        self.extras = None

    def setInitialSurroundingText(self, source):
        self._initial_text = str(source or '')

    def getInitialTextBeforeCursor(self, length, flags):
        text = getattr(self, '_initial_text', '')
        return text[max(0, self.initialSelStart - int(length)):max(0, self.initialSelStart)]

    def getInitialTextAfterCursor(self, length, flags):
        text = getattr(self, '_initial_text', '')
        return text[max(0, self.initialSelEnd):max(0, self.initialSelEnd) + int(length)]
