import itertools
import threading
import weakref

from onegram import jvm, objc, sink, ui_bridge
from onegram.emulation import telegram_core, telegram_messenger
from onegram.native import native_views
from onegram.emulation.android_app import Activity, _call
from onegram.emulation.android_view import Gravity, MeasureSpec, View
from onegram.emulation.android_widget import FrameLayout, LinearLayout, ImageView
from onegram.jvm import JavaObject, java_class, java_interface, signature, variants

_guid = itertools.count(1)
_lock = threading.RLock()
_state = {'launch': None, 'classes': None}


def _uikit():
    from onegram.native import uikit
    return uikit


def _navigation_controller():
    if not native_views.available():
        return None
    controller = _uikit().top_view_controller()
    while controller is not None:
        if controller.is_kind_of('UINavigationController'):
            return controller
        navigation = controller.send('navigationController')
        if navigation is not None:
            return navigation
        parent = controller.send('parentViewController')
        if parent is None:
            break
        controller = parent
    return None


def _top_controller():
    navigation = _navigation_controller()
    if navigation is not None:
        return navigation.send('topViewController')
    return _uikit().top_view_controller() if native_views.available() else None


def _close_navigation(navigation, animated=True):
    controllers = navigation.send('viewControllers')
    if controllers is not None and controllers.send('count') == 1:
        root = controllers.send('objectAtIndex:', 0)
        peer = objc.peer(root)
        fragment = getattr(peer, 'fragment_reference', None)
        if fragment is not None and getattr(fragment, '_owns_modal_navigation', False):
            fragment.isFinished = True
            if navigation.responds('dismissViewControllerAnimated:completion:'):
                navigation.send('dismissViewControllerAnimated:completion:', bool(animated), None)
            else:
                navigation.send('dismissModalViewControllerAnimated:', bool(animated))
            return
    navigation.send('popViewControllerAnimated:', bool(animated))


def decor_view():
    controller = _top_controller()
    if controller is None:
        return None
    peer = objc.peer(controller) if controller.objc_class.name == 'OGAndroidFragmentController' else None
    fragment = peer.fragment() if peer is not None else None
    return fragment.fragmentView if fragment is not None else None


def navigate_back():
    from onegram.emulation import android_window
    if android_window.back_pressed():
        return
    navigation = _navigation_controller()
    if navigation is not None:
        native_views._main(lambda: _close_navigation(navigation))


def launch_activity():
    with _lock:
        if _state['launch'] is None:
            _state['launch'] = LaunchActivity()
        return _state['launch']


@java_interface('org.telegram.ui.ActionBar.ActionBar$ActionBarMenuOnItemClick')
class ActionBarMenuOnItemClick(JavaObject):
    def onItemClick(self, identifier):
        pass

    def canOpenMenu(self):
        return True


@java_class('org.telegram.ui.ActionBar.ActionBarMenuSubItem')
class ActionBarMenuSubItem(FrameLayout):
    def __init__(self, context, identifier, icon, text):
        FrameLayout.__init__(self, context)
        from onegram.emulation.telegram_components import LayoutHelper
        from onegram.emulation.telegram_profile_components import SimpleTextView
        from onegram.emulation.telegram_theme import color_by_name
        self.id = int(identifier)
        self.icon = icon
        self.text = text
        self.textView = SimpleTextView(context)
        self.textView.setTextSize(16)
        self.textView.setTextColor(color_by_name('actionBarDefaultSubmenuItem'))
        self.textView.setGravity(Gravity.CENTER_VERTICAL)
        self.addView(self.textView, LayoutHelper.createFrame(-1, 48, Gravity.TOP, 48, 0, 16, 0))
        self.iconView = ImageView(context)
        self.addView(self.iconView, LayoutHelper.createFrame(24, 24, Gravity.LEFT | Gravity.CENTER_VERTICAL, 12, 0, 0, 0))
        self.setTextAndIcon(text, icon)

    def setText(self, text):
        self.text = text
        self.textView.setText(text)

    def setTextAndIcon(self, text, icon, *arguments):
        from onegram.emulation import android_resources
        self.setText(text)
        self.icon = icon
        self.iconView.setImageDrawable(android_resources.drawable(icon) if isinstance(icon, int) else icon)

    def setColors(self, icon_color, text_color):
        self.textView.setTextColor(text_color)
        self.iconView.setColorFilter(icon_color)

    def getTextView(self):
        return self.textView


@java_class('org.telegram.ui.ActionBar.ActionBarMenuItem$ActionBarMenuItemSearchListener')
class ActionBarMenuItemSearchListener(JavaObject):
    def onSearchExpand(self):
        pass

    def canCollapseSearch(self):
        return True

    def onSearchCollapse(self):
        pass

    def onTextChanged(self, edit_text):
        pass

    def onSearchPressed(self, edit_text):
        pass

    def onCaptionCleared(self):
        pass

    def forceShowClear(self):
        return False


