import threading

from onegram.jvm import JavaObject, java_class, signature, variants


@java_class('com.exteragram.messenger.utils.chats.ChatUtils')
class ChatUtils(JavaObject):
    _instances = {}
    _lock = threading.Lock()

    def __init__(self, account):
        self.currentAccount = int(account)

    @staticmethod
    def _account_instance(account):
        key = int(account)
        with ChatUtils._lock:
            instance = ChatUtils._instances.get(key)
            if instance is None:
                instance = ChatUtils(key)
                ChatUtils._instances[key] = instance
            return instance

    @signature(returns='com.exteragram.messenger.utils.chats.ChatUtils')
    def _selected_instance():
        from onegram.emulation.telegram_messenger import UserConfig
        return ChatUtils._account_instance(UserConfig.selectedAccount)

    @signature('int', returns='com.exteragram.messenger.utils.chats.ChatUtils')
    def _specified_instance(account):
        return ChatUtils._account_instance(account)

    getInstance = staticmethod(variants(_selected_instance, _specified_instance))

    @staticmethod
    @signature('int', returns='java.lang.String')
    def getDCName(dc):
        return {1: 'Miami FL, USA', 2: 'Amsterdam, NL', 3: 'Miami FL, USA',
                4: 'Amsterdam, NL', 5: 'Singapore, SG'}.get(int(dc))

    @signature('org.telegram.messenger.MessageObject', returns='java.lang.String')
    def getPathToMessage(self, message):
        if message is None:
            return None
        from onegram.emulation.telegram_media import FileLoader
        file = FileLoader.getInstance(self.currentAccount).getPathToMessage(message)
        return file.getAbsolutePath() if file is not None and file.exists() else None

    @signature('org.telegram.messenger.MessageObject', returns='java.lang.CharSequence')
    def _text(self, message):
        return '' if message is None else str(message.messageText or message.caption or '')

    @signature('org.telegram.messenger.MessageObject', 'org.telegram.messenger.MessageObject$GroupedMessages', returns='java.lang.CharSequence')
    def _group_text(self, message, group):
        return self._text(message)

    getMessageText = variants(_text, _group_text)

    @staticmethod
    @signature('long', returns='long')
    def extractOwnerId(identifier):
        value = int(identifier) & 0xffffffffffffffff
        owner = value >> 32
        if owner & 0x80000000:
            owner -= 0x100000000
        if (value >> 16) & 255 == 63:
            owner |= 0x80000000
        return owner + 0x100000000 if (value >> 24) & 255 else owner

    @signature('java.lang.String', returns='org.telegram.tgnet.TLRPC$Chat')
    def _resolve_cached(self, username):
        if not username:
            return None
        from onegram import tl
        from onegram.emulation.telegram_messages import MessagesController
        controller = MessagesController.getInstance(self.currentAccount)
        value = controller.getUserOrChatByUsername(str(username).lstrip('@'))
        chat_class = tl.containers()['TLRPC']['Chat']
        return value if isinstance(value, chat_class) else None

    @signature('java.lang.String', 'org.telegram.messenger.Utilities$Callback', returns='void')
    def _resolve_callback(self, username, callback):
        from onegram.emulation.android_app import _call
        from onegram.emulation.telegram_messages import MessagesController
        controller = MessagesController.getInstance(self.currentAccount)

        def resolved(peer_id):
            if callback is not None:
                _call(callback, 'run', controller.getChat(-peer_id) if peer_id is not None and peer_id < 0 else None)
        controller.getUserNameResolver().resolve(username, resolved)

    resolveChannel = variants(_resolve_cached, _resolve_callback)
