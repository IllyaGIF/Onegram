from onegram.emulation.telegram_translation import translate_text
from onegram.jvm import JavaObject, java_class, java_interface


@java_interface('com.exteragram.messenger.utils.text.TranslatorUtils$TranslateCallback')
class TranslateCallback(JavaObject):
    def onSuccess(self, *arguments):
        raise NotImplementedError

    def onFailed(self):
        raise NotImplementedError

    def onReqId(self, identifier):
        return None


@java_class('com.exteragram.messenger.utils.text.TranslatorUtils')
class TranslatorUtils(JavaObject):
    TranslateCallback = TranslateCallback

    @staticmethod
    def translate(text, language, callback):
        def finished(result):
            if result is None:
                callback.onFailed()
            else:
                callback.onSuccess(str(result.text))
        translate_text(str(text), (), str(language), finished)
