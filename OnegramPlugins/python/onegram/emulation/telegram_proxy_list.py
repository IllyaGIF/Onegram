from onegram import ui_bridge
from onegram.emulation.telegram_ui import BaseFragment
from onegram.jvm import java_class


@java_class('org.telegram.ui.ProxyListActivity')
class ProxyListActivity(BaseFragment):
    def _native_screen(self):
        return ui_bridge.port().open_proxy_settings