@java_class('org.telegram.ui.ActionBar.ActionBarMenuItem')
class ActionBarMenuItem(FrameLayout):
    ActionBarMenuItemSearchListener = ActionBarMenuItemSearchListener

    __java_instance_fields__ = {'parentMenu': 'org.telegram.ui.ActionBar.ActionBarMenu'}

    @signature('android.content.Context', 'org.telegram.ui.ActionBar.ActionBarMenu', 'int', 'int')
    def _init4(self, context, menu, background_color, icon_color):
        ActionBarMenuItem._init6(self, context, menu, background_color, icon_color, False, None)

    @signature('android.content.Context', 'org.telegram.ui.ActionBar.ActionBarMenu', 'int', 'int', 'org.telegram.ui.ActionBar.Theme$ResourcesProvider')
    def _init5provider(self, context, menu, background_color, icon_color, resources_provider):
        ActionBarMenuItem._init6(self, context, menu, background_color, icon_color, False, resources_provider)

    @signature('android.content.Context', 'org.telegram.ui.ActionBar.ActionBarMenu', 'int', 'int', 'boolean')
    def _init5text(self, context, menu, background_color, icon_color, text):
        ActionBarMenuItem._init6(self, context, menu, background_color, icon_color, text, None)

    @signature('android.content.Context', 'org.telegram.ui.ActionBar.ActionBarMenu', 'int', 'int', 'boolean', 'org.telegram.ui.ActionBar.Theme$ResourcesProvider')
    def _init6(self, context, menu, background_color, icon_color, text=False, resources_provider=None):
        if not isinstance(text, bool):
            resources_provider, text = text, False
        FrameLayout.__init__(self, context)
        self.parentMenu = menu
        self.resourcesProvider = resources_provider
        self.id = -1
        self._icon = 0
        self._text = None
        self._subitems = []
        self._search = False
        self._search_listener = None
        self._search_field = None
        self._search_hint = None
        self.textView = None
        self.iconView = ImageView(context)
        self.iconView.setScaleType(ImageView.ScaleType.CENTER)
        self.iconView.setColorFilter(icon_color)
        from onegram.emulation.telegram_components import LayoutHelper
        from onegram.emulation.telegram_theme import Theme
        self.addView(self.iconView, LayoutHelper.createFrame(24, 24, Gravity.CENTER))
        if background_color:
            self.setBackground(Theme.createSelectorDrawable(background_color, 5 if text else 1))
        self.setOnClickListener(self._on_click)
        if text:
            self.setText('')

    __init__ = variants(_init6, _init4, _init5provider, _init5text)

    @signature('boolean', 'boolean', 'android.view.ViewGroup', 'int', 'java.lang.CharSequence', 'boolean', 'org.telegram.ui.ActionBar.Theme$ResourcesProvider', returns='org.telegram.ui.ActionBar.ActionBarMenuSubItem')
    def _add_item_positioned(first, last, layout, icon, text, need_check, resources_provider):
        from onegram.emulation.telegram_components import LayoutHelper
        item = ActionBarMenuSubItem(layout.getContext(), layout.getChildCount(), icon, text)
        layout.addView(item, LayoutHelper.createLinear(-1, 48))
        return item

    @signature('android.view.ViewGroup', 'int', 'java.lang.CharSequence', 'boolean', 'org.telegram.ui.ActionBar.Theme$ResourcesProvider', returns='org.telegram.ui.ActionBar.ActionBarMenuSubItem')
    def _add_item(layout, icon, text, need_check, resources_provider):
        return ActionBarMenuItem._add_item_positioned(False, False, layout, icon, text, need_check, resources_provider)

    addItem = staticmethod(variants(_add_item, _add_item_positioned))

    def setText(self, text):
        from onegram.emulation.telegram_components import LayoutHelper
        from onegram.emulation.telegram_profile_components import SimpleTextView
        from onegram.emulation.telegram_messenger import AndroidUtilities
        from onegram.emulation.telegram_theme import color_by_name
        self._text = text
        if self.textView is None:
            self.textView = SimpleTextView(self.getContext())
            self.textView.setTextSize(15)
            self.textView.setTypeface(AndroidUtilities.bold())
            self.textView.setTextColor(color_by_name('actionBarDefaultIcon'))
            self.textView.setGravity(Gravity.CENTER)
            self.addView(self.textView, LayoutHelper.createFrame(-2, -1, Gravity.CENTER))
        self.textView.setText(text)
        self.iconView.setVisibility(View.GONE)
        self.setPadding(AndroidUtilities.dp(14), 0, AndroidUtilities.dp(14), 0)
        self._changed()

    def getTextView(self):
        return self.textView

    def getIconView(self):
        return self.iconView

    def getId(self):
        return self.id

    def setId(self, identifier):
        self.id = int(identifier)
        FrameLayout.setId(self, identifier)

    def performClick(self):
        return FrameLayout.performClick(self) if self.getVisibility() == View.VISIBLE and self.isEnabled() else False

    def _on_click(self, view):
        menu = self.parentMenu
        if menu is not None:
            action_bar = menu.parentActionBar
            if action_bar is not None:
                action_bar._show_submenu(self) if self._subitems else action_bar._clicked(self.id)

    def addSubItem(self, identifier, icon=0, text=None, *arguments):
        if isinstance(icon, str) and text is None:
            icon, text = 0, icon
        item = ActionBarMenuSubItem(self.getContext(), identifier, icon, text)
        self._subitems.append(item)
        self._changed()
        return item

    def lazilyAddSubItem(self, identifier, icon, text):
        return self.addSubItem(identifier, icon, text)

    def addColoredGap(self, *arguments):
        return None

    def addGap(self, *arguments):
        return None

    def removeAllSubItems(self):
        self._subitems = []
        self._changed()

    def hideSubItem(self, identifier):
        for item in self._subitems:
            if item.id == int(identifier):
                item.setVisibility(View.GONE)
        self._changed()

    def showSubItem(self, identifier, *arguments):
        for item in self._subitems:
            if item.id == int(identifier):
                item.setVisibility(View.VISIBLE)
        self._changed()

    @signature('int', 'boolean')
    def setSubItemShown(self, identifier, show):
        if show:
            self.showSubItem(identifier)
        else:
            self.hideSubItem(identifier)

    def setIcon(self, icon):
        self._icon = icon
        from onegram.emulation import android_resources
        self.iconView.setImageDrawable(android_resources.drawable(icon) if isinstance(icon, int) else icon)
        self._changed()

    def setVisibility(self, visibility):
        FrameLayout.setVisibility(self, visibility)
        self._changed()

    def getVisibility(self):
        return FrameLayout.getVisibility(self)

    def setEnabled(self, enabled):
        FrameLayout.setEnabled(self, enabled)
        self._changed()

    def setContentDescription(self, text):
        FrameLayout.setContentDescription(self, text)

    def setIsSearchField(self, value, *arguments):
        self._search = bool(value)
        return self

    def isSearchField(self):
        return self._search

    def setActionBarMenuItemSearchListener(self, listener):
        self._search_listener = listener
        return self

    def getSearchField(self):
        if self._search_field is None:
            from onegram.emulation.android_text import TextWatcher
            from onegram.emulation.android_widget import EditText
            from onegram.emulation.telegram_theme import color_by_name
            field = EditText(launch_activity())
            field.setSingleLine(True)
            field.setTextSize(1, 18)
            field.setTextColor(color_by_name('actionBarDefaultSearch'))
            field.setHintTextColor(color_by_name('actionBarDefaultSearchPlaceholder'))
            field.setImeOptions(3)
            if self._search_hint is not None:
                field.setHint(self._search_hint)
            item = self

            class _Watcher(TextWatcher):
                def beforeTextChanged(self, text, start, count, after):
                    pass

                def onTextChanged(self, text, start, before, count):
                    if item._search_listener is not None:
                        _call(item._search_listener, 'onTextChanged', field)

                def afterTextChanged(self, editable):
                    pass

            def editor_action(view, action, event):
                if item._search_listener is not None:
                    _call(item._search_listener, 'onSearchPressed', field)
                return False
            field.addTextChangedListener(_Watcher())
            field.setOnEditorActionListener(editor_action)
            self._search_field = field
        return self._search_field

    def setSearchFieldHint(self, hint):
        self._search_hint = None if hint is None else str(hint)
        if self._search_field is not None:
            self._search_field.setHint(self._search_hint)

    def setSearchFieldText(self, text, animated=False):
        self.getSearchField().setText(text)

    def clearSearchText(self):
        if self._search_field is not None:
            self._search_field.setText('')

    def openSearch(self, open_keyboard=True):
        menu = self.parentMenu
        action_bar = menu.parentActionBar if menu is not None else None
        if action_bar is not None:
            action_bar._open_search(self, bool(open_keyboard))

    def isSearchFieldVisible(self):
        menu = self.parentMenu
        action_bar = menu.parentActionBar if menu is not None else None
        return action_bar is not None and action_bar._search_item is self

    def toggleSubMenu(self, *arguments):
        menu = self.parentMenu
        if menu is not None:
            menu._show_submenu(self)

    def _changed(self):
        menu = self.parentMenu
        if menu is not None:
            menu._changed()


