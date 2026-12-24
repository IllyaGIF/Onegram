import itertools
import struct
import threading

from onegram import sdk_ui
from onegram_sdk import _core


_lock = threading.RLock()
_counter = itertools.count(1)
_handles = {}


class CanvasHandle:
    def __init__(self, record, identifier, side, callback, picked, dismissed, send,
                 inspect=None, shop=None, overlay=None, block=None, palette_changed=None, moved=None, link=None):
        self.record = record
        self.identifier = identifier
        self.side = side
        self.callback = callback
        self.picked = picked
        self.dismissed = dismissed
        self.send = send
        self.inspect = inspect
        self.shop = shop
        self.overlay = overlay
        self.block = block
        self.palette_changed = palette_changed
        self.moved = moved
        self.link = link
        self.template_action = None
        self.allowed_actions = ()
        self.controller = None
        self.active = True

    def dismiss(self):
        with _lock:
            if not self.active:
                return False
            self.active = False
            _handles.pop(self.identifier, None)
        remover = getattr(self.record, 'remove_cleanup', None)
        if remover is not None:
            remover(self.dismiss)
        def remove():
            if self.controller is not None:
                self.controller.send('dismissCanvas')
                self.controller = None
        sdk_ui.port().post_to_main(remove)
        return True

    def replace(self, pixels):
        if len(pixels) != self.side * self.side:
            raise ValueError('Invalid canvas raster')
        values = tuple(pixels)
        if any(type(entry) is not int or not 0 <= entry <= 0xffffffff for entry in values):
            raise ValueError('Invalid pixel value')
        packed = struct.pack('<%dI' % len(values), *values)
        def update():
            if self.active and self.controller is not None:
                from onegram import objc
                self.controller.send('replacePixels:', objc.to_foundation(packed))
        sdk_ui.port().post_to_main(update)

    def resize(self, side, pixels, left, top):
        if type(side) is not int or not 4 <= side <= 384 or len(pixels) != side * side:
            raise ValueError('Invalid canvas viewport')
        if type(left) is not int or type(top) is not int:
            raise ValueError('Invalid canvas viewport origin')
        if any(type(value) is not int or not 0 <= value <= 0xffffffff for value in pixels):
            raise ValueError('Invalid canvas viewport color')
        packed = struct.pack('<%dI' % len(pixels), *pixels)
        self.side = side
        description = {'side': side, 'pixels': packed, 'originX': left, 'originY': top}
        def update():
            if self.active and self.controller is not None:
                from onegram import objc
                self.controller.send('replaceViewport:', objc.to_foundation(description))
        sdk_ui.port().post_to_main(update)

    def show_owner(self, owner):
        if not isinstance(owner, dict):
            raise TypeError('Canvas owner must be a dictionary')
        def update():
            if self.active and self.controller is not None:
                from onegram import objc
                self.controller.send('showOwner:', objc.to_foundation(owner))
        sdk_ui.port().post_to_main(update)

    def set_guide(self, guide):
        if guide is not None and (not isinstance(guide, dict) or not isinstance(guide.get('image'), bytes)):
            raise ValueError('Canvas guide must contain JPEG image bytes')
        if guide is not None and not 0 < len(guide['image']) <= 100663296:
            raise ValueError('Canvas guide exceeds limits')
        description = {} if guide is None else {
            'guide': guide['image'], 'guideX': int(guide.get('x', 0)),
            'guideY': int(guide.get('y', 0)), 'guideSide': int(guide.get('side', 32)),
            'guideColors': int(guide.get('colors', 16)),
            'guideAlpha': max(0.0, min(1.0, float(guide.get('alpha', 160)) / 255.0))}
        def update():
            if self.active and self.controller is not None:
                from onegram import objc
                self.controller.send('replaceGuide:', objc.to_foundation(description))
        sdk_ui.port().post_to_main(update)

    def set_status(self, status):
        if not isinstance(status, str):
            raise TypeError('Canvas status must be text')
        def update():
            if self.active and self.controller is not None:
                from onegram import objc
                self.controller.send('updateStatus:', objc.to_foundation(status[:180]))
        sdk_ui.port().post_to_main(update)

    def set_saved_palette(self, palette):
        if len(palette) != 15 or any(type(value) is not int or not 0 <= value <= 0xffffffff for value in palette):
            raise ValueError('Canvas saved palette must contain 15 colors')
        colors = list(palette)
        def update():
            if self.active and self.controller is not None:
                from onegram import objc
                self.controller.send('replaceSavedPalette:', objc.to_foundation(colors))
        sdk_ui.port().post_to_main(update)


