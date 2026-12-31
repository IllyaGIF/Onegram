import itertools
import sys
import threading
import weakref
from urllib.parse import quote

from onegram import lifecycle, plugins, scope

_lock = threading.RLock()
_pages = {}
_page_counter = itertools.count(1)
_factories = {}
_factory_counter = itertools.count(1)
_LINK_HOSTS = {'onegram': 'onegramSettings', 'exteragram': 'exteraSettings'}


class FactoryHandle(object):
    def __init__(self, factory, identifier):
        self._factory = weakref.ref(factory)
        self.identifier = identifier
        self._java = None

    @property
    def factory(self):
        return self._factory()

    @property
    def java(self):
        if self._java is None:
            from onegram.emulation import exteragram
            self._java = exteragram.SimpleFactory(self)
        return self._java


def register_factory(factory):
    record = scope.current_plugin()
    with _lock:
        identifier = next(_factory_counter)
        handle = FactoryHandle(factory, identifier)
        _factories[identifier] = (factory, record.id if record is not None else None)
    if record is not None:
        record.add_cleanup(lambda: release_factory(factory))
    return handle


def release_factory(factory):
    with _lock:
        for identifier, (candidate, _) in list(_factories.items()):
            if candidate is factory:
                del _factories[identifier]


class _Row(object):
    __slots__ = ('item', 'kind', 'description')

    def __init__(self, item, kind, description):
        self.item = item
        self.kind = kind
        self.description = description


class _Page(object):
    def __init__(self, identifier, plugin_id, title, builder, parent):
        self.identifier = identifier
        self.plugin_id = plugin_id
        owner = plugins.manager().record(plugin_id)
        self.platform = owner.platform if owner is not None else 'exteragram'
        self.title = title
        self.builder = builder
        self.parent = parent
        self.rows = []
        self.linkable = False

    def record(self):
        record = plugins.manager().record(self.plugin_id)
        if record is None or record.instance is None:
            raise plugins.PluginError('Plugin %s is not loaded' % self.plugin_id)
        return record


def _text(value):
    if value is None:
        return None
    return str(value)


def _describe(record, item, index):
    from ui import settings as ui
    from onegram_sdk.ui import _elements as sdk_elements
    from plugin_settings import coerce_value
    settings = record.settings
    base = {'id': index}
    if isinstance(item, getattr(sdk_elements, 'Detail', ())):
        base.update(type='detail', text=item.text, value=item.value, subtext=item.subtext,
                    clickable=item.on_click is not None and not item.disabled,
                    disabled=item.disabled, red=item.red)
        return 'detail', base
    if isinstance(item, getattr(sdk_elements, 'Choice', ())):
        base.update(type='choice', text=item.text, value=item.value, subtext=item.subtext,
                    checked=item.checked, clickable=True)
        return 'choice', base
    if isinstance(item, getattr(sdk_elements, 'Toggle', ())):
        base.update(type='toggle', text=item.text, subtext=item.subtext, value=item.checked,
                    disabled=item.disabled)
        return 'toggle', base
    if isinstance(item, getattr(sdk_elements, 'Field', ())):
        base.update(type='field', text=item.text, value=item.value, max_length=item.max_length)
        return 'field', base
    if isinstance(item, getattr(sdk_elements, 'EmojiLevel', ())):
        base.update(type='emoji_level', text=item.text, document_id=item.document_id,
                    color=item.color, changed=item.changed, clickable=item.on_click is not None,
                    path=item.path)
        return 'emoji_level', base
    if isinstance(item, getattr(sdk_elements, 'Month', ())):
        base.update(type='month', year=item.year, month=item.month, days=list(item.days))
        return 'month', base
    if isinstance(item, getattr(sdk_elements, 'AnimatedMedia', ())):
        base.update(type='animation', path=item.path, size=item.size)
        return 'animation', base
    if isinstance(item, getattr(sdk_elements, 'CommentRow', ())):
        base.update(type='comment', name=item.name, text=item.text, timestamp=item.timestamp,
                    likes=item.likes, liked=item.liked, depth=item.depth,
                    reply_name=item.reply_name, avatar_path=item.avatar_path,
                    clickable=item.on_click is not None, likeable=item.on_like is not None)
        return 'comment', base
    if isinstance(item, ui.Header):
        base.update(type='header', text=_text(item.text) or '')
        return 'header', base
    if isinstance(item, ui.Divider):
        base.update(type='divider', text=_text(item.text))
        return 'divider', base
    if isinstance(item, ui.Switch):
        value = item.get_value() if item.get_value is not None else settings.get(item.key, item.default) if item.key else item.default
        base.update(type='switch', text=_text(item.text) or '', subtext=_text(item.subtext), icon=item.icon,
                    value=bool(coerce_value(value, item.default)), long_click=item.on_long_click is not None,
                    link_alias=item.link_alias, disabled=not item.enabled)
        return 'switch', base
    if isinstance(item, ui.Slider):
        value = item.normalize(settings.get(item.key, item.default))
        base.update(type='slider', text=_text(item.text) or '', value=value, min=item.min, max=item.max, step=item.step,
                    subtext=_text(item.subtext), icon=item.icon, long_click=item.on_long_click is not None, link_alias=item.link_alias)
        return 'slider', base
    if isinstance(item, ui.Selector):
        selection = list(itertools.islice(item.items or (), 129))
        if len(selection) > 128:
            raise ValueError('Settings selector exceeds 128 options')
        items = [_text(value) or '' for value in selection]
        value = settings.get(item.key, item.default)
        try:
            value = int(value)
        except (TypeError, ValueError):
            value = int(item.default or 0)
        if record.platform == 'exteragram' and items and not 0 <= value < len(items):
            value = min(max(int(item.default or 0), 0), len(items) - 1)
            settings.set(item.key, value)
        base.update(type='selector', text=_text(item.text) or '', icon=item.icon, items=items, value=value,
                    subtext=_text(item.subtext), disabled=not item.enabled,
                    long_click=item.on_long_click is not None, link_alias=item.link_alias)
        return 'selector', base
    if isinstance(item, ui.Input):
        value = settings.get(item.key, item.default)
        base.update(type='input', text=_text(item.text) or '', subtext=_text(item.subtext), icon=item.icon,
                    value='' if value is None else str(value), long_click=item.on_long_click is not None,
                    link_alias=item.link_alias, disabled=not item.enabled)
        return 'input', base
    if isinstance(item, ui.Text):
        base.update(type='text', text=_text(item.text) or '', subtext=_text(item.subtext), icon=item.icon,
                    accent=bool(item.accent), red=bool(item.red),
                    clickable=item.on_click is not None or item.create_sub_fragment is not None,
                    sub=item.create_sub_fragment is not None, long_click=item.on_long_click is not None,
                    link_alias=item.link_alias)
        return 'text', base
    if isinstance(item, ui.EditText):
        value = settings.get(item.key, item.default)
        base.update(type='edit_text', hint=_text(item.hint) or '', value='' if value is None else str(value),
                    multiline=bool(item.multiline), max_length=int(item.max_length or 0), mask=item.mask)
        return 'edit_text', base
    if isinstance(item, ui.Custom):
        if record.platform == 'onegram':
            raise TypeError('Android Custom settings items are unavailable to Onegram plugins')
        from onegram.emulation import exteragram
        base.update(exteragram.describe_custom(item))
        base['clickable'] = base.get('clickable', False) or item.on_click is not None or item.create_sub_fragment is not None
        base['sub'] = item.create_sub_fragment is not None
        base['long_click'] = base.get('long_click', False) or item.on_long_click is not None
        base['link_alias'] = item.link_alias
        return 'custom', base
    raise TypeError('Unsupported settings item %r' % (item,))