@java_class('org.telegram.ui.ActionBar.ActionBarMenu')
class ActionBarMenu(LinearLayout):
    __java_instance_fields__ = {'parentActionBar': 'org.telegram.ui.ActionBar.ActionBar'}

    @signature('android.content.Context')
    def _init1(self, context):
        ActionBarMenu._init2(self, context, None)

    @signature('android.content.Context', 'org.telegram.ui.ActionBar.ActionBar')
    def _init2(self, context, action_bar=None):
        self.parentActionBar = action_bar
        LinearLayout.__init__(self, context)
        self.setOrientation(LinearLayout.HORIZONTAL)

    __init__ = variants(_init2, _init1)

    def addItem(self, identifier, icon, *arguments):
        text = None
        if isinstance(icon, str):
            icon, text = 0, icon
        from onegram.emulation.telegram_theme import color_by_name
        color = self.parentActionBar._items_color if self.parentActionBar is not None and self.parentActionBar._items_color is not None else color_by_name('actionBarDefaultIcon')
        item = ActionBarMenuItem(self.getContext(), self, 0, color)
        item.setId(identifier)
        item.setIcon(icon)
        if text is not None:
            item.setText(text)
        from onegram.emulation.telegram_messenger import AndroidUtilities
        self.addView(item, LinearLayout.LayoutParams(-2 if text is not None else AndroidUtilities.dp(48), ActionBar.getCurrentActionBarHeight()))
        return item

    def addItemWithWidth(self, identifier, icon, width, *arguments):
        item = self.addItem(identifier, icon, *arguments)
        params = item.getLayoutParams()
        params.width = int(width)
        item.setLayoutParams(params)
        return item

    def getItem(self, identifier):
        for index in range(self.getChildCount()):
            item = self.getChildAt(index)
            if item.getId() == int(identifier):
                return item
        return None

    def clearItems(self):
        self.removeAllViews()
        self._changed()

    def onViewAdded(self, view):
        LinearLayout.onViewAdded(self, view)
        self._changed()

    def onViewRemoved(self, view):
        LinearLayout.onViewRemoved(self, view)
        self._changed()

    def _changed(self):
        action_bar = self.parentActionBar
        if action_bar is not None:
            action_bar._changed()

    def _show_submenu(self, item):
        action_bar = self.parentActionBar
        if action_bar is not None:
            action_bar._show_submenu(item)


@java_class('org.telegram.ui.ActionBar.ActionBar')
class ActionBar(JavaObject):
    ActionBarMenuOnItemClick = ActionBarMenuOnItemClick

    def __init__(self, context=None, provider=None):
        self._context = context
        self._title = None
        self._subtitle = None
        self._listener = None
        self._menu = None
        self._back_icon = None
        self._background = None
        self._items_color = None
        self._fragment = None
        self._visible = True
        self._appearance = {}
        self._search_item = None
        self._search_host = None
        self._navigation_sync_token = None

    def getContext(self):
        return self._context

    @staticmethod
    def getCurrentActionBarHeight():
        from onegram.emulation.telegram_messenger import AndroidUtilities
        return AndroidUtilities.dp(56 if not AndroidUtilities.isTablet() else 64)

    def setTitle(self, title, *arguments):
        self._title = title
        self._changed()

    def getTitle(self):
        return self._title

    def setSubtitle(self, subtitle, *arguments):
        self._subtitle = subtitle
        self._changed()

    def getSubtitle(self):
        return self._subtitle

    def setActionBarMenuOnItemClick(self, listener):
        self._listener = listener

    def getActionBarMenuOnItemClick(self):
        return self._listener

    def createMenu(self):
        if self._menu is None:
            self._menu = ActionBarMenu(self._context, self)
        return self._menu

    def getMenu(self):
        return self._menu

    def setBackButtonImage(self, icon):
        self._back_icon = icon
        self._changed()

    def setBackButtonDrawable(self, drawable):
        self._back_icon = drawable
        self._changed()

    def setBackgroundColor(self, color):
        self._background = int(color)
        self._changed()

    def setItemsColor(self, color, action_mode=False):
        self._items_color = int(color)
        if self._menu is not None and not action_mode:
            for index in range(self._menu.getChildCount()):
                item = self._menu.getChildAt(index)
                if isinstance(item, ActionBarMenuItem):
                    item.getIconView().setColorFilter(color)
                    text_view = item.getTextView()
                    if text_view is not None:
                        text_view.setTextColor(color)
        self._changed()

    def setItemsBackgroundColor(self, color, *arguments):
        self._appearance['items_background'] = int(color)

    def setTitleColor(self, color):
        self._appearance['title_color'] = int(color)
        self._changed()

    def setSubtitleColor(self, color):
        self._appearance['subtitle_color'] = int(color)
        self._changed()

    def setAllowOverlayTitle(self, value):
        self._appearance['allow_overlay_title'] = bool(value)

    def getAllowOverlayTitle(self):
        return self._appearance.get('allow_overlay_title', False)

    def setCastShadows(self, value):
        self._appearance['cast_shadows'] = bool(value)
        self._changed()

    def getCastShadows(self):
        return self._appearance.get('cast_shadows', True)

    def setOccupyStatusBar(self, value):
        self._appearance['occupy_status_bar'] = bool(value)

    def getOccupyStatusBar(self):
        return self._appearance.get('occupy_status_bar', True)

    def setAddToContainer(self, value):
        self._appearance['add_to_container'] = bool(value)

    def shouldAddToContainer(self):
        return self._appearance.get('add_to_container', True)

    def setClipContent(self, value):
        self._appearance['clip_content'] = bool(value)

    def setVisibility(self, visibility):
        self._visible = int(visibility) == 0
        self._changed()

    def getVisibility(self):
        return 0 if self._visible else 8

    def getHeight(self):
        return ActionBar.getCurrentActionBarHeight()

    def getMeasuredHeight(self):
        return self.getHeight()

    def isActionModeShowed(self):
        return bool(self.__dict__.get('_action_mode_visible', False))

    def isSearchFieldVisible(self):
        return self._search_item is not None

    def openSearchField(self, text, animated=False):
        if self._menu is None:
            return
        for index in range(self._menu.getChildCount()):
            item = self._menu.getChildAt(index)
            if isinstance(item, ActionBarMenuItem) and item._search:
                self._open_search(item, True)
                item.setSearchFieldText(text, animated)
                return

    def _open_search(self, item, open_keyboard):
        if self._search_item is item:
            return
        if self._search_item is not None:
            self.closeSearchField(False)
        self._search_item = item
        if item._search_listener is not None:
            _call(item._search_listener, 'onSearchExpand')
        self._changed()
        if open_keyboard:
            field = item.getSearchField()
            field.post(field.requestFocus)

    def closeSearchField(self, close_keyboard=True):
        item = self._search_item
        if item is None:
            return
        listener = item._search_listener
        if listener is not None and _call(listener, 'canCollapseSearch') is False:
            return
        field = item._search_field
        if field is not None:
            if close_keyboard:
                field.clearFocus()
            field.setText('')
        self._search_item = None
        if listener is not None:
            _call(listener, 'onSearchCollapse')
        self._changed()

    def _changed(self):
        fragment = self._fragment() if self._fragment is not None else None
        if fragment is None or self._navigation_sync_token is not None:
            return
        token = object()
        self._navigation_sync_token = token

        def synchronize():
            if self._navigation_sync_token is token:
                self._navigation_sync_token = None
                current = self._fragment() if self._fragment is not None else None
                if current is not None:
                    current._sync_navigation()

        native_views.post(synchronize, system=True)

    def _clicked(self, identifier):
        item = self._menu.getItem(identifier) if self._menu is not None else None
        if isinstance(item, ActionBarMenuItem) and item._search:
            self._open_search(item, True)
            return
        if self._listener is not None:
            _call(self._listener, 'onItemClick', int(identifier))

    def _search_title_view(self, width_points):
        item = self._search_item
        if item is None:
            self._search_host = None
            return None
        field = item.getSearchField()
        host = self._search_host
        if host is None or host.root is not field:
            if host is not None:
                host.detach()
            host = native_views.AndroidHost(field, native_views.AndroidHost.WRAP)
            self._search_host = host
        height = host.height_points(width_points)
        host.native.send('setFrame:', objc.CGRect.make(0.0, 0.0, width_points, max(30.0, height)))
        return host.native

    def _show_submenu(self, item):
        from onegram.emulation.telegram_alert import AlertDialog
        visible = [sub for sub in item._subitems if sub.getVisibility() == View.VISIBLE]
        if not visible:
            return
        builder = AlertDialog.Builder(self._context)
        builder.setItems([sub.text for sub in visible], [sub.icon for sub in visible], lambda dialog, which: self._clicked(visible[which].id))
        builder.show()


