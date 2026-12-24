import contextvars
import threading

from onegram_sdk import _core


class GraphEditorError(ValueError):
    pass


def _description(document):
    if not isinstance(document, dict):
        raise GraphEditorError('graph editor expects a dictionary')
    nodes = document.get('nodes')
    wires = document.get('wires')
    if not isinstance(nodes, list) or not isinstance(wires, list) or len(nodes) > 512 or len(wires) > 2048:
        raise GraphEditorError('graph editor exceeds limits')
    result = {'nodes': [], 'wires': wires}
    known = set()
    for node in nodes:
        if not isinstance(node, dict):
            raise GraphEditorError('invalid graph node')
        identifier = node.get('id')
        if type(identifier) is not int or identifier <= 0 or identifier in known:
            raise GraphEditorError('invalid or duplicate graph identifier')
        known.add(identifier)
        if any(type(node.get(field)) is not int or abs(node[field]) > 100000 for field in ('x', 'y')):
            raise GraphEditorError('invalid graph coordinates')
        knobs = node.get('knobs', ())
        if not isinstance(knobs, (list, tuple)) or len(knobs) > 16:
            raise GraphEditorError('invalid graph knobs')
        if type(node.get('inputs', 0)) is not int or type(node.get('outputs', 0)) is not int or not 0 <= node.get('inputs', 0) <= 100 or not 0 <= node.get('outputs', 0) <= 100:
            raise GraphEditorError('invalid graph pin counts')
        if not isinstance(node.get('name'), str) or type(node.get('expanded', False)) is not bool:
            raise GraphEditorError('invalid graph node metadata')
        clean_knobs = []
        for entry in knobs:
            if not isinstance(entry, dict) or not isinstance(entry.get('name'), str):
                raise GraphEditorError('invalid graph knob')
            value = entry.get('value')
            if type(value) is int:
                if abs(value) > 1000000000:
                    raise GraphEditorError('invalid graph numeric knob')
            elif isinstance(value, str):
                if len(value) > 4096 or '\x00' in value:
                    raise GraphEditorError('invalid graph text knob')
            else:
                raise GraphEditorError('invalid graph knob value')
            lower, upper = entry.get('min', -10000), entry.get('max', 10000)
            if type(lower) is not int or type(upper) is not int or lower > upper:
                raise GraphEditorError('invalid graph knob bounds')
            clean_knobs.append({'name': entry['name'][:64], 'value': value,
                                'min': lower, 'max': upper, 'editable': bool(entry.get('editable', False))})
        result['nodes'].append({'id': int(node['id']), 'name': str(node['name'])[:64],
                                'x': int(node['x']), 'y': int(node['y']),
                                'inputs': int(node.get('inputs', 0)),
                                'outputs': int(node.get('outputs', 0)),
                                'expanded': node.get('expanded', False),
                                'knobs': clean_knobs})
    for wire in wires:
        if not isinstance(wire, list) or len(wire) != 4 or any(type(item) is not int for item in wire):
            raise GraphEditorError('invalid graph wire')
        if wire[0] not in known or wire[1] not in known or not 0 <= wire[2] <= 115 or not 0 <= wire[3] <= 99:
            raise GraphEditorError('invalid graph wire endpoint')
    return result


_delegate_class = None
_delegate_lock = threading.RLock()
_controller_class = None
_preview_class = None


def _delegate():
    global _delegate_class
    if _delegate_class is not None:
        return _delegate_class
    with _delegate_lock:
        if _delegate_class is None:
            from onegram import objc

            @objc.define('OGPluginGraphEventTarget', 'NSObject')
            class GraphEventTarget(objc.ObjCPeer):
                callback = None

                @objc.method('v@:@')
                def graphEvents_(self, events):
                    if self.callback is not None:
                        self.callback(objc.to_python(events))

            _delegate_class = GraphEventTarget
    return _delegate_class


