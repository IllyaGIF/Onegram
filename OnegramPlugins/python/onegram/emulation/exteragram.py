from onegram.plugin_constants import PluginsConstants
import re
import threading
import weakref

from onegram import events, plugins, settings_ui, sink
from onegram.emulation import telegram_locale
from onegram.native import native_views
from onegram.emulation.android_text_style import ClickableSpan
from onegram.emulation.android_view import View
from onegram.emulation.telegram_theme import color_by_name
from onegram.emulation.telegram_recycler import SelectionAdapter, Holder, RecyclerListView, LinearLayoutManager
from onegram.emulation.telegram_ui import BaseFragment
from onegram.jcollections import ArrayList, HashMap
from onegram.jvm import JavaObject, java_class, signature, variants

_lock = threading.RLock()
_row_views = {}
_EDIT_SAVE_DELAY = 750
_LINKS = re.compile(r'\[([^\]]+?)\]\(((?:https?://|tg://)?[^\s()]+)\)'
                    r'|((?:https?://|tg://)[^\s<>"]*[^\s<>".,;:!?)\]*]|\bt\.me/[\w/+-]*[\w/])'
                    r'|(?<![\w/@.])(@\w+)')

_FOCUS_HIGHLIGHT_ALPHA = 0x33
_FOCUS_HIGHLIGHT_DURATION = 1.2

_STRINGS = {
    'en': {'install_title': 'Install plugin', 'version': 'Version', 'author': 'Author', 'install': 'Install',
           'installed': 'Plugin installed', 'cancel': 'Cancel', 'done': 'Done', 'enter_value': 'Enter value',
           'reset': 'Reset', 'reset_title': 'Reset settings',
           'reset_question': 'Are you sure you want to reset the settings of **%s**?',
           'reset_done': 'Settings of %s have been reset',
           'copy_link': 'Copy link'},
    'ru': {'install_title': 'Установка плагина', 'version': 'Версия', 'author': 'Автор', 'install': 'Установить',
           'installed': 'Плагин установлен', 'cancel': 'Отмена', 'done': 'Готово', 'enter_value': 'Введите значение',
           'reset': 'Сбросить', 'reset_title': 'Сброс настроек',
           'reset_question': 'Вы точно хотите сбросить настройки плагина **%s**?',
           'reset_done': 'Настройки плагина %s сброшены',
           'copy_link': 'Копировать ссылку'},
    'uk': {'install_title': 'Встановлення плагіна', 'version': 'Версія', 'author': 'Автор', 'install': 'Встановити',
           'installed': 'Плагін встановлено', 'cancel': 'Скасувати', 'done': 'Готово', 'enter_value': 'Введіть значення',
           'reset': 'Скинути', 'reset_title': 'Скидання налаштувань',
           'reset_question': 'Ви дійсно бажаєте скинути налаштування плагіна **%s**?',
           'reset_done': 'Налаштування плагіна %s скинуто',
           'copy_link': 'Копіювати посилання'},
}


def _string(name):
    language = (telegram_locale.code() or 'en').split('-', 1)[0]
    return _STRINGS.get(language, _STRINGS['en']).get(name) or _STRINGS['en'][name]


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


@java_class('org.telegram.ui.Components.UItem$UItemFactory')
class UItemFactory(JavaObject):
    _instances = {}
    _types = {}
    _next_type = 10_000

    def __init__(self):
        self.viewType = UItemFactory._next_type
        UItemFactory._next_type += 1

    @staticmethod
    def setup(factory):
        cls = factory.getClass()
        UItemFactory._instances[cls] = factory
        UItemFactory._types[factory.viewType] = factory


class _ItemFlag(int):
    def __new__(cls, value, item, name):
        flag = int.__new__(cls, bool(value))
        flag._item = item
        flag._name = name
        return flag

    def __call__(self, value=True):
        setattr(self._item, self._name, value)
        return self._item


def _item_flag(name):
    storage = '_flag_' + name

    def read(item):
        return _ItemFlag(item.__dict__.get(storage, False), item, name)

    def write(item, value):
        item.__dict__[storage] = bool(value)
    return property(read, write)


