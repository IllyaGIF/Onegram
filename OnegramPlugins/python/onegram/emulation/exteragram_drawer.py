from onegram.emulation.android_resources import R
from onegram.emulation.android_view import Gravity
from onegram.emulation.android_widget import FrameLayout, LinearLayout
from onegram.emulation.telegram_cells import _dp
from onegram.emulation.telegram_components import LayoutHelper
from onegram.emulation.telegram_messenger import LocaleController
from onegram.emulation.telegram_profile_components import SimpleTextView
from onegram.emulation.telegram_theme import color_by_name
from onegram.jvm import java_class, signature


@java_class('com.exteragram.messenger.drawer.DrawerMenuItemView')
class DrawerMenuItemView(FrameLayout):
    @signature('android.content.Context')
    def __init__(self, context):
        FrameLayout.__init__(self, context)
        self.itemId = 0
        self.account = 0
        self.icon = None
        self.textView = SimpleTextView(context)
        self.textView.setTextSize(16)
        self.textView.setTextColor(color_by_name('windowBackgroundWhiteBlackText'))
        self.textView.setGravity(Gravity.CENTER_VERTICAL)
        self.addView(self.textView, LayoutHelper.createFrame(-1, 48, Gravity.TOP, 64, 0, 16, 0))
        self.setMinimumHeight(_dp(48))
        self.setWillNotDraw(False)

    @signature('int', 'int', 'int', 'java.lang.CharSequence')
    def setMenuItem(self, identifier, account, icon, text):
        from onegram.emulation import android_resources
        self.itemId, self.account = int(identifier), int(account)
        self.icon = android_resources.drawable(icon) if icon else None
        self.textView.setText(text)
        self.invalidate()

    def onDraw(self, canvas):
        if self.icon is not None:
            self.icon.setBounds(_dp(20), _dp(12), _dp(44), _dp(36))
            self.icon.draw(canvas)


@java_class('com.exteragram.messenger.drawer.DrawerMenuView')
class DrawerMenuView(FrameLayout):
    @signature('android.content.Context')
    def __init__(self, context):
        FrameLayout.__init__(self, context)
        self.currentAccount = 0
        self.onItemClickListener = None
        self.container = LinearLayout(context)
        self.container.setOrientation(LinearLayout.VERTICAL)
        self.addView(self.container, LayoutHelper.createFrame(-1, -2))
        self.menuItems = [(2, R.drawable.msg_contacts, R.string.Contacts), (11, R.drawable.msg_saved, R.string.SavedMessages), (8, R.drawable.msg_settings, R.string.Settings)]
        self.rebuildMenu(0)

    @signature('int')
    def rebuildMenu(self, account):
        self.currentAccount = int(account)
        self.container.removeAllViews()
        for identifier, icon, resource in self.menuItems:
            item = DrawerMenuItemView(self.getContext())
            item.setMenuItem(identifier, self.currentAccount, icon, LocaleController.getString(resource))
            item.setOnClickListener(lambda view, identifier=identifier: self._clicked(identifier))
            self.container.addView(item, LayoutHelper.createLinear(-1, 48))

    def setOnItemClickListener(self, listener):
        self.onItemClickListener = listener

    def _clicked(self, identifier):
        listener = self.onItemClickListener
        if listener is not None:
            listener(identifier) if callable(listener) else listener.onItemClick(identifier)
