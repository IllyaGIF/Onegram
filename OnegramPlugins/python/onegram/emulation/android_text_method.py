import ctypes
import functools
import threading
from collections import OrderedDict

from onegram import jcollections, jvm
from onegram.emulation import native_icu
from onegram.emulation.android_text import (Editable, Emoji, GetChars, InputFilter, InputType, NoCopySpan, NoCopySpanConcrete, PositionIterator,
                                            SegmentFinder, Selection, SpannableStringBuilder, Spannable, SpannedString, Spanned, SpanWatcher,
                                            TextUtils, TextWatcher, UCHAR_WORD_BREAK, _TextUnits, char_at, compose, icu_combining_class,
                                            icu_int_property, is_bidi_control, is_variation_selector, length, to_string, units)
from onegram.emulation.android_text_style import ClickableSpan, ReplacementSpan, UpdateLayout
from onegram.emulation.java_lang_core import Character, Enum, define_enum, utf16
from onegram.jvm import JavaObject, java_class, java_interface

_INT_MAX = 2147483647
_INT_MIN = -2147483648
_BREAK_DONE = -1
_WB_MIDLETTER = 4
_WB_MIDNUMLET = 11
_WB_SINGLE_QUOTE = 15
_UNUM_DECIMAL = 1
_UNUM_ZERO_DIGIT_SYMBOL = 4
_UNUM_ONE_DIGIT_SYMBOL = 18


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _android(name):
    return jvm.require_class(name)._python_class


def _key_event():
    return _android('android.view.KeyEvent')


def _key_character_map():
    return _android('android.view.KeyCharacterMap')


def _motion_event():
    return _android('android.view.MotionEvent')


def _view():
    return _android('android.view.View')


def _span_class(python_class):
    return python_class.__javaclass__


def _char(value):
    if isinstance(value, str):
        return value
    return chr(int(value) & 0xffff)


def _char_code(value):
    if isinstance(value, str):
        return ord(value)
    return int(value) & 0xffff


def _accepted_string(accepted):
    return ''.join(_char(item) for item in accepted)


def _char_array(characters):
    return jvm.array_type('char')(list(characters))


def _icu_symbol(locale, symbol):
    from onegram.emulation import java_locale
    status = native_icu.status()
    open_format = native_icu.function('unum_open', ctypes.c_void_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_void_p,
                                      ctypes.POINTER(ctypes.c_int32))
    handle = open_format(_UNUM_DECIMAL, None, 0, java_locale.icu_identifier(locale).encode('ascii', 'replace'), None, ctypes.byref(status))
    native_icu.check(status)
    get_symbol = native_icu.function('unum_getSymbol', ctypes.c_int32, ctypes.c_void_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_int32,
                                     ctypes.POINTER(ctypes.c_int32))
    try:
        result = []
        for index in symbol:
            buffer = ctypes.create_string_buffer(64)
            status = native_icu.status()
            size = get_symbol(handle, index, buffer, 32, ctypes.byref(status))
            native_icu.check(status)
            result.append(buffer.raw[:size * 2].decode('utf-16-le', 'surrogatepass'))
        return result
    finally:
        native_icu.function('unum_close', None, ctypes.c_void_p)(handle)


def _digit_strings(locale):
    return _icu_symbol(locale, [_UNUM_ZERO_DIGIT_SYMBOL] + list(range(_UNUM_ONE_DIGIT_SYMBOL, _UNUM_ONE_DIGIT_SYMBOL + 9)))


@java_interface('android.text.method.KeyListener')
class KeyListener(JavaObject):
    def getInputType(self):
        raise _exc('java.lang.AbstractMethodError', 'getInputType')

    def onKeyDown(self, view, text, key_code, event):
        raise _exc('java.lang.AbstractMethodError', 'onKeyDown')

    def onKeyUp(self, view, text, key_code, event):
        raise _exc('java.lang.AbstractMethodError', 'onKeyUp')

    def onKeyOther(self, view, text, event):
        raise _exc('java.lang.AbstractMethodError', 'onKeyOther')

    def clearMetaKeyState(self, view, content, states):
        raise _exc('java.lang.AbstractMethodError', 'clearMetaKeyState')


@java_interface('android.text.method.MovementMethod')
class MovementMethod(JavaObject):
    def initialize(self, widget, text):
        raise _exc('java.lang.AbstractMethodError', 'initialize')

    def onKeyDown(self, widget, text, key_code, event):
        raise _exc('java.lang.AbstractMethodError', 'onKeyDown')

    def onKeyUp(self, widget, text, key_code, event):
        raise _exc('java.lang.AbstractMethodError', 'onKeyUp')

    def onKeyOther(self, view, text, event):
        raise _exc('java.lang.AbstractMethodError', 'onKeyOther')

    def onTakeFocus(self, widget, text, direction):
        raise _exc('java.lang.AbstractMethodError', 'onTakeFocus')

    def onTrackballEvent(self, widget, text, event):
        raise _exc('java.lang.AbstractMethodError', 'onTrackballEvent')

    def onTouchEvent(self, widget, text, event):
        raise _exc('java.lang.AbstractMethodError', 'onTouchEvent')

    def onGenericMotionEvent(self, widget, text, event):
        raise _exc('java.lang.AbstractMethodError', 'onGenericMotionEvent')

    def canSelectArbitrarily(self):
        raise _exc('java.lang.AbstractMethodError', 'canSelectArbitrarily')


@java_interface('android.text.method.TransformationMethod')
class TransformationMethod(JavaObject):
    def getTransformation(self, source, view):
        raise _exc('java.lang.AbstractMethodError', 'getTransformation')

    def onFocusChanged(self, view, source_text, focused, direction, previously_focused_rect):
        raise _exc('java.lang.AbstractMethodError', 'onFocusChanged')


@java_interface('android.text.method.TransformationMethod2')
class TransformationMethod2(TransformationMethod):
    def setLengthChangesAllowed(self, allow_length_changes):
        raise _exc('java.lang.AbstractMethodError', 'setLengthChangesAllowed')


@java_class('android.text.method.OffsetMapping$TextUpdate')
class TextUpdate(JavaObject):
    def __init__(self, where, before, after):
        self.where = where
        self.before = before
        self.after = after


@java_interface('android.text.method.OffsetMapping')
class OffsetMapping(JavaObject):
    MAP_STRATEGY_CHARACTER = 0
    MAP_STRATEGY_CURSOR = 1
    TextUpdate = TextUpdate

    def originalToTransformed(self, *arguments):
        raise _exc('java.lang.AbstractMethodError', 'originalToTransformed')

    def transformedToOriginal(self, offset, strategy):
        raise _exc('java.lang.AbstractMethodError', 'transformedToOriginal')


_META_SHIFT_ON = 0x1
_META_ALT_ON = 0x2
_META_SYM_ON = 0x4
_META_CAP_LOCKED = 0x100
_META_ALT_LOCKED = 0x200
_META_SYM_LOCKED = 0x400
_META_SELECTING = 0x800
_META_CAP_USED = 1 << 32
_META_ALT_USED = 1 << 33
_META_SYM_USED = 1 << 34
_META_CAP_PRESSED = 1 << 40
_META_ALT_PRESSED = 1 << 41
_META_SYM_PRESSED = 1 << 42
_META_CAP_RELEASED = 1 << 48
_META_ALT_RELEASED = 1 << 49
_META_SYM_RELEASED = 1 << 50
_META_SHIFT_MASK = _META_SHIFT_ON | _META_CAP_LOCKED | _META_CAP_USED | _META_CAP_PRESSED | _META_CAP_RELEASED
_META_ALT_MASK = _META_ALT_ON | _META_ALT_LOCKED | _META_ALT_USED | _META_ALT_PRESSED | _META_ALT_RELEASED
_META_SYM_MASK = _META_SYM_ON | _META_SYM_LOCKED | _META_SYM_USED | _META_SYM_PRESSED | _META_SYM_RELEASED
_PRESSED_RETURN_VALUE = 1
_LOCKED_RETURN_VALUE = 2
_PRESSED = Spanned.SPAN_MARK_MARK | (1 << Spanned.SPAN_USER_SHIFT)
_RELEASED = Spanned.SPAN_MARK_MARK | (2 << Spanned.SPAN_USER_SHIFT)
_USED = Spanned.SPAN_MARK_MARK | (3 << Spanned.SPAN_USER_SHIFT)
_LOCKED = jcollections._int32(Spanned.SPAN_MARK_MARK | (4 << Spanned.SPAN_USER_SHIFT))
_CAP = NoCopySpanConcrete()
_ALT = NoCopySpanConcrete()
_SYM = NoCopySpanConcrete()
_SELECTING = NoCopySpanConcrete()


def _long(value):
    value &= 0xffffffffffffffff
    return value - (1 << 64) if value & (1 << 63) else value


def _is_long_state(value):
    return isinstance(value, int) and not isinstance(value, bool)


def _get_active(text, meta, on, lock):
    if not isinstance(text, Spanned):
        return 0
    flag = text.getSpanFlags(meta)
    if flag == _LOCKED:
        return lock
    if flag != 0:
        return on
    return 0


def _modifier_behavior(event):
    return event.getKeyCharacterMap().getModifierBehavior()


def _is_shift_key(key_code):
    KeyEvent = _key_event()
    return key_code == KeyEvent.KEYCODE_SHIFT_LEFT or key_code == KeyEvent.KEYCODE_SHIFT_RIGHT


def _is_alt_key(key_code):
    KeyEvent = _key_event()
    return key_code == KeyEvent.KEYCODE_ALT_LEFT or key_code == KeyEvent.KEYCODE_ALT_RIGHT or key_code == KeyEvent.KEYCODE_NUM


def _is_sym_key(key_code):
    return key_code == _key_event().KEYCODE_SYM


def _press_state(state, what, mask, locked, pressed, released, used):
    if state & pressed:
        pass
    elif state & released:
        state = (state & ~mask) | what | locked
    elif state & used:
        pass
    elif state & locked:
        state &= ~mask
    else:
        state |= what | pressed
    return _long(state)


def _release_state(state, what, mask, pressed, released, used, event):
    if _modifier_behavior(event) == _key_character_map().MODIFIER_BEHAVIOR_CHORDED_OR_TOGGLED:
        if state & used:
            state &= ~mask
        elif state & pressed:
            state |= what | released
    else:
        state &= ~mask
    return _long(state)


@java_class('android.text.method.MetaKeyKeyListener')
class MetaKeyKeyListener(JavaObject):
    META_SHIFT_ON = _META_SHIFT_ON
    META_ALT_ON = _META_ALT_ON
    META_SYM_ON = _META_SYM_ON
    META_CAP_LOCKED = _META_CAP_LOCKED
    META_ALT_LOCKED = _META_ALT_LOCKED
    META_SYM_LOCKED = _META_SYM_LOCKED
    META_SELECTING = _META_SELECTING

    @staticmethod
    def resetMetaState(text):
        text.removeSpan(_CAP)
        text.removeSpan(_ALT)
        text.removeSpan(_SYM)
        text.removeSpan(_SELECTING)

    @staticmethod
    def getMetaState(*arguments):
        if len(arguments) == 1:
            if _is_long_state(arguments[0]):
                return MetaKeyKeyListener._long_meta_state(arguments[0])
            text = arguments[0]
            return (_get_active(text, _CAP, _META_SHIFT_ON, _META_CAP_LOCKED) | _get_active(text, _ALT, _META_ALT_ON, _META_ALT_LOCKED)
                    | _get_active(text, _SYM, _META_SYM_ON, _META_SYM_LOCKED) | _get_active(text, _SELECTING, _META_SELECTING, _META_SELECTING))
        if len(arguments) == 2:
            first, second = arguments
            if _is_long_state(first):
                return MetaKeyKeyListener._long_meta_state_of(first, second)
            if _is_long_state(second):
                return MetaKeyKeyListener._text_meta_state_of(first, second)
            meta_state = second.getMetaState()
            if _modifier_behavior(second) == _key_character_map().MODIFIER_BEHAVIOR_CHORDED_OR_TOGGLED:
                meta_state |= MetaKeyKeyListener.getMetaState(first)
            return meta_state
        text, meta, event = arguments
        meta_state = event.getMetaState()
        if _modifier_behavior(event) == _key_character_map().MODIFIER_BEHAVIOR_CHORDED_OR_TOGGLED:
            meta_state |= MetaKeyKeyListener.getMetaState(text)
        if meta == _META_SELECTING:
            return 1 if meta_state & _META_SELECTING else 0
        return MetaKeyKeyListener._long_meta_state_of(meta_state, meta)

    @staticmethod
    def _text_meta_state_of(text, meta):
        if meta == _META_SHIFT_ON:
            return _get_active(text, _CAP, _PRESSED_RETURN_VALUE, _LOCKED_RETURN_VALUE)
        if meta == _META_ALT_ON:
            return _get_active(text, _ALT, _PRESSED_RETURN_VALUE, _LOCKED_RETURN_VALUE)
        if meta == _META_SYM_ON:
            return _get_active(text, _SYM, _PRESSED_RETURN_VALUE, _LOCKED_RETURN_VALUE)
        if meta == _META_SELECTING:
            return _get_active(text, _SELECTING, _PRESSED_RETURN_VALUE, _LOCKED_RETURN_VALUE)
        return 0

    @staticmethod
    def _long_meta_state(state):
        result = 0
        if state & _META_CAP_LOCKED:
            result |= _META_CAP_LOCKED
        elif state & _META_SHIFT_ON:
            result |= _META_SHIFT_ON
        if state & _META_ALT_LOCKED:
            result |= _META_ALT_LOCKED
        elif state & _META_ALT_ON:
            result |= _META_ALT_ON
        if state & _META_SYM_LOCKED:
            result |= _META_SYM_LOCKED
        elif state & _META_SYM_ON:
            result |= _META_SYM_ON
        return result

    @staticmethod
    def _long_meta_state_of(state, meta):
        if meta == _META_SHIFT_ON:
            locked, on = _META_CAP_LOCKED, _META_SHIFT_ON
        elif meta == _META_ALT_ON:
            locked, on = _META_ALT_LOCKED, _META_ALT_ON
        elif meta == _META_SYM_ON:
            locked, on = _META_SYM_LOCKED, _META_SYM_ON
        else:
            return 0
        if state & locked:
            return _LOCKED_RETURN_VALUE
        if state & on:
            return _PRESSED_RETURN_VALUE
        return 0

    @staticmethod
    def adjustMetaAfterKeypress(content):
        if _is_long_state(content):
            state = content
            if state & _META_CAP_PRESSED:
                state = (state & ~_META_SHIFT_MASK) | _META_SHIFT_ON | _META_CAP_USED
            elif state & _META_CAP_RELEASED:
                state &= ~_META_SHIFT_MASK
            if state & _META_ALT_PRESSED:
                state = (state & ~_META_ALT_MASK) | _META_ALT_ON | _META_ALT_USED
            elif state & _META_ALT_RELEASED:
                state &= ~_META_ALT_MASK
            if state & _META_SYM_PRESSED:
                state = (state & ~_META_SYM_MASK) | _META_SYM_ON | _META_SYM_USED
            elif state & _META_SYM_RELEASED:
                state &= ~_META_SYM_MASK
            return _long(state)
        MetaKeyKeyListener._adjust(content, _CAP)
        MetaKeyKeyListener._adjust(content, _ALT)
        MetaKeyKeyListener._adjust(content, _SYM)
        return None

    @staticmethod
    def isMetaTracker(text, what):
        return what is _CAP or what is _ALT or what is _SYM or what is _SELECTING

    @staticmethod
    def isSelectingMetaTracker(text, what):
        return what is _SELECTING

    @staticmethod
    def _adjust(content, what):
        current = content.getSpanFlags(what)
        if current == _PRESSED:
            content.setSpan(what, 0, 0, _USED)
        elif current == _RELEASED:
            content.removeSpan(what)

    @staticmethod
    def resetLockedMeta(content):
        if _is_long_state(content):
            state = content
            if state & _META_CAP_LOCKED:
                state &= ~_META_SHIFT_MASK
            if state & _META_ALT_LOCKED:
                state &= ~_META_ALT_MASK
            if state & _META_SYM_LOCKED:
                state &= ~_META_SYM_MASK
            return _long(state)
        for what in (_CAP, _ALT, _SYM, _SELECTING):
            if content.getSpanFlags(what) == _LOCKED:
                content.removeSpan(what)
        return None

    def onKeyDown(self, view, content, key_code, event):
        if _is_shift_key(key_code):
            self._press(content, _CAP)
            return True
        if _is_alt_key(key_code):
            self._press(content, _ALT)
            return True
        if _is_sym_key(key_code):
            self._press(content, _SYM)
            return True
        return False

    def _press(self, content, what):
        state = content.getSpanFlags(what)
        if state == _PRESSED or state == _USED:
            return
        if state == _RELEASED:
            content.setSpan(what, 0, 0, _LOCKED)
        elif state == _LOCKED:
            content.removeSpan(what)
        else:
            content.setSpan(what, 0, 0, _PRESSED)

    @staticmethod
    def startSelecting(view, content):
        content.setSpan(_SELECTING, 0, 0, _PRESSED)

    @staticmethod
    def stopSelecting(view, content):
        content.removeSpan(_SELECTING)

    def onKeyUp(self, view, content, key_code, event):
        if _is_shift_key(key_code):
            self._release(content, _CAP, event)
            return True
        if _is_alt_key(key_code):
            self._release(content, _ALT, event)
            return True
        if _is_sym_key(key_code):
            self._release(content, _SYM, event)
            return True
        return False

    def _release(self, content, what, event):
        current = content.getSpanFlags(what)
        if _modifier_behavior(event) == _key_character_map().MODIFIER_BEHAVIOR_CHORDED_OR_TOGGLED:
            if current == _USED:
                content.removeSpan(what)
            elif current == _PRESSED:
                content.setSpan(what, 0, 0, _RELEASED)
        else:
            content.removeSpan(what)

    def clearMetaKeyState(self, *arguments):
        if len(arguments) == 3:
            MetaKeyKeyListener._clear_meta_key_state(arguments[1], arguments[2])
            return None
        state, which = arguments
        if _is_long_state(state):
            if which & _META_SHIFT_ON and state & _META_CAP_LOCKED:
                state &= ~_META_SHIFT_MASK
            if which & _META_ALT_ON and state & _META_ALT_LOCKED:
                state &= ~_META_ALT_MASK
            if which & _META_SYM_ON and state & _META_SYM_LOCKED:
                state &= ~_META_SYM_MASK
            return _long(state)
        MetaKeyKeyListener._clear_meta_key_state(state, which)
        return None

    @staticmethod
    def _clear_meta_key_state(content, states):
        if states & _META_SHIFT_ON:
            content.removeSpan(_CAP)
        if states & _META_ALT_ON:
            content.removeSpan(_ALT)
        if states & _META_SYM_ON:
            content.removeSpan(_SYM)
        if states & _META_SELECTING:
            content.removeSpan(_SELECTING)

    @staticmethod
    def handleKeyDown(state, key_code, event):
        if _is_shift_key(key_code):
            return _press_state(state, _META_SHIFT_ON, _META_SHIFT_MASK, _META_CAP_LOCKED, _META_CAP_PRESSED, _META_CAP_RELEASED, _META_CAP_USED)
        if _is_alt_key(key_code):
            return _press_state(state, _META_ALT_ON, _META_ALT_MASK, _META_ALT_LOCKED, _META_ALT_PRESSED, _META_ALT_RELEASED, _META_ALT_USED)
        if _is_sym_key(key_code):
            return _press_state(state, _META_SYM_ON, _META_SYM_MASK, _META_SYM_LOCKED, _META_SYM_PRESSED, _META_SYM_RELEASED, _META_SYM_USED)
        return state

    @staticmethod
    def handleKeyUp(state, key_code, event):
        if _is_shift_key(key_code):
            return _release_state(state, _META_SHIFT_ON, _META_SHIFT_MASK, _META_CAP_PRESSED, _META_CAP_RELEASED, _META_CAP_USED, event)
        if _is_alt_key(key_code):
            return _release_state(state, _META_ALT_ON, _META_ALT_MASK, _META_ALT_PRESSED, _META_ALT_RELEASED, _META_ALT_USED, event)
        if _is_sym_key(key_code):
            return _release_state(state, _META_SYM_ON, _META_SYM_MASK, _META_SYM_PRESSED, _META_SYM_RELEASED, _META_SYM_USED, event)
        return state


