import threading

from onegram import objc
from onegram.native import native_views, uikit

_lock = threading.RLock()
_active = {}


def _style():
    return uikit.cls('OGPluginStyle')


def _track(presented, blocks, done):
    with _lock:
        _active[presented.pointer] = presented, blocks, done


def _forget(presented):
    if presented is None:
        return
    with _lock:
        _active.pop(presented.pointer, None)


def _present(show, callback, signature='vi'):
    if not native_views.available():
        raise RuntimeError('UIKit is unavailable')
    done = [False]
    presented = [None]

    def finished(*values):
        if done[0]:
            return
        done[0] = True
        native_views.post(lambda: _forget(presented[0]), system=True)
        callback(*values)

    block = objc.Block(finished, signature)
    presented[0] = show(block)
    if presented[0] is None:
        raise RuntimeError('The dialog could not be presented')
    if not done[0]:
        _track(presented[0], (block,), done)
    return presented[0]


def _host_view():
    controller = uikit.top_view_controller()
    view = controller.send('view') if controller is not None else None
    if view is None:
        raise RuntimeError('No active screen for the dialog')
    return view


def _choice(actions, callback):
    return lambda index: callback(int(index) if 0 <= index < len(actions) else None)


def alert(title, message, buttons, callback):
    titles = [str(button) for button in buttons]
    return _present(lambda block: _style().send('presentAlertWithTitle:message:buttons:fromView:selection:',
                                                objc.ns_string(title), objc.ns_string(message), objc.to_foundation(titles),
                                                _host_view(), block), _choice(titles, callback))


def sheet(title, buttons, callback):
    titles = [str(button) for button in buttons]
    return _present(lambda block: _style().send('presentSheetWithTitle:buttons:fromView:selection:',
                                                objc.ns_string(title), objc.to_foundation(titles), _host_view(), block),
                    _choice(titles, callback))


def input(title, value, callback):
    return _present(lambda block: _style().send('presentInputWithTitle:text:completion:',
                                                objc.ns_string(title), objc.ns_string(str(value)), block),
                    lambda text: callback(objc.to_python(text) if text is not None else None), 'v@')


def progress(title, message, on_cancel=None):
    cancel_title = objc.ns_string(uikit.localized('Common.Cancel', 'Cancel')) if on_cancel is not None else None
    return _present(lambda block: _style().send('presentProgressWithTitle:message:cancelTitle:cancelled:',
                                                objc.ns_string(title), objc.ns_string(message), cancel_title, block),
                    lambda: on_cancel() if on_cancel is not None else None, 'v')


def update_progress(dialog, message):
    if dialog is None:
        return
    with _lock:
        if dialog.pointer not in _active:
            return
    dialog.send('setMessage:', objc.ns_string(str(message)))


def dismiss(dialog):
    if dialog is None:
        return
    with _lock:
        current = _active.get(dialog.pointer)
        if current is None or current[0] is not dialog:
            return
        current[2][0] = True
        _active.pop(dialog.pointer)
    _style().send('dismissPresented:', dialog)


def toast(text, icon=None):
    if icon is not None:
        raise RuntimeError('Native bulletin icons require a UIKit image, not an Android drawable identifier')
    if not native_views.available():
        raise RuntimeError('UIKit is unavailable')
    window = uikit.key_window()
    if window is None:
        raise RuntimeError('No active window for the banner')
    bounds = window.send('bounds')
    notice = _style().send('noticeViewWithText:maximumWidth:', objc.ns_string(str(text)), min(bounds.size.width - 32, 340))
    size = notice.send('bounds').size
    notice.send('setCenter:', objc.CGPoint(bounds.size.width / 2, bounds.size.height - 44 - size.height / 2))
    window.send('addSubview:', notice)
    native_views.post(lambda: notice.send('removeFromSuperview'), 2.5, system=True)
    return True
