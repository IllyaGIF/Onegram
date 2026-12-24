from onegram import ui_bridge
from onegram.jvm import JavaObject, java_class, signature, variants


def _start_call(user, video_call):
    from onegram import method_bridges
    from onegram.emulation import telegram_core
    if user is None:
        return
    peer_id = telegram_core.peer_id_for_dialog(int(user.id))
    method_bridges.approve('call', peer_id)
    ui_bridge.port().start_call(peer_id, video_call)


@java_class('org.telegram.ui.Components.voip.VoIPHelper')
class VoIPHelper(JavaObject):
    @signature('org.telegram.tgnet.TLRPC$User', 'boolean', 'boolean', 'android.app.Activity', 'org.telegram.tgnet.TLRPC$UserFull', 'org.telegram.messenger.AccountInstance', returns='void')
    def _start(user, video_call, can_video_call, activity, user_full, account_instance):
        VoIPHelper.startCall(user, video_call, can_video_call, activity, user_full, account_instance, False)

    @signature('org.telegram.tgnet.TLRPC$User', 'boolean', 'boolean', 'android.app.Activity', 'org.telegram.tgnet.TLRPC$UserFull', 'org.telegram.messenger.AccountInstance', 'boolean', returns='void')
    def _start_confirmed(user, video_call, can_video_call, activity, user_full, account_instance, confirmed):
        _start_call(user, video_call)

    startCall = staticmethod(variants(_start, _start_confirmed))

    @staticmethod
    def startGroupCall(chat, *arguments):
        from onegram.emulation import telegram_core
        if chat is not None:
            ui_bridge.port().start_group_call(telegram_core.peer_id_for_dialog(-int(chat.id)))


ui_bridge.register_interest_members(VoIPHelper, ('startCall',), ui_bridge.INTEREST_CALLS)
