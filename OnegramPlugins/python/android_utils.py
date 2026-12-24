from typing import Any, Callable

from onegram import execution, scope

with execution.engine_initialization():
    from onegram.emulation.android_view import OnClickListener as _JOnClickListener, OnLongClickListener as _JOnLongClickListener
    from onegram.emulation.java_lang_core import Runnable as _JRunnable

__all__ = ('R', 'OnClickListener', 'OnLongClickListener', 'run_on_ui_thread', 'log', 'copy_to_clipboard')


class _R(_JRunnable):
    def __init__(self, function: Callable[[], Any]):
        if not callable(function):
            raise TypeError('R() expects a callable')
        self._function = function
        self._scope = scope.capture()

    def run(self):
        self._scope.copy().run(self._function)

    def __call__(self):
        self.run()

    def __repr__(self):
        return 'R(%r)' % (self._function,)


def R(function: Callable[[], Any]) -> _R:
    return _R(function)


class OnClickListener(_JOnClickListener):
    def __init__(self, function: Callable[[Any], Any]):
        if not callable(function):
            raise TypeError('OnClickListener() expects a callable')
        self._function = function
        self._scope = scope.capture()

    def onClick(self, view):
        self._scope.copy().run(self._function, view)


class OnLongClickListener(_JOnLongClickListener):
    def __init__(self, function: Callable[[Any], bool]):
        if not callable(function):
            raise TypeError('OnLongClickListener() expects a callable')
        self._function = function
        self._scope = scope.capture()

    def onLongClick(self, view):
        return bool(self._scope.copy().run(self._function, view))


def _void_callback(function):
    context = scope.capture()

    def callback(*arguments):
        context.copy().run(function)
    return callback


def run_on_ui_thread(function: Callable[[], Any], delay: int = 0):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    runnable = function if isinstance(function, _JRunnable) else R(function)
    AndroidUtilities.runOnUIThread(runnable, int(delay or 0))
    return runnable


def log(data: Any):
    from onegram import sink
    import log_utils
    if data is None or isinstance(data, (str, int, float, bool)):
        text = str(data)
    else:
        text = log_utils.dump(data)
    record = scope.current_plugin()
    tag = 'plugin.' + record.id if record is not None else 'pysdk'
    sink.write(3, tag, text)


def copy_to_clipboard(text: str) -> bool:
    from onegram.emulation.telegram_messenger import AndroidUtilities
    copied = AndroidUtilities.addToClipboard(str(text))
    if copied and AndroidUtilities.shouldShowClipboardToast():
        from ui.bulletin import BulletinHelper
        BulletinHelper.show_copied_to_clipboard()
    return copied
