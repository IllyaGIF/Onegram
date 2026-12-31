import calendar
import threading
import weakref

from onegram import objc, plugins, scope, settings_ui
from onegram.native import dialogs, native_views, uikit

_lock = threading.RLock()
_classes = None
_controllers = weakref.WeakValueDictionary()
_EDITABLE = ('selector', 'input', 'field', 'edit_text')
_SECTION_GAP = 22.0
_SLIDER_WIDTH = 126.0
_GESTURE_BEGAN = 1


def refresh_plugin_pages(plugin_id):
    def refresh():
        for page_id, controller in list(_controllers.items()):
            description = controller.description
            if description is not None and description.get('plugin') == plugin_id:
                _callback(controller.record, lambda page=page_id: settings_ui.rebuild(page), controller._refresh)
    native_views.post(refresh, system=True)


def _callback(record, action, completed=None):
    from onegram_sdk import _core
    with scope.plugin(record):
        task = _core.run_in_background(action)
    if completed is not None:
        def finished(result):
            try:
                value = result.result()
            except Exception:
                record.logger.exception('SDK settings action failed')
                return
            native_views.post(lambda: completed(value), system=True)
        task.add_done_callback(finished)
    return task


def _native_classes():
    global _classes
    with _lock:
        if _classes is not None:
            return _classes

        @objc.define('OGOnegramSDKSettingsControl', 'NSObject')
        class Control(objc.ObjCPeer):
            handler = None

            @objc.method('v@:@')
            def changed_(self, sender):
                if self.handler is not None:
                    self.handler(sender)

        integer = 'q' if objc.encoding.POINTER_SIZE == 8 else 'i'

        @objc.define('OGOnegramSDKSettingsController', 'UITableViewController', protocols=('UITableViewDataSource', 'UITableViewDelegate'))
        class Controller(objc.ObjCPeer):
            description = None
            controls = None
            record = None
            static_scroll = None
            on_refresh = None
            close_target = None
            focused_alias = None
            appeared = False
            refreshed = False

            @objc.method('v@:')
            def viewDidLoad(self):
                self.send_super('viewDidLoad')
                self.objc.send('setTitle:', objc.ns_string(self.description['title']))
                self.objc.send('tableView').send('setRowHeight:', 52.0)
                uikit.cls('OGPluginStyle').send('applyStyleToSettingsTable:sheet:', self.objc.send('tableView'),
                                                bool(self.description.get('static_layout')))
                if self.description.get('static_layout'):
                    self.objc.send('tableView').send('setDataSource:', None)
                    self.objc.send('tableView').send('setDelegate:', None)
                    self.objc.send('tableView').send('setScrollEnabled:', False)
                    self._render_static()

            def _render_static(self):
                table = self.objc.send('tableView')
                bounds = table.send('bounds')
                scroll = self.static_scroll
                previous_y = 0.0
                if scroll is None:
                    scroll = uikit.cls('UIScrollView').send('alloc').send('initWithFrame:', bounds)
                    scroll.send('setAutoresizingMask:', 18)
                    scroll.send('setBackgroundColor:', table.send('backgroundColor'))
                    table.send('addSubview:', scroll)
                    self.static_scroll = scroll
                else:
                    previous_y = scroll.send('contentOffset').y
                    existing = scroll.send('subviews')
                    for offset in range(int(existing.send('count')) - 1, -1, -1):
                        existing.send('objectAtIndex:', offset).send('removeFromSuperview')
                    self.controls.clear()
                y = 0.0
                for index, row in enumerate(self.description['rows']):
                    path = uikit.cls('NSIndexPath').send('indexPathForRow:inSection:', index, 0)
                    height = self.tableView_heightForRowAtIndexPath_(table, path)
                    cell = self.tableView_cellForRowAtIndexPath_(table, path)
                    cell.send('setFrame:', objc.CGRect.make(0, y, bounds.size.width, height))
                    cell.send('setAutoresizingMask:', 2)
                    scroll.send('addSubview:', cell)
                    if row['type'] in ('detail', 'choice', 'emoji_level', 'selector', 'input', 'field', 'edit_text', 'text', 'comment') and row.get('clickable', row['type'] in _EDITABLE and not row.get('disabled')):
                        overlay = uikit.cls('UIButton').send('buttonWithType:', 0)
                        overlay.send('setFrame:', objc.CGRect.make(0, 0, bounds.size.width, height))
                        overlay.send('setAutoresizingMask:', 2)
                        self._connect_press(overlay, index)
                        target = cell.send('contentView') if row['type'] == 'comment' else cell
                        target.send('addSubview:', overlay)
                        if row['type'] == 'comment':
                            like = target.send('viewWithTag:', 73118)
                            if like is not None:
                                target.send('bringSubviewToFront:', like)
                    y += height
                scroll.send('setContentSize:', objc.CGSize(bounds.size.width, y))
                scroll.send('setContentOffset:animated:', objc.CGPoint(0.0, min(previous_y, max(0.0, y - bounds.size.height))), False)

            def _connect_press(self, control, index):
                target = Control.create()
                peer = objc.peer(target)
                self.controls[(index, 'press')] = target, peer
                peer.handler = lambda sender: self._row_action(index)
                control.send('addTarget:action:forControlEvents:', target, objc.selector('changed:'), 64)

            @objc.method('v@:' + ('B' if objc.encoding.POINTER_SIZE == 8 else 'c'))
            def viewWillAppear_(self, animated):
                self.send_super('viewWillAppear:', animated)
                if self.description is not None:
                    _callback(self.record, lambda: settings_ui.rebuild(self.description['page']), self._refresh)

            @objc.method('v@:' + ('B' if objc.encoding.POINTER_SIZE == 8 else 'c'))
            def viewDidAppear_(self, animated):
                self.send_super('viewDidAppear:', animated)
                self.appeared = True
                self._reveal_focused_row()

            def _reveal_focused_row(self):
                if not self.focused_alias or not self.appeared or not self.refreshed:
                    return
                index = settings_ui.linked_row(self.description['rows'], self.focused_alias)
                self.focused_alias = None
                if index is not None:
                    uikit.cls('OGPluginStyle').send('highlightRow:inSettingsTable:', index, self.objc.send('tableView'))

            @objc.method(integer + '@:@' + integer)
            def tableView_numberOfRowsInSection_(self, table, section):
                return len(self.description['rows'])

            @objc.method(('d' if objc.encoding.POINTER_SIZE == 8 else 'f') + '@:@@')
            def tableView_heightForRowAtIndexPath_(self, table, path):
                row = self.description['rows'][int(path.send('row'))]
                kind = row['type']
                if kind == 'month':
                    offset, days = calendar.monthrange(int(row['year']), int(row['month']))
                    return 58.0 + ((offset + days + 6) // 7) * 43.0
                if kind == 'animation':
                    return float(row['size']) + 16.0
                if kind == 'comment':
                    return float(objc.ObjCClass('OGPluginCommentCell').send('heightForDescription:width:',
                                 objc.to_foundation(row), self._content_width(table)))
                if kind == 'header':
                    return 38.0
                if kind == 'divider':
                    if row.get('text'):
                        return float(uikit.cls('OGPluginSettingsCell').send('footerHeightForText:width:',
                                     objc.ns_string(row['text']), self._content_width(table)))
                    return _SECTION_GAP
                if kind == 'emoji_level':
                    return 62.0
                subtitle = self._subtitle(row)
                if subtitle:
                    icon = row.get('icon')
                    return float(uikit.cls('OGPluginSettingsCell').send('heightForTitle:subtitle:iconName:accessoryWidth:width:',
                                 objc.ns_string(row.get('text') or row.get('hint') or ''), objc.ns_string(subtitle),
                                 objc.ns_string(str(icon)) if icon else None, self._accessory_width(row), self._content_width(table)))
                return 52.0

            def _subtitle(self, row):
                kind = row['type']
                if kind in ('detail', 'choice'):
                    return str(row.get('value') or row.get('subtext') or '')
                if kind in ('edit_text', 'field'):
                    return str(row.get('value') or '')
                return str(row.get('subtext') or '')

            def _accessory_width(self, row):
                kind = row['type']
                cell = uikit.cls('OGPluginSettingsCell')
                if kind in ('switch', 'toggle'):
                    return float(cell.send('switchWidth'))
                if kind == 'slider':
                    return _SLIDER_WIDTH
                if kind in _EDITABLE and not row.get('disabled') or row.get('clickable'):
                    return float(cell.send('disclosureWidth'))
                return 0.0

            @objc.method('@@:@@')
            def tableView_cellForRowAtIndexPath_(self, table, path):
                index = int(path.send('row'))
                row = self.description['rows'][index]
                cell = uikit.cls('OGPluginSettingsCell').send('alloc').send('initWithStyle:reuseIdentifier:', 3, None)
                if cell.send('respondsToSelector:', objc.selector('setAccessibilityIdentifier:')):
                    cell.send('setAccessibilityIdentifier:', objc.ns_string(
                        'onegram.plugin.%s.row.%s' % (self.description['plugin'], row['id'])))
                title = row.get('text') or row.get('hint') or ''
                cell.send('textLabel').send('setText:', objc.ns_string(title))
                if row.get('icon'):
                    asset = uikit.cls('UIImage').send('imageNamed:', objc.ns_string(str(row['icon'])))
                    if asset is not None:
                        cell.send('imageView').send('setImage:', asset)
                subtitle = self._subtitle(row)
                if subtitle:
                    cell.send('detailTextLabel').send('setText:', objc.ns_string(subtitle))
                kind = row['type']
                self._style_cell(cell, index)
                if row.get('link_alias'):
                    self._connect_link(cell.send('contentView'), index)
                if kind == 'comment':
                    cell.send('textLabel').send('setText:', None)
                    cell.send('detailTextLabel').send('setText:', None)
                    objc.ObjCClass('OGPluginCommentCell').send('configureCell:description:width:',
                             cell, objc.to_foundation(row), self._content_width(table))
                    if row.get('likeable'):
                        like = cell.send('contentView').send('viewWithTag:', 73118)
                        if like is not None:
                            self._connect(like, index, lambda sender: None,
                                          event=64, key=(index, 'like'), action='like')
                elif kind == 'header':
                    cell.send('setSelectionStyle:', 0)
                elif kind == 'divider':
                    cell.send('setSelectionStyle:', 0)
                elif kind in ('switch', 'toggle'):
                    control = uikit.cls('OGPluginStyle').send('switchControlWithValue:enabled:', bool(row['value']),
                                                              not bool(row.get('disabled')))
                    if not row.get('disabled'):
                        self._connect(control, index, lambda value: bool(value.send('isOn')))
                    cell.send('setAccessoryView:', control)
                    cell.send('setSelectionStyle:', 0)
                elif kind == 'slider':
                    control = uikit.cls('UISlider').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, _SLIDER_WIDTH, 32))
                    control.send('setMinimumValue:', float(row['min']))
                    control.send('setMaximumValue:', float(row['max']))
                    control.send('setValue:', float(row['value']))
                    control.send('setContinuous:', False)
                    uikit.cls('OGPluginStyle').send('applyStyleToSlider:', control)
                    self._connect(control, index, lambda value: float(value.send('value')))
                    cell.send('setAccessoryView:', control)
                    cell.send('setSelectionStyle:', 0)
                elif kind == 'selector':
                    choices = row['items']
                    selected = int(row['value'])
                    self._show_value(cell, row, choices[selected] if 0 <= selected < len(choices) else '')
                elif kind == 'input':
                    self._show_value(cell, row, row.get('value') or '')
                elif kind in ('edit_text', 'field'):
                    self._show_value(cell, row, '')
                elif kind == 'detail':
                    if row.get('disabled'):
                        cell.send('setSelectionStyle:', 0)
                    elif row.get('clickable'):
                        cell.send('showDisclosure')
                elif kind == 'choice':
                    cell.send('showCheckmark:', bool(row.get('checked')))
                elif kind == 'emoji_level':
                    path = row.get('path')
                    if path:
                        side = 45.0
                        scene = uikit.cls('OGPluginSceneView').send('viewWithDescription:', objc.to_foundation({
                            'size': [side, side],
                            'layers': [{'kind': 'image', 'frame': [0, 0, side, side], 'path': path,
                                        'format': path.rsplit('.', 1)[-1].lower(), 'fit': 'contain'}],
                        }))
                        if scene is not None:
                            scene.send('setFrame:', objc.CGRect.make(145, 8, side, side))
                            cell.send('contentView').send('addSubview:', scene)
                    else:
                        cell.send('detailTextLabel').send('setText:', objc.ns_string(str(row['document_id'])))
                    if row.get('color') is not None:
                        swatch = uikit.cls('UIView').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 25, 25))
                        swatch.send('setBackgroundColor:', uikit.color(row['color']))
                        swatch.send('layer').send('setCornerRadius:', 12.5)
                        cell.send('setAccessoryView:', swatch)
                elif kind == 'month':
                    self._render_month(cell, table, index, row)
                elif kind == 'animation':
                    self._render_animation(cell, table, row)
                elif row.get('clickable'):
                    cell.send('showDisclosure')
                return cell

            def _show_value(self, cell, row, value):
                if value:
                    cell.send('showValue:', objc.ns_string(str(value)))
                if row.get('disabled'):
                    cell.send('setSelectionStyle:', 0)
                else:
                    cell.send('showDisclosure')

            def _content_width(self, table):
                width = float(table.send('bounds').size.width)
                if self.description.get('static_layout'):
                    return width
                return float(uikit.cls('OGPluginStyle').send('settingsContentWidthForWidth:', width))

            def _style_cell(self, cell, index):
                rows = self.description['rows']
                row = rows[index]
                breaks = ('header', 'divider')
                cell.send('setInSheet:', bool(self.description.get('static_layout')))
                cell.send('setSectionHeader:', row['type'] == 'header')
                cell.send('setSectionFooter:', row['type'] == 'divider')
                cell.send('setFirstInBlock:', index == 0 or rows[index - 1]['type'] in breaks)
                cell.send('setLastInBlock:', index == len(rows) - 1 or rows[index + 1]['type'] in breaks)
                cell.send('setDestructive:', bool(row.get('red')))
                cell.send('setDimmed:', bool(row.get('disabled')))
                cell.send('setAccented:', bool(row.get('changed') or row.get('accent')))
                cell.send('applyStyle')

            def _render_animation(self, cell, table, row):
                side = float(row['size'])
                scene = uikit.cls('OGPluginSceneView').send('viewWithDescription:', objc.to_foundation({
                    'size': [side, side],
                    'layers': [{'kind': 'image', 'frame': [0, 0, side, side],
                                'path': row['path'], 'format': row['path'].rsplit('.', 1)[-1].lower(),
                                'fit': 'contain'}],
                }))
                if scene is not None:
                    width = self._content_width(table)
                    scene.send('setFrame:', objc.CGRect.make(max(0.0, (width - side) / 2), 8, side, side))
                    cell.send('contentView').send('addSubview:', scene)
                cell.send('setSelectionStyle:', 0)

            def _render_month(self, cell, table, index, row):
                year = int(row['year'])
                month = int(row['month'])
                offset, count = calendar.monthrange(year, month)
                width = max(38.0, (self._content_width(table) - 16.0) / 7.0)
                label = uikit.cls('UILabel').send('alloc').send('initWithFrame:', objc.CGRect.make(12, 2, width * 7 - 12, 34))
                label.send('setText:', objc.ns_string('%s %s' % (calendar.month_name[month], year)))
                label.send('setFont:', uikit.cls('UIFont').send('boldSystemFontOfSize:', 17.0))
                pallete = uikit.cls('TGPresentation').current().pallete
                label.send('setBackgroundColor:', uikit.clear_color())
                label.send('setTextColor:', pallete.menuTextColor)
                cell.send('contentView').send('addSubview:', label)
                states = dict((int(day), str(state)) for day, state in row['days'])
                for day in range(1, count + 1):
                    state = states.get(day, 'empty')
                    button = uikit.cls('UIButton').send('buttonWithType:', 1)
                    column = (offset + day - 1) % 7
                    line = (offset + day - 1) // 7
                    button.send('setFrame:', objc.CGRect.make(8 + width * column, 40 + line * 43, width, 39))
                    button.send('setTitle:forState:', objc.ns_string(str(day)), 0)
                    if state in ('active', 'restored'):
                        button.send('setTitleColor:forState:', pallete.dialogEncryptedColor if state == 'active' else pallete.menuAccentColor, 0)
                    elif state == 'empty':
                        button.send('setTitleColor:forState:', pallete.menuSecondaryTextColor, 0)
                    self._connect(button, index, lambda sender, number=day: number,
                                  event=64, key=(index, day), action='select_day')
                    cell.send('contentView').send('addSubview:', button)
                cell.send('setSelectionStyle:', 0)

            def _connect_link(self, view, index):
                link = settings_ui.link(self.description['page'], self.description['rows'][index])
                if link is None:
                    return
                existing = self.controls.get((index, 'link'))
                if existing is None:
                    target = Control.create()
                    peer = objc.peer(target)
                    self.controls[(index, 'link')] = target, peer
                else:
                    target, peer = existing
                peer.handler = lambda sender: self._offer_link(sender, link)
                recognizer = uikit.cls('UILongPressGestureRecognizer').send('alloc').send('initWithTarget:action:', target, objc.selector('changed:'))
                view.send('addGestureRecognizer:', recognizer)

            def _offer_link(self, recognizer, link):
                if int(recognizer.send('state')) != _GESTURE_BEGAN:
                    return
                dialogs.sheet(link, [uikit.localized('Conversation.ContextMenuCopyLink', 'Copy Link')],
                              lambda choice: uikit.general_pasteboard().send('setString:', objc.ns_string(link)) if choice is not None else None)

            def _connect(self, control, index, convert, event=4096, key=None, action='change'):
                identifier = index if key is None else key
                existing = self.controls.get(identifier)
                if existing is None:
                    target = Control.create()
                    peer = objc.peer(target)
                    self.controls[identifier] = (target, peer)
                else:
                    target, peer = existing
                peer.handler = lambda sender: self._change(index, convert(sender), action)
                control.send('addTarget:action:forControlEvents:', target, objc.selector('changed:'), event)

            def objc_dealloc(self):
                self.controls = None
                self.record = None
                self.static_scroll = None
                self.close_target = None

            def install_close_button(self, close):
                target = Control.create()
                objc.peer(target).handler = lambda sender: close()
                self.close_target = target
                item = uikit.cls('UIBarButtonItem').send('alloc').send('initWithBarButtonSystemItem:target:action:', 0, target, objc.selector('changed:'))
                self.objc.send('navigationItem').send('setLeftBarButtonItem:', item)

            def _refresh(self, description):
                description['static_layout'] = self.description.get('static_layout', False)
                self.description = description
                if self.static_scroll is not None:
                    self._render_static()
                else:
                    self.objc.send('tableView').send('reloadData')
                if self.on_refresh is not None:
                    self.on_refresh(description)
                self.refreshed = True
                self._reveal_focused_row()

            def _change(self, index, value, action='change'):
                def invoke():
                    settings_ui.action(self.description['page'], index, action, value)
                    return settings_ui.rebuild(self.description['page'])
                _callback(self.record, invoke, self._refresh)

            def _row_action(self, index):
                row = self.description['rows'][index]
                kind = row['type']
                if row.get('disabled'):
                    return
                if kind == 'selector':
                    dialogs.sheet(row.get('text') or '', row['items'],
                                  lambda choice: self._change(index, choice) if choice is not None else None)
                elif kind in ('input', 'edit_text', 'field'):
                    dialogs.input(row.get('text') or row.get('hint') or '', row.get('value') or '',
                                  lambda value: self._change(index, value) if value is not None else None)
                elif row.get('clickable'):
                    def invoke():
                        result = settings_ui.action(self.description['page'], index, 'click')
                        return result, settings_ui.rebuild(self.description['page'])

                    def done(response):
                        result, description = response
                        if isinstance(result, dict) and result.get('subpage'):
                            present(result['subpage'], controller=self.objc)
                        else:
                            self._refresh(description)
                    _callback(self.record, invoke, done)

            @objc.method('v@:@@')
            def tableView_didSelectRowAtIndexPath_(self, table, path):
                table.send('deselectRowAtIndexPath:animated:', path, True)
                self._row_action(int(path.send('row')))

            @objc.method('v@:' + ('B' if objc.encoding.POINTER_SIZE == 8 else 'c'))
            def viewDidDisappear_(self, animated):
                self.send_super('viewDidDisappear:', animated)
                navigation = self.objc.send('navigationController')
                visible = False
                if navigation is not None:
                    controllers = navigation.send('viewControllers')
                    if controllers is not None:
                        visible = any(controllers.send('objectAtIndex:', index).pointer == self.objc.pointer
                                      for index in range(int(controllers.send('count'))))
                    if navigation.responds('isBeingDismissed') and navigation.send('isBeingDismissed'):
                        visible = False
                if not visible:
                    _controllers.pop(self.description['page'], None)
                    settings_ui.close_page(self.description['page'])

        _classes = Controller
        return Controller