@java_class('org.telegram.ui.ActionBar.INavigationLayout')
class INavigationLayout(JavaObject):
    def getFragmentStack(self):
        from onegram.jcollections import ArrayList
        navigation = _navigation_controller()
        if navigation is None:
            return ArrayList()
        controllers = navigation.send('viewControllers')
        return ArrayList([wrap_controller(controllers.send('objectAtIndex:', index)) for index in range(controllers.send('count'))])

    def getLastFragment(self):
        return wrap_controller(_top_controller())

    def presentFragment(self, fragment, *arguments):
        remove_last = bool(arguments[0]) if arguments and isinstance(arguments[0], bool) else False
        no_animation = bool(arguments[1]) if len(arguments) > 1 and isinstance(arguments[1], bool) else False
        return present_fragment(fragment, remove_last, not no_animation)

    def closeLastFragment(self, animated=True):
        navigation = _navigation_controller()
        if navigation is not None:
            native_views._main(lambda: _close_navigation(navigation, animated))

    def removeFragmentFromStack(self, fragment, *arguments):
        fragment.removeSelfFromStack()

    def rebuildAllFragmentViews(self, last, *arguments):
        rebuild_fragments(bool(last))



@java_class('org.telegram.ui.ActionBar.BaseFragment')
class BaseFragment(JavaObject):
    def __init__(self, arguments=None):
        self.arguments = arguments
        self.currentAccount = telegram_core.selected_account()
        self.classGuid = next(_guid)
        self.fragmentView = None
        self.actionBar = None
        self.parentLayout = INavigationLayout()
        self.visibleDialog = None
        self.isFinished = False
        self.inPreviewMode = False
        self.hasOwnBackground = False
        self.inBubbleMode = False
        self.resourceProvider = None
        self._native_controller = None
        self._created = False

    def onFragmentCreate(self):
        return True

    def onFragmentDestroy(self):
        menu_host = self.__dict__.pop('_action_bar_host', None)
        if menu_host is not None:
            menu_host.detach()
        if self.visibleDialog is not None:
            self.visibleDialog.dismiss()

    def createView(self, context):
        return None

    def createActionBar(self, context):
        action_bar = ActionBar(context)
        return action_bar

    def clearViews(self):
        view = self.fragmentView
        if view is not None:
            parent = view.getParent()
            if parent is not None and hasattr(parent, 'removeView'):
                parent.removeView(view)
        self.fragmentView = None

    def _rebuild_view(self):
        controller = self._native_controller
        if controller is None:
            return
        previous = self.fragmentView
        self.clearViews()
        view = self.createView(launch_activity())
        if view is not None:
            self.fragmentView = view
        if self.fragmentView is None:
            self.fragmentView = previous
            return
        if controller.send('isViewLoaded'):
            native_views._main(lambda: _host_fragment_view(self, controller))

    def onResume(self):
        pass

    def onPause(self):
        pass

    def onBecomeFullyVisible(self):
        pass

    def onBecomeFullyHidden(self):
        pass

    def onTransitionAnimationStart(self, is_open, backward):
        pass

    def onTransitionAnimationEnd(self, is_open, backward):
        pass

    def onBackPressed(self, *arguments):
        return True

    @signature('int', 'int', 'android.content.Intent', returns='void')
    def onActivityResultFragment(self, request_code, result_code, data):
        pass

    @signature('android.content.Intent', 'int', returns='void')
    def startActivityForResult(self, intent, request_code):
        from onegram.emulation import android_activity_results
        android_activity_results.start(self.getParentActivity(), intent, request_code, self)

    def onConfigurationChanged(self, configuration):
        pass

    def getArguments(self):
        return self.arguments

    def getCurrentAccount(self):
        return self.currentAccount

    def setCurrentAccount(self, account):
        self.currentAccount = int(account)

    def getClassGuid(self):
        return self.classGuid

    def getParentActivity(self):
        return launch_activity()

    def getContext(self):
        return launch_activity()

    def getFragmentView(self):
        return self.fragmentView

    def getActionBar(self):
        return self.actionBar

    @signature(returns='boolean')
    def isSupportEdgeToEdge(self):
        return False

    def getParentLayout(self):
        return self.parentLayout

    def getResourceProvider(self):
        return self.resourceProvider

    def getThemedColor(self, key):
        from onegram.emulation.telegram_theme import Theme
        return Theme.getColor(key, self.resourceProvider)

    def isFinishing(self):
        return self.isFinished

    def isLastFragment(self):
        return wrap_controller(_top_controller()) is self

    def presentFragment(self, fragment, *arguments):
        return self.parentLayout.presentFragment(fragment, *arguments)

    def finishFragment(self, animated=True):
        self.isFinished = True
        controller = self._native_controller
        navigation = controller.send('navigationController') if controller is not None else None
        if navigation is not None:
            native_views._main(lambda: _close_navigation(navigation, animated))

    def removeSelfFromStack(self, *arguments):
        controller = self._native_controller
        navigation = controller.send('navigationController') if controller is not None else None
        if navigation is None:
            return

        def apply():
            current = navigation.send('viewControllers')
            remaining = [current.send('objectAtIndex:', index) for index in range(current.send('count'))]
            remaining = [item for item in remaining if item.pointer != controller.pointer]
            navigation.send('setViewControllers:animated:', objc.to_foundation(remaining), False)
        native_views._main(apply)

    def showDialog(self, dialog, *arguments):
        if dialog is None:
            return None
        self.visibleDialog = dialog
        dismiss_listener = arguments[-1] if arguments and not isinstance(arguments[-1], bool) else None
        if dismiss_listener is not None:
            dialog.setOnDismissListener(dismiss_listener)
        dialog.show()
        return dialog

    def dismissCurrentDialog(self):
        if self.visibleDialog is not None:
            self.visibleDialog.dismiss()
            self.visibleDialog = None

    def getVisibleDialog(self):
        return self.visibleDialog

    def setVisibleDialog(self, dialog):
        self.visibleDialog = dialog

    def needDelayOpenAnimation(self):
        return False

    def isSwipeBackEnabled(self, event):
        return True

    def canBeginSlide(self):
        return True

    def getLayoutContainer(self):
        return None

    def getAccountInstance(self):
        from onegram.emulation.telegram_messenger import AccountInstance
        return AccountInstance.getInstance(self.currentAccount)

    def getMessagesController(self):
        from onegram.emulation.telegram_messages import MessagesController
        return MessagesController.getInstance(self.currentAccount)

    def getMessagesStorage(self):
        from onegram.emulation.telegram_messages import MessagesStorage
        return MessagesStorage.getInstance(self.currentAccount)

    def getContactsController(self):
        from onegram.emulation.telegram_messages import ContactsController
        return ContactsController.getInstance(self.currentAccount)

    def getConnectionsManager(self):
        from onegram.emulation.telegram_tgnet import ConnectionsManager
        return ConnectionsManager.getInstance(self.currentAccount)

    def getUserConfig(self):
        from onegram.emulation.telegram_messenger import UserConfig
        return UserConfig.getInstance(self.currentAccount)

    def getNotificationCenter(self):
        from onegram.emulation.telegram_messenger import NotificationCenter
        return NotificationCenter.getInstance(self.currentAccount)

    def getSendMessagesHelper(self):
        from onegram.emulation.telegram_messenger import SendMessagesHelper
        return SendMessagesHelper.getInstance(self.currentAccount)

    def getMediaDataController(self):
        from onegram.emulation.telegram_media import MediaDataController
        return MediaDataController.getInstance(self.currentAccount)

    def getFileLoader(self):
        from onegram.emulation.telegram_media import FileLoader
        return FileLoader.getInstance(self.currentAccount)

    def getDownloadController(self):
        from onegram.emulation.telegram_media import DownloadController
        return DownloadController.getInstance(self.currentAccount)

    def getNotificationsController(self):
        from onegram.emulation.telegram_media import NotificationsController
        return NotificationsController.getInstance(self.currentAccount)

    def getLocationController(self):
        from onegram.emulation.telegram_media import LocationController
        return LocationController.getInstance(self.currentAccount)

    def getSecretChatHelper(self):
        from onegram.emulation.telegram_media import SecretChatHelper
        return SecretChatHelper.getInstance(self.currentAccount)

    def getNotificationsSettings(self):
        return self.getMessagesController().getNotificationsSettings()

    def _sync_navigation(self):
        if self.actionBar is not None:
            self.actionBar._navigation_sync_token = None
        controller = self._native_controller
        if controller is None:
            return

        def apply():
            _apply_navigation(self, controller)
            if controller.send('isViewLoaded') and controller.send('view').send('window') is not None:
                apply_bar_appearance(self, controller, True)
        native_views._main(apply)

    def _native_screen(self):
        return None

    def _create_native(self):
        if not self._created:
            self._created = True
            if not self.onFragmentCreate():
                return None
        context = launch_activity()
        if self.actionBar is None:
            self.actionBar = self.createActionBar(context)
        if self.actionBar is not None:
            self.actionBar._fragment = weakref.ref(self)
        view = self.createView(context)
        if view is not None:
            self.fragmentView = view
        if self.fragmentView is None:
            raise jvm.require_class('java.lang.IllegalStateException')._python_class('%s.createView returned no view' % type(self).__name__)
        controller = _classes()['fragment'].create()
        objc.peer(controller).fragment_reference = self
        self._native_controller = controller
        return controller