def _event(payload):
    identifier = payload.get('id')
    with _lock:
        handle = _handles.get(identifier)
    if handle is None or not handle.active:
        return
    if 'changes' in payload and handle.callback is not None:
        changes = payload['changes']
        if isinstance(changes, list):
            handle.callback(tuple((int(x), int(y), int(color)) for x, y, color in changes))
    if 'dots' in payload and handle.callback is not None:
        packed = payload['dots']
        if isinstance(packed, bytes) and len(packed) <= 512 * 12 and len(packed) % 12 == 0:
            handle.callback(tuple(struct.iter_unpack('<iiI', packed)))
    if 'picked' in payload and handle.picked is not None:
        handle.picked(int(payload['picked']))
    if 'paletteSlot' in payload and 'paletteColor' in payload and handle.palette_changed is not None:
        slot, color = payload['paletteSlot'], payload['paletteColor']
        if type(slot) is int and 0 <= slot < 15 and type(color) is int and 0 <= color <= 0xffffffff:
            handle.palette_changed(slot, color)
    if 'templateAction' in payload and handle.template_action is not None:
        action = payload['templateAction']
        if isinstance(action, str) and action in handle.allowed_actions:
            handle.template_action(action)
    if 'viewport' in payload and handle.moved is not None:
        viewport = payload['viewport']
        if (isinstance(viewport, (list, tuple)) and len(viewport) == 3 and
                all(type(value) is int for value in viewport) and 8 <= viewport[2] <= 384):
            handle.moved(*viewport)
    if 'link' in payload and handle.link is not None:
        point = payload['link']
        if isinstance(point, (list, tuple)) and len(point) == 2 and all(type(value) is int for value in point):
            handle.link(*point)
    if payload.get('send') and handle.send is not None:
        handle.send()
    if 'inspect' in payload and handle.inspect is not None:
        cell = payload['inspect']
        if isinstance(cell, (tuple, list)) and len(cell) == 2 and all(type(value) is int for value in cell):
            handle.inspect(cell[0], cell[1])
    if payload.get('shop') and handle.shop is not None:
        handle.shop()
    if payload.get('overlay') and handle.overlay is not None:
        handle.overlay()
    if 'blockUser' in payload and handle.block is not None:
        value = payload['blockUser']
        if type(value) is int and value > 0:
            handle.block(value, bool(payload.get('blocked')))
    if payload.get('closed'):
        with _lock:
            _handles.pop(identifier, None)
            handle.active = False
            handle.controller = None
        remover = getattr(handle.record, 'remove_cleanup', None)
        if remover is not None:
            remover(handle.dismiss)
        if handle.dismissed is not None:
            handle.dismissed()