def _build(page):
    from onegram import sdk_ui
    record = page.record()
    with scope.plugin(record):
        try:
            from onegram import execution
            def prepare():
                source = page.builder() or ()
                items = list(itertools.islice(source, 513))
                if len(items) > 512:
                    raise ValueError('Settings page exceeds 512 rows')
                return items

            items = execution.invoke(record, 'create_settings', prepare)
        except Exception:
            record.logger.exception('create_settings failed')
            raise
    rows = []
    for index, item in enumerate(items):
        if item is None:
            continue
        try:
            kind, description = _describe(record, item, len(rows))
            sdk_ui.validate_native_description(description)
        except Exception:
            if record.platform == 'onegram':
                raise
            record.logger.exception('Invalid settings item was skipped')
            continue
        rows.append(_Row(item, kind, description))
    page.rows = rows
    result = {'page': page.identifier, 'plugin': page.plugin_id, 'title': page.title,
              'rows': [row.description for row in rows]}
    sdk_ui.validate_native_description(result)
    return result


def open_page(plugin_id):
    record = plugins.manager().record(plugin_id)
    if record is None or record.instance is None:
        raise plugins.PluginError('Plugin %s is not loaded' % plugin_id)
    with _lock:
        identifier = next(_page_counter)
        page = _Page(identifier, plugin_id, record.metadata.get('name') or plugin_id, record.instance.create_settings, None)
        page.linkable = True
        _pages[identifier] = page
    try:
        return _build(page)
    except BaseException:
        close_page(identifier)
        raise


def open_custom_page(plugin_id, title, builder):
    record = plugins.manager().record(plugin_id)
    if record is None or record.instance is None or not record.loaded:
        raise plugins.PluginError('Plugin %s is not loaded' % plugin_id)
    if not callable(builder):
        raise TypeError('Page builder must be callable')
    with _lock:
        identifier = next(_page_counter)
        page = _Page(identifier, plugin_id, str(title), builder, None)
        _pages[identifier] = page
    try:
        return _build(page)
    except BaseException:
        close_page(identifier)
        raise


def rebuild(page_identifier):
    page = _page(page_identifier)
    return _build(page)


def is_root_page(page_identifier):
    return _page(page_identifier).parent is None