def _host_fragment_view(fragment, controller):
    from onegram.emulation.telegram_theme import color_by_name
    host = native_views.AndroidHost(fragment.fragmentView, native_views.AndroidHost.EXACT)
    host.native.send('setBackgroundColor:', _uikit().color(color_by_name('windowBackgroundWhite')))
    peer = objc.peer(controller)
    previous = getattr(peer, 'host', None)
    peer.host = host
    controller.send('setView:', host.native)
    if previous is not None:
        previous.detach()
    _apply_navigation(fragment, controller)


def rebuild_fragments(include_last=True):
    navigation = _navigation_controller()
    if navigation is None:
        return
    controllers = navigation.send('viewControllers')
    count = controllers.send('count')
    for index in range(count if include_last else max(0, count - 1)):
        peer = objc.peer(controllers.send('objectAtIndex:', index))
        fragment = getattr(peer, 'fragment_reference', None)
        if isinstance(fragment, BaseFragment):
            fragment._rebuild_view()


def _bar_image(icon):
    if not icon:
        return None
    from onegram.emulation import android_resources, uikit_graphics
    drawable = android_resources.drawable(icon) if isinstance(icon, int) else icon
    if drawable is None:
        return None
    image = uikit_graphics.drawable_image(drawable)
    return image if image is not None else uikit_graphics.render_drawable(drawable, max(1, drawable.getIntrinsicWidth()), max(1, drawable.getIntrinsicHeight()))


