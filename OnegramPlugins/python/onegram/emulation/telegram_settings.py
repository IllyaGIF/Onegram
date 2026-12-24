import weakref

from onegram import ui_bridge
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_graphics_rect import RectF
from onegram.emulation.android_graphics_shader import LinearGradient, TileMode
from onegram.emulation.android_resources import R
from onegram.emulation.android_view import Gravity, MeasureSpec, View
from onegram.emulation.android_widget import FrameLayout, LinearLayout, ImageView
from onegram.emulation.exteragram import UItem, UItemFactory, UniversalRecyclerView
from onegram.emulation.telegram_cells import _dp
from onegram.emulation.telegram_components import LayoutHelper
from onegram.emulation.telegram_image import AvatarDrawable, BackupImageView
from onegram.emulation.telegram_messages import UserObject
from onegram.emulation.telegram_messenger import AndroidUtilities, LocaleController, NotificationCenter
from onegram.emulation.telegram_native_fragment import BridgedFragment
from onegram.emulation.telegram_profile_components import SimpleTextView
from onegram.emulation.telegram_theme import Theme, color_by_name
from onegram.emulation.telegram_ui import ActionBarMenuItemSearchListener
from onegram.jvm import java_class, signature, variants


@java_class('org.telegram.ui.SettingsActivity$SettingCell')
class SettingCell(LinearLayout):
    def __init__(self, context, resources_provider=None, mini=False):
        LinearLayout.__init__(self, context)
        self.setOrientation(LinearLayout.HORIZONTAL)
        self.resourcesProvider = resources_provider
        self.mini = bool(mini)
        self.icon = None
        self.iconColorTop = 0
        self.iconColorBottom = 0
        self.paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self.iconLayout = FrameLayout(context)
        self.iconView = ImageView(context)
        self.iconView.setScaleType(ImageView.ScaleType.FIT_CENTER)
        self.iconLayout.addView(self.iconView, LayoutHelper.createFrame(24, 24, Gravity.CENTER))
        self.textLayout = LinearLayout(context)
        self.textLayout.setOrientation(LinearLayout.VERTICAL)
        self.titleView = SimpleTextView(context)
        self.titleView.setTextSize(16)
        self.subtitleView = SimpleTextView(context)
        self.subtitleView.setTextSize(13)
        self.textLayout.addView(self.titleView, LayoutHelper.createLinear(-1, -2))
        self.textLayout.addView(self.subtitleView, LayoutHelper.createLinear(-1, -2))
        self.valueView = SimpleTextView(context)
        self.valueView.setTextSize(16)
        self.valueView.setGravity(Gravity.RIGHT | Gravity.CENTER_VERTICAL)
        self.addView(self.iconLayout, LayoutHelper.createLinear(28, 28, Gravity.CENTER_VERTICAL, 9 if mini else 18, 0, 0, 0))
        self.addView(self.textLayout, LayoutHelper.createLinear(0, -2, 1.0, Gravity.CENTER_VERTICAL | Gravity.FILL_HORIZONTAL, 12 if mini else 18, 0, 20, 0))
        self.addView(self.valueView, LayoutHelper.createLinear(-2, -2, Gravity.CENTER_VERTICAL, 0, 0, 20, 0))
        self.setWillNotDraw(False)
        self.updateColors()

    def set(self, color_top, color_bottom, icon, title, subtitle=None, value=None):
        from onegram.emulation import android_resources
        self.iconColorTop = int(color_top)
        self.iconColorBottom = int(color_bottom)
        self.icon = android_resources.drawable(icon) if icon else None
        self.iconView.setImageDrawable(self.icon)
        self.iconLayout.setVisibility(View.VISIBLE if icon else View.GONE)
        self.titleView.setTranslationX(0.0 if icon else float(_dp(2)))
        self.subtitleView.setTranslationX(0.0 if icon else float(_dp(2)))
        self.titleView.setText(title)
        self.subtitleView.setText(subtitle)
        self.subtitleView.setVisibility(View.VISIBLE if subtitle else View.GONE)
        self.setValue(value)
        self.requestLayout()
        self.invalidate()

    def setValue(self, value):
        self.valueView.setText(value)
        self.valueView.setVisibility(View.VISIBLE if value else View.GONE)

    def updateColors(self):
        self.setBackgroundColor(color_by_name('windowBackgroundWhite'))
        self.titleView.setTextColor(color_by_name('windowBackgroundWhiteBlackText'))
        self.subtitleView.setTextColor(color_by_name('windowBackgroundWhiteGrayText'))
        self.valueView.setTextColor(color_by_name('windowBackgroundWhiteBlueText'))

    def onMeasure(self, width_spec, height_spec):
        height = _dp(44 if self.mini else 60 if self.subtitleView.getVisibility() == View.VISIBLE else 50)
        LinearLayout.onMeasure(self, width_spec, MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY))

    def onDraw(self, canvas):
        if self.icon is None:
            return
        left, top, side = self.iconLayout.getLeft(), self.iconLayout.getTop(), self.iconLayout.getWidth()
        paint = self.paint
        paint.setShader(LinearGradient(0.0, top, 0.0, top + side, self.iconColorTop, self.iconColorBottom, TileMode.CLAMP))
        canvas.drawRoundRect(RectF(left, top, left + side, top + side), float(_dp(7)), float(_dp(7)), paint)