@java_class('org.telegram.ui.Components.UItem')
class UItem(JavaObject):
    __java_instance_fields__ = {'red': 'boolean', 'accent': 'boolean', 'pad': 'boolean'}
    red = _item_flag('red')
    accent = _item_flag('accent')
    pad = _item_flag('pad')
    VIEW_TYPE_HEADER = 0
    VIEW_TYPE_BLACK_HEADER = 1
    VIEW_TYPE_LARGE_HEADER = 2
    VIEW_TYPE_TOPVIEW = 3
    VIEW_TYPE_TEXT = 4
    VIEW_TYPE_CHECK = 5
    VIEW_TYPE_SWITCH = 6
    VIEW_TYPE_SHADOW = 7
    VIEW_TYPE_LARGE_SHADOW = 8
    VIEW_TYPE_CUSTOM = 9
    VIEW_TYPE_FULLY_CUSTOM = 10
    VIEW_TYPE_RADIO = 11
    VIEW_TYPE_SPACE = 12
    VIEW_TYPE_SETTINGS_CELL = 13
    VIEW_TYPE_SLIDE = 14
    VIEW_TYPE_ROUND_CHECKBOX = 35
    VIEW_TYPE_EXPANDABLE_SWITCH = 39
    VIEW_TYPE_FACTORY = 100
    factoryViewTypeStartsWith = 10_000

    def __init__(self, view_type, transparent=False):
        self.viewType = int(view_type)
        self.transparent = bool(transparent)
        self.id = 0
        self.text = None
        self.subtext = None
        self.textValue = None
        self.iconResId = 0
        self.checked = False
        self.enabled = True
        self.collapsed = False
        self.texts = None
        self.intCallback = None
        self.switchListener = None
        self.hideDivider = False
        self.view = None
        self.object = None
        self.object2 = None
        self.intValue = 0
        self.longValue = 0
        self.clickCallback = None
        self.locked = False
        self.include = False
        self.factory = None

    @staticmethod
    def ofFactory(factory_class):
        factory = UItem.getFactory(factory_class)
        return UItem(factory.viewType)._with(factory=factory)

    @staticmethod
    def getFactory(factory_class):
        return UItemFactory._instances[factory_class]

    @staticmethod
    def findFactory(view_type):
        return UItemFactory._types.get(int(view_type))

    def instanceOf(self, factory_class):
        return self.factory is UItemFactory._instances.get(factory_class)

    def _with(self, **values):
        for name, value in values.items():
            setattr(self, name, value)
        return self

    @signature('android.view.View', returns='org.telegram.ui.Components.UItem')
    def _custom_view(view):
        return UItem(UItem.VIEW_TYPE_CUSTOM)._with(view=view)

    @signature('int', 'android.view.View', returns='org.telegram.ui.Components.UItem')
    def _custom_id_view(identifier, view):
        return UItem(UItem.VIEW_TYPE_CUSTOM)._with(id=int(identifier), view=view)

    @signature('android.view.View', 'int', returns='org.telegram.ui.Components.UItem')
    def _custom_view_id(view, identifier):
        return UItem(UItem.VIEW_TYPE_CUSTOM)._with(id=int(identifier), view=view)

    asCustom = staticmethod(variants(_custom_view, _custom_id_view, _custom_view_id))

    @staticmethod
    def asCustomShadow(*arguments):
        view = next(argument for argument in arguments if isinstance(argument, View))
        return UItem(UItem.VIEW_TYPE_CUSTOM, True)._with(view=view)

    @staticmethod
    def asFullyCustom(view):
        return UItem(UItem.VIEW_TYPE_FULLY_CUSTOM)._with(view=view)

    @staticmethod
    def asHeader(*arguments):
        identifier = arguments[0] if len(arguments) == 2 else 0
        return UItem(UItem.VIEW_TYPE_HEADER)._with(id=identifier, text=arguments[-1])

    @staticmethod
    def asLargeHeader(text):
        return UItem(UItem.VIEW_TYPE_LARGE_HEADER)._with(text=text)

    @staticmethod
    def asBlackHeader(text):
        return UItem(UItem.VIEW_TYPE_BLACK_HEADER)._with(text=text)

    @staticmethod
    def asButton(identifier, *arguments):
        item = UItem(UItem.VIEW_TYPE_TEXT)._with(id=int(identifier))
        values = list(arguments)
        if values and isinstance(values[0], int) and not isinstance(values[0], bool):
            item.iconResId = values.pop(0)
        elif values and values[0] is not None and hasattr(values[0], 'draw'):
            item.object = values.pop(0)
        item.text = values[0] if values else None
        item.textValue = values[1] if len(values) > 1 else None
        return item

    @staticmethod
    def asCheck(*arguments):
        identifier = arguments[0] if len(arguments) == 2 else 0
        return UItem(UItem.VIEW_TYPE_CHECK)._with(id=identifier, text=arguments[-1])

    @staticmethod
    def asRippleCheck(identifier, text):
        return UItem.asCheck(identifier, text)

    @staticmethod
    def asSwitch(identifier, text):
        return UItem(UItem.VIEW_TYPE_SWITCH)._with(id=int(identifier), text=text)

    @staticmethod
    def asSwitchNoIcon(identifier, text):
        return UItem.asSwitch(identifier, text)

    @staticmethod
    def asExpandableSwitch(identifier, text, subtext):
        return UItem(UItem.VIEW_TYPE_SWITCH)._with(id=int(identifier), text=text, subtext=subtext)

    @staticmethod
    def asExteraExpandableSwitch(identifier, text, subtext, switch_listener=None):
        return UItem(UItem.VIEW_TYPE_EXPANDABLE_SWITCH)._with(id=int(identifier), text=text, subtext=subtext, switchListener=switch_listener)

    @staticmethod
    def asRoundCheckbox(identifier, text):
        return UItem(UItem.VIEW_TYPE_ROUND_CHECKBOX)._with(id=int(identifier), text=text)

    @staticmethod
    def asSlideView(texts, selected, callback):
        return UItem(UItem.VIEW_TYPE_SLIDE, False)._with(texts=list(texts), intValue=int(selected), intCallback=callback)

    @staticmethod
    def asButtonCheck(identifier, text, subtext):
        return UItem(UItem.VIEW_TYPE_CHECK)._with(id=int(identifier), text=text, subtext=subtext)

    @staticmethod
    def asRadio(identifier, text, value=None):
        return UItem(UItem.VIEW_TYPE_RADIO)._with(id=int(identifier), text=text, textValue=value)

    @staticmethod
    def asRadioButton(identifier, text, subtext=None):
        return UItem.asRadio(identifier, text, subtext)

    @signature(returns='org.telegram.ui.Components.UItem')
    def _shadow_empty():
        return UItem(UItem.VIEW_TYPE_SHADOW, True)

    @signature('java.lang.CharSequence', returns='org.telegram.ui.Components.UItem')
    def _shadow_text(text):
        return UItem(UItem.VIEW_TYPE_SHADOW, True)._with(text=text)

    @signature('int', 'java.lang.CharSequence', returns='org.telegram.ui.Components.UItem')
    def _shadow_id_text(identifier, text):
        return UItem(UItem.VIEW_TYPE_SHADOW, True)._with(id=int(identifier), text=text)

    asShadow = staticmethod(variants(_shadow_empty, _shadow_text, _shadow_id_text))

    @staticmethod
    def asLargeShadow(text):
        return UItem(UItem.VIEW_TYPE_LARGE_SHADOW, True)._with(text=text)

    @staticmethod
    def asCenterShadow(text):
        return UItem(UItem.VIEW_TYPE_SHADOW, True)._with(text=text, accent=True)

    @staticmethod
    def asSpace(*arguments):
        return UItem(UItem.VIEW_TYPE_SPACE, True)._with(intValue=int(arguments[-1] if len(arguments) < 3 else arguments[1]))

    @staticmethod
    def asSettingsCell(identifier, *arguments):
        item = UItem(UItem.VIEW_TYPE_SETTINGS_CELL)._with(id=int(identifier))
        values = list(arguments)
        if values and isinstance(values[0], int) and not isinstance(values[0], bool):
            item.iconResId = values.pop(0)
        item.text = values[0] if values else None
        item.textValue = values[1] if len(values) > 1 else None
        return item

    def setTransparent(self, value):
        self.transparent = bool(value)
        return self

    def setChecked(self, checked):
        self.checked = bool(checked)
        return self

    def setEnabled(self, enabled):
        self.enabled = bool(enabled)
        return self

    def setCollapsed(self, collapsed):
        self.collapsed = bool(collapsed)
        return self

    def setClickCallback(self, callback):
        self.clickCallback = callback
        return self

    def isShadow(self):
        return self.viewType in (UItem.VIEW_TYPE_SHADOW, UItem.VIEW_TYPE_LARGE_SHADOW, UItem.VIEW_TYPE_SPACE) or self.transparent

    def equals(self, other):
        if not isinstance(other, UItem):
            return False
        if self.factory is not None and self.factory.equals is not None:
            return bool(self.factory.equals(self, other))
        return self.viewType == other.viewType and self.id == other.id and str(self.text) == str(other.text)


