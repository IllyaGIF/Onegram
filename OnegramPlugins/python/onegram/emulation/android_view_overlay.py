import weakref

from onegram import jcollections, jvm
from onegram.emulation.android_view_group import ViewGroup
from onegram.emulation.android_view_view import View
from onegram.jvm import JavaObject, java_class, java_interface


def _exc(name, message=None):
    return jcollections._exc(name, message)


class _OverlayViewGroup(ViewGroup):
    def __init__(self, context, host_view):
        ViewGroup.__init__(self, context)
        self.mHostView = host_view
        self.mAttachInfo = host_view.mAttachInfo
        self.mDrawables = None
        self.mRight = host_view.getWidth()
        self.mBottom = host_view.getHeight()
        self.mRenderNode.setPosition(0, 0, self.mRight, self.mBottom)

    def add(self, item):
        if item is None:
            raise _exc('java.lang.IllegalArgumentException', 'drawable must be non-null' if not isinstance(item, View) else 'view must be non-null')
        if isinstance(item, View):
            self._add_view(item)
            return
        if self.mDrawables is None:
            self.mDrawables = []
        if not any(existing is item for existing in self.mDrawables):
            self.mDrawables.append(item)
            self.invalidate(item.getBounds())
            item.setCallback(self)

    def remove(self, item):
        if item is None:
            raise _exc('java.lang.IllegalArgumentException', 'drawable must be non-null')
        if isinstance(item, View):
            ViewGroup.removeView(self, item)
            return
        if self.mDrawables is not None:
            self.mDrawables = [existing for existing in self.mDrawables if existing is not item]
            self.invalidate(item.getBounds())
            item.setCallback(None)

    def verifyDrawable(self, who):
        return ViewGroup.verifyDrawable(self, who) or (self.mDrawables is not None and any(existing is who for existing in self.mDrawables))

    def _add_view(self, child):
        parent = child.getParent()
        if isinstance(parent, ViewGroup):
            if parent is not self.mHostView and parent.getParent() is not None and parent.mAttachInfo is not None:
                parent_location = [0, 0]
                host_location = [0, 0]
                parent.getLocationOnScreen(parent_location)
                self.mHostView.getLocationOnScreen(host_location)
                child.offsetLeftAndRight(parent_location[0] - host_location[0])
                child.offsetTopAndBottom(parent_location[1] - host_location[1])
            parent.removeView(child)
            if parent.getLayoutTransition() is not None:
                from onegram.emulation.android_animation_transition import LayoutTransition
                parent.getLayoutTransition().cancel(LayoutTransition.DISAPPEARING)
            if child.getParent() is not None:
                child.mParent = None
        ViewGroup.addView(self, child)

    def clear(self):
        self.removeAllViews()
        if self.mDrawables is not None:
            for drawable in self.mDrawables:
                drawable.setCallback(None)
            self.mDrawables = []

    def isEmpty(self):
        return self.getChildCount() == 0 and not self.mDrawables

    def invalidateDrawable(self, drawable):
        self.invalidate(drawable.getBounds())

    def dispatchDraw(self, canvas):
        canvas.enableZ()
        ViewGroup.dispatchDraw(self, canvas)
        canvas.disableZ()
        for drawable in list(self.mDrawables or ()):
            drawable.draw(canvas)

    def onLayout(self, changed, left, top, right, bottom):
        return None

    def invalidate(self, *arguments):
        ViewGroup.invalidate(self, *arguments)
        if self.mHostView is not None:
            self.mHostView.invalidate(*arguments)

    def invalidateViewProperty(self, invalidate_parent, force_redraw):
        ViewGroup.invalidateViewProperty(self, invalidate_parent, force_redraw)
        if self.mHostView is not None:
            self.mHostView.invalidateViewProperty(invalidate_parent, force_redraw)

    def invalidateParentCaches(self):
        ViewGroup.invalidateParentCaches(self)
        if self.mHostView is not None:
            self.mHostView.invalidateParentCaches()

    def invalidateParentIfNeeded(self):
        ViewGroup.invalidateParentIfNeeded(self)
        if self.mHostView is not None:
            self.mHostView.invalidateParentIfNeeded()

    def onDescendantInvalidated(self, child, target):
        if self.mHostView is not None:
            if isinstance(self.mHostView, ViewGroup):
                self.mHostView.onDescendantInvalidated(self.mHostView, target)
                ViewGroup.onDescendantInvalidated(self, child, target)
            else:
                self.invalidate()

    def invalidateChildInParent(self, location, dirty):
        if self.mHostView is not None:
            dirty.offset(location[0], location[1])
            if isinstance(self.mHostView, ViewGroup):
                location[0] = 0
                location[1] = 0
                ViewGroup.invalidateChildInParent(self, location, dirty)
                return self.mHostView.invalidateChildInParent(location, dirty)
            self.invalidate(dirty)
        return None


