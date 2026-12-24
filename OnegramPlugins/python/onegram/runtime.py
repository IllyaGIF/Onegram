import importlib
import os
import sys
import threading
import traceback

from onegram import events, paths, sink

try:
    import _onegram
except ImportError:
    _onegram = None

_config = {}
_started = threading.Event()
_restore_lock = threading.Lock()
_restore_done = False
_emulation_lock = threading.RLock()
_emulation_ready = False


def _configure_thread_switching():
    sys.setswitchinterval(0.001)


def emulation_ready():
    return _emulation_ready


def ensure_emulation():
    global _emulation_ready
    with _emulation_lock:
        if _emulation_ready:
            return
        from onegram import jvm, emulation
        jvm.install_importer()
        emulation.install()
        from onegram.emulation import java_io
        java_io.run_exit_deletions()
        importlib.import_module('base_plugin')
        _emulation_ready = True


def config():
    return _config


class Dispatcher(object):
    def __init__(self):
        self._selected_account = None
        self._account_lock = threading.Lock()

    def _check_account_changed(self):
        from onegram import accounts, plugins
        selected = accounts.selected_account()
        self.account_changed(selected)

    def account_changed(self, selected):
        from onegram import plugins
        with self._account_lock:
            previous = self._selected_account
            if selected == previous:
                return
            self._selected_account = selected
        plugins.manager().dispatch_account_changed(selected)

    def request(self, account, payload):
        from onegram import plugins
        return plugins.manager().hooks.dispatch_request(account, payload)

    def response(self, account, request, data, error_code, error_text):
        from onegram import plugins
        return plugins.manager().hooks.dispatch_response(account, request, data, error_code, error_text)

    def updates(self, account, data):
        from onegram import plugins
        return plugins.manager().hooks.dispatch_updates(account, data)

    def send_message(self, account, parameters):
        from onegram import hooks, plugins
        parameters = dict(parameters)
        parameters.setdefault('account', account)
        if not _emulation_ready:
            return plugins.manager().hooks.dispatch_send_message(account, parameters)
        from onegram import ui_bridge
        if not ui_bridge.wants(ui_bridge.INTEREST_SEND_MESSAGES):
            return plugins.manager().hooks.dispatch_send_message(account, parameters)
        from onegram import jvm, send_params, xposed
        members = (member for member in jvm.declared_methods(jvm.require_class('org.telegram.messenger.SendMessagesHelper')) if member.getName() == 'sendMessage')
        member = next(members, None)
        if member is None or not xposed.has_hooks(member):
            return plugins.manager().hooks.dispatch_send_message(account, parameters)
        from onegram.emulation.telegram_messenger import SendMessagesHelper
        helper = SendMessagesHelper.getInstance(account)
        current = send_params.from_native(parameters)
        initial = send_params.to_native(current)
        invoked = []

        def original(target, args):
            result = plugins.manager().hooks.dispatch_send_message(account, send_params.to_native(args[0]))
            if result is not None and result[0] == hooks.ACTION_CANCEL:
                invoked.append(None)
            elif result is not None and result[0] == hooks.ACTION_REPLACE:
                invoked.append(result[1])
            else:
                invoked.append(send_params.to_native(args[0]))

        xposed.invoke(member, helper, (current,), original)
        if not invoked or invoked[0] is None:
            return (hooks.ACTION_CANCEL, None)
        if invoked[0] != initial:
            return (hooks.ACTION_REPLACE, invoked[0])
        return None

    def open_link(self, url, phase):
        from onegram.native import intents_bridge
        return bool(intents_bridge.dispatch_url(url, phase))

    def open_document(self, account, place, path, file_name, peer_id, message_id):
        if not _emulation_ready:
            return False
        import file_utils
        from onegram.emulation import telegram_bridge, telegram_core
        message = telegram_bridge.message_from_native(telegram_core.message(message_id, peer_id)) if message_id else None
        return bool(file_utils.FilesController.dispatch_open(place, path, file_name, message, account))

    def menu_items(self, menu_type, native):
        from onegram import menu_context, plugins
        return plugins.manager().menus.describe(menu_type, menu_context.build(menu_type, native))

    def menu_click(self, menu_type, plugin_id, item_id, native, long_press=False):
        from onegram import menu_context, plugins
        return plugins.manager().menus.click(plugin_id, item_id, menu_context.build(menu_type, native), long_press)

    def ui_event(self, kind, payload):
        if not _emulation_ready:
            from onegram import sdk_ui
            return sdk_ui.dispatch(kind, payload)
        from onegram import ui_bridge
        return ui_bridge.dispatch(kind, payload)

    def app_event(self, name):
        if name in ('LOW_MEMORY', 'PAUSE', 'STOP'):
            rendering = sys.modules.get('onegram.emulation.uikit_graphics')
            if rendering is not None:
                rendering.trim_surface_pool()
            text = sys.modules.get('onegram.emulation.android_graphics_text')
            if text is not None:
                text.trim_raster_cache()
            decorations = sys.modules.get('onegram_sdk.ui._decorations')
            if decorations is not None:
                decorations.trim_caches(critical=name != 'PAUSE')
            if name == 'LOW_MEMORY':
                import gc
                gc.collect()
        from onegram import plugins
        plugins.manager().dispatch_app_event(name)
        if _emulation_ready:
            from onegram.emulation import android_app
            android_app.dispatch_app_event(name)
            if name == 'STOP':
                from onegram.emulation import java_io
                java_io.run_exit_deletions()

    def report_exception(self, context, error):
        text = ''.join(traceback.format_exception(type(error), error, error.__traceback__)) if isinstance(error, BaseException) else str(error)
        sink.write(6, 'pysdk', '%s\n%s' % (context, text))