@java_class('org.telegram.ui.Components.UniversalAdapter')
class UniversalAdapter(SelectionAdapter):
    def __init__(self, list_view=None, context=None, current_account=0, class_guid=0, fill_items=None, resources_provider=None):
        SelectionAdapter.__init__(self)
        self._page = weakref.ref(list_view) if list_view is not None and context is None else None
        self.listView = list_view if context is not None else None
        self.context = context
        self.currentAccount = int(current_account)
        self.classGuid = int(class_guid)
        self.fillItems = fill_items
        self.resourcesProvider = resources_provider
        self.items = ArrayList()
        if self.fillItems is not None:
            self.update(False)

    def update(self, animated=False):
        page = self._page() if self._page is not None else None
        if page is not None:
            page.reload()
            return
        self.items.clear()
        if self.fillItems is not None:
            self.fillItems(self.items, self) if callable(self.fillItems) else self.fillItems.run(self.items, self)
        SelectionAdapter.notifyDataSetChanged(self)

    def notifyDataSetChanged(self):
        if self._page is not None:
            self.update(False)
        else:
            SelectionAdapter.notifyDataSetChanged(self)

    def getItemCount(self):
        page = self._page() if self._page is not None else None
        return len(page.items) if page is not None else len(self.items)

    def getItem(self, position):
        return self.items[int(position)]

    def getItemViewType(self, position):
        item = self.items[position]
        return 100000 + position if item.view is not None else item.viewType

    def onCreateViewHolder(self, parent, view_type):
        factory = UItem.findFactory(view_type)
        if factory is not None:
            view = factory.createView(parent.getContext(), self.listView, self.currentAccount, self.classGuid, self.resourcesProvider)
        else:
            item = next(item for index, item in enumerate(self.items) if self.getItemViewType(index) == view_type)
            view = self.create_view(parent.getContext(), item, self.resourcesProvider)
        return Holder(view)

    def onBindViewHolder(self, holder, position):
        item = self.items[position]
        if item.factory is not None:
            item.factory.bindView(holder.itemView, item, not item.hideDivider, self, self.listView)
        elif item.view is None and item.text is not None:
            if item.viewType in (UItem.VIEW_TYPE_HEADER, UItem.VIEW_TYPE_BLACK_HEADER, UItem.VIEW_TYPE_LARGE_HEADER):
                holder.itemView.setText(item.text)
            elif item.viewType in (UItem.VIEW_TYPE_SHADOW, UItem.VIEW_TYPE_LARGE_SHADOW):
                holder.itemView.setText(item.text)
            elif item.viewType in UniversalAdapter._CHECKED_TYPES:
                UniversalAdapter._bind_checked(holder.itemView, item)
            else:
                holder.itemView.setTextAndValueAndIcon(item.text, item.textValue, item.iconResId, not item.hideDivider)
        elif item.viewType == UItem.VIEW_TYPE_SLIDE:
            UniversalAdapter._bind_slide(holder.itemView, item)
        holder.itemView.setEnabled(item.enabled)

    _CHECKED_TYPES = (UItem.VIEW_TYPE_SWITCH, UItem.VIEW_TYPE_CHECK, UItem.VIEW_TYPE_RADIO,
                      UItem.VIEW_TYPE_ROUND_CHECKBOX, UItem.VIEW_TYPE_EXPANDABLE_SWITCH)

    @staticmethod
    def _bind_checked(cell, item):
        divider = not item.hideDivider
        if item.viewType == UItem.VIEW_TYPE_ROUND_CHECKBOX:
            cell.setPadding(_dp(48 if item.pad else 16), 0, _dp(16), 0)
            cell.setText(item.text, None, item.checked, divider)
        elif item.viewType == UItem.VIEW_TYPE_EXPANDABLE_SWITCH:
            summary = '%s %s' % (item.subtext or '', '▸' if item.collapsed else '▾')
            cell.setTextAndValueAndCheck(item.text, summary.strip(), item.checked, False, divider)
            if item.switchListener is not None:
                cell.checkBox.setOnClickListener(item.switchListener)
        elif item.viewType == UItem.VIEW_TYPE_SWITCH:
            if item.subtext:
                cell.setTextAndValueAndCheck(item.text, item.subtext, item.checked, False, divider)
            else:
                cell.setTextAndCheck(item.text, item.checked, divider)
        elif item.subtext:
            cell.setTextAndSubtitle(item.text, item.subtext, divider)
            cell.setChecked(item.checked)
        else:
            cell.setTextAndCheck(item.text, item.checked, divider)

    @staticmethod
    def _bind_slide(view, item):
        from onegram.emulation.android_app import _call
        view.setCallback(lambda index: _call(item.intCallback, 'run', index) if item.intCallback is not None else None)
        view.setOptions(item.intValue, *(item.texts or ()))

    def isEnabled(self, holder):
        item = self.items[holder.getBindingAdapterPosition()]
        return item.enabled and not item.isShadow()

    @staticmethod
    def create_view(context, item, provider=None):
        from onegram.emulation import telegram_cells
        kind = item.viewType
        if kind in (UItem.VIEW_TYPE_CUSTOM, UItem.VIEW_TYPE_FULLY_CUSTOM):
            view = item.view
            parent = view.getParent() if view is not None else None
            if parent is not None and hasattr(parent, 'removeView'):
                parent.removeView(view)
            if not item.transparent and kind == UItem.VIEW_TYPE_CUSTOM and view is not None and view.getBackground() is None:
                view.setBackgroundColor(color_by_name('windowBackgroundWhite'))
            return view
        if kind in (UItem.VIEW_TYPE_HEADER, UItem.VIEW_TYPE_BLACK_HEADER, UItem.VIEW_TYPE_LARGE_HEADER):
            cell = telegram_cells.HeaderCell(context)
            cell.setText(item.text)
            if kind == UItem.VIEW_TYPE_BLACK_HEADER:
                cell.setTextColor(color_by_name('windowBackgroundWhiteBlackText'))
            if kind == UItem.VIEW_TYPE_LARGE_HEADER:
                cell.setTextSize(20)
            cell.setBackgroundColor(color_by_name('windowBackgroundWhite'))
            return cell
        if kind in (UItem.VIEW_TYPE_SHADOW, UItem.VIEW_TYPE_LARGE_SHADOW):
            if item.text:
                cell = telegram_cells.TextInfoPrivacyCell(context)
                cell.setText(item.text)
                return cell
            cell = telegram_cells.ShadowSectionCell(context)
            if kind == UItem.VIEW_TYPE_LARGE_SHADOW:
                cell.setSize(24)
            return cell
        if kind == UItem.VIEW_TYPE_SPACE:
            from onegram.emulation.android_widget import Space
            space = Space(context)
            space.setMinimumHeight(_dp(item.intValue))
            return space
        if kind == UItem.VIEW_TYPE_SLIDE:
            from onegram.emulation.telegram_slide_choose import SlideChooseView
            cell = SlideChooseView(context, provider)
            UniversalAdapter._bind_slide(cell, item)
        elif kind in UniversalAdapter._CHECKED_TYPES:
            if kind in (UItem.VIEW_TYPE_SWITCH, UItem.VIEW_TYPE_EXPANDABLE_SWITCH):
                cell = telegram_cells.TextCheckCell(context)
            elif kind == UItem.VIEW_TYPE_ROUND_CHECKBOX:
                cell = telegram_cells.CheckBoxCell(context)
                cell.setOnClickListener(None)
                cell.setClickable(False)
                cell.checkBox.setClickable(False)
                cell.setMinimumHeight(_dp(50))
            else:
                cell = telegram_cells.TextCell(context)
            UniversalAdapter._bind_checked(cell, item)
        elif kind == UItem.VIEW_TYPE_SETTINGS_CELL:
            cell = telegram_cells.TextSettingsCell(context)
            if item.iconResId:
                cell.setTextAndIcon(item.text, item.iconResId, not item.hideDivider)
            else:
                cell.setTextAndValue(item.text, item.textValue, not item.hideDivider)
        else:
            cell = telegram_cells.TextCell(context)
            icon = item.iconResId or item.object
            if item.textValue is not None:
                cell.setTextAndValueAndIcon(item.text, item.textValue, icon, not item.hideDivider)
            elif icon:
                cell.setTextAndIcon(item.text, icon, not item.hideDivider)
            else:
                cell.setText(item.text, not item.hideDivider)
            if item.red:
                cell.setColors(-1, 'text_RedRegular')
                cell.getTextView().setTextColor(color_by_name('text_RedRegular'))
            elif item.accent:
                cell.getTextView().setTextColor(color_by_name('windowBackgroundWhiteBlueText4'))
        cell.setBackgroundColor(color_by_name('windowBackgroundWhite'))
        cell.setEnabled(item.enabled)
        return cell


class SimpleFactory(JavaObject):
    def __init__(self, handle):
        self._handle = handle

    def factory(self):
        return self._handle.factory


def describe_custom(item):
    factory = getattr(item.factory, 'factory', lambda: None)() if item.factory is not None else None
    if factory is not None:
        return {'type': 'custom', 'clickable': bool(factory.is_clickable), 'shadow': bool(factory.is_shadow), 'long_click': factory.on_long_click is not None}
    if item.item is not None:
        uitem = item.item
        clickable = not uitem.isShadow() and uitem.viewType not in (UItem.VIEW_TYPE_HEADER, UItem.VIEW_TYPE_BLACK_HEADER, UItem.VIEW_TYPE_LARGE_HEADER, UItem.VIEW_TYPE_SLIDE)
        return {'type': 'custom', 'clickable': clickable, 'shadow': uitem.isShadow()}
    return {'type': 'custom', 'clickable': False, 'shadow': False}


def _register_view(page, row, view, uitem):
    with _lock:
        _row_views[(page.identifier, row.description['id'])] = (weakref.ref(view), uitem)


def _bound(page, row):
    with _lock:
        entry = _row_views.get((page.identifier, row.description['id']))
    if entry is None:
        return None, None
    return entry[0](), entry[1]


def row_view(page, row):
    return _bound(page, row)[0]


def _plugin_instance(page):
    return page.record().instance


def custom_click(page, row):
    factory = getattr(row.item.factory, 'factory', lambda: None)() if row.item.factory is not None else None
    view, uitem = _bound(page, row)
    if factory is not None and factory.on_click is not None:
        factory.on_click(_plugin_instance(page), uitem, view)
    elif uitem is not None and uitem.clickCallback is not None:
        from onegram.emulation.android_app import _call
        _call(uitem.clickCallback, 'run', view)


def custom_long_click(page, row):
    factory = getattr(row.item.factory, 'factory', lambda: None)() if row.item.factory is not None else None
    view, uitem = _bound(page, row)
    if factory is not None and factory.on_long_click is not None:
        return bool(factory.on_long_click(_plugin_instance(page), uitem, view))
    return False


def page_closed(page):
    with _lock:
        for key in [key for key in _row_views if key[0] == page.identifier]:
            del _row_views[key]


