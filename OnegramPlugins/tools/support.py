import contextlib
import os
import pathlib
import shutil
import subprocess
import sys
import sysconfig
import tempfile
import types


ROOT = pathlib.Path(__file__).resolve().parents[1]
DIRECTORIES = ('data', 'plugins', 'settings', 'site_packages', 'files', 'logs', 'cache', 'documents')


class ScenarioController:
    def __init__(self, name):
        self.objc_class = types.SimpleNamespace(name=name)

    def is_kind_of(self, name):
        return name == self.objc_class.name

    def responds(self, selector):
        return selector in ('isViewLoaded', 'view', 'tabBarController')

    def send(self, selector, *arguments):
        if selector == 'isViewLoaded':
            return True
        if selector == 'view':
            return self
        if selector == 'window':
            return self
        if selector == 'tabBarController':
            return None
        return None


class ScenarioPort:
    def __init__(self, messages):
        self.messages = list(messages)
        self.cells = []
        self.applied = []

    def available(self):
        return False

    def on_main(self):
        return True

    def call_on_main(self, function):
        return function()

    def post_to_main(self, function):
        from onegram.native import native_views
        native_views.post(function)

    def scale(self):
        return 1.0

    def view_size(self, controller):
        return 320.0, 568.0

    def native_identity(self, native):
        return id(native)

    def dialog_id(self, controller):
        return 2

    def profile_dialog_id(self, controller):
        return 1 if getattr(controller, 'own', False) else 2

    def conversation_messages(self, controller):
        return self.messages

    def visible_cells(self, controller):
        return list(self.cells)

    def message(self, native, dialog_id):
        return native

    def input_frame(self, controller):
        return 0.0, 500.0, 320.0, 48.0

    def input_text(self, controller):
        return ''

    def set_input_text(self, controller, text):
        return None

    def keyboard_visible(self, controller):
        return False

    def apply_cell_state(self, controller, cell, state):
        self.applied.append((cell, state))

    def track_conversation(self, controller):
        return None

    def untrack_conversation(self, controller):
        return None

    def capture_profile_navigation(self, controller):
        return {}

    def restore_profile_navigation(self, controller, state):
        return None

    def host_overlay(self, controller, root):
        from onegram.emulation.android_view import MeasureSpec

        class Overlay:
            def __init__(self, view):
                self.root = view
            def layout_from_native(self):
                width = MeasureSpec.makeMeasureSpec(320, MeasureSpec.EXACTLY)
                height = MeasureSpec.makeMeasureSpec(568, MeasureSpec.EXACTLY)
                root.measure(width, height)
                root.layout(0, 0, 320, 568)

            def detach(self):
                return None

        overlay = Overlay(root)
        overlay.layout_from_native()
        return overlay

    def open_user_profile(self, user_id):
        return None

    def open_conversation(self, dialog_id, message_id=0, open_media=False):
        return None


@contextlib.contextmanager
def host_extensions():
    compiler = shutil.which('cc')
    if compiler is None:
        raise RuntimeError('C compiler required for host emulation extensions')
    with tempfile.TemporaryDirectory(prefix='onegram-compat-native-') as directory:
        extension = sysconfig.get_config_var('EXT_SUFFIX')
        include = sysconfig.get_paths()['include']
        for source, name, define in (
            ('OGGraphicsPipeline.c', '_onegram_graphics', 'OG_GRAPHICS_HOST'),
            ('OGDexRuntime.c', '_onegram_dex', 'OG_DEX_HOST'),
            ('OGImaging.c', '_onegram_imaging', 'OG_IMAGING_HOST'),
        ):
            subprocess.run([compiler, '-shared', '-fPIC', '-O0', '-D' + define, '-I' + include,
                            str(ROOT / source), '-o', str(pathlib.Path(directory) / (name + extension)), '-lm'],
                           check=True, capture_output=True, timeout=90)
        yield directory


@contextlib.contextmanager
def isolated_paths():
    from onegram import paths, plugins
    with tempfile.TemporaryDirectory(prefix='onegram-compat-state-') as directory:
        previous = dict(paths._paths)
        previous_manager = plugins._manager
        paths.configure({key: str(pathlib.Path(directory) / key) for key in DIRECTORIES})
        manager = plugins.PluginManager()
        plugins._manager = manager
        try:
            yield manager
        finally:
            from onegram import structured
            for record in manager.records():
                manager.unload(record)
                if record.kind == plugins.KIND_STRUCTURED:
                    structured.unregister(record)
            plugins._manager = previous_manager
            paths._paths.clear()
            paths._paths.update(previous)
