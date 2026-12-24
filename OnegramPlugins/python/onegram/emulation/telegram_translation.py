from onegram import objc, tl, ui_bridge
from onegram.emulation import telegram_core
from onegram.emulation.telegram_messenger import Utilities
from onegram.jvm import JavaObject, java_class, signature


def _unsupported(feature):
    from onegram.emulation.java_lang import UnsupportedOperationException
    raise UnsupportedOperationException(feature + ' is not exposed by the native TGPluginHost bridge')


def translate_text(text, entities, language, completion):
    from onegram import scope
    context = scope.capture()

    def translated(value, serialized):
        if value is None:
            context.run(completion, None)
            return
        result = tl.containers()['TLRPC']['TL_textWithEntities']()
        result.text = objc.to_python(value)
        result.entities = tl.Vector(entity for entity in (tl.deserialize(data, exception=False) for data in objc.to_python(serialized) or ()) if entity is not None)
        context.run(completion, result)

    if not telegram_core.available():
        completion(None)
        return
    block = objc.Block(translated, 'v@@')
    try:
        telegram_core.host().send('translateText:entities:targetLanguage:completion:', objc.ns_string(text), objc.to_foundation(list(entities)), objc.ns_string(language), block)
    finally:
        block.release()


class TranslationCallback(Utilities.Callback4):
    def __init__(self, completion):
        self._completion = completion

    def run(self, *arguments):
        translated_type = tl.containers()['TLRPC']['TL_textWithEntities']
        translated = next((value for value in arguments if isinstance(value, translated_type)), None)
        if translated is not None:
            self._completion(translated)


@java_class('org.telegram.messenger.TranslateController')
class TranslateController(JavaObject):
    def __init__(self, account=0):
        self.currentAccount = int(account)

    def isTranslatingDialog(self, dialog_id):
        return False

    def isTranslateDialogHidden(self, dialog_id):
        return False

    def setDialogTranslateTo(self, dialog_id, language):
        _unsupported('Telegram chat translation')

    def setChatTranslateEnabled(self, enabled):
        _unsupported('Telegram chat translation')

    def isChatTranslateEnabled(self):
        return False

    def translateMessage(self, *args):
        _unsupported('Telegram message translation')

    @signature('org.telegram.messenger.MessageObject', 'java.lang.String', 'org.telegram.messenger.Utilities$Callback4', returns='void')
    def pushToTranslate(self, message, language, callback):
        owner = getattr(message, 'messageOwner', None)
        text = str(getattr(owner, 'message', None) or '')
        if not text or callback is None or not telegram_core.available():
            return
        entities = [bytes(entity.toByteArray()) for entity in getattr(owner, 'entities', None) or ()]
        translate_text(text, entities, str(language), lambda result: callback.run(message.getId(), result, None, language))


ui_bridge.register_interest_members(TranslateController, ('pushToTranslate',), ui_bridge.INTEREST_TRANSLATION)