_OLD_SEL_START = NoCopySpanConcrete()
_LINE_FEED = 0x0A
_CARRIAGE_RETURN = 0x0D
_paint_lock = threading.Lock()
_cached_paint = []


def _adjust_replacement_span(text, offset, move_to_start):
    if not isinstance(text, Spanned):
        return offset
    for span in text.getSpans(offset, offset, _span_class(ReplacementSpan)):
        start = text.getSpanStart(span)
        end = text.getSpanEnd(span)
        if start < offset < end:
            offset = start if move_to_start else end
    return offset


_STATE_START = 0
_STATE_LF = 1
_STATE_BEFORE_KEYCAP = 2
_STATE_BEFORE_VS_AND_KEYCAP = 3
_STATE_BEFORE_EMOJI_MODIFIER = 4
_STATE_BEFORE_VS_AND_EMOJI_MODIFIER = 5
_STATE_BEFORE_VS = 6
_STATE_BEFORE_EMOJI = 7
_STATE_BEFORE_ZWJ = 8
_STATE_BEFORE_VS_AND_ZWJ = 9
_STATE_ODD_NUMBERED_RIS = 10
_STATE_EVEN_NUMBERED_RIS = 11
_STATE_IN_TAG_SEQUENCE = 12
_STATE_FINISHED = 13


def _offset_for_backspace_key(text, offset):
    if offset <= 1:
        return 0
    data = units(text)
    delete_char_count = 0
    last_seen_vs_char_count = 0
    state = _STATE_START
    temporary_offset = offset
    while True:
        code_point = Character.codePointBefore(data, temporary_offset)
        count = Character.charCount(code_point)
        temporary_offset -= count
        if state == _STATE_START:
            delete_char_count = count
            if code_point == _LINE_FEED:
                state = _STATE_LF
            elif is_variation_selector(code_point):
                state = _STATE_BEFORE_VS
            elif Emoji.isRegionalIndicatorSymbol(code_point):
                state = _STATE_ODD_NUMBERED_RIS
            elif Emoji.isEmojiModifier(code_point):
                state = _STATE_BEFORE_EMOJI_MODIFIER
            elif code_point == Emoji.COMBINING_ENCLOSING_KEYCAP:
                state = _STATE_BEFORE_KEYCAP
            elif Emoji.isEmoji(code_point):
                state = _STATE_BEFORE_EMOJI
            elif code_point == Emoji.CANCEL_TAG:
                state = _STATE_IN_TAG_SEQUENCE
            else:
                state = _STATE_FINISHED
        elif state == _STATE_LF:
            if code_point == _CARRIAGE_RETURN:
                delete_char_count += 1
            state = _STATE_FINISHED
        elif state == _STATE_ODD_NUMBERED_RIS:
            if Emoji.isRegionalIndicatorSymbol(code_point):
                delete_char_count += 2
                state = _STATE_EVEN_NUMBERED_RIS
            else:
                state = _STATE_FINISHED
        elif state == _STATE_EVEN_NUMBERED_RIS:
            if Emoji.isRegionalIndicatorSymbol(code_point):
                delete_char_count -= 2
                state = _STATE_ODD_NUMBERED_RIS
            else:
                state = _STATE_FINISHED
        elif state == _STATE_BEFORE_KEYCAP:
            if is_variation_selector(code_point):
                last_seen_vs_char_count = count
                state = _STATE_BEFORE_VS_AND_KEYCAP
            else:
                if Emoji.isKeycapBase(code_point):
                    delete_char_count += count
                state = _STATE_FINISHED
        elif state == _STATE_BEFORE_VS_AND_KEYCAP:
            if Emoji.isKeycapBase(code_point):
                delete_char_count += last_seen_vs_char_count + count
            state = _STATE_FINISHED
        elif state == _STATE_BEFORE_EMOJI_MODIFIER:
            if is_variation_selector(code_point):
                last_seen_vs_char_count = count
                state = _STATE_BEFORE_VS_AND_EMOJI_MODIFIER
            elif Emoji.isEmojiModifierBase(code_point):
                delete_char_count += count
                state = _STATE_BEFORE_EMOJI
            else:
                state = _STATE_FINISHED
        elif state == _STATE_BEFORE_VS_AND_EMOJI_MODIFIER:
            if Emoji.isEmojiModifierBase(code_point):
                delete_char_count += last_seen_vs_char_count + count
            state = _STATE_FINISHED
        elif state == _STATE_BEFORE_VS:
            if Emoji.isEmoji(code_point):
                delete_char_count += count
                state = _STATE_BEFORE_EMOJI
            else:
                if not is_variation_selector(code_point) and icu_combining_class(code_point) == 0:
                    delete_char_count += count
                state = _STATE_FINISHED
        elif state == _STATE_BEFORE_EMOJI:
            state = _STATE_BEFORE_ZWJ if code_point == Emoji.ZERO_WIDTH_JOINER else _STATE_FINISHED
        elif state == _STATE_BEFORE_ZWJ:
            if Emoji.isEmoji(code_point):
                delete_char_count += count + 1
                state = _STATE_BEFORE_EMOJI_MODIFIER if Emoji.isEmojiModifier(code_point) else _STATE_BEFORE_EMOJI
            elif is_variation_selector(code_point):
                last_seen_vs_char_count = count
                state = _STATE_BEFORE_VS_AND_ZWJ
            else:
                state = _STATE_FINISHED
        elif state == _STATE_BEFORE_VS_AND_ZWJ:
            if Emoji.isEmoji(code_point):
                delete_char_count += last_seen_vs_char_count + 1 + count
                last_seen_vs_char_count = 0
                state = _STATE_BEFORE_EMOJI
            else:
                state = _STATE_FINISHED
        elif state == _STATE_IN_TAG_SEQUENCE:
            if Emoji.isTagSpecChar(code_point):
                delete_char_count += 2
            elif Emoji.isEmoji(code_point):
                delete_char_count += count
                state = _STATE_FINISHED
            else:
                delete_char_count = 2
                state = _STATE_FINISHED
        else:
            raise _exc('java.lang.IllegalArgumentException', 'state %d is unknown' % state)
        if not (temporary_offset > 0 and state != _STATE_FINISHED):
            break
    return _adjust_replacement_span(text, offset - delete_char_count, True)


def _offset_for_forward_delete_key(text, offset, paint):
    size = length(text)
    if offset >= size - 1:
        return size
    from onegram.emulation.android_graphics_paint import Paint
    offset = paint.getTextRunCursor(text, offset, size, False, offset, Paint.CURSOR_AFTER)
    return _adjust_replacement_span(text, offset, False)


def _is_text_view(view):
    text_view = jvm.find_class('android.widget.TextView')
    return text_view is not None and text_view.isInstance(view)


@java_class('android.text.method.BaseKeyListener')
class BaseKeyListener(MetaKeyKeyListener, KeyListener):
    def backspace(self, view, content, key_code, event):
        return self._backspace_or_forward_delete(view, content, key_code, event, False)

    def forwardDelete(self, view, content, key_code, event):
        return self._backspace_or_forward_delete(view, content, key_code, event, True)

    def _backspace_or_forward_delete(self, view, content, key_code, event, is_forward_delete):
        KeyEvent = _key_event()
        if not KeyEvent.metaStateHasNoModifiers(event.getMetaState() & ~(KeyEvent.META_SHIFT_MASK | KeyEvent.META_ALT_MASK | KeyEvent.META_CTRL_MASK)):
            return False
        if self._delete_selection(view, content):
            return True
        is_ctrl_active = (event.getMetaState() & KeyEvent.META_CTRL_ON) != 0
        is_shift_active = MetaKeyKeyListener.getMetaState(content, _META_SHIFT_ON, event) == 1
        is_alt_active = MetaKeyKeyListener.getMetaState(content, _META_ALT_ON, event) == 1
        if is_ctrl_active:
            if is_alt_active or is_shift_active:
                return False
            return self._delete_until_word_boundary(view, content, is_forward_delete)
        if is_alt_active and self._delete_line_from_cursor(view, content, is_forward_delete):
            return True
        start = Selection.getSelectionEnd(content)
        if is_forward_delete:
            if _is_text_view(view):
                paint = view.getPaint()
            else:
                with _paint_lock:
                    if not _cached_paint:
                        from onegram.emulation.android_graphics_paint import Paint
                        _cached_paint.append(Paint())
                    paint = _cached_paint[0]
            end = _offset_for_forward_delete_key(content, start, paint)
        else:
            end = _offset_for_backspace_key(content, start)
        if start != end:
            content.delete(min(start, end), max(start, end))
            return True
        return False

    def _delete_until_word_boundary(self, view, content, is_forward_delete):
        current_cursor_offset = Selection.getSelectionStart(content)
        if current_cursor_offset != Selection.getSelectionEnd(content):
            return False
        if (not is_forward_delete and current_cursor_offset == 0) or (is_forward_delete and current_cursor_offset == content.length()):
            return False
        word_iterator = view.getWordIterator() if _is_text_view(view) else None
        if word_iterator is None:
            word_iterator = WordIterator()
        if is_forward_delete:
            delete_from = current_cursor_offset
            word_iterator.setCharSequence(content, delete_from, content.length())
            delete_to = word_iterator.following(current_cursor_offset)
            if delete_to == _BREAK_DONE:
                delete_to = content.length()
        else:
            delete_to = current_cursor_offset
            word_iterator.setCharSequence(content, 0, delete_to)
            delete_from = word_iterator.preceding(current_cursor_offset)
            if delete_from == _BREAK_DONE:
                delete_from = 0
        content.delete(delete_from, delete_to)
        return True

    def _delete_selection(self, view, content):
        selection_start = Selection.getSelectionStart(content)
        selection_end = Selection.getSelectionEnd(content)
        if selection_end < selection_start:
            selection_start, selection_end = selection_end, selection_start
        if selection_start != selection_end:
            content.delete(selection_start, selection_end)
            return True
        return False

    def _delete_line_from_cursor(self, view, content, forward):
        if _is_text_view(view):
            selection_start = Selection.getSelectionStart(content)
            selection_end = Selection.getSelectionEnd(content)
            selection_min = min(selection_start, selection_end)
            selection_max = max(selection_start, selection_end)
            layout = view.getLayout()
            if layout is not None and not view.isOffsetMappingAvailable():
                line = layout.getLineForOffset(Selection.getSelectionStart(content))
                start = layout.getLineStart(line)
                end = layout.getLineEnd(line)
                if forward:
                    content.delete(selection_min, end)
                else:
                    content.delete(start, selection_max)
                return True
        return False

    @staticmethod
    def _make_text_content_type(caps, auto_text):
        content_type = InputType.TYPE_CLASS_TEXT
        if caps is Capitalize.CHARACTERS:
            content_type |= InputType.TYPE_TEXT_FLAG_CAP_CHARACTERS
        elif caps is Capitalize.WORDS:
            content_type |= InputType.TYPE_TEXT_FLAG_CAP_WORDS
        elif caps is Capitalize.SENTENCES:
            content_type |= InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
        if auto_text:
            content_type |= InputType.TYPE_TEXT_FLAG_AUTO_CORRECT
        return content_type

    def onKeyDown(self, view, content, key_code, event):
        KeyEvent = _key_event()
        if key_code == KeyEvent.KEYCODE_DEL:
            handled = self.backspace(view, content, key_code, event)
        elif key_code == KeyEvent.KEYCODE_FORWARD_DEL:
            handled = self.forwardDelete(view, content, key_code, event)
        else:
            handled = False
        if handled:
            MetaKeyKeyListener.adjustMetaAfterKeypress(content)
            return True
        return MetaKeyKeyListener.onKeyDown(self, view, content, key_code, event)

    def onKeyOther(self, view, content, event):
        KeyEvent = _key_event()
        if event.getAction() != KeyEvent.ACTION_MULTIPLE or event.getKeyCode() != KeyEvent.KEYCODE_UNKNOWN:
            return False
        selection_start = Selection.getSelectionStart(content)
        selection_end = Selection.getSelectionEnd(content)
        if selection_end < selection_start:
            selection_start, selection_end = selection_end, selection_start
        text = event.getCharacters()
        if text is None:
            return False
        content.replace(selection_start, selection_end, text)
        return True