def _title_view(action_bar):
    from onegram.native import uikit
    from onegram.emulation.telegram_theme import color_by_name
    if action_bar._subtitle is None:
        return None
    appearance = action_bar._appearance
    view = uikit.cls('UIView').send('alloc').send('initWithFrame:', objc.CGRect.make(0.0, 0.0, 200.0, 40.0))
    view.send('setBackgroundColor:', uikit.clear_color())
    view.send('setAutoresizingMask:', 2)
    rows = ((action_bar._title, 17.0, True, appearance.get('title_color', color_by_name('actionBarDefaultTitle')), 2.0),
            (action_bar._subtitle, 13.0, False, appearance.get('subtitle_color', color_by_name('actionBarDefaultSubtitle')), 22.0))
    for text, size, bold, text_color, top in rows:
        label = uikit.cls('UILabel').send('alloc').send('initWithFrame:', objc.CGRect.make(0.0, top, 200.0, size + 3.0))
        label.send('setBackgroundColor:', uikit.clear_color())
        label.send('setTextAlignment:', 1)
        label.send('setAutoresizingMask:', 2)
        font_class = uikit.cls('UIFont')
        label.send('setFont:', font_class.send('boldSystemFontOfSize:' if bold else 'systemFontOfSize:', size))
        label.send('setTextColor:', uikit.color(text_color))
        label.send('setText:', objc.ns_string('' if text is None else str(text)))
        view.send('addSubview:', label)
    return view


def apply_bar_appearance(fragment, controller, appearing):
    from onegram.native import uikit
    navigation = controller.send('navigationController')
    if navigation is None:
        return
    bar = navigation.send('navigationBar')
    saved = fragment.__dict__.get('_saved_bar')
    if not appearing:
        if saved is not None:
            fragment.__dict__['_saved_bar'] = None
            for selector, value in saved:
                bar.send(selector, value)
            navigation.send('setNavigationBarHidden:animated:', False, True)
        return
    action_bar = fragment.actionBar
    if action_bar is None:
        return
    appearance = action_bar._appearance
    if saved is None:
        saved = []
        if bar.responds('barTintColor'):
            saved.append(('setBarTintColor:', bar.send('barTintColor')))
        saved.append(('setTintColor:', bar.send('tintColor')))
        if bar.responds('titleTextAttributes'):
            saved.append(('setTitleTextAttributes:', bar.send('titleTextAttributes')))
        fragment.__dict__['_saved_bar'] = saved
    if action_bar._background is not None:
        bar.send('setBarTintColor:' if bar.responds('setBarTintColor:') else 'setTintColor:', uikit.color(action_bar._background))
    if action_bar._items_color is not None and bar.responds('setBarTintColor:'):
        bar.send('setTintColor:', uikit.color(action_bar._items_color))
    if 'title_color' in appearance and bar.responds('setTitleTextAttributes:'):
        key = 'NSColor' if bar.responds('setBarTintColor:') else 'UITextAttributeTextColor'
        bar.send('setTitleTextAttributes:', objc.to_foundation({key: uikit.color(appearance['title_color'])}))
    navigation.send('setNavigationBarHidden:animated:', not action_bar._visible, True)


def _apply_navigation(fragment, controller):
    from onegram.native import uikit
    item = controller.send('navigationItem')
    action_bar = fragment.actionBar
    if action_bar is None:
        return
    title = action_bar._title
    item.send('setTitle:', objc.ns_string(str(title)) if title is not None else None)
    menu = action_bar._menu
    back_image = _bar_image(action_bar._back_icon)
    if back_image is not None:
        back_target = _classes()['target'].create()
        fragment.__dict__['_back_target'] = back_target
        objc.peer(back_target).handlers[-1] = lambda: action_bar._clicked(-1) if action_bar._listener is not None else fragment.finishFragment()
        back = uikit.cls('UIBarButtonItem').send('alloc').send('initWithImage:style:target:action:', back_image, 0, back_target, objc.selector('barButtonPressed:'))
        back.send('setTag:', -1)
        item.send('setLeftBarButtonItem:', back)
    elif getattr(fragment, '_owns_modal_navigation', False):
        back_target = _classes()['target'].create()
        fragment.__dict__['_back_target'] = back_target
        objc.peer(back_target).handlers[-1] = fragment.finishFragment
        back = uikit.cls('UIBarButtonItem').send('alloc').send('initWithBarButtonSystemItem:target:action:', 0, back_target, objc.selector('barButtonPressed:'))
        back.send('setTag:', -1)
        item.send('setLeftBarButtonItem:', back)
    else:
        item.send('setLeftBarButtonItem:', None)
    if action_bar._search_item is not None:
        target = _classes()['target'].create()
        fragment.__dict__['_navigation_target'] = target
        objc.peer(target).handlers[-1] = lambda: action_bar.closeSearchField(True)
        cancel = uikit.cls('UIBarButtonItem').send('alloc').send('initWithBarButtonSystemItem:target:action:', 1, target, objc.selector('barButtonPressed:'))
        cancel.send('setTag:', -1)
        width = float(controller.send('view').send('bounds').size.width) - 96.0
        item.send('setTitleView:', action_bar._search_title_view(max(120.0, width)))
        if item.responds('setRightBarButtonItems:'):
            item.send('setRightBarButtonItems:', objc.to_foundation([cancel]))
        else:
            item.send('setRightBarButtonItem:', cancel)
        return
    item.send('setTitleView:', action_bar._search_title_view(0.0) or _title_view(action_bar))
    if menu is not None and menu.getChildCount():
        menu.measure(MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED), MeasureSpec.makeMeasureSpec(ActionBar.getCurrentActionBarHeight(), MeasureSpec.EXACTLY))
        width, height = menu.getMeasuredWidth(), menu.getMeasuredHeight()
        menu_host = fragment.__dict__.get('_action_bar_host')
        if menu_host is not None and menu_host.root is not menu:
            menu_host.detach()
            menu_host = None
        if menu_host is None:
            menu_host = native_views.AndroidHost(menu, native_views.AndroidHost.EXACT)
            fragment.__dict__['_action_bar_host'] = menu_host
        factor = uikit.screen_scale()
        menu_host.native.send('setFrame:', objc.CGRect.make(0, 0, width / factor, height / factor))
        menu_host.layout_from_native()
        button = uikit.cls('UIBarButtonItem').send('alloc').send('initWithCustomView:', menu_host.native)
        item.send('setRightBarButtonItem:', button)
    else:
        item.send('setRightBarButtonItem:', None)


def _classes():
    classes = _state['classes']
    if classes is not None:
        return classes
    with _lock:
        if _state['classes'] is not None:
            return _state['classes']
        _state['classes'] = _define_classes()
        return _state['classes']


