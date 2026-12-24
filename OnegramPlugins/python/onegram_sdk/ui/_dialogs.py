from dataclasses import dataclass

from onegram import lifecycle, scope
from onegram_sdk import _core


@dataclass(frozen=True)
class Action:
    text: str
    on_click: object = None


def _actions(buttons):
    actions = []
    for value in buttons:
        if isinstance(value, Action):
            action = value
        elif isinstance(value, str):
            action = Action(value)
        elif isinstance(value, (tuple, list)) and len(value) == 2:
            action = Action(value[0], value[1])
        else:
            raise TypeError('An action must be a label, Action, or (label, callback)')
        if action.on_click is not None and not callable(action.on_click):
            raise TypeError('An action callback must be callable')
        actions.append(action)
    if not actions:
        raise ValueError('At least one action is required')
    return actions


def _pending():
    task = _core._task()
    _core.add_cleanup(task.cancel)
    return task


def _finish(task, action):
    if task.done() or not lifecycle.active(task._token):
        return
    task._future.set_result(action.text if action is not None else None)
    if action is not None and action.on_click is not None:
        with scope.plugin(task._record):
            _core.run_in_background(action.on_click)


def _present(task, callback):
    display = _core.run_on_main(callback)

    def finished(result):
        failure = result.exception()
        if failure is not None and not task.done():
            task._future.set_exception(failure)

    display.add_done_callback(finished)


def alert(title, text, buttons=None):
    from onegram.native import dialogs
    actions = _actions(('OK',) if buttons is None else buttons)
    task = _pending()

    def show():
        from onegram.native import native_views
        dialog = dialogs.alert(str(title), str(text), [action.text for action in actions],
                               lambda index: _finish(task, actions[index] if index is not None else None))
        _core.add_cleanup(lambda: native_views.post(lambda: dialogs.dismiss(dialog), system=True))

    _present(task, show)
    return task


def confirm(text, title='Подтверждение', *, yes='Да', no='Нет'):
    answer = _pending()
    choice = alert(title, text, (yes, no))

    def completed(task):
        if not answer.done():
            if task.cancelled():
                answer.cancel()
            else:
                answer._future.set_result(task.result() == yes)

    choice.add_done_callback(completed)
    return answer


def toast(text):
    from onegram.native import dialogs
    return _core.run_on_main(dialogs.toast, str(text))


def bulletin(text, icon=None):
    from onegram.native import dialogs
    if not isinstance(icon, int):
        if icon is not None:
            raise _core.SDKError('Bulletin icon must be a native drawable resource identifier')
    return _core.run_on_main(dialogs.toast, str(text), icon)


class Progress:
    def __init__(self, title='', text='', on_cancel=None):
        self._record = _core.current_plugin()
        self._closed = False
        self._dialog = None
        self._title = title
        self._text = text
        self._on_cancel = on_cancel
        _core.add_cleanup(self.close)
        self._opening = _core.run_on_main(self._show)

    def _show(self):
        if self._closed:
            return
        from onegram.native import dialogs
        self._dialog = dialogs.progress(str(self._title), str(self._text), self._on_cancel)

    def update(self, text):
        if self._closed:
            return
        self._text = text
        from onegram.native import dialogs, native_views
        native_views.post(lambda: dialogs.update_progress(self._dialog, self._text) if not self._closed else None)

    def close(self):
        if self._closed:
            return
        self._closed = True
        from onegram.native import dialogs
        from onegram.native import native_views
        native_views.post(lambda: dialogs.dismiss(self._dialog))

    def __enter__(self):
        return self

    def __exit__(self, error_type, error, traceback):
        self.close()


def progress(title='', text='', on_cancel=None):
    return Progress(title, text, on_cancel)


def sheet(title, actions):
    from onegram.native import dialogs
    choices = _actions(actions)
    task = _pending()

    def show():
        from onegram.native import native_views
        dialog = dialogs.sheet(str(title), [action.text for action in choices],
                               lambda index: _finish(task, choices[index] if index is not None else None))
        _core.add_cleanup(lambda: native_views.post(lambda: dialogs.dismiss(dialog), system=True))

    _present(task, show)
    return task
