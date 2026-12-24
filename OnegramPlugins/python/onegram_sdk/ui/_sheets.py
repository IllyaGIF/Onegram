from onegram import settings_ui
from onegram_sdk import _core
from onegram_sdk.ui._scene import Scene


class SheetHandle:
    def __init__(self, record, title, builder, scene, scene_height, background, on_dismiss):
        self.record = record
        self.title = str(title)
        self.builder = builder
        self.scene = scene
        self.scene_height = float(scene_height)
        self.background = background
        self.on_dismiss = on_dismiss
        self.page = None
        self.native = None
        self.closed = False

    def _prepare(self):
        from onegram import scope
        from onegram.native import native_views, sheets
        with scope.plugin(self.record):
            if self.closed:
                return
            description = settings_ui.open_custom_page(self.record.id, self.title, self.builder)
            try:
                scene = self.scene() if callable(self.scene) else self.scene
                if scene is not None and not isinstance(scene, Scene):
                    scene = Scene(scene)
            except BaseException:
                settings_ui.close_page(description['page'])
                raise
            self.page = description['page']

        def present():
            if self.closed:
                settings_ui.close_page(description['page'])
                return
            try:
                self.native = sheets.present(description, self.record, scene, self.scene_height,
                                             self.background, self._dismissed)
            except Exception:
                self.record.logger.exception('Native bottom sheet failed to present')
                self.closed = True
                settings_ui.close_page(description['page'])
                return
            if self.native is None:
                self.closed = True
                settings_ui.close_page(description['page'])

        native_views.post(present, system=True)

    def _dismissed(self):
        if self.closed:
            return
        self.closed = True
        if self.page is not None:
            settings_ui.close_page(self.page)
        if self.on_dismiss is not None:
            from onegram import scope
            with scope.plugin(self.record):
                _core.run_in_background(self.on_dismiss)

    def close(self):
        if self.closed:
            return
        self.closed = True
        from onegram.native import native_views, sheets
        native_views.post(lambda: sheets.dismiss(self.native) if self.native is not None else None,
                          system=True)
        if self.page is not None:
            settings_ui.close_page(self.page)

    def refresh(self):
        if self.closed or self.page is None:
            return None

        def prepare():
            from onegram.native import native_views, sheets
            description = settings_ui.rebuild(self.page)
            native_views.post(lambda: sheets.refresh(self.native, description)
                              if not self.closed and self.native is not None else None, system=True)

        return _core.run_in_background(prepare)

    def refresh_scene(self):
        if self.closed or self.native is None or self.scene is None:
            return None
        from onegram import scope
        from onegram.native import native_views, sheets
        with scope.plugin(self.record):
            scene = self.scene() if callable(self.scene) else self.scene
            if scene is not None and not isinstance(scene, Scene):
                scene = Scene(scene)
        native_views.post(lambda: sheets.refresh_scene(self.native, scene)
                          if not self.closed and self.native is not None else None, system=True)


def bottom_sheet(title, build, *, scene=None, scene_height=0, background=None, on_dismiss=None):
    if not callable(build):
        rows = tuple(build)
        build = lambda: rows
    if scene is not None and not isinstance(scene, (Scene, dict)) and not callable(scene):
        raise TypeError('Sheet scene must be a Scene, description, or builder')
    if not 0 <= float(scene_height) <= 600:
        raise ValueError('Sheet scene height must be between 0 and 600')
    if scene is not None and not scene_height:
        raise ValueError('A sheet scene requires a nonzero scene_height')
    if background is not None and (not isinstance(background, int) or not 0 <= background <= 0xffffffff):
        raise ValueError('Sheet background must be an ARGB integer')
    if on_dismiss is not None and not callable(on_dismiss):
        raise TypeError('Sheet dismissal callback must be callable')
    record = _core.current_plugin()
    handle = SheetHandle(record, title, build, scene, scene_height, background, on_dismiss)
    _core.add_cleanup(handle.close)
    _core.run_in_background(handle._prepare)
    return handle