def _define_classes():
    from onegram.objc import ObjCPeer, define, method

    @define('OGAndroidFragmentController', 'UIViewController')
    class FragmentController(ObjCPeer):
        fragment_reference = None

        def fragment(self):
            return self.fragment_reference

        @method()
        def loadView(self):
            _host_fragment_view(self.fragment_reference, self.objc)

        @method()
        def viewWillAppear_(self, animated):
            self.send_super('viewWillAppear:', animated)
            fragment = self.fragment_reference
            if fragment is not None:
                apply_bar_appearance(fragment, self.objc, True)
                fragment.onTransitionAnimationStart(True, False)
                fragment.onResume()

        @method()
        def viewDidAppear_(self, animated):
            self.send_super('viewDidAppear:', animated)
            fragment = self.fragment_reference
            if fragment is not None:
                fragment.onTransitionAnimationEnd(True, False)
                fragment.onBecomeFullyVisible()

        @method()
        def viewWillDisappear_(self, animated):
            self.send_super('viewWillDisappear:', animated)
            fragment = self.fragment_reference
            if fragment is not None:
                fragment.onPause()
                apply_bar_appearance(fragment, self.objc, False)

        @method()
        def viewDidDisappear_(self, animated):
            self.send_super('viewDidDisappear:', animated)
            fragment = self.fragment_reference
            if fragment is None:
                return
            fragment.onBecomeFullyHidden()
            navigation = self.objc.send('navigationController')
            still_present = False
            if navigation is not None:
                controllers = navigation.send('viewControllers')
                still_present = any(controllers.send('objectAtIndex:', index).pointer == self.objc.pointer for index in range(controllers.send('count')))
            if fragment.isFinished or not still_present:
                fragment.isFinished = True
                try:
                    fragment.onFragmentDestroy()
                finally:
                    host = getattr(self, 'host', None)
                    if host is not None:
                        host.detach()
                    fragment._native_controller = None
                    self.fragment_reference = None

    @define('OGAndroidBarTarget', 'NSObject')
    class BarTarget(ObjCPeer):
        def __init__(self):
            self.handlers = {}

        @method('v@:@')
        def barButtonPressed_(self, sender):
            handler = self.handlers.get(int(sender.send('tag')))
            if handler is not None:
                try:
                    handler()
                except Exception:
                    sink.report_exception('Action bar item')

    return {'fragment': FragmentController, 'target': BarTarget}


def present_fragment(fragment, remove_last=False, animated=True):
    if not native_views.available():
        fragment._created = True
        fragment.onFragmentCreate()
        if fragment.actionBar is None:
            fragment.actionBar = fragment.createActionBar(launch_activity())
        view = fragment.createView(launch_activity())
        if view is not None:
            fragment.fragmentView = view
        return True
    navigation = _navigation_controller()
    presenter = _uikit().top_view_controller() if navigation is None else None
    if navigation is None and presenter is None:
        return False
    open_screen = fragment._native_screen()
    if open_screen is not None:
        def replace():
            if remove_last and navigation is not None:
                current = navigation.send('viewControllers')
                remaining = [current.send('objectAtIndex:', index) for index in range(current.send('count') - 1)]
                if remaining:
                    navigation.send('setViewControllers:animated:', objc.to_foundation(remaining), False)
            open_screen()
        native_views._main(replace)
        return True

    def apply():
        controller = fragment._create_native()
        if controller is None:
            return
        if navigation is None:
            modal = _uikit().cls('UINavigationController').send('alloc').send('initWithRootViewController:', controller)
            fragment._owns_modal_navigation = True
            if presenter.responds('presentViewController:animated:completion:'):
                presenter.send('presentViewController:animated:completion:', modal, bool(animated), None)
            else:
                presenter.send('presentModalViewController:animated:', modal, bool(animated))
        elif remove_last:
            current = navigation.send('viewControllers')
            items = [current.send('objectAtIndex:', index) for index in range(current.send('count') - 1)] + [controller]
            navigation.send('setViewControllers:animated:', objc.to_foundation(items), bool(animated))
        else:
            navigation.send('pushViewController:animated:', controller, bool(animated))
    native_views._main(apply)
    return True


_wrappers = weakref.WeakValueDictionary()


def wrap_controller(controller):
    if controller is None:
        return None
    if controller.objc_class.name == 'OGAndroidFragmentController':
        peer = objc.peer(controller)
        return peer.fragment() if peer is not None else None
    with _lock:
        existing = _wrappers.get(controller.pointer)
        if existing is not None:
            return existing
    name = controller.objc_class.name
    if controller.is_kind_of('TGModernConversationController'):
        return _conversation_fragment(controller)
    if 'DialogList' in name:
        from onegram.emulation.telegram_dialogs import DialogsActivity
        bridged = DialogsActivity._bridged(controller)
        if bridged is not None:
            return bridged
        fragment = DialogsActivity._from_native(controller)
    elif controller.conforms_to('OGPluginUISettingsHost'):
        from onegram import ui_bridge
        if not ui_bridge.wants(ui_bridge.INTEREST_SETTINGS):
            return NativeFragment._from_native(controller)
        ui_bridge.settings_event({'controller': controller, 'phase': ui_bridge.CONVERSATION_RESUME})
        return ui_bridge.activity_for(controller)
    elif controller.conforms_to('OGPluginUIProfileHost'):
        return _profile_fragment(controller)
    elif controller.is_kind_of('UITabBarController') or 'MainTabs' in name or 'RootController' in name:
        fragment = MainTabsActivity._from_native(controller)
    else:
        fragment = NativeFragment._from_native(controller)
    with _lock:
        _wrappers[controller.pointer] = fragment
    return fragment


def _conversation_fragment(controller):
    from onegram import ui_bridge
    fragment = ui_bridge.activity_for(controller)
    if fragment is None:
        fragment = ui_bridge.activity_for(controller, create=True)
        if fragment is None:
            return None
        ui_bridge.track_conversation(controller)
        ui_bridge.conversation_event({'controller': controller, 'phase': ui_bridge.CONVERSATION_CREATE})
        if fragment is not None and controller.send('isViewLoaded'):
            view = controller.send('view')
            if view is not None and view.send('window') is not None:
                ui_bridge.conversation_event({'controller': controller, 'phase': ui_bridge.CONVERSATION_RESUME})
                ui_bridge.conversation_event({'controller': controller, 'phase': ui_bridge.CONVERSATION_VISIBLE})
    else:
        ui_bridge.track_conversation(controller)
    return fragment


def _profile_fragment(controller):
    from onegram import ui_bridge
    fragment = ui_bridge.activity_for(controller, factory=ui_bridge.profile_factory)
    if fragment is None:
        ui_bridge.profile_event({'controller': controller, 'phase': ui_bridge.CONVERSATION_CREATE})
        fragment = ui_bridge.activity_for(controller, factory=ui_bridge.profile_factory)
    return fragment


@java_class('org.telegram.ui.NativeFragment')
class NativeFragment(BaseFragment):
    @classmethod
    def _from_native(cls, controller):
        fragment = cls.__new__(cls)
        BaseFragment.__init__(fragment)
        fragment._native_controller = controller
        fragment._created = True
        return fragment

    def native_controller(self):
        return self._native_controller

    def createView(self, context):
        return self.fragmentView