@java_class('org.telegram.ui.SettingsActivity$SettingCell$Factory')
class SettingCellFactory(UItemFactory):
    def createView(self, context, list_view, current_account, class_guid, resources_provider):
        return SettingCell(context, resources_provider)

    def bindView(self, view, item, divider, adapter, list_view):
        view.set(item.longValue & 0xffffffff, item.longValue >> 32 & 0xffffffff, item.iconResId, item.text, item.subtext, item.textValue)

    @signature('int', 'int', 'int', 'int', 'java.lang.CharSequence', returns='org.telegram.ui.Components.UItem')
    def _of5(identifier, top, bottom, icon, title):
        return SettingCellFactory._of7(identifier, top, bottom, icon, title, None, None)

    @signature('int', 'int', 'int', 'int', 'java.lang.CharSequence', 'java.lang.CharSequence', returns='org.telegram.ui.Components.UItem')
    def _of6(identifier, top, bottom, icon, title, subtitle):
        return SettingCellFactory._of7(identifier, top, bottom, icon, title, subtitle, None)

    @signature('int', 'int', 'int', 'int', 'java.lang.CharSequence', 'java.lang.CharSequence', 'java.lang.CharSequence', returns='org.telegram.ui.Components.UItem')
    def _of7(identifier, top, bottom, icon, title, subtitle, value):
        item = UItem.ofFactory(SettingCellFactory.__javaclass__)
        item.id = int(identifier)
        item.iconResId = int(icon)
        item.text, item.subtext, item.textValue = title, subtitle, value
        item.longValue = (int(bottom) << 32) | (int(top) & 0xffffffff)
        return item

    of = staticmethod(variants(_of5, _of6, _of7))


UItemFactory.setup(SettingCellFactory())
SettingCell.Factory = SettingCellFactory


class _SearchListener(ActionBarMenuItemSearchListener):
    def __init__(self, activity):
        self.activity = weakref.ref(activity)

    def onTextChanged(self, edit_text):
        activity = self.activity()
        if activity is not None:
            activity.query = str(edit_text.getText()).casefold()
            activity.listView.adapter.update(False)

    def onSearchCollapse(self):
        activity = self.activity()
        if activity is not None:
            activity.query = ''
            activity.listView.adapter.update(False)