def pixel_canvas(side, pixels, palette, on_changes, *, color=1, tools=None,
                 on_picked=None, on_dismiss=None, on_send=None, guide=None,
                 on_inspect=None, on_shop=None, on_overlay=None, on_block=None,
                 on_palette_change=None, on_viewport=None, on_link=None,
                 saved_palette=None, origin=(0, 0), labels=None):
    if type(side) is not int or not 4 <= side <= 384:
        raise ValueError('Canvas side must be between 4 and 384')
    if not callable(on_changes) or any(value is not None and not callable(value) for value in
                                    (on_picked, on_dismiss, on_send, on_inspect, on_shop, on_overlay, on_block,
                                     on_palette_change, on_viewport, on_link)):
        raise TypeError('Canvas callbacks must be callable')
    if len(palette) < 2 or len(palette) > 64:
        raise ValueError('Canvas palette must have 2 to 64 colors')
    if len(pixels) != side * side:
        raise ValueError('Canvas raster size mismatch')
    if not 0 <= color < len(palette):
        raise ValueError('Canvas color index out of bounds')
    converted = []
    for entry in pixels:
        if type(entry) is not int or not 0 <= entry <= 0xffffffff:
            raise ValueError('Invalid canvas raster color')
        converted.append(entry)
    for entry in palette:
        if type(entry) is not int or not 0 <= entry <= 0xffffffff:
            raise ValueError('Invalid palette color')
    tool_names = tools or ('Brush', 'Fill', 'Pick', 'Move', 'Undo', 'Send')
    if len(tool_names) not in (6, 7) or not all(isinstance(name, str) for name in tool_names):
        raise ValueError('Canvas requires six or seven tool names')
    record = _core.current_plugin()
    identifier = '%s:canvas:%d' % (record.id, next(_counter))
    if len(origin) != 2 or any(type(value) is not int for value in origin):
        raise ValueError('Canvas origin requires two integers')
    if labels is not None and (not isinstance(labels, dict) or
                               any(not isinstance(name, str) or not isinstance(value, str)
                                   for name, value in labels.items())):
        raise ValueError('Canvas labels must be text')
    if saved_palette is not None and (len(saved_palette) != 15 or
                                      any(type(value) is not int or not 0 <= value <= 0xffffffff
                                          for value in saved_palette)):
        raise ValueError('Canvas saved palette must contain 15 colors')
    handle = CanvasHandle(record, identifier, side, on_changes, on_picked, on_dismiss, on_send,
                          on_inspect, on_shop, on_overlay, on_block, on_palette_change, on_viewport, on_link)
    data = struct.pack('<%dI' % len(converted), *converted)
    description = {'id': identifier, 'side': side, 'pixels': data,
                   'palette': list(palette), 'color': color, 'tools': list(tool_names),
                   'originX': origin[0], 'originY': origin[1],
                   'labels': dict(labels or {}), 'savedPalette': list(saved_palette or [0] * 15)}
    if guide is not None:
        if not isinstance(guide, dict) or not isinstance(guide.get('image'), bytes):
            raise ValueError('Canvas guide must contain JPEG image bytes')
        if not 0 < len(guide['image']) <= 100663296:
            raise ValueError('Canvas guide exceeds limits')
        description.update({'guide': guide['image'], 'guideX': int(guide.get('x', 0)),
                            'guideY': int(guide.get('y', 0)), 'guideSide': int(guide.get('side', 32)),
                            'guideColors': int(guide.get('colors', 16)),
                            'guideAlpha': max(0.0, min(1.0, float(guide.get('alpha', 160)) / 255.0))})
    with _lock:
        _handles[identifier] = handle
    sdk_ui.set_sdk_observer('sdk_canvas', _event)

    def present():
        from onegram import objc
        with _lock:
            if not handle.active:
                return
        cls = objc.ObjCClass('OGPluginSDKCanvas')
        controller = cls.send('presentWithDescription:', objc.to_foundation(description))
        with _lock:
            if handle.active:
                handle.controller = controller
            elif controller is not None:
                controller.send('dismissCanvas')

    try:
        sdk_ui.port().post_to_main(present)
        _core.add_cleanup(handle.dismiss)
    except BaseException:
        with _lock:
            _handles.pop(identifier, None)
            handle.active = False
        raise
    return handle


def canvas_template_preview(name, image, details, actions, on_action, *, side=32, colors=16):
    if not isinstance(name, str) or not isinstance(details, str) or not isinstance(image, bytes):
        raise TypeError('Template preview requires a name, details and JPEG bytes')
    if not image or len(image) > 100663296 or len(name) > 128 or len(details) > 512:
        raise ValueError('Canvas template preview exceeds limits')
    if not callable(on_action) or not isinstance(actions, (tuple, list)) or not 1 <= len(actions) <= 3:
        raise ValueError('Canvas template preview needs one to three actions')
    if type(side) is not int or type(colors) is not int or not 4 <= side <= 384 or not 2 <= colors <= 64:
        raise ValueError('Invalid canvas template preview size or color count')
    entries = []
    for action, title in actions:
        if not isinstance(action, str) or not isinstance(title, str) or not action or not title or len(title) > 80:
            raise ValueError('Invalid canvas template preview action')
        if action in (entry['name'] for entry in entries):
            raise ValueError('Duplicate canvas template preview action')
        entries.append({'name': action, 'title': title})
    record = _core.current_plugin()
    identifier = '%s:template:%d' % (record.id, next(_counter))
    handle = CanvasHandle(record, identifier, 0, None, None, None, None)
    handle.template_action = on_action
    handle.allowed_actions = tuple(entry['name'] for entry in entries)
    description = {'id': identifier, 'name': name, 'details': details,
                   'image': image, 'actions': entries, 'side': side, 'colors': colors}
    with _lock:
        _handles[identifier] = handle
    sdk_ui.set_sdk_observer('sdk_canvas', _event)

    def present():
        from onegram import objc
        with _lock:
            if not handle.active:
                return
        cls = objc.ObjCClass('OGPluginSDKCanvas')
        controller = cls.send('presentTemplateWithDescription:', objc.to_foundation(description))
        with _lock:
            if handle.active:
                handle.controller = controller
            elif controller is not None:
                controller.send('dismissCanvas')

    try:
        sdk_ui.port().post_to_main(present)
        _core.add_cleanup(handle.dismiss)
    except BaseException:
        with _lock:
            _handles.pop(identifier, None)
            handle.active = False
        raise
    return handle