def _custom_view(fragment, page, row, context, list_view, adapter):
    item = row.item
    factory = getattr(item.factory, 'factory', lambda: None)() if item.factory is not None else None
    record = page.record()
    if factory is not None:
        uitem = factory.create_item(record.instance, item, item.factory_args) if factory.create_item is not None else None
        if uitem is None:
            uitem = UItem(UItem.VIEW_TYPE_FACTORY, factory.is_shadow)
            uitem.object = item.factory_args
        uitem.factory = factory
        view = factory.create_view(context, list_view, fragment.currentAccount, fragment.classGuid, fragment.getResourceProvider())
        factory.bind_view(view, uitem, row.description.get('divider', False), adapter, list_view)
        if factory.attached_view is not None:
            factory.attached_view(list_view, view, uitem)
        return view, uitem
    if item.item is not None:
        return UniversalAdapter.create_view(context, item.item, fragment.getResourceProvider()), item.item
    view = item.view
    parent = view.getParent() if view is not None else None
    if parent is not None and hasattr(parent, 'removeView'):
        parent.removeView(view)
    return view, None


@java_class('com.exteragram.messenger.plugins.Plugin')
class Plugin(JavaObject):
    def __init__(self, record):
        self._record = record

    def _metadata(self, name):
        return self._record.metadata.get(name) or ''

    @signature(returns='java.lang.String')
    def getId(self):
        return self._record.id

    def getName(self):
        return self._metadata('name') or self._record.id

    def getDescription(self):
        return self._metadata('description')

    def getAuthor(self):
        return self._metadata('author')

    def getVersion(self):
        return self._metadata('version')

    def getIcon(self):
        return self._metadata('icon')

    def getMinVersion(self):
        return self._metadata('min_version')

    def getPath(self):
        return self._record.path

    def isEnabled(self):
        return self._record.enabled

    def setEnabled(self, enabled):
        return plugins.manager().set_enabled(self._record.id, bool(enabled), wait=False)

    def isLoaded(self):
        return self._record.state == plugins.STATE_LOADED

    def hasError(self):
        return bool(self._record.error)

    def getError(self):
        return self._record.error

    def setError(self, error):
        self._record.error = None if error is None else (error.toString() if hasattr(error, 'toString') else str(error))
        events.post('changed')

    def getEngine(self):
        return PluginsConstants.PYTHON

    def hasSettings(self):
        return self._record.has_settings()

    def equals(self, other):
        return isinstance(other, Plugin) and other._record is self._record

    def hashCode(self):
        return hash(self._record.id) & 0x7fffffff

    def toString(self):
        return 'Plugin{%s}' % self._record.id


class _PluginMap(HashMap):
    def _sync(self):
        records = plugins.manager().records()
        cache = PluginsController._wrappers
        current = {}
        for record in records:
            wrapper = cache.get(record.id)
            if wrapper is None or wrapper._record is not record:
                wrapper = Plugin(record)
                cache[record.id] = wrapper
            current[record.id] = wrapper
        for identifier in list(cache):
            if identifier not in current:
                del cache[identifier]
        HashMap.clear(self)
        for identifier, wrapper in current.items():
            HashMap.put(self, identifier, wrapper)

    def get(self, key, *arguments):
        self._sync()
        return HashMap.get(self, key, *arguments)

    def containsKey(self, key):
        self._sync()
        return HashMap.containsKey(self, key)

    def keySet(self):
        self._sync()
        return HashMap.keySet(self)

    def values(self):
        self._sync()
        return HashMap.values(self)

    def entrySet(self):
        self._sync()
        return HashMap.entrySet(self)

    def size(self):
        self._sync()
        return HashMap.size(self)

    def isEmpty(self):
        self._sync()
        return HashMap.isEmpty(self)

    def __iter__(self):
        self._sync()
        return HashMap.__iter__(self)

    def __len__(self):
        self._sync()
        return HashMap.__len__(self)

    def keys(self):
        self._sync()
        return list(HashMap.keySet(self))


class _Instances(HashMap):
    def _sync(self):
        HashMap.clear(self)
        for record in plugins.manager().records():
            if record.instance is not None:
                HashMap.put(self, record.id, record.instance)

    def get(self, key, *arguments):
        self._sync()
        return HashMap.get(self, key, *arguments)

    def containsKey(self, key):
        self._sync()
        return HashMap.containsKey(self, key)

    def keySet(self):
        self._sync()
        return HashMap.keySet(self)

    def values(self):
        self._sync()
        return HashMap.values(self)

    def entrySet(self):
        self._sync()
        return HashMap.entrySet(self)

    def size(self):
        self._sync()
        return HashMap.size(self)

    def __iter__(self):
        self._sync()
        return HashMap.__iter__(self)

    def __len__(self):
        self._sync()
        return HashMap.__len__(self)


@java_class('com.exteragram.messenger.plugins.PythonPluginsEngine')
class PythonPluginsEngine(JavaObject):
    def __init__(self):
        self.pluginInstances = _Instances()

    def getName(self):
        return PluginsConstants.PYTHON

    def getPluginPath(self, identifier):
        record = plugins.manager().record(str(identifier))
        return record.path if record is not None else None

    def getAllPluginSettings(self, identifier):
        record = plugins.manager().record(str(identifier))
        result = HashMap()
        if record is not None:
            for key, value in record.settings.export().items():
                result.put(key, value)
        return result

    def setPluginSetting(self, identifier, key, value):
        record = plugins.manager().record(str(identifier))
        if record is not None:
            record.settings.set(str(key), value)

    def loadPlugin(self, identifier, path, *arguments):
        callback = arguments[-1] if arguments else None
        PluginsController.getInstance().loadPluginFromFile(path, callback)

    def loadPluginFromFile(self, path, *arguments):
        callback = arguments[-1] if arguments else None
        PluginsController.getInstance().loadPluginFromFile(path, callback)

    def loadPlugins(self, callback=None):
        manager = plugins.manager()

        def apply():
            for record in manager.records():
                if manager.is_enabled(record.id) and not record.loaded:
                    manager.load(record)
            if callback is not None:
                native_views.post(lambda: _run(callback))
        _background(apply)

    def unloadPlugin(self, identifier):
        record = plugins.manager().record(str(identifier))
        if record is None:
            raise plugins.PluginError('Unknown plugin ' + str(identifier))
        plugins.manager().unload(record)

    def setPluginEnabled(self, identifier, enabled, *arguments):
        PluginsController.getInstance().setPluginEnabled(identifier, enabled, *arguments)


def _run(callback):
    from onegram.emulation.android_app import _call
    _call(callback, 'run')