_DATE_TIME_FORMAT_SYMBOLS = 'GyYuUrQqMLlwWdDFgEecabBhHKkjJCmsSAzZOvVXx'


def _ok(accept, character):
    character = _char(character)
    for index in range(len(accept) - 1, -1, -1):
        if _char(accept[index]) == character:
            return True
    return False


class _OrderedCharacters(object):
    def __init__(self):
        self._items = {}

    def add(self, character):
        self._items.setdefault(character, None)

    def to_array(self):
        return _char_array(self._items)

    def contains_all_of(self, characters):
        accepted = set(_char(item) for item in characters)
        return all(item in accepted for item in self._items)


def _add_digits(collection, locale):
    if locale is None:
        return False
    for digit in _digit_strings(locale):
        if len(utf16(digit)) > 1:
            return False
        collection.add(utf16(digit)[0])
    return True


def _add_format_chars_from_skeleton(collection, locale, skeleton, symbols_to_ignore):
    if locale is None:
        return False
    from onegram.emulation.android_text_format import DateFormat
    pattern = utf16(DateFormat.getBestDateTimePattern(locale, skeleton))
    outside_quotes = True
    for index, character in enumerate(pattern):
        if Character.isSurrogate(character):
            return False
        if character == "'":
            outside_quotes = not outside_quotes
            if index == 0 or pattern[index - 1] != "'":
                continue
        if outside_quotes:
            if character in symbols_to_ignore:
                continue
            if character in _DATE_TIME_FORMAT_SYMBOLS:
                return False
        collection.add(character)
    return True


def _add_format_chars_from_skeletons(collection, locale, skeletons, symbols_to_ignore):
    for skeleton in skeletons:
        if not _add_format_chars_from_skeleton(collection, locale, skeleton, symbols_to_ignore):
            return False
    return True


def _add_am_pm_chars(collection, locale):
    if locale is None:
        return False
    from onegram.emulation import java_locale, native_icu_data
    for marker in native_icu_data.date_symbols(java_locale.icu_identifier(locale))['am_pms']:
        for character in utf16(marker):
            if Character.isSurrogate(character):
                return False
            collection.add(character)
    return True


@java_class('android.text.method.NumberKeyListener')
class NumberKeyListener(BaseKeyListener, InputFilter):
    def getAcceptedChars(self):
        raise _exc('java.lang.AbstractMethodError', 'getAcceptedChars')

    def lookup(self, event, content):
        return event.getMatch(self.getAcceptedChars(), MetaKeyKeyListener.getMetaState(content, event))

    def filter(self, source, start, end, destination, destination_start, destination_end):
        accept = self.getAcceptedChars()
        index = start
        while index < end:
            if not _ok(accept, char_at(source, index)):
                break
            index += 1
        if index == end:
            return None
        if end - start == 1:
            return ''
        filtered = SpannableStringBuilder(source, start, end)
        index -= start
        end -= start
        for position in range(end - 1, index - 1, -1):
            if not _ok(accept, char_at(source, position)):
                filtered.delete(position, position + 1)
        return filtered

    @staticmethod
    def ok(accept, character):
        return _ok(accept, character)

    def onKeyDown(self, view, content, key_code, event):
        first = Selection.getSelectionStart(content)
        second = Selection.getSelectionEnd(content)
        selection_start = min(first, second)
        selection_end = max(first, second)
        if selection_start < 0 or selection_end < 0:
            selection_start = selection_end = 0
            Selection.setSelection(content, 0)
        character = self.lookup(event, content) if event is not None else 0
        repeat_count = event.getRepeatCount() if event is not None else 0
        if repeat_count == 0:
            if character != 0:
                if selection_start != selection_end:
                    Selection.setSelection(content, selection_end)
                content.replace(selection_start, selection_end, _char(character))
                MetaKeyKeyListener.adjustMetaAfterKeypress(content)
                return True
        elif character == ord('0') and repeat_count == 1:
            if selection_start == selection_end and selection_end > 0 and char_at(content, selection_start - 1) == '0':
                content.replace(selection_start - 1, selection_end, '+')
                MetaKeyKeyListener.adjustMetaAfterKeypress(content)
                return True
        MetaKeyKeyListener.adjustMetaAfterKeypress(content)
        return BaseKeyListener.onKeyDown(self, view, content, key_code, event)


_DEFAULT_DECIMAL_POINT_CHARS = '.'
_DEFAULT_SIGN_CHARS = '-+'
_HYPHEN_MINUS = '-'
_MINUS_SIGN = chr(0x2212)
_EN_DASH = chr(0x2013)
_SIGN = 1
_DECIMAL = 2
_COMPATIBILITY_CHARACTERS = ('0123456789', '0123456789-+', '0123456789.', '0123456789-+.')


def _strip_bidi_controls(sign):
    return ''.join(character for character in utf16(sign) if not is_bidi_control(ord(character)))


def _locale_key(locale):
    return None if locale is None else locale.toLanguageTag()


_digits_lock = threading.Lock()
_digits_locale_cache = OrderedDict()
_digits_string_cache = OrderedDict()
_DIGITS_LOCALE_CACHE_LIMIT = 128
_DIGITS_STRING_CACHE_LIMIT = 256
_DATE_TIME_CACHE_LIMIT = 128


@java_class('android.text.method.DigitsKeyListener')
class DigitsKeyListener(NumberKeyListener):
    def __init__(self, *arguments):
        self._decimal_point_chars = _DEFAULT_DECIMAL_POINT_CHARS
        self._sign_chars = _DEFAULT_SIGN_CHARS
        if len(arguments) == 1 and isinstance(arguments[0], str) and not jvm.find_class('java.util.Locale').isInstance(arguments[0]):
            accepted = arguments[0]
            self._sign = False
            self._decimal = False
            self._string_mode = True
            self._locale = None
            self._accepted = _char_array(utf16(accepted))
            self._needs_advanced_input = False
            return
        if not arguments:
            locale, sign, decimal = None, False, False
        elif len(arguments) == 1:
            locale, sign, decimal = arguments[0], False, False
        elif len(arguments) == 2:
            locale, sign, decimal = None, bool(arguments[0]), bool(arguments[1])
        else:
            locale, sign, decimal = arguments[0], bool(arguments[1]), bool(arguments[2])
        self._sign = sign
        self._decimal = decimal
        self._string_mode = False
        self._locale = locale
        if locale is None:
            self._set_to_compat()
            return
        characters = _OrderedCharacters()
        if not _add_digits(characters, locale):
            self._set_to_compat()
            return
        if sign or decimal:
            from onegram.emulation import java_locale, native_icu_data
            symbols = native_icu_data.decimal_symbols(java_locale.icu_identifier(locale))
            if sign:
                minus_string = utf16(_strip_bidi_controls(symbols['minus']))
                plus_string = utf16(_strip_bidi_controls(symbols['plus']))
                if len(minus_string) > 1 or len(plus_string) > 1:
                    self._set_to_compat()
                    return
                minus = minus_string[0]
                plus = plus_string[0]
                characters.add(minus)
                characters.add(plus)
                self._sign_chars = minus + plus
                if minus == _MINUS_SIGN or minus == _EN_DASH:
                    characters.add(_HYPHEN_MINUS)
                    self._sign_chars += _HYPHEN_MINUS
            if decimal:
                separator_string = utf16(symbols['decimal'])
                if len(separator_string) > 1:
                    self._set_to_compat()
                    return
                characters.add(separator_string[0])
                self._decimal_point_chars = separator_string[0]
        self._accepted = characters.to_array()
        self._calculate_need_for_advanced_input()

    def getAcceptedChars(self):
        return self._accepted

    def _kind(self):
        return (_SIGN if self._sign else 0) | (_DECIMAL if self._decimal else 0)

    def _set_to_compat(self):
        self._decimal_point_chars = _DEFAULT_DECIMAL_POINT_CHARS
        self._sign_chars = _DEFAULT_SIGN_CHARS
        self._accepted = _char_array(_COMPATIBILITY_CHARACTERS[self._kind()])
        self._needs_advanced_input = False

    def _calculate_need_for_advanced_input(self):
        compatible = set(_COMPATIBILITY_CHARACTERS[self._kind()])
        self._needs_advanced_input = not all(_char(item) in compatible for item in self._accepted)

    def _is_sign_char(self, character):
        return character in self._sign_chars

    def _is_decimal_point_char(self, character):
        return character in self._decimal_point_chars

    @staticmethod
    def getInstance(*arguments):
        if not arguments:
            return DigitsKeyListener._cached(None, False, False)
        if len(arguments) == 1:
            argument = arguments[0]
            if isinstance(argument, str) and not jvm.find_class('java.util.Locale').isInstance(argument):
                with _digits_lock:
                    result = _digits_string_cache.get(argument)
                    if result is None:
                        result = DigitsKeyListener(argument)
                        _digits_string_cache[argument] = result
                        if len(_digits_string_cache) > _DIGITS_STRING_CACHE_LIMIT:
                            _digits_string_cache.popitem(last=False)
                    else:
                        _digits_string_cache.move_to_end(argument)
                return result
            return DigitsKeyListener._cached(argument, False, False)
        if len(arguments) == 2:
            if isinstance(arguments[1], DigitsKeyListener):
                listener = arguments[1]
                if listener._string_mode:
                    return listener
                return DigitsKeyListener._cached(arguments[0], listener._sign, listener._decimal)
            return DigitsKeyListener._cached(None, bool(arguments[0]), bool(arguments[1]))
        return DigitsKeyListener._cached(arguments[0], bool(arguments[1]), bool(arguments[2]))

    @staticmethod
    def _cached(locale, sign, decimal):
        kind = (_SIGN if sign else 0) | (_DECIMAL if decimal else 0)
        key = _locale_key(locale)
        with _digits_lock:
            cached = _digits_locale_cache.get(key)
            if cached is not None and cached[kind] is not None:
                _digits_locale_cache.move_to_end(key)
                return cached[kind]
            if cached is None:
                cached = [None, None, None, None]
                _digits_locale_cache[key] = cached
                if len(_digits_locale_cache) > _DIGITS_LOCALE_CACHE_LIMIT:
                    _digits_locale_cache.popitem(last=False)
            else:
                _digits_locale_cache.move_to_end(key)
            cached[kind] = DigitsKeyListener(locale, sign, decimal)
            return cached[kind]

    def getInputType(self):
        if self._needs_advanced_input:
            return InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_NORMAL
        content_type = InputType.TYPE_CLASS_NUMBER
        if self._sign:
            content_type |= InputType.TYPE_NUMBER_FLAG_SIGNED
        if self._decimal:
            content_type |= InputType.TYPE_NUMBER_FLAG_DECIMAL
        return content_type

    def filter(self, source, start, end, destination, destination_start, destination_end):
        out = NumberKeyListener.filter(self, source, start, end, destination, destination_start, destination_end)
        if not self._sign and not self._decimal:
            return out
        if out is not None:
            source = out
            start = 0
            end = length(out)
        sign = -1
        decimal = -1
        destination_length = length(destination)
        for index in range(destination_start):
            character = char_at(destination, index)
            if self._is_sign_char(character):
                sign = index
            elif self._is_decimal_point_char(character):
                decimal = index
        for index in range(destination_end, destination_length):
            character = char_at(destination, index)
            if self._is_sign_char(character):
                return ''
            if self._is_decimal_point_char(character):
                decimal = index
        stripped = None
        for index in range(end - 1, start - 1, -1):
            character = char_at(source, index)
            strip = False
            if self._is_sign_char(character):
                if index != start or destination_start != 0:
                    strip = True
                elif sign >= 0:
                    strip = True
                else:
                    sign = index
            elif self._is_decimal_point_char(character):
                if decimal >= 0:
                    strip = True
                else:
                    decimal = index
            if strip:
                if end == start + 1:
                    return ''
                if stripped is None:
                    stripped = SpannableStringBuilder(source, start, end)
                stripped.delete(index - start, index + 1 - start)
        if stripped is not None:
            return stripped
        return out


class _LocaleCharacterListener(NumberKeyListener):
    _CHARACTERS = ''
    _TEXT_INPUT = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_NORMAL

    def _setup(self, success, characters, english_simple):
        if success:
            self._characters = characters.to_array()
            self._needs_advanced_input = False if english_simple else not characters.contains_all_of(type(self).CHARACTERS)
        else:
            self._characters = _char_array(type(self)._CHARACTERS)
            self._needs_advanced_input = False

    def getAcceptedChars(self):
        return self._characters

    def _input_type(self, variation):
        if self._needs_advanced_input:
            return _LocaleCharacterListener._TEXT_INPUT
        return InputType.TYPE_CLASS_DATETIME | variation

    @classmethod
    def _instance_for(cls, cache, locale):
        key = _locale_key(locale)
        with _digits_lock:
            instance = cache.get(key)
            if instance is None:
                instance = cls(locale)
                cache[key] = instance
                if len(cache) > _DATE_TIME_CACHE_LIMIT:
                    cache.popitem(last=False)
            else:
                cache.move_to_end(key)
        return instance


_date_cache = OrderedDict()
_time_cache = OrderedDict()
_date_time_cache = OrderedDict()


@java_class('android.text.method.DateKeyListener')
class DateKeyListener(_LocaleCharacterListener):
    _CHARACTERS = '0123456789/-.'
    CHARACTERS = _char_array(_CHARACTERS)

    def __init__(self, *locale):
        locale = locale[0] if locale else None
        characters = _OrderedCharacters()
        success = _add_digits(characters, locale) and _add_format_chars_from_skeletons(characters, locale, ('yMd', 'yM', 'Md'), 'yMLd')
        self._setup(success, characters, False)

    def getInputType(self):
        return self._input_type(InputType.TYPE_DATETIME_VARIATION_DATE)

    @staticmethod
    def getInstance(*locale):
        return DateKeyListener._instance_for(_date_cache, locale[0] if locale else None)


def _is_english(locale):
    return locale is not None and locale.getLanguage() == 'en'


@java_class('android.text.method.TimeKeyListener')
class TimeKeyListener(_LocaleCharacterListener):
    _CHARACTERS = '0123456789amp:'
    CHARACTERS = _char_array(_CHARACTERS)

    def __init__(self, *locale):
        locale = locale[0] if locale else None
        characters = _OrderedCharacters()
        success = (_add_digits(characters, locale) and _add_am_pm_chars(characters, locale)
                   and _add_format_chars_from_skeleton(characters, locale, 'hms', 'ahHKkms')
                   and _add_format_chars_from_skeleton(characters, locale, 'Hms', 'ahHKkms'))
        self._setup(success, characters, _is_english(locale))

    def getInputType(self):
        return self._input_type(InputType.TYPE_DATETIME_VARIATION_TIME)

    @staticmethod
    def getInstance(*locale):
        return TimeKeyListener._instance_for(_time_cache, locale[0] if locale else None)


