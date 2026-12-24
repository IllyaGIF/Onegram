from onegram.emulation.android_view_input import abstract
from onegram.jvm import JavaObject, java_class


@java_class('android.view.ViewOutlineProvider')
class ViewOutlineProvider(JavaObject):
    BACKGROUND = None
    BOUNDS = None
    PADDED_BOUNDS = None

    def getOutline(self, view, outline):
        raise abstract('void android.view.ViewOutlineProvider.getOutline(android.view.View, android.graphics.Outline)')


class _BackgroundOutlineProvider(ViewOutlineProvider):
    def getOutline(self, view, outline):
        background = view.getBackground()
        if background is not None:
            background.getOutline(outline)
        else:
            outline.setRect(0, 0, view.getWidth(), view.getHeight())
            outline.setAlpha(0.0)


class _BoundsOutlineProvider(ViewOutlineProvider):
    def getOutline(self, view, outline):
        outline.setRect(0, 0, view.getWidth(), view.getHeight())


class _PaddedBoundsOutlineProvider(ViewOutlineProvider):
    def getOutline(self, view, outline):
        outline.setRect(view.getPaddingLeft(), view.getPaddingTop(), view.getWidth() - view.getPaddingRight(),
                        view.getHeight() - view.getPaddingBottom())


ViewOutlineProvider.BACKGROUND = _BackgroundOutlineProvider()
ViewOutlineProvider.BOUNDS = _BoundsOutlineProvider()
ViewOutlineProvider.PADDED_BOUNDS = _PaddedBoundsOutlineProvider()


@java_class('org.telegram.messenger.utils.ViewOutlineProviderImpl')
class ViewOutlineProviderImpl(ViewOutlineProvider):
    def __init__(self, radius=0.0):
        self.radius = float(radius)

    @staticmethod
    def boundsWithRoundRect(radius):
        return ViewOutlineProviderImpl(radius)

    def getOutline(self, view, outline):
        outline.setRoundRect(0, 0, view.getWidth(), view.getHeight(), self.radius)