@java_class('com.exteragram.messenger.plugins.PluginsController')
class PluginsController(JavaObject):
    _instance = None
    _wrappers = {}
    engines = HashMap()

    def __init__(self):
        from onegram import paths
        from onegram.emulation.java_io import File
        self.plugins = _PluginMap()
        self.pluginsDir = File(paths.get('plugins'))

    @staticmethod
    def getEngines():
        return PluginsController.engines

    @staticmethod
    @signature('java.lang.Runnable', returns='void')
    def runOnPluginsQueue(runnable):
        _background(lambda: _run(runnable))

    @signature('java.lang.String', returns='void')
    def _open_settings(plugin_id):
        open_plugin_settings(plugin_id)

    @signature('java.lang.String', 'java.lang.String', returns='void')
    def _open_linked_setting(plugin_id, link_alias):
        open_plugin_settings(plugin_id, link_alias)

    openPluginSettings = staticmethod(variants(_open_settings, _open_linked_setting))

    def getPluginEngine(self, identifier):
        return PluginsController.engines.get(PluginsConstants.PYTHON) if plugins.manager().record(str(identifier)) is not None else None

    def getPluginPath(self, identifier):
        record = plugins.manager().record(str(identifier))
        return record.path if record is not None else None

    def getPluginsDir(self):
        return self.pluginsDir

    @signature('java.lang.String', returns='void')
    def _load_plugin_settings(self, identifier):
        plugins.manager().reload_settings(str(identifier))

    @signature(returns='void')
    def _load_all_settings(self):
        manager = plugins.manager()
        for record in manager.records():
            manager.reload_settings(record.id)

    loadPluginSettings = variants(_load_plugin_settings, _load_all_settings)

    def getPluginSettingsPreferences(self, identifier):
        record = plugins.manager().record(str(identifier))
        return HashMap(record.settings.export()) if record is not None else HashMap()

    def hasPluginSettingsPreferences(self, identifier):
        record = plugins.manager().record(str(identifier))
        return bool(record is not None and record.settings.export())

    def clearPluginSettingsPreferences(self, identifier, *arguments):
        record = plugins.manager().record(str(identifier))
        if record is not None:
            record.settings.clear()

    def getPluginSettingBoolean(self, identifier, key, default=False):
        record = plugins.manager().record(str(identifier))
        return bool(record.settings.get(str(key), default)) if record is not None else bool(default)

    def getPluginSettingInt(self, identifier, key, default=0):
        record = plugins.manager().record(str(identifier))
        return int(record.settings.get(str(key), default)) if record is not None else int(default)

    def getPluginSettingString(self, identifier, key, default=None):
        record = plugins.manager().record(str(identifier))
        value = record.settings.get(str(key), default) if record is not None else default
        return str(value) if value is not None else None

    def setPluginSetting(self, identifier, key, value):
        from onegram.emulation.java_lang import IllegalArgumentException
        record = plugins.manager().record(str(identifier))
        if record is None:
            raise IllegalArgumentException('Unknown plugin ' + str(identifier))
        record.settings.set(str(key), value)

    def getInitialized(self):
        return plugins.manager().engine_enabled

    def isPluginEngineAvailable(self):
        return plugins.manager().engine_enabled

    def isPluginEngineSupported(self):
        return True

    @signature('java.lang.String', 'de.robv.android.xposed.XC_MethodHook$Unhook', returns='void')
    def addXposedHook(self, identifier, unhook):
        from onegram.emulation.java_lang import IllegalArgumentException
        record = plugins.manager().record(str(identifier))
        if record is None:
            raise IllegalArgumentException('Unknown plugin ' + str(identifier))
        if unhook is None or not callable(getattr(unhook, 'unhook', None)):
            raise IllegalArgumentException('Expected a live Xposed unhook handle')
        if getattr(unhook, '_record', None) is not record:
            record.add_cleanup(unhook.unhook)

    @signature('java.lang.String', 'java.util.ArrayList', returns='void')
    def addXposedHooks(self, identifier, unhooks):
        for unhook in unhooks:
            self.addXposedHook(identifier, unhook)

    @signature('java.lang.String', 'de.robv.android.xposed.XC_MethodHook$Unhook', returns='void')
    def removeXposedHook(self, identifier, unhook):
        record = plugins.manager().record(str(identifier))
        if record is not None and unhook is not None:
            record.remove_cleanup(unhook.unhook)

    def removeHooksByPluginId(self, identifier):
        record = plugins.manager().record(str(identifier))
        if record is not None:
            with record.lock:
                hooks = [cleanup for cleanup in record.cleanups if getattr(getattr(cleanup, '__self__', None), 'getHookedMethod', None)]
            for cleanup in hooks:
                cleanup()

    @staticmethod
    def getInstance():
        if PluginsController._instance is None:
            PluginsController._instance = PluginsController()
        return PluginsController._instance

    @staticmethod
    def isPlugin(source):
        from onegram import structured
        if source is None:
            return False
        if hasattr(source, 'getDocumentName'):
            name = source.getDocumentName()
        elif hasattr(source, 'getName'):
            name = source.getName()
        else:
            name = source
        return str(name or '').lower().endswith(('.plugin',) + tuple(structured.ARCHIVE_SUFFIXES))

    def getPlugin(self, identifier):
        return self.plugins.get(str(identifier))

    def isPluginEnabled(self, identifier):
        return plugins.manager().is_enabled(str(identifier))

    def setPluginEnabled(self, identifier, enabled, *arguments):
        callback = arguments[-1] if arguments else None
        manager = plugins.manager()

        def apply():
            error = None
            try:
                manager.set_enabled(str(identifier), bool(enabled))
            except Exception as failure:
                error = str(failure)
            if callback is not None:
                native_views.post(lambda: _deliver(callback, error))
        _background(apply)

    def loadPluginFromFile(self, path, *arguments):
        callback = arguments[-1] if arguments else None

        def apply():
            error = None
            try:
                plugins.manager().install(str(path), True)
            except Exception as failure:
                error = str(failure)
            if callback is not None:
                native_views.post(lambda: _deliver(callback, error))
        _background(apply)

    def deletePlugin(self, identifier, *arguments):
        callback = arguments[-1] if arguments else None

        def apply():
            error = None
            try:
                plugins.manager().delete(str(identifier))
            except Exception as failure:
                error = str(failure)
            if callback is not None:
                native_views.post(lambda: _deliver(callback, error))
        _background(apply)

    def reloadPlugin(self, identifier):
        _background(lambda: plugins.manager().reload(str(identifier)))

    def hasPluginSettings(self, identifier):
        record = plugins.manager().record(str(identifier))
        return record is not None and record.has_settings()

    def isEngineEnabled(self):
        return plugins.manager().engine_enabled

    def shutdown(self):
        plugins.manager().set_engine_enabled(False, wait=False)

    def init(self):
        plugins.manager().set_engine_enabled(True, wait=False)

    def restart(self):
        from onegram.emulation.exteragram_settings import ExteraConfig
        manager = plugins.manager()
        manager.set_engine_enabled(False, wait=False)
        if not ExteraConfig.pluginsSafeMode:
            manager.set_engine_enabled(True, wait=False)

    def isDevModeEnabled(self):
        return plugins.manager().developer_mode

    def showInstallDialog(self, fragment, path, *arguments):
        from onegram.emulation.telegram_alert import AlertDialog
        try:
            info = plugins.manager().inspect(str(path))
        except Exception as failure:
            from onegram.emulation.telegram_components import BulletinFactory
            BulletinFactory.of(fragment).createErrorBulletin(str(failure)).show()
            return
        builder = AlertDialog.Builder(fragment.getParentActivity() if fragment is not None else None)
        builder.setTitle(_string('install_title'))
        details = [info.get('name') or info.get('id') or '']
        if info.get('version'):
            details.append(_string('version') + ': ' + str(info['version']))
        if info.get('author'):
            details.append(_string('author') + ': ' + str(info['author']))
        if info.get('description'):
            details.append(str(info['description']))
        builder.setMessage('\n'.join(details))
        builder.setPositiveButton(_string('install'), lambda dialog, which: self.loadPluginFromFile(path, lambda error: _installed(fragment, error)))
        builder.setNegativeButton(_string('cancel'), None)
        builder.show()


PluginsController.engines.put(PluginsConstants.PYTHON, PythonPluginsEngine())


@java_class('com.exteragram.messenger.plugins.ui.PluginsActivity')
class PluginsActivity(BaseFragment):
    def _create_native(self):
        from onegram.native import uikit
        if not uikit.has_class('TGPluginsController'):
            raise RuntimeError('Native TGPluginsController is unavailable')
        return uikit.cls('TGPluginsController').send('alloc').send('init')

    @signature('android.content.Context', returns='android.view.View')
    def createView(self, context):
        from onegram.emulation.android_widget import LinearLayout
        self.fragmentView = LinearLayout(context)
        return self.fragmentView

    @signature('java.util.ArrayList', 'org.telegram.ui.Components.UniversalAdapter', returns='void')
    def fillItems(self, items, adapter):
        for index, record in enumerate(plugins.manager().records()):
            item = UItem.asButton(index, record.metadata.get('name') or record.id)
            item.textValue = record.state
            item.object = Plugin(record)
            items.add(item)


def _installed(fragment, error):
    from onegram.emulation.telegram_components import BulletinFactory
    factory = BulletinFactory.of(fragment) if fragment is not None else BulletinFactory.global_()
    if error is None:
        factory.createSuccessBulletin(_string('installed')).show()
    else:
        factory.createErrorBulletin(error).show()


def _deliver(callback, error):
    from onegram.emulation.android_app import _call
    _call(callback, 'run', error)


def _background(function):
    from onegram import scope
    context = scope.capture()

    def run():
        try:
            context.copy().run(function)
        except Exception:
            sink.report_exception('PluginsController task')
    try:
        import _onegram
    except ImportError:
        run()
        return
    _onegram.run_on_queue('pluginsQueue', run)