@java_class('android.text.method.DateTimeKeyListener')
class DateTimeKeyListener(_LocaleCharacterListener):
    _CHARACTERS = '0123456789amp:/- '
    CHARACTERS = _char_array(_CHARACTERS)

    def __init__(self, *locale):
        locale = locale[0] if locale else None
        characters = _OrderedCharacters()
        success = (_add_digits(characters, locale) and _add_am_pm_chars(characters, locale)
                   and _add_format_chars_from_skeleton(characters, locale, 'yMdhms', 'yMLdahHKkms')
                   and _add_format_chars_from_skeleton(characters, locale, 'yMdHms', 'yMLdahHKkms'))
        self._setup(success, characters, _is_english(locale))

    def getInputType(self):
        return self._input_type(InputType.TYPE_DATETIME_VARIATION_NORMAL)

    @staticmethod
    def getInstance(*locale):
        return DateTimeKeyListener._instance_for(_date_time_cache, locale[0] if locale else None)


@java_class('android.text.method.DialerKeyListener')
class DialerKeyListener(NumberKeyListener):
    CHARACTERS = _char_array('0123456789#*+-(),/N. ;')
    _instance = None

    def getAcceptedChars(self):
        return DialerKeyListener.CHARACTERS

    @staticmethod
    def getInstance():
        if DialerKeyListener._instance is None:
            DialerKeyListener._instance = DialerKeyListener()
        return DialerKeyListener._instance

    def getInputType(self):
        return InputType.TYPE_CLASS_PHONE

    def lookup(self, event, content):
        meta = MetaKeyKeyListener.getMetaState(content, event)
        number = event.getNumber()
        if (meta & (_META_ALT_ON | _META_SHIFT_ON)) == 0:
            if number != 0 and number != '\0':
                return _char_code(number)
        match = NumberKeyListener.lookup(self, event, content)
        if match != 0:
            return match
        if meta != 0:
            data = _key_character_map().KeyData()
            accepted = self.getAcceptedChars()
            if event.getKeyData(data):
                for index in range(1, len(data.meta)):
                    if _ok(accepted, data.meta[index]):
                        return _char_code(data.meta[index])
        return _char_code(number)


@java_class('android.text.method.TextKeyListener$Capitalize')
class Capitalize(Enum):
    pass


define_enum(Capitalize, ('NONE', 'SENTENCES', 'WORDS', 'CHARACTERS'))

_ACTIVE = NoCopySpanConcrete()
_CAPPED = NoCopySpanConcrete()
_INHIBIT_REPLACEMENT = NoCopySpanConcrete()
_LAST_TYPED = NoCopySpanConcrete()
_AUTO_CAP = 1
_AUTO_TEXT = 2
_AUTO_PERIOD = 4
_SHOW_PASSWORD = 8
_SETTINGS_KEYS = (('auto_caps', _AUTO_CAP), ('auto_replace', _AUTO_TEXT), ('auto_punctuate', _AUTO_PERIOD), ('show_password', _SHOW_PASSWORD))


def _settings_system():
    found = jvm.find_class('android.provider.Settings$System')
    return None if found is None else found._python_class


@java_class('android.text.method.TextKeyListener$NullKeyListener')
class _NullKeyListener(KeyListener):
    _instance = None

    def getInputType(self):
        return InputType.TYPE_NULL

    def onKeyDown(self, view, content, key_code, event):
        return False

    def onKeyUp(self, view, content, key_code, event):
        return False

    def onKeyOther(self, view, content, event):
        return False

    def clearMetaKeyState(self, view, content, states):
        pass

    @staticmethod
    def getInstance():
        if _NullKeyListener._instance is None:
            _NullKeyListener._instance = _NullKeyListener()
        return _NullKeyListener._instance


@java_class('android.text.method.TextKeyListener')
class TextKeyListener(BaseKeyListener, SpanWatcher):
    Capitalize = Capitalize
    ACTIVE = _ACTIVE
    CAPPED = _CAPPED
    INHIBIT_REPLACEMENT = _INHIBIT_REPLACEMENT
    LAST_TYPED = _LAST_TYPED
    AUTO_CAP = _AUTO_CAP
    AUTO_TEXT = _AUTO_TEXT
    AUTO_PERIOD = _AUTO_PERIOD
    SHOW_PASSWORD = _SHOW_PASSWORD
    _instances = {}

    def __init__(self, cap, autotext):
        self._auto_cap = cap
        self._auto_text = bool(autotext)
        self._prefs = 0
        self._prefs_inited = False
        self._resolver = None
        self._observer = None
        self._lock = threading.RLock()

    @staticmethod
    def getInstance(*arguments):
        if not arguments:
            return TextKeyListener.getInstance(False, Capitalize.NONE)
        autotext, cap = bool(arguments[0]), arguments[1]
        offset = cap.ordinal() * 2 + (1 if autotext else 0)
        instance = TextKeyListener._instances.get(offset)
        if instance is None:
            instance = TextKeyListener(cap, autotext)
            TextKeyListener._instances[offset] = instance
        return instance

    @staticmethod
    def shouldCap(cap, text, offset):
        if cap is Capitalize.NONE:
            return False
        if cap is Capitalize.CHARACTERS:
            return True
        mode = TextUtils.CAP_MODE_WORDS if cap is Capitalize.WORDS else TextUtils.CAP_MODE_SENTENCES
        return TextUtils.getCapsMode(text, offset, mode) != 0

    def getInputType(self):
        return BaseKeyListener._make_text_content_type(self._auto_cap, self._auto_text)

    def onKeyDown(self, view, content, key_code, event):
        return self._key_listener(event).onKeyDown(view, content, key_code, event)

    def onKeyUp(self, view, content, key_code, event):
        return self._key_listener(event).onKeyUp(view, content, key_code, event)

    def onKeyOther(self, view, content, event):
        return self._key_listener(event).onKeyOther(view, content, event)

    @staticmethod
    def clear(editable):
        editable.clear()
        editable.removeSpan(_ACTIVE)
        editable.removeSpan(_CAPPED)
        editable.removeSpan(_INHIBIT_REPLACEMENT)
        editable.removeSpan(_LAST_TYPED)
        for replaced in editable.getSpans(0, editable.length(), _span_class(_Replaced)):
            editable.removeSpan(replaced)

    def onSpanAdded(self, text, what, start, end):
        pass

    def onSpanRemoved(self, text, what, start, end):
        pass

    def onSpanChanged(self, text, what, start, end, new_start, new_end):
        if what is Selection.SELECTION_END:
            text.removeSpan(_ACTIVE)

    def _key_listener(self, event):
        KeyCharacterMap = _key_character_map()
        kind = event.getKeyCharacterMap().getKeyboardType()
        if kind == KeyCharacterMap.ALPHA:
            return QwertyKeyListener.getInstance(self._auto_text, self._auto_cap)
        if kind == KeyCharacterMap.NUMERIC:
            return MultiTapKeyListener.getInstance(self._auto_text, self._auto_cap)
        if kind == KeyCharacterMap.FULL or kind == KeyCharacterMap.SPECIAL_FUNCTION:
            return QwertyKeyListener.getInstanceForFullKeyboard()
        return _NullKeyListener.getInstance()

    def release(self):
        if self._resolver is not None:
            resolver = self._resolver.get()
            if resolver is not None:
                resolver.unregisterContentObserver(self._observer)
                self._resolver.clear()
            self._observer = None
            self._resolver = None
            self._prefs_inited = False

    def _init_prefs(self, context):
        from onegram.emulation.java_lang import WeakReference
        resolver = context.getContentResolver()
        self._resolver = WeakReference(resolver)
        settings = _settings_system()
        if self._observer is None and settings is not None:
            self._observer = _SettingsObserver(self)
            resolver.registerContentObserver(settings.CONTENT_URI, True, self._observer)
        self._update_prefs(resolver)
        self._prefs_inited = True

    def _update_prefs(self, resolver):
        settings = _settings_system()
        prefs = 0
        for key, bit in _SETTINGS_KEYS:
            value = 1 if settings is None else settings.getInt(resolver, getattr(settings, 'TEXT_' + key.upper()), 1)
            if value > 0:
                prefs |= bit
        self._prefs = prefs

    def getPrefs(self, context):
        with self._lock:
            if not self._prefs_inited or self._resolver.refersTo(None):
                self._init_prefs(context)
        return self._prefs


def _content_observer_class():
    return _android('android.database.ContentObserver')


@functools.lru_cache(maxsize=1)
def _make_settings_observer():
    ContentObserver = _content_observer_class()

    @java_class('android.text.method.TextKeyListener$SettingsObserver')
    class SettingsObserver(ContentObserver):
        def __init__(self, owner):
            from onegram.emulation.android_os import Handler
            ContentObserver.__init__(self, Handler())
            self._owner = owner

        def onChange(self, self_change, *arguments):
            owner = self._owner
            if owner._resolver is not None:
                resolver = owner._resolver.get()
                if resolver is None:
                    owner._prefs_inited = False
                else:
                    owner._update_prefs(resolver)
            else:
                owner._prefs_inited = False

    return SettingsObserver


def _SettingsObserver(owner):
    if not _settings_observer_class:
        _settings_observer_class.append(_make_settings_observer())
    return _settings_observer_class[0](owner)


_settings_observer_class = []


@java_class('android.text.method.QwertyKeyListener$Replaced')
class _Replaced(NoCopySpan):
    def __init__(self, text):
        self._text = text


_PICKER_SETS = {
    'A': '\u00c0\u00c1\u00c2\u00c4\u00c6\u00c3\u00c5\u0104\u0100', 'C': '\u00c7\u0106\u010c', 'D': '\u010e',
    'E': '\u00c8\u00c9\u00ca\u00cb\u0118\u011a\u0112', 'G': '\u011e', 'L': '\u0141', 'I': '\u00cc\u00cd\u00ce\u00cf\u012a\u0130',
    'N': '\u00d1\u0143\u0147', 'O': '\u00d8\u0152\u00d5\u00d2\u00d3\u00d4\u00d6\u014c', 'R': '\u0158', 'S': '\u015a\u0160\u015e', 'T': '\u0164',
    'U': '\u00d9\u00da\u00db\u00dc\u016e\u016a', 'Y': '\u00dd\u0178', 'Z': '\u0179\u017b\u017d',
    'a': '\u00e0\u00e1\u00e2\u00e4\u00e6\u00e3\u00e5\u0105\u0101', 'c': '\u00e7\u0107\u010d', 'd': '\u010f',
    'e': '\u00e8\u00e9\u00ea\u00eb\u0119\u011b\u0113', 'g': '\u011f', 'i': '\u00ec\u00ed\u00ee\u00ef\u012b\u0131', 'l': '\u0142',
    'n': '\u00f1\u0144\u0148', 'o': '\u00f8\u0153\u00f5\u00f2\u00f3\u00f4\u00f6\u014d', 'r': '\u0159', 's': '\u00a7\u00df\u015b\u0161\u015f',
    't': '\u0165', 'u': '\u00f9\u00fa\u00fb\u00fc\u016f\u016b', 'y': '\u00fd\u00ff', 'z': '\u017a\u017c\u017e',
    '\uef01': '\u2026\u00a5\u2022\u00ae\u00a9\u00b1[]{}\\|', '/': '\\', '1': '\u00b9\u00bd\u2153\u00bc\u215b', '2': '\u00b2\u2154',
    '3': '\u00b3\u00be\u215c', '4': '\u2074', '5': '\u215d', '7': '\u215e', '0': '\u207f\u2205', '$': '\u00a2\u00a3\u20ac\u00a5\u20a3\u20a4\u20b1',
    '%': '\u2030', '*': '\u2020\u2021', '-': '\u2013\u2014', '+': '\u00b1', '(': '[{<', ')': ']}>', '!': '\u00a1',
    '"': '\u201c\u201d\u00ab\u00bb\u02dd', '?': '\u00bf', ',': '\u201a\u201e', '=': '\u2260\u2248\u221e', '<': '\u2264\u00ab\u2039',
    '>': '\u2265\u00bb\u203a',
}
_AUTO_TEXT_TRIGGERS = frozenset((ord(' '), ord('\t'), ord('\n'), ord(','), ord('.'), ord('!'), ord('?'), ord('"')))


def _to_title_case(text):
    return Character.toUpperCase(text[0]) + text[1:]