@java_class('org.telegram.ui.GroupCreateActivity$GroupCreateActivityDelegate', interface=True)
class GroupCreateActivityDelegate(JavaObject):
    def didSelectUsers(self, fragment, users, identifiers):
        raise NotImplementedError


@java_class('org.telegram.ui.GroupCreateActivity$GroupCreateAdapter')
class GroupCreateAdapter(JavaObject):
    def __init__(self, *arguments):
        from onegram.jcollections import ArrayList
        self.contacts = ArrayList()


@java_class('org.telegram.ui.GroupCreateActivity')
class GroupCreateActivity(BaseFragment):
    GroupCreateActivityDelegate = GroupCreateActivityDelegate
    GroupCreateAdapter = GroupCreateAdapter

    def __init__(self, arguments=None):
        BaseFragment.__init__(self, arguments)
        from onegram.jcollections import ArrayList
        self._delegate = None
        self._selection = ArrayList()

    def setDelegate(self, delegate):
        self._delegate = delegate

    def select(self, identifiers, *arguments):
        from onegram.jcollections import ArrayList
        self._selection = ArrayList(identifiers)

    def finishSelection(self):
        if self._delegate is None:
            raise RuntimeError('GroupCreateActivity requires a selection delegate')
        from onegram.jcollections import _call
        _call(self._delegate, self, None, self._selection, method='didSelectUsers')

    def createView(self, context):
        raise RuntimeError('Onegram has no native mixed chat and user picker for GroupCreateActivity')


@java_class('org.telegram.ui.MainTabsActivity')
class MainTabsActivity(NativeFragment):
    def __init__(self, arguments=None):
        NativeFragment.__init__(self, arguments)
        self.dialogsActivity = None
        self.currentPosition = 0
        self.drawerLayoutContainer = None

    @classmethod
    def _from_native(cls, controller):
        fragment = cls()
        fragment._native_controller = controller
        fragment._created = True
        return fragment

    def createView(self, context):
        from onegram.emulation.telegram_profile_components import DrawerLayoutContainer
        from onegram.emulation.exteragram_drawer import DrawerMenuView
        self.fragmentView = DrawerLayoutContainer(context)
        self.drawerLayoutContainer = self.fragmentView
        self.drawerMenuView = DrawerMenuView(context)
        self.fragmentView.setDrawerLayout(self.drawerMenuView)
        return self.fragmentView

    def getDialogsActivity(self):
        from onegram.emulation.telegram_dialogs import DialogsActivity
        if self.dialogsActivity is None:
            controller = self._native_controller
            if controller is not None and controller.responds('viewControllers'):
                controllers = controller.send('viewControllers')
                if controllers.send('count'):
                    child = controllers.send('objectAtIndex:', 0)
                    if child.responds('topViewController'):
                        child = child.send('topViewController')
                    bridged = DialogsActivity._bridged(child)
                    self.dialogsActivity = bridged if bridged is not None else DialogsActivity._from_native(child)
            if self.dialogsActivity is None:
                self.dialogsActivity = DialogsActivity()
        return self.dialogsActivity

    def selectTab(self, position, animated):
        self.currentPosition = int(position)
        controller = self._native_controller
        if controller is not None and controller.responds('setSelectedIndex:'):
            controller.send('setSelectedIndex:', self.currentPosition)



class _InstanceAttribute(object):
    def __get__(self, instance, owner):
        return launch_activity()

    def __set__(self, instance, value):
        raise AttributeError('LaunchActivity.instance is managed by the application')


class _LaunchActivityType(type(Activity)):
    instance = _InstanceAttribute()


@java_class('org.telegram.ui.LaunchActivity')
class LaunchActivity(Activity, metaclass=_LaunchActivityType):
    __java_static_fields__ = {'instance': 'org.telegram.ui.LaunchActivity'}

    def __init__(self):
        Activity.__init__(self, telegram_core.application_context())

    @signature('android.content.Intent', 'int', returns='void')
    def startActivityForResult(self, intent, request_code, options=None):
        from onegram.emulation import android_activity_results
        android_activity_results.start(self, intent, request_code, self.getLastFragment())

    @signature('int', 'int', 'android.content.Intent', returns='void')
    def onActivityResult(self, request_code, result_code, data):
        from onegram.emulation import android_activity_results
        from onegram.emulation.telegram_messenger import NotificationCenter
        owner = android_activity_results.take_owner(self, request_code)
        if owner is None:
            owner = self.getLastFragment()
        if owner is not None:
            owner.onActivityResultFragment(int(request_code), int(result_code), data)
        NotificationCenter.getGlobalInstance().postNotificationName(NotificationCenter.onActivityResultReceived, int(request_code), int(result_code), data)

    @signature('android.content.Intent', 'boolean', 'boolean', 'boolean', returns='boolean')
    def _handle_intent(self, intent, is_new, restore, from_passcode):
        return self.handleIntent(intent, is_new, restore, from_passcode, None, True, False)

    @signature('android.content.Intent', 'boolean', 'boolean', 'boolean', 'org.telegram.messenger.browser.Browser$Progress', 'boolean', 'boolean', returns='boolean')
    def _handle_intent_progress(self, intent, is_new, restore, from_passcode, progress, rebuild_fragments, opened_telegram):
        from onegram import method_bridges
        data = intent.getData() if intent is not None else None
        if data is None or intent.getAction() != 'android.intent.action.VIEW':
            return False
        url = data.toString()
        if ui_bridge.wants(ui_bridge.INTEREST_INTENT):
            method_bridges.approve('intent', url)
        return telegram_core.open_url(url)

    handleIntent = variants(_handle_intent, _handle_intent_progress)

    def getActionBarLayout(self):
        return INavigationLayout()

    def getLayersActionBarLayout(self):
        return INavigationLayout()

    def getRightActionBarLayout(self):
        return INavigationLayout()

    def getLastFragment(self):
        return wrap_controller(_top_controller())

    @staticmethod
    def getSafeLastFragment():
        return launch_activity().getLastFragment()

    def presentFragment(self, fragment, *arguments):
        return INavigationLayout().presentFragment(fragment, *arguments)

    def getMainFragmentsStack(self):
        return INavigationLayout().getFragmentStack()

    def rebuildAllFragments(self, last):
        rebuild_fragments(bool(last))

    def _recreate_content(self):
        rebuild_fragments(True)

    def switchToAccount(self, account, *arguments):
        telegram_core.switch_account(int(account))

    def showBulletin(self, factory):
        bulletin = _call(factory, 'apply', None) if not hasattr(factory, 'show') else factory
        if bulletin is not None:
            bulletin.show()

    def getCurrentAccount(self):
        return telegram_core.selected_account()


ui_bridge.register_interest_members(LaunchActivity, ('handleIntent',), ui_bridge.INTEREST_INTENT)
ui_bridge.register_interest_members(telegram_messenger.AndroidUtilities, ('handleProxyIntent',), ui_bridge.INTEREST_INTENT)