def _dismiss(presenter, modal, animated):
    presented = presenter.send('presentedViewController' if presenter.responds('presentedViewController') else 'modalViewController')
    if presented is None or presented.pointer != modal.pointer:
        return
    if presenter.responds('dismissViewControllerAnimated:completion:'):
        presenter.send('dismissViewControllerAnimated:completion:', bool(animated), None)
    else:
        presenter.send('dismissModalViewControllerAnimated:', bool(animated))


def present(description, controller=None, link_alias=None):
    record = plugins.manager().record(description['plugin'])
    if record is None or not record.loaded:
        settings_ui.close_page(description['page'])
        return False
    presenter = controller or uikit.top_view_controller()
    if presenter is None:
        settings_ui.close_page(description['page'])
        return False
    instance = _native_classes().create(initializer='initWithStyle:', initializer_arguments=(0,))
    peer = objc.peer(instance)
    peer.description = description
    peer.controls = {}
    peer.record = record
    peer.focused_alias = link_alias
    _controllers[description['page']] = peer
    navigation = presenter.send('navigationController') if presenter.responds('navigationController') else None
    modal = None
    if navigation is not None:
        navigation.send('pushViewController:animated:', instance, True)
    else:
        modal = uikit.cls('UINavigationController').send('alloc').send('initWithRootViewController:', instance)

        def close():
            _dismiss(presenter, modal, True)
            _controllers.pop(description['page'], None)
            settings_ui.close_page(description['page'])

        peer.install_close_button(close)
        if presenter.responds('presentViewController:animated:completion:'):
            presenter.send('presentViewController:animated:completion:', modal, True, None)
        else:
            presenter.send('presentModalViewController:animated:', modal, True)

    def detach():
        if objc.peer(instance) is not peer:
            return
        if navigation is not None:
            controllers = navigation.send('viewControllers')
            if controllers is not None:
                owned = any(controllers.send('objectAtIndex:', index).pointer == instance.pointer
                            for index in range(int(controllers.send('count'))))
                if owned:
                    remaining = uikit.cls('NSMutableArray').send('arrayWithArray:', controllers)
                    remaining.send('removeObjectIdenticalTo:', instance)
                    navigation.send('setViewControllers:animated:', remaining, False)
        elif modal is not None:
            _dismiss(presenter, modal, False)

    record.add_cleanup(lambda: native_views.post(detach, system=True))
    return True
