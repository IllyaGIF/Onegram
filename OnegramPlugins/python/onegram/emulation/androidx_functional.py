from onegram.emulation.android_app import _call
from onegram.jvm import JavaObject, java_interface


@java_interface('com.google.android.exoplayer2.util.Consumer')
class ExoPlayerConsumer(JavaObject):
    def accept(self, value):
        raise NotImplementedError


@java_interface('androidx.core.util.Consumer')
class Consumer(JavaObject):
    def accept(self, value):
        raise NotImplementedError

    def andThen(self, after):
        if after is None:
            from onegram.emulation.java_lang import NullPointerException
            raise NullPointerException()
        first = self

        class ChainedConsumer(Consumer):
            def accept(self, value):
                _call(first, 'accept', value)
                _call(after, 'accept', value)

        return ChainedConsumer()