@java_class('android.view.ViewOverlay')
class ViewOverlay(JavaObject):
    def __init__(self, context, host_view):
        self.mOverlayViewGroup = _OverlayViewGroup(context, host_view)

    def getOverlayView(self):
        return self.mOverlayViewGroup

    def add(self, drawable):
        if isinstance(drawable, View):
            raise _exc('java.lang.ClassCastException', 'android.view.View cannot be cast to android.graphics.drawable.Drawable')
        self.mOverlayViewGroup.add(drawable)

    def remove(self, drawable):
        if isinstance(drawable, View):
            raise _exc('java.lang.ClassCastException', 'android.view.View cannot be cast to android.graphics.drawable.Drawable')
        self.mOverlayViewGroup.remove(drawable)

    def clear(self):
        self.mOverlayViewGroup.clear()

    def isEmpty(self):
        return self.mOverlayViewGroup.isEmpty()


@java_class('android.view.ViewGroupOverlay')
class ViewGroupOverlay(ViewOverlay):
    def add(self, item):
        self.mOverlayViewGroup.add(item)

    def remove(self, item):
        self.mOverlayViewGroup.remove(item)


@java_interface('android.view.ViewStub$OnInflateListener')
class OnInflateListener(JavaObject):
    def onInflate(self, stub, inflated):
        from onegram.emulation.android_view_input import abstract
        raise abstract('void android.view.ViewStub$OnInflateListener.onInflate(android.view.ViewStub, android.view.View)')


@java_class('android.view.ViewStub')
class ViewStub(View):
    OnInflateListener = OnInflateListener

    def __init__(self, context, *arguments):
        layout = 0
        if arguments and isinstance(arguments[0], int) and not isinstance(arguments[0], bool):
            layout = int(arguments[0])
            arguments = ()
        View.__init__(self, context, *arguments)
        self.mInflatedId = View.NO_ID
        self.mLayoutResource = layout
        self.mInflatedViewRef = None
        self.mInflater = None
        self.mInflateListener = None
        self.setVisibility(View.GONE)
        self.setWillNotDraw(True)

    def getInflatedId(self):
        return self.mInflatedId

    def setInflatedId(self, identifier):
        self.mInflatedId = int(identifier)

    def getLayoutResource(self):
        return self.mLayoutResource

    def setLayoutResource(self, resource):
        self.mLayoutResource = int(resource)

    def setLayoutInflater(self, inflater):
        self.mInflater = inflater

    def getLayoutInflater(self):
        return self.mInflater

    def onMeasure(self, width_measure_spec, height_measure_spec):
        self.setMeasuredDimension(0, 0)

    def draw(self, canvas):
        return None

    def dispatchDraw(self, canvas):
        return None

    def setVisibility(self, visibility):
        if self.mInflatedViewRef is not None:
            view = self.mInflatedViewRef()
            if view is None:
                raise _exc('java.lang.IllegalStateException', 'setVisibility called on un-referenced view')
            view.setVisibility(visibility)
        else:
            View.setVisibility(self, visibility)
            if visibility == View.VISIBLE or visibility == View.INVISIBLE:
                self.inflate()

    def _inflate_view_no_add(self, parent):
        if self.mInflater is not None:
            factory = self.mInflater
        else:
            factory = getattr(jvm.find_class('android.view.LayoutInflater')._python_class, 'from')(self.mContext)
        view = factory.inflate(self.mLayoutResource, parent, False)
        if self.mInflatedId != View.NO_ID:
            view.setId(self.mInflatedId)
        return view

    def _replace_self_with_view(self, view, parent):
        index = parent.indexOfChild(self)
        parent.removeViewInLayout(self)
        params = self.getLayoutParams()
        if params is not None:
            parent.addView(view, index, params)
        else:
            parent.addView(view, index)

    def inflate(self):
        parent = self.getParent()
        if isinstance(parent, ViewGroup):
            if self.mLayoutResource != 0:
                view = self._inflate_view_no_add(parent)
                self._replace_self_with_view(view, parent)
                self.mInflatedViewRef = weakref.ref(view)
                if self.mInflateListener is not None:
                    from onegram.emulation.android_view_input import call
                    call(self.mInflateListener, 'onInflate', self, view)
                return view
            raise _exc('java.lang.IllegalArgumentException', 'ViewStub must have a valid layoutResource')
        raise _exc('java.lang.IllegalStateException', 'ViewStub must have a non-null ViewGroup viewParent')

    def setOnInflateListener(self, listener):
        self.mInflateListener = listener

