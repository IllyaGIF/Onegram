from onegram.emulation.android_widget import FrameLayout, ImageView
from onegram.emulation.telegram_compat_animator import ScaleStateListAnimator
from onegram.jvm import java_class


@java_class('org.telegram.ui.Stories.recorder.CaptionContainerView$BounceableImageView')
class BounceableImageView(ImageView):
    def __init__(self, context, scale=0.2):
        ImageView.__init__(self, context)
        ScaleStateListAnimator.apply(self, 1.0 - float(scale))


@java_class('org.telegram.ui.Stories.recorder.CaptionContainerView')
class CaptionContainerView(FrameLayout):
    BounceableImageView = BounceableImageView
