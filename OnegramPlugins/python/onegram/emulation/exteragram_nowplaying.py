from onegram.jvm import JavaObject, java_class


@java_class('com.exteragram.messenger.nowplaying.NowPlayingController')
class NowPlayingController(JavaObject):
    @staticmethod
    def shouldShowCard(*arguments):
        from onegram.emulation.telegram_media import MediaController
        return MediaController.getInstance().getPlayingMessageObject() is not None

    @staticmethod
    def getNowPlayingInfo(consumer):
        handler = getattr(consumer, 'accept', None)
        if handler is not None:
            handler(None)
        elif callable(consumer):
            consumer(None)
        else:
            raise TypeError('NowPlayingInfo consumer must implement accept')