def link(page_identifier, description):
    with _lock:
        page = _pages.get(page_identifier)
    alias = description.get('link_alias')
    if not alias or page is None or not page.linkable:
        return None
    return 'https://t.me/%s?p=%s&s=%s' % (_LINK_HOSTS.get(page.platform, 'exteraSettings'),
                                          quote(page.plugin_id, safe=''), quote(str(alias), safe=''))


def linked_row(rows, link_alias):
    wanted = str(link_alias or '').lower()
    if not wanted:
        return None
    for description in rows:
        if str(description.get('link_alias') or '').lower() == wanted:
            return description['id']
    return None


def close_page(page_identifier):
    with _lock:
        identifiers = {page_identifier}
        while True:
            children = {identifier for identifier, page in _pages.items() if page.parent in identifiers}
            if children <= identifiers:
                break
            identifiers.update(children)
        pages = [_pages.pop(identifier) for identifier in identifiers if identifier in _pages]
    bridge = sys.modules.get('onegram.emulation.exteragram')
    for page in pages:
        if bridge is not None and page.platform == 'exteragram':
            bridge.page_closed(page)
        page.rows = []
        page.builder = None
    return True


def _release_pages(record):
    with _lock:
        identifiers = [identifier for identifier, page in _pages.items() if page.plugin_id == record.id]
    for identifier in identifiers:
        close_page(identifier)


lifecycle.on_release(_release_pages)


def _page(page_identifier):
    with _lock:
        page = _pages.get(page_identifier)
    if page is None:
        raise KeyError('Settings page %s is closed' % page_identifier)
    return page


def _row(page, row_identifier):
    if row_identifier < 0 or row_identifier >= len(page.rows):
        raise IndexError('Settings row %s does not exist' % row_identifier)
    return page.rows[row_identifier]


def _row_view(page, row):
    if page.record().platform == 'onegram':
        return dict(row.description)
    from onegram.emulation import exteragram
    return exteragram.row_view(page, row)


def action(page_identifier, row_identifier, name, value=None):
    page = _page(page_identifier)
    row = _row(page, row_identifier)
    record = page.record()
    item = row.item
    result = {'reload': False}
    with scope.plugin(record):
        if name == 'like' and row.kind == 'comment':
            if item.on_like is not None:
                _invoke(record, item.on_like, _row_view(page, row))
            return result
        if name == 'select_day' and row.kind == 'month':
            day = int(value)
            if any(day == number for number, state in item.days):
                _invoke(record, item.on_select, day)
            return result
        if name == 'change':
            if row.description.get('disabled'):
                return result
            if row.kind == 'switch':
                value = bool(value)
            elif row.kind == 'toggle':
                value = bool(value)
            elif row.kind == 'slider':
                value = item.normalize(value)
            elif row.kind == 'selector':
                value = int(value)
            elif row.kind in ('input', 'edit_text', 'field'):
                value = '' if value is None else str(value)
                if row.kind == 'edit_text' and item.max_length:
                    value = value[:int(item.max_length)]
                if row.kind == 'field' and item.max_length:
                    value = value[:int(item.max_length)]
            else:
                raise ValueError('Row %s cannot change' % row_identifier)
            if row.kind not in ('toggle', 'field') and item.key:
                record.settings.set(item.key, value)
            row.description['value'] = value
            callback = getattr(item, 'on_change', None)
            if callback is not None:
                _invoke(record, callback, value)
        elif name == 'click':
            if getattr(item, 'create_sub_fragment', None) is not None:
                return _open_sub_page(page, row)
            callback = getattr(item, 'on_click', None)
            if callback is not None:
                _invoke(record, callback, _row_view(page, row))
            elif row.kind == 'custom':
                from onegram.emulation import exteragram
                exteragram.custom_click(page, row)
        elif name == 'long_click':
            callback = getattr(item, 'on_long_click', None)
            handled = False
            if callback is not None:
                handled = bool(_invoke(record, callback, _row_view(page, row)))
            elif row.kind == 'custom':
                from onegram.emulation import exteragram
                handled = bool(exteragram.custom_long_click(page, row))
            result['handled'] = handled
        else:
            raise ValueError('Unknown settings action %r' % name)
    return result


def _open_sub_page(page, row):
    title = row.description.get('text') or page.title
    with _lock:
        identifier = next(_page_counter)
        sub = _Page(identifier, page.plugin_id, title, row.item.create_sub_fragment, page.identifier)
        _pages[identifier] = sub
    try:
        description = _build(sub)
    except BaseException:
        close_page(identifier)
        raise
    return {'reload': False, 'subpage': description}


def _invoke(record, callback, *arguments):
    try:
        from onegram import execution
        return execution.invoke(record, 'settings callback', callback, *arguments)
    except Exception:
        record.logger.exception('Settings callback failed')
        return None


def pages_for_plugin(plugin_id):
    with _lock:
        return [page.identifier for page in _pages.values() if page.plugin_id == plugin_id]