def _controller():
    global _controller_class
    if _controller_class is not None:
        return _controller_class
    with _delegate_lock:
        if _controller_class is None:
            from onegram import objc

            @objc.define('OGPluginGraphEditorController', 'UIViewController')
            class EditorController(objc.ObjCPeer):
                editor = None
                caption = None
                handle = None
                action_context = None
                labels = None

                def _action(self, name):
                    callback = self.editor._on_action
                    if callback is not None:
                        self.action_context.copy().run(_core.run_in_background, callback, name)

                @objc.method('v@:@')
                def graphSave_(self, sender):
                    self._action('save')

                @objc.method('v@:@')
                def graphAdd_(self, sender):
                    self._action('add')

                @objc.method('v@:@')
                def graphClose_(self, sender):
                    controller = self.objc
                    navigation = controller.send('navigationController')
                    if navigation is not None and int(navigation.send('viewControllers').send('count')) > 1:
                        navigation.send('popViewControllerAnimated:', True)
                    else:
                        if navigation is not None and navigation.responds('dismissViewControllerAnimated:completion:'):
                            navigation.send('dismissViewControllerAnimated:completion:', True, None)
                        elif navigation is not None:
                            navigation.send('dismissModalViewControllerAnimated:', True)

                @objc.method('v@:@')
                def graphMenu_(self, sender):
                    self._action('menu')

                @objc.method('v@:')
                def viewDidLoad(self):
                    self.send_super('viewDidLoad')
                    view = self.objc.send('view')
                    view.send('setBackgroundColor:', objc.ObjCClass('UIColor').send('blackColor'))
                    self.objc.send('setTitle:', objc.ns_string(self.caption))
                    self.handle = self.action_context.copy().run(self.editor.mount, view)
                    bar = objc.ObjCClass('UIBarButtonItem')
                    save = bar.send('alloc').send('initWithTitle:style:target:action:', objc.ns_string(self.labels['save']), 0,
                                                   self.objc, objc.Selector('graphSave:'))
                    add = bar.send('alloc').send('initWithTitle:style:target:action:', objc.ns_string('+'), 0,
                                                  self.objc, objc.Selector('graphAdd:'))
                    close = bar.send('alloc').send('initWithTitle:style:target:action:', objc.ns_string(self.labels['done']), 0,
                                                    self.objc, objc.Selector('graphClose:'))
                    menu = bar.send('alloc').send('initWithTitle:style:target:action:', objc.ns_string('•••'), 0,
                                                   self.objc, objc.Selector('graphMenu:'))
                    navigation = self.objc.send('navigationItem')
                    navigation.send('setLeftBarButtonItem:', close)
                    navigation.send('setRightBarButtonItems:animated:', objc.to_foundation([menu, add, save]), False)

                @objc.method('v@:' + ('B' if objc.encoding.POINTER_SIZE == 8 else 'c'))
                def viewDidDisappear_(self, animated):
                    self.send_super('viewDidDisappear:', animated)
                    controller = self.objc
                    navigation = controller.send('navigationController')
                    if controller.send('isMovingFromParentViewController') or controller.send('isBeingDismissed') or navigation is not None and navigation.send('isBeingDismissed'):
                        if self.handle is not None:
                            self.handle.remove()
                            self.handle = None

            _controller_class = EditorController
    return _controller_class


def _scene_controller():
    global _preview_class
    if _preview_class is not None:
        return _preview_class
    with _delegate_lock:
        if _preview_class is None:
            from onegram import objc

            @objc.define('OGPluginFramePreviewController', 'UIViewController')
            class PreviewController(objc.ObjCPeer):
                frame_scene = None
                handle = None
                scene_context = None
                caption = None

                @objc.method('v@:@')
                def closePreview_(self, sender):
                    navigation = self.objc.send('navigationController')
                    if navigation is not None and int(navigation.send('viewControllers').send('count')) > 1:
                        navigation.send('popViewControllerAnimated:', True)
                    elif navigation is not None:
                        if navigation.responds('dismissViewControllerAnimated:completion:'):
                            navigation.send('dismissViewControllerAnimated:completion:', True, None)
                        else:
                            navigation.send('dismissModalViewControllerAnimated:', True)

                @objc.method('v@:')
                def viewDidLoad(self):
                    self.send_super('viewDidLoad')
                    from onegram import objc
                    view = self.objc.send('view')
                    view.send('setBackgroundColor:', objc.ObjCClass('UIColor').send('blackColor'))
                    self.objc.send('setTitle:', objc.ns_string(self.caption))
                    bar = objc.ObjCClass('UIBarButtonItem').send('alloc').send('initWithTitle:style:target:action:',
                           objc.ns_string('Done'), 0, self.objc, objc.Selector('closePreview:'))
                    self.objc.send('navigationItem').send('setLeftBarButtonItem:', bar)
                    bounds = view.send('bounds')
                    size = min(float(bounds.size.width), float(bounds.size.height), 260)
                    canvas = objc.ObjCClass('UIView').send('alloc').send('initWithFrame:',
                             objc.CGRect.make((bounds.size.width - size) / 2, (bounds.size.height - size) / 2, size, size))
                    canvas.send('setAutoresizingMask:', 0)
                    view.send('addSubview:', canvas)
                    self.handle = self.scene_context.copy().run(self.frame_scene.mount, canvas)

                @objc.method('v@:' + ('B' if objc.encoding.POINTER_SIZE == 8 else 'c'))
                def viewDidDisappear_(self, animated):
                    self.send_super('viewDidDisappear:', animated)
                    controller = self.objc
                    navigation = controller.send('navigationController')
                    if controller.send('isMovingFromParentViewController') or controller.send('isBeingDismissed') or navigation is not None and navigation.send('isBeingDismissed'):
                        if self.handle is not None:
                            self.handle.remove()
                            self.handle = None

            _preview_class = PreviewController
    return _preview_class