@java_class('android.text.method.QwertyKeyListener')
class QwertyKeyListener(BaseKeyListener):
    Replaced = _Replaced
    _instances = {}
    _full_keyboard_instance = None

    def __init__(self, cap, auto_text, *full_keyboard):
        self._auto_cap = cap
        self._auto_text = bool(auto_text)
        self._full_keyboard = bool(full_keyboard[0]) if full_keyboard else False

    @staticmethod
    def getInstance(auto_text, cap):
        offset = cap.ordinal() * 2 + (1 if auto_text else 0)
        instance = QwertyKeyListener._instances.get(offset)
        if instance is None:
            instance = QwertyKeyListener(cap, auto_text)
            QwertyKeyListener._instances[offset] = instance
        return instance

    @staticmethod
    def getInstanceForFullKeyboard():
        if QwertyKeyListener._full_keyboard_instance is None:
            QwertyKeyListener._full_keyboard_instance = QwertyKeyListener(Capitalize.NONE, False, True)
        return QwertyKeyListener._full_keyboard_instance

    def getInputType(self):
        return BaseKeyListener._make_text_content_type(self._auto_cap, self._auto_text)

    def onKeyDown(self, view, content, key_code, event):
        KeyEvent = _key_event()
        KeyCharacterMap = _key_character_map()
        pref = TextKeyListener.getInstance().getPrefs(view.getContext()) if view is not None else 0
        first = Selection.getSelectionStart(content)
        second = Selection.getSelectionEnd(content)
        selection_start = min(first, second)
        selection_end = max(first, second)
        if selection_start < 0 or selection_end < 0:
            selection_start = selection_end = 0
            Selection.setSelection(content, 0, 0)
        active_start = content.getSpanStart(_ACTIVE)
        active_end = content.getSpanEnd(_ACTIVE)
        character = event.getUnicodeChar(MetaKeyKeyListener.getMetaState(content, event))
        if not self._full_keyboard:
            count = event.getRepeatCount()
            if count > 0 and selection_start == selection_end and selection_start > 0:
                previous = ord(char_at(content, selection_start - 1))
                if (previous == character or previous == Character.toUpperCase(character)) and view is not None:
                    if self._show_character_picker(view, content, chr(previous), False, count):
                        MetaKeyKeyListener.resetMetaState(content)
                        return True
        if character == KeyCharacterMap.PICKER_DIALOG_INPUT:
            if view is not None:
                self._show_character_picker(view, content, chr(KeyCharacterMap.PICKER_DIALOG_INPUT), True, 1)
            MetaKeyKeyListener.resetMetaState(content)
            return True
        if character == KeyCharacterMap.HEX_INPUT:
            if selection_start == selection_end:
                start = selection_end
                while start > 0 and selection_end - start < 4 and Character.digit(char_at(content, start - 1), 16) >= 0:
                    start -= 1
            else:
                start = selection_start
            hex_text = TextUtils.substring(content, start, selection_end)
            try:
                value = int(hex_text, 16) if hex_text and all(item in '0123456789abcdefABCDEF' for item in hex_text) else -1
            except ValueError:
                value = -1
            if value >= 0:
                selection_start = start
                Selection.setSelection(content, selection_start, selection_end)
                character = value
            else:
                character = 0
        if character != 0:
            dead = False
            if character & KeyCharacterMap.COMBINING_ACCENT:
                dead = True
                character &= KeyCharacterMap.COMBINING_ACCENT_MASK
            if active_start == selection_start and active_end == selection_end:
                replace = False
                if selection_end - selection_start - 1 == 0:
                    accent = ord(char_at(content, selection_start))
                    composed = event.getDeadChar(accent, character)
                    if character == composed and event.getRepeatCount() > 0:
                        return True
                    if composed != 0:
                        character = composed
                        replace = True
                        dead = False
                if not replace:
                    Selection.setSelection(content, selection_end)
                    content.removeSpan(_ACTIVE)
                    selection_start = selection_end
            if (pref & _AUTO_CAP) and Character.isLowerCase(character) and TextKeyListener.shouldCap(self._auto_cap, content, selection_start):
                where = content.getSpanEnd(_CAPPED)
                flags = content.getSpanFlags(_CAPPED)
                if where == selection_start and ((flags >> 16) & 0xFFFF) == character:
                    content.removeSpan(_CAPPED)
                else:
                    flags = character << 16
                    character = Character.toUpperCase(character)
                    if selection_start == 0:
                        content.setSpan(_CAPPED, 0, 0, Spanned.SPAN_MARK_MARK | flags)
                    else:
                        content.setSpan(_CAPPED, selection_start - 1, selection_start, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE | flags)
            if selection_start != selection_end:
                Selection.setSelection(content, selection_end)
            content.setSpan(_OLD_SEL_START, selection_start, selection_start, Spanned.SPAN_MARK_MARK)
            content.replace(selection_start, selection_end, chr(character & 0xffff))
            old_start = content.getSpanStart(_OLD_SEL_START)
            selection_end = Selection.getSelectionEnd(content)
            if old_start < selection_end:
                content.setSpan(_LAST_TYPED, old_start, selection_end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                if dead:
                    Selection.setSelection(content, old_start, selection_end)
                    content.setSpan(_ACTIVE, old_start, selection_end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            MetaKeyKeyListener.adjustMetaAfterKeypress(content)
            if ((pref & _AUTO_TEXT) and self._auto_text
                    and (character in _AUTO_TEXT_TRIGGERS or Character.getType(character) == Character.END_PUNCTUATION)
                    and content.getSpanEnd(_INHIBIT_REPLACEMENT) != old_start):
                position = old_start
                while position > 0:
                    previous = char_at(content, position - 1)
                    if previous != "'" and not Character.isLetter(previous):
                        break
                    position -= 1
                replacement = self._replacement(content, position, old_start, view)
                if replacement is not None:
                    for replaced in content.getSpans(0, content.length(), _span_class(_Replaced)):
                        content.removeSpan(replaced)
                    original = [''] * (old_start - position)
                    TextUtils.getChars(content, position, old_start, original, 0)
                    content.setSpan(_Replaced(_char_array(original)), position, old_start, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                    content.replace(position, old_start, replacement)
            if (pref & _AUTO_PERIOD) and self._auto_text:
                selection_end = Selection.getSelectionEnd(content)
                if selection_end - 3 >= 0:
                    if char_at(content, selection_end - 1) == ' ' and char_at(content, selection_end - 2) == ' ':
                        previous = char_at(content, selection_end - 3)
                        for position in range(selection_end - 3, 0, -1):
                            if previous == '"' or Character.getType(previous) == Character.END_PUNCTUATION:
                                previous = char_at(content, position - 1)
                            else:
                                break
                        if Character.isLetter(previous) or Character.isDigit(previous):
                            content.replace(selection_end - 2, selection_end - 1, '.')
            return True
        if (key_code == KeyEvent.KEYCODE_DEL and (event.hasNoModifiers() or event.hasModifiers(KeyEvent.META_ALT_ON))
                and selection_start == selection_end):
            consider = 1
            if content.getSpanEnd(_LAST_TYPED) == selection_start:
                if char_at(content, selection_start - 1) != '\n':
                    consider = 2
            replaced = content.getSpans(selection_start - consider, selection_start, _span_class(_Replaced))
            if len(replaced) > 0:
                start = content.getSpanStart(replaced[0])
                end = content.getSpanEnd(replaced[0])
                old = ''.join(_char(item) for item in replaced[0]._text)
                content.removeSpan(replaced[0])
                if selection_start >= end:
                    content.setSpan(_INHIBIT_REPLACEMENT, end, end, Spanned.SPAN_POINT_POINT)
                    content.replace(start, end, compose(old))
                    end = content.getSpanStart(_INHIBIT_REPLACEMENT)
                    if end - 1 >= 0:
                        content.setSpan(_INHIBIT_REPLACEMENT, end - 1, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                    else:
                        content.removeSpan(_INHIBIT_REPLACEMENT)
                    MetaKeyKeyListener.adjustMetaAfterKeypress(content)
                else:
                    MetaKeyKeyListener.adjustMetaAfterKeypress(content)
                    return BaseKeyListener.onKeyDown(self, view, content, key_code, event)
                return True
        elif key_code == KeyEvent.KEYCODE_ESCAPE and event.hasNoModifiers():
            if active_start == selection_start and active_end == selection_end:
                Selection.setSelection(content, selection_end)
                content.removeSpan(_ACTIVE)
                return True
        return BaseKeyListener.onKeyDown(self, view, content, key_code, event)

    def _replacement(self, source, start, end, view):
        from onegram.emulation.android_text import AutoText
        size = end - start
        change_case = False
        replacement = AutoText.get(source, start, end, view)
        if replacement is None:
            key = TextUtils.substring(source, start, end).lower()
            replacement = AutoText.get(key, 0, end - start, view)
            change_case = True
            if replacement is None:
                return None
        caps = 0
        if change_case:
            for index in range(start, end):
                if Character.isUpperCase(char_at(source, index)):
                    caps += 1
        if caps == 0:
            out = replacement
        elif caps == size and caps != 1:
            out = replacement.upper()
        else:
            out = _to_title_case(replacement)
        if length(out) == size and TextUtils.regionMatches(source, start, out, 0, size):
            return None
        return out

    @staticmethod
    def markAsReplaced(content, start, end, original):
        for replaced in content.getSpans(0, content.length(), _span_class(_Replaced)):
            content.removeSpan(replaced)
        content.setSpan(_Replaced(_char_array(utf16(original))), start, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)

    def _show_character_picker(self, view, content, character, insert, count):
        options = _PICKER_SETS.get(character)
        if options is None:
            return False
        if count == 1:
            dialog = _android('android.text.method.CharacterPickerDialog')
            dialog(view.getContext(), view, content, options, insert).show()
        return True


_MULTI_TAP_RECORDS = ((7, '0+'), (8, ".,1!@#$%^&*:/?'=()"), (9, 'abc2ABC'), (10, 'def3DEF'), (11, 'ghi4GHI'), (12, 'jkl5JKL'), (13, 'mno6MNO'),
                      (14, 'pqrs7PQRS'), (15, 'tuv8TUV'), (16, 'wxyz9WXYZ'), (18, ' '))


def _record_index(key_code):
    for index, (key, _value) in enumerate(_MULTI_TAP_RECORDS):
        if key == key_code:
            return index
        if key > key_code:
            return ~index
    return ~len(_MULTI_TAP_RECORDS)


def _handler_class():
    return _android('android.os.Handler')


def _runnable_class():
    return _android('java.lang.Runnable')


_timeout_class = []


@functools.lru_cache(maxsize=1)
def _make_timeout_class():
    Handler = _handler_class()
    Runnable = _runnable_class()

    @java_class('android.text.method.MultiTapKeyListener$Timeout')
    class Timeout(Handler, Runnable):
        def __init__(self, buffer):
            from onegram.emulation.android_os import SystemClock
            Handler.__init__(self)
            self._buffer = buffer
            buffer.setSpan(self, 0, buffer.length(), Spanned.SPAN_INCLUSIVE_INCLUSIVE)
            self.postAtTime(self, SystemClock.uptimeMillis() + 2000)

        def run(self):
            buffer = self._buffer
            if buffer is not None:
                selection_start = Selection.getSelectionStart(buffer)
                selection_end = Selection.getSelectionEnd(buffer)
                start = buffer.getSpanStart(_ACTIVE)
                end = buffer.getSpanEnd(_ACTIVE)
                if selection_start == start and selection_end == end:
                    Selection.setSelection(buffer, Selection.getSelectionEnd(buffer))
                buffer.removeSpan(self)

    return Timeout


def _timeout():
    if not _timeout_class:
        _timeout_class.append(_make_timeout_class())
    return _timeout_class[0]


@java_class('android.text.method.MultiTapKeyListener')
class MultiTapKeyListener(BaseKeyListener, SpanWatcher):
    _instances = {}

    def __init__(self, cap, autotext):
        self._capitalize = cap
        self._auto_text = bool(autotext)

    @staticmethod
    def getInstance(autotext, cap):
        offset = cap.ordinal() * 2 + (1 if autotext else 0)
        instance = MultiTapKeyListener._instances.get(offset)
        if instance is None:
            instance = MultiTapKeyListener(cap, autotext)
            MultiTapKeyListener._instances[offset] = instance
        return instance

    def getInputType(self):
        return BaseKeyListener._make_text_content_type(self._capitalize, self._auto_text)

    def onKeyDown(self, view, content, key_code, event):
        KeyEvent = _key_event()
        pref = TextKeyListener.getInstance().getPrefs(view.getContext()) if view is not None else 0
        first = Selection.getSelectionStart(content)
        second = Selection.getSelectionEnd(content)
        selection_start = min(first, second)
        selection_end = max(first, second)
        active_start = content.getSpanStart(_ACTIVE)
        active_end = content.getSpanEnd(_ACTIVE)
        record = ((content.getSpanFlags(_ACTIVE) & Spanned.SPAN_USER) & 0xffffffff) >> Spanned.SPAN_USER_SHIFT
        if active_start == selection_start and active_end == selection_end and selection_end - selection_start == 1 and 0 <= record < len(_MULTI_TAP_RECORDS):
            if key_code == KeyEvent.KEYCODE_STAR:
                current = char_at(content, selection_start)
                if Character.isLowerCase(current):
                    content.replace(selection_start, selection_end, current.upper())
                    MultiTapKeyListener._remove_timeouts(content)
                    _timeout()(content)
                    return True
                if Character.isUpperCase(current):
                    content.replace(selection_start, selection_end, current.lower())
                    MultiTapKeyListener._remove_timeouts(content)
                    _timeout()(content)
                    return True
            if _record_index(key_code) == record:
                value = _MULTI_TAP_RECORDS[record][1]
                current = char_at(content, selection_start)
                index = value.find(current)
                if index >= 0:
                    index = (index + 1) % len(value)
                    content.replace(selection_start, selection_end, value, index, index + 1)
                    MultiTapKeyListener._remove_timeouts(content)
                    _timeout()(content)
                    return True
            record = _record_index(key_code)
            if record >= 0:
                Selection.setSelection(content, selection_end, selection_end)
                selection_start = selection_end
        else:
            record = _record_index(key_code)
        if record >= 0:
            value = _MULTI_TAP_RECORDS[record][1]
            offset = 0
            if (pref & _AUTO_CAP) and TextKeyListener.shouldCap(self._capitalize, content, selection_start):
                for index, character in enumerate(value):
                    if Character.isUpperCase(character):
                        offset = index
                        break
            if selection_start != selection_end:
                Selection.setSelection(content, selection_end)
            content.setSpan(_OLD_SEL_START, selection_start, selection_start, Spanned.SPAN_MARK_MARK)
            content.replace(selection_start, selection_end, value, offset, offset + 1)
            old_start = content.getSpanStart(_OLD_SEL_START)
            selection_end = Selection.getSelectionEnd(content)
            if selection_end != old_start:
                Selection.setSelection(content, old_start, selection_end)
                content.setSpan(_LAST_TYPED, old_start, selection_end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                content.setSpan(_ACTIVE, old_start, selection_end, jcollections._int32(Spanned.SPAN_EXCLUSIVE_EXCLUSIVE | (record << Spanned.SPAN_USER_SHIFT)))
            MultiTapKeyListener._remove_timeouts(content)
            _timeout()(content)
            if content.getSpanStart(self) < 0:
                for method in content.getSpans(0, content.length(), _span_class(KeyListener)):
                    content.removeSpan(method)
                content.setSpan(self, 0, content.length(), Spanned.SPAN_INCLUSIVE_INCLUSIVE)
            return True
        return BaseKeyListener.onKeyDown(self, view, content, key_code, event)

    def onSpanChanged(self, buffer, what, start, end, new_start, new_end):
        if what is Selection.SELECTION_END:
            buffer.removeSpan(_ACTIVE)
            MultiTapKeyListener._remove_timeouts(buffer)

    @staticmethod
    def _remove_timeouts(buffer):
        for timeout in buffer.getSpans(0, buffer.length(), _span_class(_timeout())):
            timeout.removeCallbacks(timeout)
            timeout._buffer = None
            buffer.removeSpan(timeout)

    def onSpanAdded(self, text, what, start, end):
        pass

    def onSpanRemoved(self, text, what, start, end):
        pass


@java_class('android.text.method.ReplacementTransformationMethod$ReplacementCharSequence')
class _ReplacementCharSequence(_TextUnits, GetChars):
    def __init__(self, source, original, replacement):
        self._source = source
        self._original = _accepted_string(original)
        self._replacement = _accepted_string(replacement)

    def _replace(self, character):
        result = character
        for index, original in enumerate(self._original):
            if result == original:
                result = self._replacement[index]
        return result

    def _unit_string(self):
        return ''.join(self._replace(character) for character in units(self._source))

    def length(self):
        return length(self._source)

    def charAt(self, index):
        return self._replace(char_at(self._source, index))

    def subSequence(self, start, end):
        buffer = [''] * (end - start)
        self.getChars(start, end, buffer, 0)
        return compose(''.join(buffer))

    def toString(self):
        size = self.length()
        buffer = [''] * size
        self.getChars(0, size, buffer, 0)
        return compose(''.join(buffer))

    def getChars(self, start, end, destination, offset):
        TextUtils.getChars(self._source, start, end, destination, offset)
        for index in range(offset, end - start + offset):
            destination[index] = self._replace(_char(destination[index]))


@java_class('android.text.method.ReplacementTransformationMethod$SpannedReplacementCharSequence')
class _SpannedReplacementCharSequence(_ReplacementCharSequence, Spanned):
    def __init__(self, source, original, replacement):
        _ReplacementCharSequence.__init__(self, source, original, replacement)
        self._spanned = source

    def subSequence(self, start, end):
        return SpannedString(self).subSequence(start, end)

    def getSpans(self, start, end, kind):
        return self._spanned.getSpans(start, end, kind)

    def getSpanStart(self, tag):
        return self._spanned.getSpanStart(tag)

    def getSpanEnd(self, tag):
        return self._spanned.getSpanEnd(tag)

    def getSpanFlags(self, tag):
        return self._spanned.getSpanFlags(tag)

    def nextSpanTransition(self, start, end, kind):
        return self._spanned.nextSpanTransition(start, end, kind)


@java_class('android.text.method.ReplacementTransformationMethod')
class ReplacementTransformationMethod(TransformationMethod):
    def getOriginal(self):
        raise _exc('java.lang.AbstractMethodError', 'getOriginal')

    def getReplacement(self):
        raise _exc('java.lang.AbstractMethodError', 'getReplacement')

    def getTransformation(self, source, view):
        original = self.getOriginal()
        replacement = self.getReplacement()
        if not isinstance(source, Editable):
            do_nothing = True
            for character in original:
                if TextUtils.indexOf(source, _char(character)) >= 0:
                    do_nothing = False
                    break
            if do_nothing:
                return source
            if not isinstance(source, Spannable):
                if isinstance(source, Spanned):
                    return SpannedString(_SpannedReplacementCharSequence(source, original, replacement))
                return _ReplacementCharSequence(source, original, replacement).toString()
        if isinstance(source, Spanned):
            return _SpannedReplacementCharSequence(source, original, replacement)
        return _ReplacementCharSequence(source, original, replacement)

    def onFocusChanged(self, view, source_text, focused, direction, previously_focused_rect):
        pass


@java_class('android.text.method.HideReturnsTransformationMethod')
class HideReturnsTransformationMethod(ReplacementTransformationMethod):
    _ORIGINAL = _char_array('\r')
    _REPLACEMENT = _char_array('\ufeff')
    _instance = None

    def getOriginal(self):
        return HideReturnsTransformationMethod._ORIGINAL

    def getReplacement(self):
        return HideReturnsTransformationMethod._REPLACEMENT

    @staticmethod
    def getInstance():
        if HideReturnsTransformationMethod._instance is None:
            HideReturnsTransformationMethod._instance = HideReturnsTransformationMethod()
        return HideReturnsTransformationMethod._instance


@java_class('android.text.method.SingleLineTransformationMethod')
class SingleLineTransformationMethod(ReplacementTransformationMethod):
    _ORIGINAL = _char_array('\n\r')
    _REPLACEMENT = _char_array(' \ufeff')
    _instance = None

    def getOriginal(self):
        return SingleLineTransformationMethod._ORIGINAL

    def getReplacement(self):
        return SingleLineTransformationMethod._REPLACEMENT

    @staticmethod
    def getInstance():
        if SingleLineTransformationMethod._instance is None:
            SingleLineTransformationMethod._instance = SingleLineTransformationMethod()
        return SingleLineTransformationMethod._instance


@java_class('android.text.method.AllCapsTransformationMethod')
class AllCapsTransformationMethod(TransformationMethod2):
    def __init__(self, context):
        self._enabled = False
        self._locale = context.getResources().getConfiguration().getLocales().get(0)

    def getTransformation(self, source, view):
        if not self._enabled:
            from onegram.emulation.android_util import Log
            Log.w('AllCapsTransformationMethod', 'Caller did not enable length changes; not transforming text')
            return source
        if source is None:
            return None
        locale = view.getTextLocale() if _is_text_view(view) else None
        if locale is None:
            locale = self._locale
        return TextUtils.toUpperCase(locale, source, isinstance(source, Spanned))

    def onFocusChanged(self, view, source_text, focused, direction, previously_focused_rect):
        pass

    def setLengthChangesAllowed(self, allow_length_changes):
        self._enabled = bool(allow_length_changes)


_DOT = '\u2022'


@java_class('android.text.method.PasswordTransformationMethod$PasswordCharSequence')
class _PasswordCharSequence(_TextUnits, GetChars):
    def __init__(self, source):
        self._source = source

    def _unit_string(self):
        size = self.length()
        buffer = [''] * size
        self.getChars(0, size, buffer, 0)
        return ''.join(buffer)

    def length(self):
        return length(self._source)

    def charAt(self, index):
        source = self._source
        if isinstance(source, Spanned):
            start = source.getSpanStart(_ACTIVE)
            end = source.getSpanEnd(_ACTIVE)
            if start <= index < end:
                return char_at(source, index)
            for visible in source.getSpans(0, source.length(), _span_class(_visible())):
                if source.getSpanStart(visible._transformer) >= 0:
                    start = source.getSpanStart(visible)
                    end = source.getSpanEnd(visible)
                    if start <= index < end:
                        return char_at(source, index)
        return _DOT

    def subSequence(self, start, end):
        buffer = [''] * (end - start)
        self.getChars(start, end, buffer, 0)
        return compose(''.join(buffer))

    def toString(self):
        return to_string(self.subSequence(0, self.length()))

    def getChars(self, start, end, destination, offset):
        source = self._source
        TextUtils.getChars(source, start, end, destination, offset)
        active_start = -1
        active_end = -1
        starts = []
        ends = []
        if isinstance(source, Spanned):
            active_start = source.getSpanStart(_ACTIVE)
            active_end = source.getSpanEnd(_ACTIVE)
            visible = source.getSpans(0, source.length(), _span_class(_visible()))
            starts = [0] * len(visible)
            ends = [0] * len(visible)
            for index, span in enumerate(visible):
                if source.getSpanStart(span._transformer) >= 0:
                    starts[index] = source.getSpanStart(span)
                    ends[index] = source.getSpanEnd(span)
        for index in range(start, end):
            if not (active_start <= index < active_end):
                shown = False
                for position in range(len(starts)):
                    if starts[position] <= index < ends[position]:
                        shown = True
                        break
                if not shown:
                    destination[index - start + offset] = _DOT


_visible_class = []


@functools.lru_cache(maxsize=1)
def _make_visible_class():
    Handler = _handler_class()
    Runnable = _runnable_class()

    @java_class('android.text.method.PasswordTransformationMethod$Visible')
    class Visible(Handler, UpdateLayout, Runnable):
        def __init__(self, text, transformer):
            from onegram.emulation.android_os import SystemClock
            Handler.__init__(self)
            self._text = text
            self._transformer = transformer
            self.postAtTime(self, SystemClock.uptimeMillis() + 1500)

        def run(self):
            self._text.removeSpan(self)

    return Visible


def _visible():
    if not _visible_class:
        _visible_class.append(_make_visible_class())
    return _visible_class[0]


_view_reference_class = []


@functools.lru_cache(maxsize=1)
def _make_view_reference_class():
    from onegram.emulation.java_lang import WeakReference

    @java_class('android.text.method.PasswordTransformationMethod$ViewReference')
    class ViewReference(WeakReference, NoCopySpan):
        pass

    return ViewReference


def _view_reference():
    if not _view_reference_class:
        _view_reference_class.append(_make_view_reference_class())
    return _view_reference_class[0]


def _remove_visible_spans(text):
    for span in text.getSpans(0, text.length(), _span_class(_visible())):
        text.removeSpan(span)


@java_class('android.text.method.PasswordTransformationMethod')
class PasswordTransformationMethod(TransformationMethod, TextWatcher):
    _instance = None

    def getTransformation(self, source, view):
        if isinstance(source, Spannable):
            ViewReference = _view_reference()
            for reference in source.getSpans(0, source.length(), _span_class(ViewReference)):
                source.removeSpan(reference)
            _remove_visible_spans(source)
            source.setSpan(ViewReference(view), 0, 0, Spanned.SPAN_POINT_POINT)
        return _PasswordCharSequence(source)

    @staticmethod
    def getInstance():
        if PasswordTransformationMethod._instance is None:
            PasswordTransformationMethod._instance = PasswordTransformationMethod()
        return PasswordTransformationMethod._instance

    def beforeTextChanged(self, text, start, count, after):
        pass

    def onTextChanged(self, text, start, before, count):
        if isinstance(text, Spannable):
            references = text.getSpans(0, length(text), _span_class(_view_reference()))
            if len(references) == 0:
                return
            view = None
            for reference in references:
                view = reference.get()
                if view is not None:
                    break
            if view is None:
                return
            pref = TextKeyListener.getInstance().getPrefs(view.getContext())
            if pref & _SHOW_PASSWORD:
                if count > 0:
                    _remove_visible_spans(text)
                    if count == 1:
                        text.setSpan(_visible()(text, self), start, start + count, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)

    def afterTextChanged(self, editable):
        pass

    def onFocusChanged(self, view, source_text, focused, direction, previously_focused_rect):
        if not focused and isinstance(source_text, Spannable):
            _remove_visible_spans(source_text)


_WINDOW_WIDTH = 50


@java_class('android.text.method.WordIterator')
class WordIterator(PositionIterator):
    def __init__(self, *locale):
        from onegram.emulation.java_locale import Locale
        from onegram.emulation.java_text_icu import BreakIterator
        if not locale:
            value = Locale.getDefault()
        elif jvm.find_class('android.icu.util.ULocale') is not None and jvm.find_class('android.icu.util.ULocale').isInstance(locale[0]):
            value = locale[0].toLocale()
        else:
            value = locale[0]
        self._iterator = BreakIterator.getWordInstance(value)
        self._start = 0
        self._end = 0
        self._sequence = None
        self._units = ''

    def setCharSequence(self, sequence, start, end):
        if 0 <= start and end <= length(sequence):
            self._sequence = sequence
            self._units = units(sequence)
            self._start = max(0, start - _WINDOW_WIDTH)
            self._end = min(len(self._units), end + _WINDOW_WIDTH)
            self._iterator.setText(compose(self._units[self._start:self._end]))
        else:
            raise _exc('java.lang.IndexOutOfBoundsException', 'input indexes are outside the CharSequence')

    def _absolute(self, offset):
        return offset if offset == _BREAK_DONE else offset + self._start

    def _following(self, offset):
        return self._absolute(self._iterator.following(offset - self._start))

    def _preceding(self, offset):
        return self._absolute(self._iterator.preceding(offset - self._start))

    def preceding(self, offset):
        self._check_offset_is_valid(offset)
        while True:
            offset = self._preceding(offset)
            if offset == _BREAK_DONE or self._is_on_letter_or_digit(offset):
                return offset

    def following(self, offset):
        self._check_offset_is_valid(offset)
        while True:
            offset = self._following(offset)
            if offset == _BREAK_DONE or self._is_after_letter_or_digit(offset):
                return offset

    def isBoundary(self, offset):
        self._check_offset_is_valid(offset)
        return self._iterator.isBoundary(offset - self._start)

    def nextBoundary(self, offset):
        self._check_offset_is_valid(offset)
        return self._following(offset)

    def prevBoundary(self, offset):
        self._check_offset_is_valid(offset)
        return self._preceding(offset)

    def getBeginning(self, offset):
        return self._beginning(offset, False)

    def getEnd(self, offset):
        return self._ending(offset, False)

    def getPrevWordBeginningOnTwoWordsBoundary(self, offset):
        return self._beginning(offset, True)

    def getNextWordEndOnTwoWordBoundary(self, offset):
        return self._ending(offset, True)

    def _beginning(self, offset, previous_on_two_words):
        self._check_offset_is_valid(offset)
        if self._is_on_letter_or_digit(offset):
            if self.isBoundary(offset) and (not self._is_after_letter_or_digit(offset) or not previous_on_two_words):
                return offset
            return self._preceding(offset)
        if self._is_after_letter_or_digit(offset):
            return self._preceding(offset)
        return _BREAK_DONE

    def _ending(self, offset, next_on_two_words):
        self._check_offset_is_valid(offset)
        if self._is_after_letter_or_digit(offset):
            if self.isBoundary(offset) and (not self._is_on_letter_or_digit(offset) or not next_on_two_words):
                return offset
            return self._following(offset)
        if self._is_on_letter_or_digit(offset):
            return self._following(offset)
        return _BREAK_DONE

    def getPunctuationBeginning(self, offset):
        self._check_offset_is_valid(offset)
        while offset != _BREAK_DONE and not self._is_punctuation_start_boundary(offset):
            offset = self.prevBoundary(offset)
        return offset

    def getPunctuationEnd(self, offset):
        self._check_offset_is_valid(offset)
        while offset != _BREAK_DONE and not self._is_punctuation_end_boundary(offset):
            offset = self.nextBoundary(offset)
        return offset

    def isAfterPunctuation(self, offset):
        if self._start < offset <= self._end:
            return TextUtils.isPunctuation(Character.codePointBefore(self._units, offset))
        return False

    def isOnPunctuation(self, offset):
        if self._start <= offset < self._end:
            return TextUtils.isPunctuation(Character.codePointAt(self._units, offset))
        return False

    @staticmethod
    def isMidWordPunctuation(locale, code_point):
        word_break = icu_int_property(code_point, UCHAR_WORD_BREAK)
        return word_break == _WB_MIDLETTER or word_break == _WB_MIDNUMLET or word_break == _WB_SINGLE_QUOTE

    def _is_punctuation_start_boundary(self, offset):
        return self.isOnPunctuation(offset) and not self.isAfterPunctuation(offset)

    def _is_punctuation_end_boundary(self, offset):
        return not self.isOnPunctuation(offset) and self.isAfterPunctuation(offset)

    def _is_after_letter_or_digit(self, offset):
        if self._start < offset <= self._end:
            return Character.isLetterOrDigit(Character.codePointBefore(self._units, offset))
        return False

    def _is_on_letter_or_digit(self, offset):
        if self._start <= offset < self._end:
            return Character.isLetterOrDigit(Character.codePointAt(self._units, offset))
        return False

    def _check_offset_is_valid(self, offset):
        if not (self._start <= offset <= self._end):
            raise _exc('java.lang.IllegalArgumentException', 'Invalid offset: %d. Valid range is [%d, %d]' % (offset, self._start, self._end))


@java_class('android.text.WordSegmentFinder')
class WordSegmentFinder(SegmentFinder):
    def __init__(self, text, locale_or_iterator):
        self._text = text
        if isinstance(locale_or_iterator, WordIterator):
            self._word_iterator = locale_or_iterator
        else:
            self._word_iterator = WordIterator(locale_or_iterator)
            self._word_iterator.setCharSequence(text, 0, length(text))

    def _is_whitespace(self, index):
        return Character.isWhitespace(char_at(self._text, index))

    def previousStartBoundary(self, offset):
        boundary = offset
        while True:
            boundary = self._word_iterator.prevBoundary(boundary)
            if boundary == _BREAK_DONE:
                return SegmentFinder.DONE
            if not self._is_whitespace(boundary):
                return boundary

    def previousEndBoundary(self, offset):
        boundary = offset
        while True:
            boundary = self._word_iterator.prevBoundary(boundary)
            if boundary == _BREAK_DONE or boundary == 0:
                return SegmentFinder.DONE
            if not self._is_whitespace(boundary - 1):
                return boundary

    def nextStartBoundary(self, offset):
        boundary = offset
        while True:
            boundary = self._word_iterator.nextBoundary(boundary)
            if boundary == _BREAK_DONE or boundary == length(self._text):
                return SegmentFinder.DONE
            if not self._is_whitespace(boundary):
                return boundary

    def nextEndBoundary(self, offset):
        boundary = offset
        while True:
            boundary = self._word_iterator.nextBoundary(boundary)
            if boundary == _BREAK_DONE:
                return SegmentFinder.DONE
            if not self._is_whitespace(boundary - 1):
                return boundary


@java_class('android.text.GraphemeClusterSegmentFinder')
class GraphemeClusterSegmentFinder(SegmentFinder):
    def __init__(self, text, text_paint):
        from onegram.emulation.android_graphics_text_props import is_grapheme_break
        size = length(text)
        characters = units(text)
        advances = jvm.array_type('float')([0.0] * size)
        text_paint.getTextWidths(_char_array(characters), 0, size, advances)
        self._is_grapheme_break = [is_grapheme_break(advances, characters, 0, size, offset) for offset in range(size)]

    def _previous_boundary(self, offset):
        if offset <= 0:
            return SegmentFinder.DONE
        while True:
            offset -= 1
            if not (offset > 0 and not self._is_grapheme_break[offset]):
                return offset

    def _next_boundary(self, offset):
        size = len(self._is_grapheme_break)
        if offset >= size:
            return SegmentFinder.DONE
        while True:
            offset += 1
            if not (offset < size and not self._is_grapheme_break[offset]):
                return offset

    def previousStartBoundary(self, offset):
        return self._previous_boundary(offset)

    def previousEndBoundary(self, offset):
        if offset == 0:
            return SegmentFinder.DONE
        boundary = self._previous_boundary(offset)
        if boundary == SegmentFinder.DONE or self._previous_boundary(boundary) == SegmentFinder.DONE:
            return SegmentFinder.DONE
        return boundary

    def nextStartBoundary(self, offset):
        if offset == len(self._is_grapheme_break):
            return SegmentFinder.DONE
        boundary = self._next_boundary(offset)
        if boundary == SegmentFinder.DONE or self._next_boundary(boundary) == SegmentFinder.DONE:
            return SegmentFinder.DONE
        return boundary

    def nextEndBoundary(self, offset):
        return self._next_boundary(offset)


def _view_constant(name):
    return getattr(_view(), name)


@java_class('android.text.method.BaseMovementMethod')
class BaseMovementMethod(MovementMethod):
    def canSelectArbitrarily(self):
        return False

    def initialize(self, widget, text):
        pass

    def onKeyDown(self, widget, text, key_code, event):
        movement_meta_state = self.getMovementMetaState(text, event)
        handled = self.handleMovementKey(widget, text, key_code, movement_meta_state, event)
        if handled:
            MetaKeyKeyListener.adjustMetaAfterKeypress(text)
            MetaKeyKeyListener.resetLockedMeta(text)
        return handled

    def onKeyOther(self, widget, text, event):
        KeyEvent = _key_event()
        movement_meta_state = self.getMovementMetaState(text, event)
        key_code = event.getKeyCode()
        if key_code != KeyEvent.KEYCODE_UNKNOWN and event.getAction() == KeyEvent.ACTION_MULTIPLE:
            handled = False
            for _index in range(event.getRepeatCount()):
                if not self.handleMovementKey(widget, text, key_code, movement_meta_state, event):
                    break
                handled = True
            if handled:
                MetaKeyKeyListener.adjustMetaAfterKeypress(text)
                MetaKeyKeyListener.resetLockedMeta(text)
            return handled
        return False

    def onKeyUp(self, widget, text, key_code, event):
        return False

    def onTakeFocus(self, widget, text, direction):
        pass

    def onTouchEvent(self, widget, text, event):
        return False

    def onTrackballEvent(self, widget, text, event):
        return False

    def onGenericMotionEvent(self, widget, text, event):
        import math
        InputDevice = _android('android.view.InputDevice')
        MotionEvent = _motion_event()
        if event.getSource() & InputDevice.SOURCE_CLASS_POINTER:
            if event.getAction() == MotionEvent.ACTION_SCROLL:
                if event.getMetaState() & _key_event().META_SHIFT_ON:
                    vertical = 0.0
                    horizontal = event.getAxisValue(MotionEvent.AXIS_VSCROLL)
                else:
                    vertical = -event.getAxisValue(MotionEvent.AXIS_VSCROLL)
                    horizontal = event.getAxisValue(MotionEvent.AXIS_HSCROLL)
                handled = False
                if horizontal < 0:
                    handled |= bool(self.scrollLeft(widget, text, int(math.ceil(-horizontal))))
                elif horizontal > 0:
                    handled |= bool(self.scrollRight(widget, text, int(math.ceil(horizontal))))
                if vertical < 0:
                    handled |= bool(self.scrollUp(widget, text, int(math.ceil(-vertical))))
                elif vertical > 0:
                    handled |= bool(self.scrollDown(widget, text, int(math.ceil(vertical))))
                return handled
        return False

    def getMovementMetaState(self, buffer, event):
        KeyEvent = _key_event()
        meta_state = MetaKeyKeyListener.getMetaState(buffer, event) & ~(_META_ALT_LOCKED | _META_SYM_LOCKED)
        return KeyEvent.normalizeMetaState(meta_state) & ~KeyEvent.META_SHIFT_MASK

    def handleMovementKey(self, widget, buffer, key_code, movement_meta_state, event):
        KeyEvent = _key_event()
        none = KeyEvent.metaStateHasNoModifiers(movement_meta_state)
        ctrl = KeyEvent.metaStateHasModifiers(movement_meta_state, KeyEvent.META_CTRL_ON)
        alt = KeyEvent.metaStateHasModifiers(movement_meta_state, KeyEvent.META_ALT_ON)
        if key_code == KeyEvent.KEYCODE_DPAD_LEFT:
            if none:
                return self.left(widget, buffer)
            if ctrl:
                return self.leftWord(widget, buffer)
            if alt:
                return self.lineStart(widget, buffer)
        elif key_code == KeyEvent.KEYCODE_DPAD_RIGHT:
            if none:
                return self.right(widget, buffer)
            if ctrl:
                return self.rightWord(widget, buffer)
            if alt:
                return self.lineEnd(widget, buffer)
        elif key_code == KeyEvent.KEYCODE_DPAD_UP:
            if none:
                return self.up(widget, buffer)
            if alt:
                return self.top(widget, buffer)
            if ctrl:
                return self.previousParagraph(widget, buffer)
        elif key_code == KeyEvent.KEYCODE_DPAD_DOWN:
            if none:
                return self.down(widget, buffer)
            if alt:
                return self.bottom(widget, buffer)
            if ctrl:
                return self.nextParagraph(widget, buffer)
        elif key_code == KeyEvent.KEYCODE_PAGE_UP:
            if none:
                return self.pageUp(widget, buffer)
            if alt:
                return self.top(widget, buffer)
        elif key_code == KeyEvent.KEYCODE_PAGE_DOWN:
            if none:
                return self.pageDown(widget, buffer)
            if alt:
                return self.bottom(widget, buffer)
        elif key_code == KeyEvent.KEYCODE_MOVE_HOME:
            if none:
                return self.home(widget, buffer)
            if ctrl:
                return self.top(widget, buffer)
        elif key_code == KeyEvent.KEYCODE_MOVE_END:
            if none:
                return self.end(widget, buffer)
            if ctrl:
                return self.bottom(widget, buffer)
        return False

    def left(self, widget, buffer):
        return False

    def right(self, widget, buffer):
        return False

    def up(self, widget, buffer):
        return False

    def down(self, widget, buffer):
        return False

    def pageUp(self, widget, buffer):
        return False

    def pageDown(self, widget, buffer):
        return False

    def top(self, widget, buffer):
        return False

    def bottom(self, widget, buffer):
        return False

    def lineStart(self, widget, buffer):
        return False

    def lineEnd(self, widget, buffer):
        return False

    def leftWord(self, widget, buffer):
        return False

    def rightWord(self, widget, buffer):
        return False

    def home(self, widget, buffer):
        return False

    def end(self, widget, buffer):
        return False

    def previousParagraph(self, widget, buffer):
        return False

    def nextParagraph(self, widget, buffer):
        return False

    @staticmethod
    def _top_line(widget):
        return widget.getLayout().getLineForVertical(widget.getScrollY())

    @staticmethod
    def _bottom_line(widget):
        return widget.getLayout().getLineForVertical(widget.getScrollY() + BaseMovementMethod._inner_height(widget))

    @staticmethod
    def _inner_width(widget):
        return widget.getWidth() - widget.getTotalPaddingLeft() - widget.getTotalPaddingRight()

    @staticmethod
    def _inner_height(widget):
        return widget.getHeight() - widget.getTotalPaddingTop() - widget.getTotalPaddingBottom()

    @staticmethod
    def _character_width(widget):
        import math
        return int(math.ceil(widget.getPaint().getFontSpacing()))

    @staticmethod
    def _scroll_bounds_left(widget):
        import math
        layout = widget.getLayout()
        top_line = BaseMovementMethod._top_line(widget)
        bottom_line = BaseMovementMethod._bottom_line(widget)
        if top_line > bottom_line:
            return 0
        left = _INT_MAX
        for line in range(top_line, bottom_line + 1):
            left = min(left, int(math.floor(layout.getLineLeft(line))))
        return left

    @staticmethod
    def _scroll_bounds_right(widget):
        import math
        layout = widget.getLayout()
        top_line = BaseMovementMethod._top_line(widget)
        bottom_line = BaseMovementMethod._bottom_line(widget)
        if top_line > bottom_line:
            return 0
        right = _INT_MIN
        for line in range(top_line, bottom_line + 1):
            right = max(right, int(math.ceil(layout.getLineRight(line))))
        return right

    def scrollLeft(self, widget, buffer, amount):
        minimum = BaseMovementMethod._scroll_bounds_left(widget)
        scroll_x = widget.getScrollX()
        if scroll_x > minimum:
            scroll_x = max(scroll_x - BaseMovementMethod._character_width(widget) * amount, minimum)
            widget.scrollTo(scroll_x, widget.getScrollY())
            return True
        return False

    def scrollRight(self, widget, buffer, amount):
        maximum = BaseMovementMethod._scroll_bounds_right(widget) - BaseMovementMethod._inner_width(widget)
        scroll_x = widget.getScrollX()
        if scroll_x < maximum:
            scroll_x = min(scroll_x + BaseMovementMethod._character_width(widget) * amount, maximum)
            widget.scrollTo(scroll_x, widget.getScrollY())
            return True
        return False

    def scrollUp(self, widget, buffer, amount):
        layout = widget.getLayout()
        top = widget.getScrollY()
        top_line = layout.getLineForVertical(top)
        if layout.getLineTop(top_line) == top:
            top_line -= 1
        if top_line >= 0:
            top_line = max(top_line - amount + 1, 0)
            Touch.scrollTo(widget, layout, widget.getScrollX(), layout.getLineTop(top_line))
            return True
        return False

    def scrollDown(self, widget, buffer, amount):
        layout = widget.getLayout()
        inner_height = BaseMovementMethod._inner_height(widget)
        bottom = widget.getScrollY() + inner_height
        bottom_line = layout.getLineForVertical(bottom)
        if layout.getLineTop(bottom_line + 1) < bottom + 1:
            bottom_line += 1
        limit = layout.getLineCount() - 1
        if bottom_line <= limit:
            bottom_line = min(bottom_line + amount - 1, limit)
            Touch.scrollTo(widget, layout, widget.getScrollX(), layout.getLineTop(bottom_line + 1) - inner_height)
            return True
        return False

    def scrollPageUp(self, widget, buffer):
        layout = widget.getLayout()
        top = widget.getScrollY() - BaseMovementMethod._inner_height(widget)
        top_line = layout.getLineForVertical(top)
        if top_line >= 0:
            Touch.scrollTo(widget, layout, widget.getScrollX(), layout.getLineTop(top_line))
            return True
        return False

    def scrollPageDown(self, widget, buffer):
        layout = widget.getLayout()
        inner_height = BaseMovementMethod._inner_height(widget)
        bottom = widget.getScrollY() + inner_height + inner_height
        bottom_line = layout.getLineForVertical(bottom)
        if bottom_line <= layout.getLineCount() - 1:
            Touch.scrollTo(widget, layout, widget.getScrollX(), layout.getLineTop(bottom_line + 1) - inner_height)
            return True
        return False

    def scrollTop(self, widget, buffer):
        layout = widget.getLayout()
        if BaseMovementMethod._top_line(widget) >= 0:
            Touch.scrollTo(widget, layout, widget.getScrollX(), layout.getLineTop(0))
            return True
        return False

    def scrollBottom(self, widget, buffer):
        layout = widget.getLayout()
        line_count = layout.getLineCount()
        if BaseMovementMethod._bottom_line(widget) <= line_count - 1:
            Touch.scrollTo(widget, layout, widget.getScrollX(), layout.getLineTop(line_count) - BaseMovementMethod._inner_height(widget))
            return True
        return False

    def scrollLineStart(self, widget, buffer):
        minimum = BaseMovementMethod._scroll_bounds_left(widget)
        if widget.getScrollX() > minimum:
            widget.scrollTo(minimum, widget.getScrollY())
            return True
        return False

    def scrollLineEnd(self, widget, buffer):
        maximum = BaseMovementMethod._scroll_bounds_right(widget) - BaseMovementMethod._inner_width(widget)
        if widget.getScrollX() < maximum:
            widget.scrollTo(maximum, widget.getScrollY())
            return True
        return False


@java_class('android.text.method.Touch$DragState')
class _DragState(NoCopySpan):
    def __init__(self, x, y, scroll_x, scroll_y):
        self.mX = x
        self.mY = y
        self.mScrollX = scroll_x
        self.mScrollY = scroll_y
        self.mFarEnough = False
        self.mUsed = False


@java_class('android.text.method.Touch')
class Touch(JavaObject):
    def __init__(self):
        raise _exc('java.lang.IllegalAccessError', 'android.text.method.Touch')

    @staticmethod
    def scrollTo(widget, layout, x, y):
        from onegram.emulation.android_text_layout import Alignment
        horizontal_padding = widget.getTotalPaddingLeft() + widget.getTotalPaddingRight()
        available_width = widget.getWidth() - horizontal_padding
        top = layout.getLineForVertical(y)
        alignment = layout.getParagraphAlignment(top)
        ltr = layout.getParagraphDirection(top) > 0
        if widget.getHorizontallyScrolling():
            vertical_padding = widget.getTotalPaddingTop() + widget.getTotalPaddingBottom()
            bottom = layout.getLineForVertical(y + widget.getHeight() - vertical_padding)
            left = _INT_MAX
            right = 0
            for line in range(top, bottom + 1):
                left = int(min(left, layout.getLineLeft(line)))
                right = int(max(right, layout.getLineRight(line)))
        else:
            left = 0
            right = available_width
        actual_width = right - left
        if actual_width < available_width:
            if alignment is Alignment.ALIGN_CENTER:
                x = left - int((available_width - actual_width) / 2)
            elif (ltr and alignment is Alignment.ALIGN_OPPOSITE) or (not ltr and alignment is Alignment.ALIGN_NORMAL) or alignment is Alignment.ALIGN_RIGHT:
                x = left - (available_width - actual_width)
            else:
                x = left
        else:
            x = min(x, right - available_width)
            x = max(x, left)
        widget.scrollTo(x, y)

    @staticmethod
    def onTouchEvent(widget, buffer, event):
        MotionEvent = _motion_event()
        action = event.getActionMasked()
        if action == MotionEvent.ACTION_DOWN:
            for state in buffer.getSpans(0, buffer.length(), _span_class(_DragState)):
                buffer.removeSpan(state)
            buffer.setSpan(_DragState(event.getX(), event.getY(), widget.getScrollX(), widget.getScrollY()), 0, 0, Spanned.SPAN_MARK_MARK)
            return True
        if action == MotionEvent.ACTION_UP:
            states = buffer.getSpans(0, buffer.length(), _span_class(_DragState))
            for state in states:
                buffer.removeSpan(state)
            return len(states) > 0 and states[0].mUsed
        if action == MotionEvent.ACTION_MOVE:
            states = buffer.getSpans(0, buffer.length(), _span_class(_DragState))
            if len(states) > 0:
                state = states[0]
                if not state.mFarEnough:
                    slop = _android('android.view.ViewConfiguration').get(widget.getContext()).getScaledTouchSlop()
                    if abs(event.getX() - state.mX) >= slop or abs(event.getY() - state.mY) >= slop:
                        state.mFarEnough = True
                if state.mFarEnough:
                    state.mUsed = True
                    cap = ((event.getMetaState() & _key_event().META_SHIFT_ON) != 0
                           or MetaKeyKeyListener.getMetaState(buffer, _META_SHIFT_ON) == 1
                           or MetaKeyKeyListener.getMetaState(buffer, _META_SELECTING) != 0)
                    if cap:
                        dx = event.getX() - state.mX
                        dy = event.getY() - state.mY
                    else:
                        dx = state.mX - event.getX()
                        dy = state.mY - event.getY()
                    state.mX = event.getX()
                    state.mY = event.getY()
                    nx = widget.getScrollX() + int(dx)
                    ny = widget.getScrollY() + int(dy)
                    padding = widget.getTotalPaddingTop() + widget.getTotalPaddingBottom()
                    layout = widget.getLayout()
                    ny = min(ny, layout.getHeight() - (widget.getHeight() - padding))
                    ny = max(ny, 0)
                    old_x = widget.getScrollX()
                    old_y = widget.getScrollY()
                    Touch.scrollTo(widget, layout, nx, ny)
                    if old_x != widget.getScrollX() or old_y != widget.getScrollY():
                        widget.cancelLongPress()
                    return True
        return False

    @staticmethod
    def getInitialScrollX(widget, buffer):
        states = buffer.getSpans(0, buffer.length(), _span_class(_DragState))
        return states[0].mScrollX if len(states) > 0 else -1

    @staticmethod
    def getInitialScrollY(widget, buffer):
        states = buffer.getSpans(0, buffer.length(), _span_class(_DragState))
        return states[0].mScrollY if len(states) > 0 else -1


def _is_selecting(buffer):
    return (MetaKeyKeyListener.getMetaState(buffer, _META_SHIFT_ON) == 1 or MetaKeyKeyListener.getMetaState(buffer, _META_SELECTING) != 0)


def _current_line_top(buffer, layout):
    return layout.getLineTop(layout.getLineForOffset(Selection.getSelectionEnd(buffer)))


def _page_height(widget):
    from onegram.emulation.android_graphics_rect import Rect
    rect = Rect()
    return rect.height() if widget.getGlobalVisibleRect(rect) else 0


_LAST_TAP_DOWN = JavaObject()


@java_class('android.text.method.ArrowKeyMovementMethod')
class ArrowKeyMovementMethod(BaseMovementMethod):
    _instance = None

    def handleMovementKey(self, widget, buffer, key_code, movement_meta_state, event):
        KeyEvent = _key_event()
        if key_code == KeyEvent.KEYCODE_DPAD_CENTER and KeyEvent.metaStateHasNoModifiers(movement_meta_state):
            if (event.getAction() == KeyEvent.ACTION_DOWN and event.getRepeatCount() == 0
                    and MetaKeyKeyListener.getMetaState(buffer, _META_SELECTING, event) != 0):
                return widget.showContextMenu()
        return BaseMovementMethod.handleMovementKey(self, widget, buffer, key_code, movement_meta_state, event)

    def _selection_move(self, widget, buffer, extend, move):
        if widget.isOffsetMappingAvailable():
            return False
        layout = widget.getLayout()
        if _is_selecting(buffer):
            return extend(buffer, layout)
        return move(buffer, layout)

    def left(self, widget, buffer):
        return self._selection_move(widget, buffer, Selection.extendLeft, Selection.moveLeft)

    def right(self, widget, buffer):
        return self._selection_move(widget, buffer, Selection.extendRight, Selection.moveRight)

    def up(self, widget, buffer):
        return self._selection_move(widget, buffer, Selection.extendUp, Selection.moveUp)

    def down(self, widget, buffer):
        return self._selection_move(widget, buffer, Selection.extendDown, Selection.moveDown)

    def _page(self, widget, buffer, direction):
        if widget.isOffsetMappingAvailable():
            return False
        layout = widget.getLayout()
        selecting = _is_selecting(buffer)
        target_y = _current_line_top(buffer, layout) + direction * _page_height(widget)
        handled = False
        while True:
            previous_selection_end = Selection.getSelectionEnd(buffer)
            if direction < 0:
                if selecting:
                    Selection.extendUp(buffer, layout)
                else:
                    Selection.moveUp(buffer, layout)
            else:
                if selecting:
                    Selection.extendDown(buffer, layout)
                else:
                    Selection.moveDown(buffer, layout)
            if Selection.getSelectionEnd(buffer) == previous_selection_end:
                break
            handled = True
            top = _current_line_top(buffer, layout)
            if (direction < 0 and top <= target_y) or (direction > 0 and top >= target_y):
                break
        return handled

    def pageUp(self, widget, buffer):
        return self._page(widget, buffer, -1)

    def pageDown(self, widget, buffer):
        return self._page(widget, buffer, 1)

    def top(self, widget, buffer):
        if _is_selecting(buffer):
            Selection.extendSelection(buffer, 0)
        else:
            Selection.setSelection(buffer, 0)
        return True

    def bottom(self, widget, buffer):
        if _is_selecting(buffer):
            Selection.extendSelection(buffer, buffer.length())
        else:
            Selection.setSelection(buffer, buffer.length())
        return True

    def lineStart(self, widget, buffer):
        return self._selection_move(widget, buffer, Selection.extendToLeftEdge, Selection.moveToLeftEdge)

    def lineEnd(self, widget, buffer):
        return self._selection_move(widget, buffer, Selection.extendToRightEdge, Selection.moveToRightEdge)

    def leftWord(self, widget, buffer):
        selection_end = widget.getSelectionEnd()
        word_iterator = widget.getWordIterator()
        word_iterator.setCharSequence(buffer, selection_end, selection_end)
        return Selection.moveToPreceding(buffer, word_iterator, _is_selecting(buffer))

    def rightWord(self, widget, buffer):
        selection_end = widget.getSelectionEnd()
        word_iterator = widget.getWordIterator()
        word_iterator.setCharSequence(buffer, selection_end, selection_end)
        return Selection.moveToFollowing(buffer, word_iterator, _is_selecting(buffer))

    def home(self, widget, buffer):
        return self.lineStart(widget, buffer)

    def end(self, widget, buffer):
        return self.lineEnd(widget, buffer)

    def previousParagraph(self, widget, buffer):
        if widget.isOffsetMappingAvailable():
            return False
        layout = widget.getLayout()
        if _is_selecting(buffer):
            return Selection.extendToParagraphStart(buffer)
        return Selection.moveToParagraphStart(buffer, layout)

    def nextParagraph(self, widget, buffer):
        if widget.isOffsetMappingAvailable():
            return False
        layout = widget.getLayout()
        if _is_selecting(buffer):
            return Selection.extendToParagraphEnd(buffer)
        return Selection.moveToParagraphEnd(buffer, layout)

    def onTouchEvent(self, widget, buffer, event):
        MotionEvent = _motion_event()
        initial_scroll_x = -1
        initial_scroll_y = -1
        action = event.getAction()
        if action == MotionEvent.ACTION_UP:
            initial_scroll_x = Touch.getInitialScrollX(widget, buffer)
            initial_scroll_y = Touch.getInitialScrollY(widget, buffer)
        was_touch_selecting = _is_selecting(buffer)
        handled = Touch.onTouchEvent(widget, buffer, event)
        if widget.didTouchFocusSelect():
            return handled
        if action == MotionEvent.ACTION_DOWN:
            if _is_selecting(buffer):
                if not widget.isFocused():
                    if not widget.requestFocus():
                        return handled
                offset = widget.getOffsetForPosition(event.getX(), event.getY())
                buffer.setSpan(_LAST_TAP_DOWN, offset, offset, Spanned.SPAN_POINT_POINT)
                widget.getParent().requestDisallowInterceptTouchEvent(True)
        elif widget.isFocused():
            if action == MotionEvent.ACTION_MOVE:
                if _is_selecting(buffer) and handled:
                    start_offset = buffer.getSpanStart(_LAST_TAP_DOWN)
                    widget.cancelLongPress()
                    offset = widget.getOffsetForPosition(event.getX(), event.getY())
                    Selection.setSelection(buffer, min(start_offset, offset), max(start_offset, offset))
                    return True
            elif action == MotionEvent.ACTION_UP:
                if ((initial_scroll_y >= 0 and initial_scroll_y != widget.getScrollY())
                        or (initial_scroll_x >= 0 and initial_scroll_x != widget.getScrollX())):
                    widget.moveCursorToVisibleOffset()
                    return True
                if was_touch_selecting:
                    start_offset = buffer.getSpanStart(_LAST_TAP_DOWN)
                    end_offset = widget.getOffsetForPosition(event.getX(), event.getY())
                    Selection.setSelection(buffer, min(start_offset, end_offset), max(start_offset, end_offset))
                    buffer.removeSpan(_LAST_TAP_DOWN)
                MetaKeyKeyListener.adjustMetaAfterKeypress(buffer)
                MetaKeyKeyListener.resetLockedMeta(buffer)
                return True
        return handled

    def canSelectArbitrarily(self):
        return True

    def initialize(self, widget, text):
        Selection.setSelection(text, 0)

    def onTakeFocus(self, view, text, direction):
        if direction & (_view_constant('FOCUS_FORWARD') | _view_constant('FOCUS_DOWN')):
            if view.getLayout() is None:
                Selection.setSelection(text, text.length())
        else:
            Selection.setSelection(text, text.length())

    @staticmethod
    def getInstance():
        if ArrowKeyMovementMethod._instance is None:
            ArrowKeyMovementMethod._instance = ArrowKeyMovementMethod()
        return ArrowKeyMovementMethod._instance


@java_class('android.text.method.ScrollingMovementMethod')
class ScrollingMovementMethod(BaseMovementMethod):
    _instance = None

    def left(self, widget, buffer):
        return self.scrollLeft(widget, buffer, 1)

    def right(self, widget, buffer):
        return self.scrollRight(widget, buffer, 1)

    def up(self, widget, buffer):
        return self.scrollUp(widget, buffer, 1)

    def down(self, widget, buffer):
        return self.scrollDown(widget, buffer, 1)

    def pageUp(self, widget, buffer):
        return self.scrollPageUp(widget, buffer)

    def pageDown(self, widget, buffer):
        return self.scrollPageDown(widget, buffer)

    def top(self, widget, buffer):
        return self.scrollTop(widget, buffer)

    def bottom(self, widget, buffer):
        return self.scrollBottom(widget, buffer)

    def lineStart(self, widget, buffer):
        return self.scrollLineStart(widget, buffer)

    def lineEnd(self, widget, buffer):
        return self.scrollLineEnd(widget, buffer)

    def home(self, widget, buffer):
        return self.top(widget, buffer)

    def end(self, widget, buffer):
        return self.bottom(widget, buffer)

    def onTouchEvent(self, widget, buffer, event):
        return Touch.onTouchEvent(widget, buffer, event)

    def onTakeFocus(self, widget, text, direction):
        layout = widget.getLayout()
        if layout is not None and direction & _view_constant('FOCUS_FORWARD'):
            widget.scrollTo(widget.getScrollX(), layout.getLineTop(0))
        if layout is not None and direction & _view_constant('FOCUS_BACKWARD'):
            padding = widget.getTotalPaddingTop() + widget.getTotalPaddingBottom()
            line = layout.getLineCount() - 1
            widget.scrollTo(widget.getScrollX(), layout.getLineTop(line + 1) - (widget.getHeight() - padding))

    @staticmethod
    def getInstance():
        if ScrollingMovementMethod._instance is None:
            ScrollingMovementMethod._instance = ScrollingMovementMethod()
        return ScrollingMovementMethod._instance


_CLICK = 1
_UP = 2
_DOWN = 3
_HIDE_FLOATING_TOOLBAR_DELAY_MS = 200
_BUILD_VERSION_CODES_P = 28
_FROM_BELOW = NoCopySpanConcrete()


def _text_link_span_class():
    return jvm.find_class('android.view.textclassifier.TextLinks$TextLinkSpan')


def _click_link(link, widget, invocation_method_name):
    text_link_span = _text_link_span_class()
    if text_link_span is not None and text_link_span.isInstance(link):
        link.onClick(widget, getattr(text_link_span._python_class, invocation_method_name))
    else:
        link.onClick(widget)


@java_class('android.text.method.LinkMovementMethod')
class LinkMovementMethod(ScrollingMovementMethod):
    _instance = None

    def canSelectArbitrarily(self):
        return True

    def handleMovementKey(self, widget, buffer, key_code, movement_meta_state, event):
        KeyEvent = _key_event()
        if key_code == KeyEvent.KEYCODE_DPAD_CENTER or key_code == KeyEvent.KEYCODE_ENTER:
            if KeyEvent.metaStateHasNoModifiers(movement_meta_state):
                if event.getAction() == KeyEvent.ACTION_DOWN and event.getRepeatCount() == 0 and self._action(_CLICK, widget, buffer):
                    return True
        return ScrollingMovementMethod.handleMovementKey(self, widget, buffer, key_code, movement_meta_state, event)

    def up(self, widget, buffer):
        if self._action(_UP, widget, buffer):
            return True
        return ScrollingMovementMethod.up(self, widget, buffer)

    def down(self, widget, buffer):
        if self._action(_DOWN, widget, buffer):
            return True
        return ScrollingMovementMethod.down(self, widget, buffer)

    def left(self, widget, buffer):
        if self._action(_UP, widget, buffer):
            return True
        return ScrollingMovementMethod.left(self, widget, buffer)

    def right(self, widget, buffer):
        if self._action(_DOWN, widget, buffer):
            return True
        return ScrollingMovementMethod.right(self, widget, buffer)

    def _action(self, what, widget, buffer):
        layout = widget.getLayout()
        if widget.isOffsetMappingAvailable():
            return False
        padding = widget.getTotalPaddingTop() + widget.getTotalPaddingBottom()
        area_top = widget.getScrollY()
        area_bottom = area_top + widget.getHeight() - padding
        line_top = layout.getLineForVertical(area_top)
        line_bottom = layout.getLineForVertical(area_bottom)
        first = layout.getLineStart(line_top)
        last = layout.getLineEnd(line_bottom)
        candidates = buffer.getSpans(first, last, _span_class(ClickableSpan))
        a = Selection.getSelectionStart(buffer)
        b = Selection.getSelectionEnd(buffer)
        selection_start = min(a, b)
        selection_end = max(a, b)
        if selection_start < 0:
            if buffer.getSpanStart(_FROM_BELOW) >= 0:
                selection_start = selection_end = buffer.length()
        if selection_start > last:
            selection_start = selection_end = _INT_MAX
        if selection_end < first:
            selection_start = selection_end = -1
        if what == _CLICK:
            if selection_start == selection_end:
                return False
            links = buffer.getSpans(selection_start, selection_end, _span_class(ClickableSpan))
            if len(links) != 1:
                return False
            _click_link(links[0], widget, 'INVOCATION_METHOD_KEYBOARD')
        elif what == _UP:
            best_start = -1
            best_end = -1
            for candidate in candidates:
                end = buffer.getSpanEnd(candidate)
                if end < selection_end or selection_start == selection_end:
                    if end > best_end:
                        best_start = buffer.getSpanStart(candidate)
                        best_end = end
            if best_start >= 0:
                Selection.setSelection(buffer, best_end, best_start)
                return True
        elif what == _DOWN:
            best_start = _INT_MAX
            best_end = _INT_MAX
            for candidate in candidates:
                start = buffer.getSpanStart(candidate)
                if start > selection_start or selection_start == selection_end:
                    if start < best_start:
                        best_start = start
                        best_end = buffer.getSpanEnd(candidate)
            if best_end < _INT_MAX:
                Selection.setSelection(buffer, best_start, best_end)
                return True
        return False

    def onTouchEvent(self, widget, buffer, event):
        MotionEvent = _motion_event()
        action = event.getAction()
        if action == MotionEvent.ACTION_UP or action == MotionEvent.ACTION_DOWN:
            x = int(event.getX())
            y = int(event.getY())
            x -= widget.getTotalPaddingLeft()
            y -= widget.getTotalPaddingTop()
            x += widget.getScrollX()
            y += widget.getScrollY()
            layout = widget.getLayout()
            line = layout.getLineForVertical(y)
            offset = layout.getOffsetForHorizontal(line, x)
            links = buffer.getSpans(offset, offset, _span_class(ClickableSpan))
            if len(links) != 0:
                link = links[0]
                if action == MotionEvent.ACTION_UP:
                    _click_link(link, widget, 'INVOCATION_METHOD_TOUCH')
                else:
                    if widget.getContext().getApplicationInfo().targetSdkVersion >= _BUILD_VERSION_CODES_P:
                        widget.hideFloatingToolbar(_HIDE_FLOATING_TOOLBAR_DELAY_MS)
                    Selection.setSelection(buffer, buffer.getSpanStart(link), buffer.getSpanEnd(link))
                return True
            Selection.removeSelection(buffer)
        return ScrollingMovementMethod.onTouchEvent(self, widget, buffer, event)

    def initialize(self, widget, text):
        Selection.removeSelection(text)
        text.removeSpan(_FROM_BELOW)

    def onTakeFocus(self, view, text, direction):
        Selection.removeSelection(text)
        if direction & _view_constant('FOCUS_BACKWARD'):
            text.setSpan(_FROM_BELOW, 0, 0, Spanned.SPAN_POINT_POINT)
        else:
            text.removeSpan(_FROM_BELOW)

    @staticmethod
    def getInstance():
        if LinkMovementMethod._instance is None:
            LinkMovementMethod._instance = LinkMovementMethod()
        return LinkMovementMethod._instance
