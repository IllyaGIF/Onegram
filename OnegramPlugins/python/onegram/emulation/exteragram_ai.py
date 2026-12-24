from onegram.jvm import JavaObject, java_interface


@java_interface('com.exteragram.messenger.ai.network.GenerationCallback')
class GenerationCallback(JavaObject):
    def onChunk(self, chunk):
        raise NotImplementedError

    def onResponse(self, response):
        raise NotImplementedError

    def onError(self, code, message):
        raise NotImplementedError
