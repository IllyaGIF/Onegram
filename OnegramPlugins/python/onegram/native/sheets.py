import threading

from onegram import objc
from onegram.native import settings, uikit


_lock = threading.RLock()
_classes = None
_active = {}


def _native_classes():
    global _classes
    with _lock:
        if _classes is not None:
            return _classes

        @objc.define('OGOnegramSDKSheetAction', 'NSObject')
        class Action(objc.ObjCPeer):
            handler = None

            @objc.method('v@:@')
            def selected_(self, sender):
                if self.handler is not None:
                    self.handler(sender)

        @objc.define('OGOnegramSDKSheetOverlay', 'UIView')
        class Overlay(objc.ObjCPeer):
            owner = None

            @objc.method('v@:')
            def layoutSubviews(self):
                self.send_super('layoutSubviews')
                if self.owner is not None:
                    self.owner.layout()

        _classes = Action, Overlay
        return _classes


def _row_height(row, width=320.0):
    kind = row['type']
    if kind == 'month':
        import calendar
        offset, days = calendar.monthrange(int(row['year']), int(row['month']))
        return 58.0 + ((offset + days + 6) // 7) * 43.0
    if kind == 'animation':
        return float(row['size']) + 16.0
    if kind == 'comment':
        from onegram import objc
        return float(objc.ObjCClass('OGPluginCommentCell').send('heightForDescription:width:',
                     objc.to_foundation(row), float(width)))
    if kind in ('header', 'divider'):
        return 38.0
    if kind == 'emoji_level':
        return 62.0
    return 70.0 if row.get('subtext') else 52.0


class NativeSheet:
    def __init__(self, description, record, scene, scene_height, background, on_dismiss):
        self.description = description
        self.record = record
        self.scene = scene
        self.scene_height = scene_height
        self.background = background
        self.on_dismiss = on_dismiss
        self.active = True
        self.drag_distance = 0.0
        self.corner_radius = 0.0
        self._content_width = None
        self.targets = []
        self.mount = None
        self.controller = None
        self.controller_peer = None
        self.overlay = None
        self.overlay_peer = None
        self.window = None
        self.dimmer = None
        self.panel = None
        self.header = None
        self.close_button = None
        self.hero = None
        self.scroll = None

    def _action(self, view, selector, handler, events=None):
        target = _native_classes()[0].create()
        peer = objc.peer(target)
        peer.handler = handler
        self.targets.append((target, peer))
        if events is None:
            view.send('addTarget:action:', target, objc.selector(selector))
        else:
            view.send('addTarget:action:forControlEvents:', target, objc.selector(selector), events)

    def show(self):
        self.window = uikit.key_window()
        if self.window is None:
            return False
        self.overlay = _native_classes()[1].create(initializer='initWithFrame:',
                                                   initializer_arguments=(self.window.send('bounds'),))
        self.overlay_peer = objc.peer(self.overlay)
        self.overlay_peer.owner = self
        self.overlay.send('setAutoresizingMask:', 18)
        self.overlay.send('setBackgroundColor:', uikit.clear_color())
        self.dimmer = uikit.cls('UIButton').send('buttonWithType:', 0)
        self.dimmer.send('setBackgroundColor:', uikit.color(0x66000000))
        self._action(self.dimmer, 'selected:', lambda _: self.dismiss(), 64)
        self.overlay.send('addSubview:', self.dimmer)

        self.panel = uikit.cls('UIView').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 1, 1))
        style = uikit.cls('OGPluginStyle')
        self.corner_radius = float(style.send('sheetCornerRadius'))
        style.send('installSheetSurfaceInView:backgroundColor:', self.panel,
                   uikit.color(self.background) if self.background is not None else None)
        pallete = uikit.cls('TGPresentation').current().pallete
        self.overlay.send('addSubview:', self.panel)

        self.header = uikit.cls('UILabel').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 1, 52))
        self.header.send('setFont:', uikit.system_font(17, bold=True))
        self.header.send('setTextAlignment:', 1)
        self.header.send('setText:', objc.ns_string(self.description['title']))
        self.header.send('setBackgroundColor:', uikit.clear_color())
        self.header.send('setTextColor:', pallete.menuTextColor)
        self.header.send('setUserInteractionEnabled:', True)
        self.panel.send('addSubview:', self.header)
        self.close_button = uikit.cls('UIButton').send('buttonWithType:', 0)
        self.close_button.send('setTitle:forState:', objc.ns_string('\u00d7'), 0)
        self.close_button.send('setTitleColor:forState:', pallete.menuAccentColor, 0)
        self.close_button.send('titleLabel').send('setFont:', uikit.system_font(27))
        self._action(self.close_button, 'selected:', lambda _: self.dismiss(), 64)
        self.panel.send('addSubview:', self.close_button)

        if self.scene is not None:
            self.scroll = uikit.cls('UIScrollView').send('alloc').send('initWithFrame:',
                                                                    objc.CGRect.make(0, 52, 1, 1))
            self.scroll.send('setBackgroundColor:', uikit.clear_color())
            self.scroll.send('setShowsVerticalScrollIndicator:', True)
            self.panel.send('addSubview:', self.scroll)

        if self.scene is not None:
            self.hero = uikit.cls('UIView').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 52, 1, self.scene_height))
            self.hero.send('setClipsToBounds:', True)
            (self.scroll if self.scroll is not None else self.panel).send('addSubview:', self.hero)

        self.controller = settings._native_classes().create(initializer='initWithStyle:',
                                                             initializer_arguments=(0,))
        self.controller_peer = objc.peer(self.controller)
        self.controller_peer.description = dict(self.description, static_layout=True)
        self.controller_peer.controls = {}
        self.controller_peer.record = self.record
        self.controller_peer.on_refresh = self._refreshed
        table = self.controller.send('view')
        style.send('applyStyleToSettingsTable:sheet:', table, True)
        if self.background is not None:
            table.send('setBackgroundColor:', pallete.menuBackgroundColor)
        if self.scroll is not None:
            table.send('setScrollEnabled:', False)
        (self.scroll if self.scroll is not None else self.panel).send('addSubview:', table)

        pan = uikit.cls('UIPanGestureRecognizer').send('alloc').send('initWithTarget:action:', None, None)
        self._action(pan, 'selected:', self._pan)
        self.header.send('addGestureRecognizer:', pan)
        self.window.send('addSubview:', self.overlay)
        self.layout()
        if self.scene is not None:
            self.mount = self.scene.mount(self.hero)
        _active[self.overlay.pointer] = self
        return True

    def layout(self):
        if not self.active or self.overlay is None or self.panel is None:
            return
        bounds = self.overlay.send('bounds')
        width, height = float(bounds.size.width), float(bounds.size.height)
        safe_bottom = 0.0
        if self.overlay.responds('safeAreaInsets'):
            safe_bottom = float(self.overlay.send('safeAreaInsets').bottom)
        wanted = 52.0 + self.scene_height + sum(_row_height(row, width) for row in self.description['rows']) + 14.0 + safe_bottom
        panel_height = min(wanted, height * 0.89)
        self.dimmer.send('setFrame:', bounds)
        self.panel.send('setFrame:', objc.CGRect.make(0, height - panel_height + self.drag_distance,
                                                      width, panel_height + self.corner_radius))
        self.header.send('setFrame:', objc.CGRect.make(56, 0, max(0, width - 112), 52))
        self.close_button.send('setFrame:', objc.CGRect.make(8, 4, 48, 44))
        if self.scroll is not None:
            body_height = max(0, panel_height - 52.0 - safe_bottom - 8.0)
            rows_height = sum(_row_height(row, width) for row in self.description['rows']) + 14.0
            self.scroll.send('setFrame:', objc.CGRect.make(0, 52, width, body_height))
            self.scroll.send('setContentSize:', objc.CGSize(width, self.scene_height + rows_height))
            if self.hero is not None:
                self.hero.send('setFrame:', objc.CGRect.make(0, 0, width, self.scene_height))
            self.controller.send('view').send('setFrame:', objc.CGRect.make(0, self.scene_height, width, rows_height))
            if self._content_width != width:
                self.controller_peer._render_static()
                self._content_width = width
            return
        if self.hero is not None:
            self.hero.send('setFrame:', objc.CGRect.make(0, 52, width, self.scene_height))
        body_height = max(0, panel_height - 52.0 - self.scene_height - safe_bottom - 8.0)
        table = self.controller.send('view')
        table.send('setFrame:', objc.CGRect.make(0, 52 + self.scene_height, width, body_height))
        if self._content_width != width:
            self.controller_peer._render_static()
            self._content_width = width

    def _pan(self, recognizer):
        state = int(recognizer.send('state'))
        location = recognizer.send('translationInView:', self.overlay)
        self.drag_distance = max(0.0, float(location.y))
        if state in (3, 4, 5):
            velocity = recognizer.send('velocityInView:', self.overlay)
            if state == 3 and (self.drag_distance > 90 or velocity.y > 850):
                self.dismiss()
                return
            self.drag_distance = 0
        self.layout()

    def refresh(self, description):
        if not self.active:
            return
        self.controller_peer._refresh(dict(description, static_layout=True))

    def refresh_scene(self, scene):
        if not self.active or self.hero is None:
            return
        if self.mount is not None:
            self.mount.remove()
            self.mount = None
        self.scene = scene
        if scene is not None:
            self.mount = scene.mount(self.hero)

    def _refreshed(self, description):
        self.description = description
        self.layout()

    def dismiss(self, notify=True):
        if not self.active:
            return
        self.active = False
        if self.overlay is not None:
            _active.pop(self.overlay.pointer, None)
        if self.mount is not None:
            self.mount.remove()
            self.mount = None
        if self.overlay_peer is not None:
            self.overlay_peer.owner = None
        if self.overlay is not None:
            self.overlay.send('removeFromSuperview')
            self.overlay = None
        if self.controller_peer is not None:
            self.controller_peer.on_refresh = None
            self.controller_peer.description = None
        self.controller = None
        self.header = None
        self.panel = None
        self.hero = None
        self.scroll = None
        for target, peer in self.targets:
            peer.handler = None
        self.targets.clear()
        if notify:
            self.on_dismiss()


def present(description, record, scene, scene_height, background, on_dismiss):
    sheet = NativeSheet(description, record, scene, scene_height, background, on_dismiss)
    try:
        return sheet if sheet.show() else None
    except Exception:
        sheet.dismiss(notify=False)
        raise


def refresh(sheet, description):
    if sheet is not None:
        sheet.refresh(description)


def refresh_scene(sheet, scene):
    if sheet is not None:
        sheet.refresh_scene(scene)


def dismiss(sheet):
    if sheet is not None:
        sheet.dismiss(notify=False)
