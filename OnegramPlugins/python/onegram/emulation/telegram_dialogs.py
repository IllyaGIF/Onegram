from onegram import ui_bridge
from onegram.emulation.android_widget import FrameLayout
from onegram.emulation.telegram_native_fragment import ActivityView, BridgedFragment
from onegram.jvm import JavaObject, java_class, java_interface, signature


@java_interface('org.telegram.ui.DialogsActivity$DialogsActivityDelegate')
class DialogsActivityDelegate(JavaObject):
    def didSelectDialogs(self, fragment, dialogs, message, param, notify, schedule_date, schedule_repeat_period, topics_fragment):
        raise NotImplementedError


@java_class('org.telegram.ui.DialogsActivity$ContentView')
class ContentView(FrameLayout, ActivityView):
    def onViewAdded(self, child):
        FrameLayout.onViewAdded(self, child)
        self._plugin_child_added(child)


def _native_folder_id(controller):
    return 1 if controller is not None and controller.responds('isArchive') and controller.send('isArchive') else 0


@java_class('org.telegram.ui.DialogsActivity')
class DialogsActivity(BridgedFragment):
    _bridge_surface = 'dialogs'
    DialogsActivityDelegate = DialogsActivityDelegate
    __java_instance_fields__ = {
        'onlySelect': 'boolean', 'folderId': 'int', 'initialDialogsType': 'int',
        'openedDialogId': 'org.telegram.messenger.MessagesStorage$TopicKey',
    }

    def __init__(self, args=None):
        BridgedFragment.__init__(self, args)
        self._init_fields()

    def _init_fields(self):
        from onegram.emulation.telegram_messages import MessagesStorage
        self.onlySelect = False
        self.folderId = 0
        self.initialDialogsType = 0
        self.openedDialogId = MessagesStorage.TopicKey()

    @classmethod
    def _attach_native(cls, controller):
        from onegram.emulation.android_os import Bundle
        arguments = Bundle()
        arguments.putBoolean('onlySelect', bool(ui_bridge.screen_info(controller).get('onlySelect', False)))
        activity = cls(arguments)
        activity._bind_controller(controller)
        return activity

    @classmethod
    def _from_native(cls, controller):
        fragment = cls.__new__(cls)
        BridgedFragment.__init__(fragment)
        fragment._init_fields()
        fragment.folderId = _native_folder_id(controller)
        fragment._native_controller = controller
        fragment._created = True
        return fragment

    @classmethod
    def _bridged(cls, controller):
        if not ui_bridge.wants(ui_bridge.INTEREST_DIALOGS) or not controller.conforms_to('OGPluginUIDialogsHost'):
            return None
        existing = ui_bridge.activity_for(controller)
        if existing is not None or not controller.send('isViewLoaded'):
            return existing
        ui_bridge.dialogs_event({'controller': controller, 'phase': ui_bridge.CONVERSATION_CREATE})
        if controller.send('view').send('window') is not None:
            ui_bridge.dialogs_event({'controller': controller, 'phase': ui_bridge.CONVERSATION_RESUME})
            ui_bridge.dialogs_event({'controller': controller, 'phase': ui_bridge.CONVERSATION_VISIBLE})
        return ui_bridge.activity_for(controller)

    @signature(returns='boolean')
    def onFragmentCreate(self):
        arguments = self.arguments
        if arguments is not None:
            self.onlySelect = arguments.getBoolean('onlySelect', False)
            self.folderId = arguments.getInt('folderId', 0)
            self.initialDialogsType = arguments.getInt('dialogsType', 0)
        return BridgedFragment.onFragmentCreate(self)

    @signature('android.content.Context', returns='android.view.View')
    def createView(self, context):
        if self._controller is None:
            return self.fragmentView
        if self.actionBar is None:
            self.actionBar = self.createActionBar(context)
        view = ContentView(context)
        view._set_activity(self)
        self.fragmentView = view
        return self.fragmentView

    @signature(returns='void')
    def onResume(self):
        BridgedFragment.onResume(self)

    @signature(returns='void')
    def onPause(self):
        BridgedFragment.onPause(self)

    @signature(returns='void')
    def onBecomeFullyVisible(self):
        BridgedFragment.onBecomeFullyVisible(self)

    @signature(returns='void')
    def onBecomeFullyHidden(self):
        BridgedFragment.onBecomeFullyHidden(self)

    @signature('boolean', 'boolean', returns='void')
    def onTransitionAnimationStart(self, is_open, backward):
        BridgedFragment.onTransitionAnimationStart(self, is_open, backward)

    @signature('boolean', 'boolean', returns='void')
    def onTransitionAnimationEnd(self, is_open, backward):
        BridgedFragment.onTransitionAnimationEnd(self, is_open, backward)

    @signature(returns='void')
    def onFragmentDestroy(self):
        BridgedFragment.onFragmentDestroy(self)

    def isArchive(self):
        return self.folderId == 1

    def getFolderId(self):
        return self.folderId


DialogsActivity.ContentView = ContentView

for _dialogs_class in (DialogsActivity, ContentView):
    ui_bridge.register_interest_class(_dialogs_class, ui_bridge.INTEREST_DIALOGS)