_dispatcher = Dispatcher()


def dispatcher():
    return _dispatcher


def _configure_certificates():
    try:
        import certifi
    except ImportError:
        return
    from importlib import resources
    import tempfile
    directory = paths.get('cache')
    os.makedirs(directory, exist_ok=True)
    bundle = os.path.join(directory, 'certifi-' + certifi.__version__ + '.pem')
    if not os.path.isfile(bundle):
        data = resources.files(certifi).joinpath('cacert.pem').read_bytes()
        with tempfile.NamedTemporaryFile(dir=directory, delete=False) as stream:
            temporary = stream.name
            stream.write(data)
        try:
            os.replace(temporary, bundle)
        finally:
            if os.path.exists(temporary):
                os.unlink(temporary)
    os.environ['SSL_CERT_FILE'] = bundle
    os.environ['REQUESTS_CA_BUNDLE'] = bundle


def _configure_environment(settings):
    os.environ['HOME'] = settings.get('files') or settings.get('data') or os.environ.get('HOME', '/')
    os.environ['TMPDIR'] = settings.get('cache') or os.environ.get('TMPDIR', '/tmp')
    import tempfile
    tempfile.tempdir = None
    _configure_certificates()


def start(settings):
    _configure_thread_switching()
    _config.clear()
    _config.update(settings)
    paths.configure(settings)
    _configure_environment(settings)
    sink.configure(paths.get('logs'))
    if not isinstance(sys.stdout, sink.Stream):
        sys.stdout = sink.Stream(4, 'python.stdout')
    if not isinstance(sys.stderr, sink.Stream):
        sys.stderr = sink.Stream(6, 'python.stderr')
    from onegram import plugins
    manager = plugins.manager()
    sink.set_developer_mode(manager.developer_mode)
    if _onegram is not None:
        from onegram import capability_gate
        capability_gate.install()
        _onegram.set_handler(_dispatcher)
        manager.begin_restore()
        _onegram.run_on_queue('pluginsQueue', _restore)
    else:
        _restore()
    _started.set()
    return True


def _restore():
    global _restore_done
    from onegram import plugins
    with _restore_lock:
        if _restore_done:
            return
        try:
            plugins.manager().restore()
        except Exception:
            sink.write(6, 'pysdk', 'Plugin restore failed\n' + traceback.format_exc())
        else:
            _restore_done = True
        events.post('ready')


def run_on_plugins_queue(function):
    if _onegram is not None:
        _onegram.run_on_queue('pluginsQueue', function)
    else:
        function()


def wait_started(timeout=None):
    return _started.wait(timeout)