@java_class('com.exteragram.messenger.plugins.ui.PluginSettingsActivity')
class PluginSettingsActivity(BaseFragment):
    __java_instance_fields__ = {'plugin': 'com.exteragram.messenger.plugins.Plugin', 'items': 'java.util.ArrayList'}
    def __init__(self, plugin, page=None, link_alias=None):
        BaseFragment.__init__(self)
        self._focused_alias = link_alias
        self._linked_views = {}
        self._scroll = None
        self._plugin_id = plugin.getId() if isinstance(plugin, Plugin) else str(plugin)
        self.plugin = plugin if isinstance(plugin, Plugin) else Plugin(plugins.manager().record(self._plugin_id))
        self.items = ArrayList()
        self._settings_items = {}
        self._description = page
        self._rows = []
        self._list = None
        self._adapter = UniversalAdapter(self)
        self._observer = None
        self._shown = None
        self._reset_item = None
        self._pending_edits = {}

    def onFragmentCreate(self):
        if self._description is None:
            self._description = settings_ui.open_page(self._plugin_id)
        self._observer = self._settings_event
        events.observe(self._observer)
        return True

    def _settings_event(self, name, payload):
        if name == 'changed':
            record = plugins.manager().record(self._plugin_id)
            if record is None or not record.loaded:
                native_views.post(self.finishFragment)
        if name == 'settings' and payload == self._plugin_id:
            native_views.post(self.reload)

    def onFragmentDestroy(self):
        self._flush_edits()
        BaseFragment.onFragmentDestroy(self)
        if self._observer is not None:
            events.unobserve(self._observer)
            self._observer = None
        if self._description is not None:
            settings_ui.close_page(self._description['page'])

    @signature('android.content.Context', returns='android.view.View')
    def createView(self, context):
        from onegram.emulation.android_widget import LinearLayout, ScrollView
        if self.actionBar is None:
            self.actionBar = self.createActionBar(context)
        self.actionBar.setTitle(self._description.get('title'))
        if self._reset_item is None and settings_ui.is_root_page(self._description['page']):
            self._reset_item = self.actionBar.createMenu().addItem(0, _icon('msg_reset'))
            self._reset_item.setContentDescription(_string('reset'))
            self._reset_item.setOnClickListener(lambda view: self._confirm_reset())
            self._update_reset_item()
        scroll = ScrollView(context)
        scroll.setBackgroundColor(color_by_name('windowBackgroundGray'))
        scroll.setFillViewport(True)
        container = LinearLayout(context)
        container.setOrientation(LinearLayout.VERTICAL)
        scroll.addView(container)
        self._list = container
        self._scroll = scroll
        self.fragmentView = scroll
        self._populate()
        return scroll

    def onTransitionAnimationEnd(self, is_open, backward):
        BaseFragment.onTransitionAnimationEnd(self, is_open, backward)
        if is_open and not backward:
            self._reveal_focused_row()

    def _reveal_focused_row(self):
        alias, self._focused_alias = self._focused_alias, None
        view = self._linked_views.get(str(alias or '').lower())
        if view is None or self._scroll is None:
            return
        from onegram.emulation.android_graphics_drawable import ColorDrawable
        self._scroll.smoothScrollTo(0, max(0, view.getTop() - (self._scroll.getHeight() - view.getHeight()) // 2))
        highlight = ColorDrawable(color_by_name('featuredStickers_addButton') & 0xffffff | _FOCUS_HIGHLIGHT_ALPHA << 24)
        view.setForeground(highlight)
        native_views.post(lambda: view.setForeground(None) if view.getForeground() is highlight else None, _FOCUS_HIGHLIGHT_DURATION)

    def reload(self):
        if self._description is None or self.isFinished:
            return
        try:
            self._description = settings_ui.rebuild(self._description['page'])
        except KeyError:
            return
        self._update_reset_item()
        if self._shown != self._snapshot():
            self._populate()

    def _snapshot(self):
        rows = settings_ui._page(self._description['page']).rows
        if any(row.kind == 'custom' for row in rows) or _fill_items_hooked():
            return object()
        return [{key: value for key, value in row.description.items() if key != 'divider'} for row in rows]

    def _current(self, page, description):
        rows = page.rows
        index = description['id']
        return rows[index].description if index < len(rows) else description

    def _change(self, page, description, value):
        identifier = description['id']
        shown = self._shown
        if isinstance(shown, list) and identifier < len(shown):
            shown[identifier]['value'] = value

        def apply():
            try:
                settings_ui.action(page.identifier, identifier, 'change', value)
            except (KeyError, IndexError):
                return
            native_views.post(self.reload)
        _background(apply)

    def _flush_edits(self):
        from onegram.emulation.telegram_messenger import AndroidUtilities
        pending, self._pending_edits = self._pending_edits, {}
        for identifier, (save, field) in pending.items():
            AndroidUtilities.cancelRunOnUIThread(save)
            settings_ui.action(self._description['page'], identifier, 'change', str(field.getText()))

    def _update_reset_item(self):
        if self._reset_item is not None:
            stored = PluginsController.getInstance().hasPluginSettingsPreferences(self._plugin_id)
            self._reset_item.setVisibility(View.VISIBLE if stored else View.GONE)

    def _confirm_reset(self):
        from onegram.emulation.telegram_alert import AlertDialog
        from onegram.emulation.telegram_messenger import AndroidUtilities
        name = self.plugin.getName()
        builder = AlertDialog.Builder(self.getParentActivity())
        builder.setTitle(_string('reset_title'))
        builder.setMessage(AndroidUtilities.replaceTags(_string('reset_question') % name))
        builder.setPositiveButton(_string('reset'), lambda dialog, which: self._reset(name))
        builder.setNegativeButton(_string('cancel'), None)
        dialog = builder.show()
        button = dialog.getButton(AlertDialog.BUTTON_POSITIVE)
        if button is not None:
            button.setTextColor(color_by_name('text_RedBold'))

    def _reset(self, name):
        from onegram.emulation.telegram_components import BulletinFactory
        self._pending_edits.clear()

        def announce():
            BulletinFactory.of(self).createSimpleBulletin(_raw('info'), _string('reset_done') % name).show()

        def apply():
            PluginsController.getInstance().clearPluginSettingsPreferences(self._plugin_id)
            plugins.manager().reload_settings(self._plugin_id)
            native_views.post(announce)
        _background(apply)

    @signature('java.util.ArrayList', 'org.telegram.ui.Components.UniversalAdapter', returns='void')
    def fillItems(self, items, adapter):
        page = settings_ui._page(self._description['page'])
        self._settings_items = {}
        for row in page.rows:
            description = row.description
            kind = description['type']
            identifier = description['id']
            text = description.get('text') or ''
            if kind == 'header':
                item = UItem.asHeader(identifier, text)
            elif kind == 'divider':
                item = UItem.asShadow(_formatted(self, text))
            elif kind == 'switch':
                item = UItem.asSwitch(identifier, text).setChecked(description['value'])
            elif kind in ('text', 'selector', 'input'):
                item = UItem.asButton(identifier, _icon(description.get('icon')), text)
                if kind == 'selector':
                    options = description['items']
                    value = description['value']
                    item.textValue = options[value] if 0 <= value < len(options) else ''
                elif kind == 'input':
                    item.textValue = description['value']
            elif kind == 'slider':
                item = UItem.asFullyCustom(self._slider(page, row, description, self.getContext()))
            elif kind == 'edit_text':
                item = UItem.asFullyCustom(self._edit_text(page, row, description, self.getContext()))
            elif kind == 'custom':
                view, item = _custom_view(self, page, row, self.getContext(), self._list, adapter)
                if item is None:
                    item = UItem.asCustom(view)
                else:
                    item.view = view
            else:
                raise ValueError('Unsupported settings row %s' % kind)
            item.subtext = description.get('subtext')
            item.enabled = not description.get('disabled')
            self._settings_items[id(item)] = row
            items.add(item)

    def _populate(self):
        container = self._list
        if container is None:
            return
        from onegram import scope
        from onegram.emulation.android_app import _call
        container.removeAllViews()
        self._linked_views = {}
        page = settings_ui._page(self._description['page'])
        context = container.getContext()
        self.items = ArrayList()
        with scope.plugin(page.record()):
            self.fillItems(self.items, self._adapter)
        self._rows = list(self.items)
        self._shown = self._snapshot()
        for index, item in enumerate(self.items):
            following = self.items[index + 1] if index + 1 < len(self.items) else None
            divider = following is not None and not following.isShadow() and following.viewType not in (UItem.VIEW_TYPE_HEADER, UItem.VIEW_TYPE_BLACK_HEADER, UItem.VIEW_TYPE_LARGE_HEADER)
            item.hideDivider = not divider
            row = self._settings_items.get(id(item))
            if item.view is not None:
                view = item.view
                parent = view.getParent()
                if parent is not None:
                    parent.removeView(view)
            elif row is not None:
                description = dict(row.description)
                if 'text' in description:
                    description['text'] = item.text if description['type'] == 'divider' else str(item.text or '')
                if description['type'] == 'switch':
                    description['value'] = item.checked
                view, _ = self._view_for(page, row, description, context, divider)
            else:
                view = UniversalAdapter.create_view(context, item, self.getResourceProvider())
            if view is None:
                continue
            if row is not None:
                row.description['divider'] = divider
                _register_view(page, row, view, item)
                self._bind_clicks(page, row, row.description, view)
                if row.description.get('link_alias'):
                    self._linked_views.setdefault(str(row.description['link_alias']).lower(), view)
            if item.clickCallback is not None:
                view.setOnClickListener(lambda child, callback=item.clickCallback: _call(callback, 'run'))
            view.setEnabled(item.enabled)
            container.addView(view)
        if self.items and not self.items[-1].isShadow():
            from onegram.emulation import telegram_cells
            container.addView(telegram_cells.ShadowSectionCell(context))

    def _view_for(self, page, row, description, context, divider):
        from onegram.emulation import telegram_cells
        kind = description['type']
        white = color_by_name('windowBackgroundWhite')
        if kind == 'header':
            cell = telegram_cells.HeaderCell(context)
            cell.setText(description['text'])
            cell.setBackgroundColor(white)
            return cell, None
        if kind == 'divider':
            if description.get('text'):
                cell = telegram_cells.TextInfoPrivacyCell(context)
                cell.setText(description['text'])
            else:
                cell = telegram_cells.ShadowSectionCell(context)
            return cell, None
        if kind == 'switch':
            if description.get('icon'):
                cell = telegram_cells.TextCell(context)
                cell.setTextAndCheckAndIcon(description['text'], description['value'], _icon(description['icon']), divider)
                if description.get('subtext'):
                    cell.setMultilineSubtitle(description['subtext'])
            else:
                cell = telegram_cells.TextCheckCell(context)
                if description.get('subtext'):
                    cell.setTextAndValueAndCheck(description['text'], description['subtext'], description['value'], True, divider)
                else:
                    cell.setTextAndCheck(description['text'], description['value'], divider)
            cell.setBackgroundColor(white)
            return cell, None
        if kind == 'selector':
            items = description['items']
            value = items[description['value']] if 0 <= description['value'] < len(items) else ''
            cell = telegram_cells.TextCell(context)
            cell.setTextAndValueAndIcon(description['text'], value, _icon(description.get('icon')), divider)
            cell.setBackgroundColor(white)
            return cell, None
        if kind == 'input':
            cell = telegram_cells.TextCell(context)
            cell.setTextAndValueAndIcon(description['text'], description.get('value') or '', _icon(description.get('icon')), divider)
            cell.setBackgroundColor(white)
            return cell, None
        if kind == 'text':
            cell = telegram_cells.TextCell(context)
            icon = _icon(description.get('icon'))
            if description.get('subtext'):
                cell.setTextAndSubtitleAndIcon(description['text'], description['subtext'], icon, divider)
            else:
                cell.setTextAndIcon(description['text'], icon, divider)
            if description.get('red'):
                cell.getTextView().setTextColor(color_by_name('text_RedRegular'))
                cell.getImageView().setColorFilter(color_by_name('text_RedRegular'))
            elif description.get('accent'):
                cell.getTextView().setTextColor(color_by_name('windowBackgroundWhiteBlueText4'))
                cell.getImageView().setColorFilter(color_by_name('windowBackgroundWhiteBlueText4'))
            cell.setBackgroundColor(white)
            return cell, None
        if kind == 'edit_text':
            return self._edit_text(page, row, description, context), None
        if kind == 'custom':
            return _custom_view(self, page, row, context, self._list, self._adapter)
        return None, None

    def _slider(self, page, row, description, context):
        import math
        from onegram.emulation.android_widget import LinearLayout, TextView, SeekBar
        from onegram.emulation.telegram_components import LayoutHelper
        container = LinearLayout(context)
        container.setOrientation(LinearLayout.VERTICAL)
        container.setPadding(_dp(21), _dp(10), _dp(21), _dp(8))
        container.setBackgroundColor(color_by_name('windowBackgroundWhite'))
        label = TextView(context)
        label.setTextSize(1, 16)
        label.setTextColor(color_by_name('windowBackgroundWhiteBlackText'))
        container.addView(label, LayoutHelper.createLinear(-1, -2))
        slider = SeekBar(context)
        slider.setMax(int(math.ceil((description['max'] - description['min']) / description['step'])))
        slider.setProgress(int(math.floor((description['value'] - description['min']) / description['step'] + 0.5)))
        container.addView(slider, LayoutHelper.createLinear(-1, 36))
        if description.get('subtext'):
            detail = TextView(context)
            detail.setTextSize(1, 13)
            detail.setTextColor(color_by_name('windowBackgroundWhiteGrayText'))
            detail.setText(description['subtext'])
            container.addView(detail, LayoutHelper.createLinear(-1, -2))
        item = row.item
        fragment = self

        def display(value):
            label.setText('%s: %s' % (description['text'], format(value, '.12g')))

        display(description['value'])

        class Listener(SeekBar.OnSeekBarChangeListener):
            def onProgressChanged(self, bar, progress, from_user):
                display(item.normalize(description['min'] + progress * description['step']))

            def onStartTrackingTouch(self, bar):
                pass

            def onStopTrackingTouch(self, bar):
                value = item.normalize(description['min'] + bar.getProgress() * description['step'])
                if value != description['value']:
                    description['value'] = value
                    fragment._change(page, description, value)
                bar.setProgress(int(math.floor((value - description['min']) / description['step'] + 0.5)))
                display(value)

        slider.setOnSeekBarChangeListener(Listener())
        return container

    def _edit_text(self, page, row, description, context):
        from onegram.emulation.android_widget import EditText, FrameLayout
        from onegram.emulation.android_text import InputFilter, TextWatcher
        from onegram.emulation.telegram_components import LayoutHelper
        from onegram.emulation.telegram_messenger import AndroidUtilities
        frame = FrameLayout(context)
        frame.setBackgroundColor(color_by_name('windowBackgroundWhite'))
        field = EditText(context)
        field.setTextSize(1, 16)
        field.setTextColor(color_by_name('windowBackgroundWhiteBlackText'))
        field.setHintTextColor(color_by_name('windowBackgroundWhiteHintText'))
        field.setHint(description.get('hint') or '')
        field.setText(description.get('value') or '')
        field.setSingleLine(not description.get('multiline'))
        filters = []
        mask = _mask_filter(description.get('mask'))
        if mask is not None:
            filters.append(mask)
        if description.get('max_length'):
            filters.append(InputFilter.LengthFilter(int(description['max_length'])))
        field.setFilters(filters)
        field.setPadding(0, _dp(8), 0, _dp(8))
        frame.addView(field, LayoutHelper.createFrame(-1, -2, 0, 21, 4, 21, 4))
        fragment = self
        identifier = description['id']

        def save():
            AndroidUtilities.cancelRunOnUIThread(save)
            if fragment._pending_edits.pop(identifier, None) is not None:
                fragment._change(page, description, str(field.getText()))

        class _Watcher(TextWatcher):
            def onTextChanged(self, text, start, before, count):
                AndroidUtilities.cancelRunOnUIThread(save)
                fragment._pending_edits[identifier] = save, field
                AndroidUtilities.runOnUIThread(save, _EDIT_SAVE_DELAY)
        field.addTextChangedListener(_Watcher())
        return frame

    def _bind_clicks(self, page, row, description, view):
        kind = description['type']
        clickable = kind in ('switch', 'selector', 'input') or description.get('clickable')
        if clickable:
            view.setOnClickListener(lambda target: self._clicked(page, row, description, target))
            view.setBackground(_selector(view))
        link = settings_ui.link(page.identifier, description)
        if description.get('long_click') or link is not None:
            view.setOnLongClickListener(lambda target: self._long_clicked(page, row, target, link))

    def _long_clicked(self, page, row, view, link):
        if row.description.get('long_click'):
            result = settings_ui.action(page.identifier, row.description['id'], 'long_click')
            if row.item.on_long_click is not None or bool(result.get('handled')):
                return True
        if link is None:
            return False
        from onegram.emulation.telegram_popups import ItemOptions
        ItemOptions.makeOptions(self, view).add(_icon('msg_link'), _string('copy_link'), lambda: self._copy_link(link)).show()
        return True

    def _copy_link(self, link):
        from onegram.emulation.telegram_components import BulletinFactory
        from onegram.emulation.telegram_messenger import AndroidUtilities
        if AndroidUtilities.addToClipboard(link):
            BulletinFactory.of(self).createCopyLinkBulletin().show()

    def _clicked(self, page, row, description, view):
        description = self._current(page, description)
        if description.get('disabled'):
            return
        kind = description['type']
        if kind == 'switch':
            value = not bool(description['value'])
            description['value'] = value
            view.setChecked(value)
            self._change(page, description, value)
            return
        if kind == 'selector':
            self._choose(page, description, view)
            return
        if kind == 'input':
            self._input(page, description, view)
            return
        result = settings_ui.action(page.identifier, description['id'], 'click')
        subpage = result.get('subpage') if isinstance(result, dict) else None
        if subpage is not None:
            self.presentFragment(PluginSettingsActivity(self._plugin_id, subpage))

    def _choose(self, page, description, view):
        from onegram.emulation.telegram_alert import AlertDialog
        builder = AlertDialog.Builder(self.getParentActivity())
        builder.setTitle(description['text'])

        def chosen(dialog, which):
            dialog.dismiss()
            description['value'] = int(which)
            view.setValue(description['items'][which], True)
            self._change(page, description, int(which))
        builder.setSingleChoiceItems(list(description['items']), int(description['value']), chosen)
        builder.setNegativeButton(_cancel_text(), None)
        builder.show()

    def _input(self, page, description, view):
        from onegram.emulation.android_widget import EditText, LinearLayout, TextView
        from onegram.emulation.telegram_alert import AlertDialog
        from onegram.emulation.telegram_components import LayoutHelper
        context = self.getParentActivity()
        container = LinearLayout(context)
        container.setOrientation(LinearLayout.VERTICAL)
        if description.get('subtext'):
            detail = TextView(context)
            detail.setTextSize(1, 16)
            detail.setTextColor(color_by_name('dialogTextBlack'))
            detail.setText(description['subtext'])
            container.addView(detail, LayoutHelper.createLinear(-1, -2, 24.0, 5.0, 24.0, 12.0))
        field = EditText(context)
        field.setTextSize(1, 18)
        field.setText(description.get('value') or '')
        field.setTextColor(color_by_name('dialogTextBlack'))
        field.setHintTextColor(color_by_name('dialogTextHint'))
        field.setHint(_string('enter_value'))
        field.setSingleLine(False)
        container.addView(field, LayoutHelper.createLinear(-1, -2, 24.0, 0.0, 24.0, 10.0))
        builder = AlertDialog.Builder(context)
        builder.setTitle(description['text'])
        builder.setView(container)

        def saved(dialog, which):
            value = str(field.getText())
            description['value'] = value
            view.setValue(value, True)
            self._change(page, description, value)
        builder.setPositiveButton(_done_text(), saved)
        builder.setNegativeButton(_cancel_text(), None)
        dialog = builder.show()
        field.post(field.requestFocus)
        return dialog


def _cancel_text():
    return _string('cancel')


def _done_text():
    return _string('done')


def _fill_items_hooked():
    from onegram import xposed
    return any(xposed.has_hooks(member) for member in PluginSettingsActivity.__dict__['__java_methods__'] if member.name == 'fillItems')


def _mask_filter(mask):
    import re
    from onegram.emulation.android_text import InputFilter
    if not mask:
        return None
    try:
        pattern = re.compile(mask)
    except re.error:
        sink.write(5, 'pysdk', 'Invalid mask for EditText: %s' % mask)
        return None

    class _MaskFilter(InputFilter):
        def filter(self, source, start, end, destination, destination_start, destination_end):
            text = str(source)[start:end]
            accepted = ''.join(character for character in text if pattern.fullmatch(character))
            return None if accepted == text else accepted
    return _MaskFilter()


class _LinkSpan(ClickableSpan):
    def __init__(self, action):
        ClickableSpan.__init__(self)
        self._action = action

    def onClick(self, widget):
        self._action(widget)

    def updateDrawState(self, paint):
        paint.setColor(paint.linkColor)
        paint.setUnderlineText(False)


def _formatted(fragment, text):
    from onegram.emulation.android_text import SpannableStringBuilder, Spanned
    from onegram.emulation.telegram_media import Browser
    from onegram.emulation.telegram_messages import MessagesController
    from onegram.emulation.telegram_messenger import AndroidUtilities
    if not text:
        return text

    def open_url(address):
        target = address if '://' in address else 'https://' + address
        return lambda widget: Browser.openUrl(widget.getContext(), target)

    def open_username(name):
        return lambda widget: MessagesController.getInstance(fragment.currentAccount).openByUserName(name, fragment, 1)

    builder = SpannableStringBuilder()
    position = 0
    for match in _LINKS.finditer(text):
        builder.append(text[position:match.start()])
        title, address, plain, username = match.groups()
        start = builder.length()
        builder.append(title or plain or username)
        action = open_username(username[1:]) if username else open_url(address or plain)
        builder.setSpan(_LinkSpan(action), start, builder.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        position = match.end()
    builder.append(text[position:])
    return AndroidUtilities.replaceTags(builder)


def _raw(name):
    from onegram.emulation import android_resources
    return android_resources.identifier(name, 'raw')


def _icon(icon):
    if not icon:
        return 0
    if isinstance(icon, int):
        return icon
    from onegram.emulation import android_resources
    return android_resources.identifier(str(icon), 'drawable') or 0


def _selector(view):
    from onegram.emulation.telegram_theme import Theme
    return Theme.getSelectorDrawable(True)


def open_plugin_settings(plugin_id, link_alias=None):
    from onegram.emulation import telegram_ui
    plugin_id = str(plugin_id)
    record = plugins.manager().record(plugin_id)
    if record is None or not record.loaded:
        sink.write(5, 'pysdk', 'Cannot open settings for %s: plugin is not loaded' % plugin_id)
        return False
    if not record.has_settings():
        sink.write(5, 'pysdk', 'Cannot open settings for %s: plugin has no settings page' % plugin_id)
        return False

    def present():
        current = plugins.manager().record(plugin_id)
        if current is not record or not current.loaded:
            return
        try:
            if not telegram_ui.present_fragment(PluginSettingsActivity(plugin_id, link_alias=link_alias)):
                sink.write(5, 'pysdk', 'Cannot open settings for %s: navigation is unavailable' % plugin_id)
        except Exception:
            sink.report_exception('opening settings for %s' % plugin_id)

    sink.write(3, 'pysdk', 'Opening plugin settings for %s' % plugin_id)
    native_views.post(present, system=True)
    return True


UItem.UItemFactory = UItemFactory


@java_class('org.telegram.ui.Components.UniversalRecyclerView')
class UniversalRecyclerView(RecyclerListView):
    def __init__(self, fragment, fill_items, on_click=None, on_long_click=None):
        RecyclerListView.__init__(self, fragment.getContext(), fragment.getResourceProvider())
        self.layoutManager = LinearLayoutManager(fragment.getContext())
        self.setLayoutManager(self.layoutManager)
        self.adapter = UniversalAdapter(self, fragment.getContext(), fragment.currentAccount, fragment.classGuid, fill_items, fragment.getResourceProvider())
        self.setAdapter(self.adapter)
        if on_click is not None:
            self.setOnItemClickListener(lambda view, position: on_click(self.adapter.getItem(position), view, position, 0.0, 0.0))
        if on_long_click is not None:
            self.setOnItemLongClickListener(lambda view, position: on_long_click(self.adapter.getItem(position), view, position, 0.0, 0.0))