def present_scene(frame_scene, title='Preview'):
    _core.current_plugin()
    if not callable(getattr(frame_scene, 'mount', None)):
        raise GraphEditorError('scene preview requires a mountable scene')
    release = getattr(frame_scene, 'release', None)
    if callable(release):
        _core.add_cleanup(release)
    context = contextvars.copy_context()
    from onegram import objc
    from onegram.native import native_views, uikit

    def show():
        presenter = uikit.top_view_controller()
        if presenter is None:
            frame_scene.release()
            return
        controller = _scene_controller().create()
        peer = objc.peer(controller)
        peer.frame_scene = frame_scene
        peer.caption = title
        peer.scene_context = context
        navigation = presenter.send('navigationController') if presenter.responds('navigationController') else None
        if navigation is not None:
            navigation.send('pushViewController:animated:', controller, True)
        else:
            modal = objc.ObjCClass('UINavigationController').send('alloc').send('initWithRootViewController:', controller)
            if presenter.responds('presentViewController:animated:completion:'):
                presenter.send('presentViewController:animated:completion:', modal, True, None)
            else:
                presenter.send('presentModalViewController:animated:', modal, True)

    native_views.post(show)


class GraphEditor:
    def __init__(self, graph, on_events=None, on_action=None, labels=None):
        if on_events is not None and not callable(on_events):
            raise GraphEditorError('on_events must be callable')
        if on_action is not None and not callable(on_action):
            raise GraphEditorError('on_action must be callable')
        self._graph = _description(graph)
        self._callback = on_events
        self._on_action = on_action
        self._labels = dict({'save': 'Save', 'done': 'Done'}, **(labels or {}))
        self._lock = threading.RLock()
        self._handles = set()

    @property
    def description(self):
        with self._lock:
            return {'nodes': [dict(node, knobs=[dict(knob) for knob in node['knobs']])
                              for node in self._graph['nodes']],
                    'wires': [list(wire) for wire in self._graph['wires']]}

    def update(self, graph):
        description = _description(graph)
        with self._lock:
            self._graph = description
            handles = tuple(self._handles)
        for handle in handles:
            handle.update(description)

    def mount(self, parent):
        _core.current_plugin()
        handle = GraphEditorMount(self, contextvars.copy_context())
        with self._lock:
            self._handles.add(handle)
        handle._start(parent)
        _core.add_cleanup(handle.remove)
        return handle

    def present(self, title='Frame studio'):
        _core.current_plugin()
        action_context = contextvars.copy_context()
        from onegram import objc
        from onegram.native import native_views, uikit

        def show():
            presenter = uikit.top_view_controller()
            if presenter is None:
                return
            controller = _controller().create()
            peer = objc.peer(controller)
            peer.editor = self
            peer.caption = str(title)
            peer.action_context = action_context
            peer.labels = self._labels
            navigation = presenter.send('navigationController') if presenter.responds('navigationController') else None
            if navigation is not None:
                navigation.send('pushViewController:animated:', controller, True)
            else:
                host = objc.ObjCClass('UINavigationController').send('alloc').send('initWithRootViewController:', controller)
                if presenter.responds('presentViewController:animated:completion:'):
                    presenter.send('presentViewController:animated:completion:', host, True, None)
                else:
                    presenter.send('presentModalViewController:animated:', host, True)

        native_views.post(show)


class GraphEditorMount:
    def __init__(self, owner, context):
        self._owner = owner
        self._context = context
        self._native = None
        self._target = None
        self._active = True
        self._lock = threading.RLock()

    def _start(self, parent):
        from onegram import objc
        from onegram.native import native_views

        def attach():
            with self._lock:
                if not self._active:
                    return
                view = objc.ObjCClass('OGPluginGraphCanvas').send('alloc').send('initWithFrame:', parent.send('bounds'))
                target = _delegate().create()
                objc.peer(target).callback = self._events
                view.send('setAutoresizingMask:', 18)
                view.send('setEventTarget:', target)
                view.send('setGraph:', objc.to_foundation(self._owner.description))
                parent.send('addSubview:', view)
                self._native = view
                self._target = target

        native_views.post(attach)

    def _events(self, events):
        with self._lock:
            if not self._active:
                return
            callback = self._owner._callback
        if callback is not None and isinstance(events, list) and len(events) <= 64:
            self._context.copy().run(_core.run_in_background, callback, events)

    def update(self, graph):
        from onegram import objc
        from onegram.native import native_views

        def change():
            with self._lock:
                if self._active and self._native is not None:
                    self._native.send('setGraph:', objc.to_foundation(graph))

        native_views.post(change)

    def reset_viewport(self):
        from onegram.native import native_views

        def reset():
            with self._lock:
                if self._active and self._native is not None:
                    self._native.send('resetViewport')

        native_views.post(reset)

    def remove(self):
        from onegram.native import native_views
        with self._lock:
            if not self._active:
                return
            self._active = False
        with self._owner._lock:
            self._owner._handles.discard(self)

        def detach():
            with self._lock:
                if self._native is not None:
                    self._native.send('setEventTarget:', None)
                    self._native.send('removeFromSuperview')
                    self._native = None
                self._target = None

        native_views.post(detach, system=True)


def graph_editor(graph, on_events=None, on_action=None, labels=None):
    return GraphEditor(graph, on_events, on_action, labels)
