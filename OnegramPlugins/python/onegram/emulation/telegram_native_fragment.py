import weakref

from onegram import sink, ui_bridge
from onegram.emulation.android_view import MeasureSpec, ViewGroup
from onegram.emulation.telegram_ui import BaseFragment, launch_activity


class ActivityView(object):
    def _activity(self):
        reference = self.__dict__.get('_activity_reference')
        return reference() if reference is not None else None

    def _set_activity(self, activity):
        self.__dict__['_activity_reference'] = weakref.ref(activity)

    def _plugin_child_added(self, child):
        activity = self._activity()
        if activity is not None and not child._native_external:
            activity._request_overlay()


def _public_address(dialog_id):
    from onegram.emulation import telegram_core
    from onegram.emulation.telegram_messages import ChatObject, MessagesController, UserObject
    peer = telegram_core.peer_id_for_dialog(dialog_id)
    known = telegram_core.user(dialog_id) if dialog_id > 0 else telegram_core.conversation(peer)
    if known is not None:
        return None
    value = MessagesController.getInstance(telegram_core.selected_account()).getUserOrChat(dialog_id)
    username = (UserObject if dialog_id > 0 else ChatObject).getPublicUsername(value) if value is not None else None
    return 'https://t.me/' + str(username) if username else None


def open_dialog_screen(dialog_id, message_id=0):
    from onegram.emulation import telegram_core
    address = _public_address(dialog_id)
    if address is None:
        ui_bridge.port().open_conversation(dialog_id, message_id)
    else:
        telegram_core.open_url('%s/%d' % (address, message_id) if message_id else address)


def open_profile_screen(dialog_id):
    from onegram.emulation import telegram_core
    if _public_address(dialog_id) is not None:
        open_dialog_screen(dialog_id)
    elif dialog_id > 0:
        ui_bridge.port().open_user_profile(dialog_id)
    else:
        ui_bridge.port().open_chat_info(telegram_core.peer_id_for_dialog(dialog_id))


class BridgedFragment(BaseFragment):
    _bridge_surface = 'conversation'
    def __init__(self, args=None):
        BaseFragment.__init__(self, args)
        self._controller = None
        self._overlay = None
        self._overlay_requested = False
        self._view_attached = False
        self._overlay_rebinds = 0

    def _bind_controller(self, controller):
        self._controller = controller
        self._native_controller = controller

    def _native_phase(self, phase, payload):
        if phase == ui_bridge.CONVERSATION_CREATE:
            self._native_create(payload)
        elif not self._created:
            return
        elif phase == ui_bridge.CONVERSATION_RESUME:
            self.onResume()
            self.onTransitionAnimationStart(True, False)
        elif phase == ui_bridge.CONVERSATION_VISIBLE:
            self.onTransitionAnimationEnd(True, False)
            self.onBecomeFullyVisible()
        elif phase == ui_bridge.CONVERSATION_PAUSE:
            self.onPause()
            self.onTransitionAnimationStart(False, bool(payload.get('backward', False)))
        elif phase == ui_bridge.CONVERSATION_HIDDEN:
            self.onTransitionAnimationEnd(False, bool(payload.get('backward', False)))
            self.onBecomeFullyHidden()
        elif phase == ui_bridge.CONVERSATION_DESTROY:
            self._native_destroy()

    def _native_create(self, payload):
        if self._created:
            return
        self.inPreviewMode = bool(payload.get('preview', False))
        if not self.onFragmentCreate():
            return
        self._created = True
        view = self.createView(launch_activity())
        if view is not None:
            self.fragmentView = view
        if self.fragmentView is None:
            return
        self._attach_view()
        if self._overlay_requested or self._has_plugin_views():
            ui_bridge.port().call_on_main(self._install_overlay)

    def _native_teardown(self):
        pass

    def _native_destroy(self):
        from onegram.emulation.android_view import detach_tree
        self.isFinished = True
        try:
            self.onFragmentDestroy()
        finally:
            self._native_teardown()
            overlay = self._overlay
            self._overlay = None
            if overlay is not None:
                ui_bridge.port().post_to_main(overlay.detach)
            if self.fragmentView is not None and self._view_attached:
                detach_tree(self.fragmentView)
            self._view_attached = False
            self._controller = None
            self._native_controller = None

    def _attach_view(self):
        from onegram.emulation.android_view import attach_tree
        if not self._view_attached:
            attach_tree(self.fragmentView)
            self._view_attached = True
        self._layout_view()

    def _layout_view(self):
        controller = self._controller
        view = self.fragmentView
        if controller is None or view is None:
            return
        if self._overlay is not None:
            ui_bridge.port().post_to_main(self._overlay.layout_from_native)
            return
        port = ui_bridge.port()
        width, height = port.view_size(controller)
        factor = port.scale()
        width_px = int(round(width * factor))
        height_px = int(round(height * factor))
        view.measure(MeasureSpec.makeMeasureSpec(width_px, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(height_px, MeasureSpec.EXACTLY))
        view.layout(0, 0, width_px, height_px)

    def _has_plugin_views(self):
        view = self.fragmentView
        if not isinstance(view, ViewGroup):
            return False
        return any(not child._native_external for child in view._children)

    def _request_overlay(self):
        self._overlay_requested = True
        if self._controller is None or self._overlay is not None or not self._created:
            return
        ui_bridge.port().post_to_main(self._install_overlay)

    def _install_overlay(self):
        if self._controller is None or self.fragmentView is None:
            return
        if self._overlay is not None:
            if getattr(self._overlay, 'root', None) is self.fragmentView:
                return
            self._overlay.detach()
            self._overlay = None
        try:
            self._overlay = ui_bridge.port().host_overlay(self._controller, self.fragmentView)
            def verify():
                if self._overlay is not None and getattr(self._overlay, 'root', None) is not self.fragmentView and self._overlay_rebinds < 3:
                    self._overlay_rebinds += 1
                    self._install_overlay()
            ui_bridge.port().post_to_main(verify)
        except Exception:
            sink.report_exception('%s overlay' % type(self).__name__)