@java_class('org.telegram.ui.SettingsActivity')
class SettingsActivity(BridgedFragment):
    _bridge_surface = 'settings'

    def __init__(self, arguments=None):
        BridgedFragment.__init__(self, arguments)
        self.hasMainTabs = False
        self.listView = None
        self.topView = None
        self.searchItem = None
        self.otherItem = None
        self.query = ''
        self._navigation_state = None

    @classmethod
    def _attach_native(cls, controller):
        activity = cls()
        activity._bind_controller(controller)
        activity.hasMainTabs = bool(ui_bridge.screen_info(controller).get('hasMainTabs', False))
        port = ui_bridge.port()
        def capture():
            if activity._controller is controller:
                activity._navigation_state = port.capture_profile_navigation(controller)
        port.call_on_main(capture) if port.available() else capture()
        return activity

    def onFragmentCreate(self):
        if self.arguments is not None:
            self.hasMainTabs = self.arguments.getBoolean('hasMainTabs', False)
        NotificationCenter.getInstance(self.currentAccount).addObserver(self, NotificationCenter.updateInterfaces)
        return BridgedFragment.onFragmentCreate(self)

    def createView(self, context):
        self.fragmentView = FrameLayout(context)
        self.fragmentView.setBackgroundColor(color_by_name('windowBackgroundGray'))
        self.actionBar = self.createActionBar(context)
        self.actionBar._fragment = weakref.ref(self)
        self.actionBar.setTitle(LocaleController.getString(R.string.Settings))
        self.actionBar.setBackButtonImage(R.drawable.outline_header_qr_24 if self.hasMainTabs else R.drawable.ic_ab_back)
        self.actionBar.setActionBarMenuOnItemClick(self._menu_clicked)
        self.searchItem = self.actionBar.createMenu().addItem(0, R.drawable.outline_header_search).setIsSearchField(True).setActionBarMenuItemSearchListener(_SearchListener(self))
        self.topView = FrameLayout(context)
        self.topView.setBackgroundColor(color_by_name('windowBackgroundWhite'))
        self.avatarDrawable = AvatarDrawable()
        self.avatarView = BackupImageView(context)
        self.avatarContainer = FrameLayout(context)
        self.topView.addView(self.avatarContainer, LayoutHelper.createFrame(120, 120, Gravity.TOP | Gravity.CENTER_HORIZONTAL, 0, 11, 0, 0))
        self.avatarView.setRoundRadius(_dp(90))
        self.avatarContainer.addView(self.avatarView, LayoutHelper.createFrame(90, 90, Gravity.TOP | Gravity.CENTER_HORIZONTAL, 0, 15, 0, 0))
        self.cameraButton = FrameLayout(context)
        self.cameraButton.setBackground(Theme.createCircleDrawable(_dp(32), color_by_name('windowBackgroundGray')))
        self.cameraButton.setPadding(_dp(2), _dp(2), _dp(2), _dp(2))
        self.cameraBackground = FrameLayout(context)
        self.cameraBackground.setBackground(Theme.createCircleDrawable(_dp(30), color_by_name('featuredStickers_addButton')))
        self.cameraImageView = ImageView(context)
        self.cameraImageView.setScaleType(ImageView.ScaleType.CENTER_INSIDE)
        self.cameraImageView.setImageResource(R.drawable.filled_premium_camera)
        self.cameraBackground.addView(self.cameraImageView, LayoutHelper.createFrame(22, 22, Gravity.CENTER))
        self.cameraButton.addView(self.cameraBackground, LayoutHelper.createFrame(30, 30))
        self.avatarContainer.addView(self.cameraButton, LayoutHelper.createFrame(34, 34, Gravity.TOP | Gravity.CENTER_HORIZONTAL, 32, 75, 0, 0))
        self.avatarContainer.setOnClickListener(self._avatar_clicked)
        self.cameraButton.setOnClickListener(self._avatar_clicked)
        self.titleView = SimpleTextView(context)
        self.titleView.setTextSize(22)
        self.titleView.setTypeface(AndroidUtilities.bold())
        self.titleView.setGravity(Gravity.CENTER)
        self.titleView.setTextColor(color_by_name('windowBackgroundWhiteBlackText'))
        self.topView.addView(self.titleView, LayoutHelper.createFrame(-1, 32, Gravity.TOP, 16, 126.333, 16, 0))
        self.subtitleView = SimpleTextView(context)
        self.subtitleView.setTextSize(13)
        self.subtitleView.setGravity(Gravity.CENTER)
        self.subtitleView.setTextColor(color_by_name('windowBackgroundWhiteGrayText'))
        self.topView.addView(self.subtitleView, LayoutHelper.createFrame(-1, 28, Gravity.TOP, 16, 156, 16, 0))
        self.topView.setLayoutParams(LayoutHelper.createFrame(-1, 188))
        self.updateUserInfo()
        self.listView = UniversalRecyclerView(self, self.fillItems, self.onClick)
        self.fragmentView.addView(self.listView, LayoutHelper.createFrame(-1, -1))
        self._request_overlay()
        self._sync_navigation()
        return self.fragmentView

    @signature('java.util.ArrayList', 'org.telegram.ui.Components.UniversalAdapter')
    def fillItems(self, items, adapter):
        if not self.query:
            items.add(UItem.asCustomShadow(self.topView))
        preferences = LocaleController.getString(R.string.Preferences)
        if not self.query or self.query in preferences.casefold():
            color = color_by_name('windowBackgroundWhiteBlueText')
            items.add(SettingCellFactory.of(-1, color, color, R.drawable.etg_settings, preferences))
        for identifier, icon, title, subtitle, color in (
            (1, R.drawable.settings_account, R.string.SettingsAccount, R.string.SettingsAccountInfo, 0xff3390ec),
            (2, R.drawable.settings_chat, R.string.SettingsChat, R.string.SettingsChatInfo, 0xfff59b28),
            (3, R.drawable.settings_privacy, R.string.SettingsPrivacySecurity, R.string.SettingsPrivacySecurityInfo, 0xff56b947),
            (5, R.drawable.settings_sounds, R.string.SettingsNotifications, R.string.SettingsNotificationsInfo, 0xffe95b5b),
            (6, R.drawable.settings_data, R.string.SettingsData, R.string.SettingsDataInfo, 0xff4977ce),
            (7, R.drawable.settings_folders, R.string.SettingsFolders, R.string.SettingsFoldersInfo, 0xff529be0),
            (8, R.drawable.settings_devices, R.string.SettingsDevices, R.string.SettingsDevicesInfo, 0xff38b5d6),
            (9, R.drawable.settings_power, R.string.SettingsPowerSaving, R.string.SettingsPowerSavingInfo, 0xffdc8439),
            (10, R.drawable.settings_language, R.string.SettingsLanguage, R.string.LanguageName, 0xff985fd6),
        ):
            if not self.query or self.query in LocaleController.getString(title).casefold() or self.query in LocaleController.getString(subtitle).casefold():
                items.add(SettingCellFactory.of(identifier, color, color, icon, LocaleController.getString(title), LocaleController.getString(subtitle)))
        if self.query:
            return
        items.add(UItem.asShadow())
        items.add(SettingCellFactory.of(18, 0xff55a5ec, 0xff448bd4, R.drawable.settings_faq, LocaleController.getString(R.string.TelegramFAQ)))
        items.add(SettingCellFactory.of(19, 0xff65c957, 0xff4da640, R.drawable.settings_policy, LocaleController.getString(R.string.PrivacyPolicy)))

    def _avatar_clicked(self, view):
        if self._controller is not None:
            self._controller.send('setProfilePhotoPressed')

    def _menu_clicked(self, identifier):
        if identifier != -1:
            return
        if not self.hasMainTabs:
            self.finishFragment()
            return
        user = self.getUserConfig().getCurrentUser()
        if user is not None and self._controller is not None:
            link = 'https://t.me/' + user.username if user.username else 'tg://user?id=' + str(user.id)
            ui_bridge.port().show_qr_code(self._controller, link, UserObject.getUserName(user))

    @signature('org.telegram.ui.Components.UItem', 'android.view.View', 'int', 'float', 'float')
    def onClick(self, item, view, position, x, y):
        if item.clickCallback is not None:
            item.clickCallback.run() if not callable(item.clickCallback) else item.clickCallback()
        else:
            if self._controller is not None and self._controller.send('pluginUIOpenSettingsItem:', item.id):
                return
            targets = {-1: 'com.exteragram.messenger.preferences.MainPreferencesActivity', 1: 'org.telegram.ui.UserInfoActivity', 2: 'org.telegram.ui.ThemeActivity', 3: 'org.telegram.ui.PrivacySettingsActivity', 5: 'org.telegram.ui.NotificationsSettingsActivity', 6: 'org.telegram.ui.DataSettingsActivity', 7: 'org.telegram.ui.FiltersSetupActivity', 8: 'org.telegram.ui.SessionsActivity', 9: 'org.telegram.ui.LiteModeSettingsActivity', 10: 'org.telegram.ui.LanguageSelectActivity'}
            target = targets.get(item.id)
            if target is not None:
                from onegram.emulation.java_lang import Class
                self.presentSettingFragment(Class.forName(target).newInstance())

    def presentSettingFragment(self, fragment):
        return self.presentFragment(fragment)

    def updateUserInfo(self):
        user = self.getUserConfig().getCurrentUser()
        if user is None or self.topView is None:
            return
        self.avatarDrawable.setInfo(user)
        self.avatarView.setForUserOrChat(user, self.avatarDrawable)
        self.titleView.setText(UserObject.getUserName(user))
        self.subtitleView.setText('+' + user.phone + (' • @' + user.username if user.username else ''))

    def didReceivedNotification(self, identifier, account, *arguments):
        if identifier == NotificationCenter.updateInterfaces:
            self.updateUserInfo()

    def onResume(self):
        BridgedFragment.onResume(self)

    def onPause(self):
        BridgedFragment.onPause(self)

    def onBecomeFullyVisible(self):
        BridgedFragment.onBecomeFullyVisible(self)

    def onBecomeFullyHidden(self):
        BridgedFragment.onBecomeFullyHidden(self)

    def onTransitionAnimationStart(self, is_open, backward):
        BridgedFragment.onTransitionAnimationStart(self, is_open, backward)

    def onTransitionAnimationEnd(self, is_open, backward):
        BridgedFragment.onTransitionAnimationEnd(self, is_open, backward)

    def onFragmentDestroy(self):
        NotificationCenter.getInstance(self.currentAccount).removeObserver(self, NotificationCenter.updateInterfaces)
        BridgedFragment.onFragmentDestroy(self)

    def _native_teardown(self):
        if self._navigation_state is not None:
            controller = self._controller
            state = self._navigation_state
            ui_bridge.port().post_to_main(lambda: ui_bridge.port().restore_profile_navigation(controller, state))
            self._navigation_state = None


SettingsActivity.SettingCell = SettingCell
for _class in (SettingsActivity, SettingCell, SettingCellFactory):
    ui_bridge.register_interest_class(_class, ui_bridge.INTEREST_SETTINGS)
