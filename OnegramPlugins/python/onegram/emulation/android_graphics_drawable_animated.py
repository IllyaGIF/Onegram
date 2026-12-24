from onegram import jcollections
from onegram.emulation.android_animation import Animator, AnimatorListenerAdapter, AnimatorSet
from onegram.emulation.android_graphics_drawable import Animatable2, Callback, ConstantState, Drawable, filter_arguments
from onegram.emulation.android_graphics_drawable_vector import ANDROID_NAMESPACE, VectorDrawable, VectorDrawableState, VObject
from onegram.emulation.android_graphics_rect import PixelFormat
from onegram.jvm import java_class

ANIMATED_VECTOR = 'animated-vector'
TARGET = 'target'
_END_DOCUMENT = 1
_START_TAG = 2
_END_TAG = 3


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _load_animator(resources, theme, resource_id, path_error_scale):
    from onegram.emulation.android_animation_xml import AnimatorInflater
    return AnimatorInflater.loadAnimator(resources, theme, resource_id, path_error_scale)


class _PendingAnimator(object):
    def __init__(self, resource_id, path_error_scale, target):
        self.animResId = resource_id
        self.pathErrorScale = path_error_scale
        self.target = target

    def newInstance(self, resources, theme):
        return _load_animator(resources, theme, self.animResId, self.pathErrorScale)


@java_class('android.graphics.drawable.AnimatedVectorDrawable$AnimatedVectorDrawableState')
class AnimatedVectorDrawableState(ConstantState):
    def __init__(self, copy_source, owner, resources):
        self.mChangingConfigurations = 0
        self.mVectorDrawable = None
        self.mShouldIgnoreInvalidAnim = False
        self.mPendingAnims = None
        self.mAnimators = None
        self.mTargetNameMap = None
        if copy_source is None:
            self.mVectorDrawable = VectorDrawable()
            return
        self.mChangingConfigurations = copy_source.mChangingConfigurations
        if copy_source.mVectorDrawable is not None:
            state = copy_source.mVectorDrawable.getConstantState()
            drawable = state.newDrawable(resources) if resources is not None else state.newDrawable()
            drawable = drawable.mutate()
            drawable.setCallback(owner)
            drawable.setLayoutDirection(copy_source.mVectorDrawable.getLayoutDirection())
            drawable.setBounds(copy_source.mVectorDrawable.getBounds())
            drawable.setAllowCaching(False)
            self.mVectorDrawable = drawable
        if copy_source.mAnimators is not None:
            self.mAnimators = list(copy_source.mAnimators)
        if copy_source.mTargetNameMap is not None:
            self.mTargetNameMap = dict(copy_source.mTargetNameMap)
        if copy_source.mPendingAnims is not None:
            self.mPendingAnims = list(copy_source.mPendingAnims)

    def canApplyTheme(self):
        return ((self.mVectorDrawable is not None and self.mVectorDrawable.canApplyTheme()) or self.mPendingAnims is not None
                or ConstantState.canApplyTheme(self))

    def newDrawable(self, *arguments):
        return AnimatedVectorDrawable.from_state(self, arguments[0] if arguments else None)

    def getChangingConfigurations(self):
        return self.mChangingConfigurations

    def addPendingAnimator(self, resource_id, path_error_scale, target):
        if self.mPendingAnims is None:
            self.mPendingAnims = []
        self.mPendingAnims.append(_PendingAnimator(resource_id, path_error_scale, target))

    def addTargetAnimator(self, target_name, animator):
        if self.mAnimators is None:
            self.mAnimators = []
            self.mTargetNameMap = {}
        self.mAnimators.append(animator)
        self.mTargetNameMap[id(animator)] = target_name

    def prepareLocalAnimators(self, animator_set, resources):
        if self.mPendingAnims is not None:
            if resources is not None:
                self.inflatePendingAnimators(resources, None)
            self.mPendingAnims = None
        if self.mAnimators:
            animator_set.playTogether(*[self._prepare_local_animator(index) for index in range(len(self.mAnimators))])

    def _prepare_local_animator(self, index):
        animator = self.mAnimators[index]
        local = animator.clone()
        target_name = self.mTargetNameMap[id(animator)]
        target = self.mVectorDrawable.getTargetByName(target_name)
        if not self.mShouldIgnoreInvalidAnim:
            if target is None:
                raise _exc('java.lang.IllegalStateException',
                           'Target with the name "%s" cannot be found in the VectorDrawable to be animated.' % target_name)
            if not isinstance(target, (VectorDrawableState, VObject)):
                raise _exc('java.lang.UnsupportedOperationException', 'Target should be either VGroup, VPath, or ConstantState, %s is not supported'
                           % type(target).__javaclass__.toString())
        local.setTarget(target)
        return local

    def inflatePendingAnimators(self, resources, theme):
        pending = self.mPendingAnims
        if pending is not None:
            self.mPendingAnims = None
            for entry in pending:
                self.addTargetAnimator(entry.target, entry.newInstance(resources, theme))


class _VectorDrawableAnimatorUI(object):
    def __init__(self, drawable):
        self._set = None
        self._drawable = drawable
        self._listeners = None
        self._infinite = False

    def init(self, animator_set):
        if self._set is not None:
            raise _exc('java.lang.UnsupportedOperationException', 'VectorDrawableAnimator cannot be re-initialized')
        self._set = animator_set.clone()
        self._infinite = self._set.getTotalDuration() == Animator.DURATION_INFINITE
        if self._listeners:
            for listener in self._listeners:
                self._set.addListener(listener)
        self._listeners = None

    def start(self):
        if self._set is None or self._set.isStarted():
            return
        self._set.start()
        self._drawable.invalidateSelf()

    def end(self):
        if self._set is not None:
            self._set.end()

    def reset(self):
        if self._set is None:
            return
        self.start()
        self._set.cancel()

    def reverse(self):
        if self._set is None:
            return
        self._set.reverse()
        self._drawable.invalidateSelf()

    def canReverse(self):
        return self._set is not None and self._set.canReverse()

    def setListener(self, listener):
        if self._set is None:
            if self._listeners is None:
                self._listeners = []
            self._listeners.append(listener)
        else:
            self._set.addListener(listener)

    def removeListener(self, listener):
        if self._set is None:
            if self._listeners is not None and listener in self._listeners:
                self._listeners.remove(listener)
        else:
            self._set.removeListener(listener)

    def onDraw(self, canvas):
        if self._set is not None and self._set.isStarted():
            self._drawable.invalidateSelf()

    def isStarted(self):
        return self._set is not None and self._set.isStarted()

    def isRunning(self):
        return self._set is not None and self._set.isRunning()

    def isInfinite(self):
        return self._infinite

    def pause(self):
        if self._set is not None:
            self._set.pause()

    def resume(self):
        if self._set is not None:
            self._set.resume()

    def getTotalDuration(self):
        return self._set.getTotalDuration() if self._set is not None else 0


class _OwnerCallback(Callback):
    def __init__(self, owner):
        self._owner = owner

    def invalidateDrawable(self, who):
        self._owner.invalidateSelf()

    def scheduleDrawable(self, who, what, when):
        self._owner.scheduleSelf(what, when)

    def unscheduleDrawable(self, who, what):
        self._owner.unscheduleSelf(what)


@java_class('android.graphics.drawable.AnimatedVectorDrawable')
class AnimatedVectorDrawable(Drawable, Animatable2):
    LOGTAG = 'AnimatedVectorDrawable'

    def __init__(self):
        self._init_animated(None, None)

    def _init_animated(self, state, resources):
        Drawable.__init__(self)
        self._callback_owner = _OwnerCallback(self)
        self._animated_state = AnimatedVectorDrawableState(state, self._callback_owner, resources)
        self._animator = _VectorDrawableAnimatorUI(self)
        self._resources = resources
        self._animator_set_from_xml = None
        self._mutated = False
        self._animation_callbacks = None
        self._animator_listener = None

    @staticmethod
    def from_state(state, resources):
        drawable = AnimatedVectorDrawable.__new__(AnimatedVectorDrawable)
        drawable._init_animated(state, resources)
        return drawable

    def mutate(self):
        if not self._mutated and Drawable.mutate(self) is self:
            self._animated_state = AnimatedVectorDrawableState(self._animated_state, self._callback_owner, self._resources)
            self._mutated = True
        return self

    def clearMutated(self):
        Drawable.clearMutated(self)
        if self._animated_state.mVectorDrawable is not None:
            self._animated_state.mVectorDrawable.clearMutated()
        self._mutated = False

    def getConstantState(self):
        self._animated_state.mChangingConfigurations = self.getChangingConfigurations()
        return self._animated_state

    def getChangingConfigurations(self):
        return Drawable.getChangingConfigurations(self) | self._animated_state.getChangingConfigurations()

    def draw(self, canvas):
        self._animator.onDraw(canvas)
        self._animated_state.mVectorDrawable.draw(canvas)

    def onBoundsChange(self, bounds):
        self._animated_state.mVectorDrawable.setBounds(bounds)

    def onStateChange(self, state):
        return self._animated_state.mVectorDrawable.setState(state)

    def onLevelChange(self, level):
        return self._animated_state.mVectorDrawable.setLevel(level)

    def onLayoutDirectionChanged(self, layout_direction):
        return self._animated_state.mVectorDrawable.setLayoutDirection(layout_direction)

    def getAlpha(self):
        return self._animated_state.mVectorDrawable.getAlpha()

    def setAlpha(self, alpha):
        self._animated_state.mVectorDrawable.setAlpha(alpha)

    def setColorFilter(self, *arguments):
        if filter_arguments(self, Drawable, arguments) is not None:
            self._animated_state.mVectorDrawable.setColorFilter(arguments[0])

    def getColorFilter(self):
        return self._animated_state.mVectorDrawable.getColorFilter()

    def setTintList(self, tint):
        self._animated_state.mVectorDrawable.setTintList(tint)

    def setHotspot(self, x, y):
        self._animated_state.mVectorDrawable.setHotspot(x, y)

    def setHotspotBounds(self, left, top, right, bottom):
        self._animated_state.mVectorDrawable.setHotspotBounds(left, top, right, bottom)

    def setTintBlendMode(self, blend_mode):
        self._animated_state.mVectorDrawable.setTintBlendMode(blend_mode)

    def setVisible(self, visible, restart):
        if self._animator.isInfinite() and self._animator.isStarted():
            if visible:
                self._animator.resume()
            else:
                self._animator.pause()
        self._animated_state.mVectorDrawable.setVisible(visible, restart)
        return Drawable.setVisible(self, visible, restart)

    def isStateful(self):
        return self._animated_state.mVectorDrawable.isStateful()

    def getOpacity(self):
        return PixelFormat.TRANSLUCENT

    def getIntrinsicWidth(self):
        return self._animated_state.mVectorDrawable.getIntrinsicWidth()

    def getIntrinsicHeight(self):
        return self._animated_state.mVectorDrawable.getIntrinsicHeight()

    def getOutline(self, outline):
        self._animated_state.mVectorDrawable.getOutline(outline)

    def getOpticalInsets(self):
        return self._animated_state.mVectorDrawable.getOpticalInsets()

    def inflate(self, resources, parser, attrs, theme=None):
        state = self._animated_state
        event = parser.getEventType()
        path_error_scale = 1.0
        inner_depth = parser.getDepth() + 1
        while event != _END_DOCUMENT and (parser.getDepth() >= inner_depth or event != _END_TAG):
            if event == _START_TAG:
                tag = parser.getName()
                if tag == ANIMATED_VECTOR:
                    drawable_id = attrs.getAttributeResourceValue(ANDROID_NAMESPACE, 'drawable', 0)
                    if drawable_id != 0:
                        vector = resources.getDrawable(drawable_id, theme).mutate()
                        vector.setAllowCaching(False)
                        vector.setCallback(self._callback_owner)
                        path_error_scale = vector.getPixelSize()
                        if state.mVectorDrawable is not None:
                            state.mVectorDrawable.setCallback(None)
                        state.mVectorDrawable = vector
                elif tag == TARGET:
                    target = attrs.getAttributeValue(ANDROID_NAMESPACE, 'name')
                    animation_id = attrs.getAttributeResourceValue(ANDROID_NAMESPACE, 'animation', 0)
                    if animation_id != 0:
                        if theme is not None:
                            state.addTargetAnimator(target, _load_animator(resources, theme, animation_id, path_error_scale))
                        else:
                            state.addPendingAnimator(animation_id, path_error_scale, target)
            event = parser.next()
        self._resources = None if state.mPendingAnims is None else resources

    def forceAnimationOnUI(self):
        pass

    def canApplyTheme(self):
        return (self._animated_state is not None and self._animated_state.canApplyTheme()) or Drawable.canApplyTheme(self)

    def applyTheme(self, theme):
        Drawable.applyTheme(self, theme)
        vector = self._animated_state.mVectorDrawable
        if vector is not None and vector.canApplyTheme():
            vector.applyTheme(theme)
        if theme is not None:
            self._animated_state.inflatePendingAnimators(theme.getResources(), theme)
        if self._animated_state.mPendingAnims is None:
            self._resources = None

    def getTotalDuration(self):
        return self._animator.getTotalDuration()

    def isRunning(self):
        return self._animator.isRunning()

    def reset(self):
        self._ensure_animator_set()
        self._animator.reset()

    def start(self):
        self._ensure_animator_set()
        self._animator.start()

    def _ensure_animator_set(self):
        if self._animator_set_from_xml is None:
            self._animator_set_from_xml = AnimatorSet()
            self._animated_state.prepareLocalAnimators(self._animator_set_from_xml, self._resources)
            self._animator.init(self._animator_set_from_xml)
            self._resources = None

    def stop(self):
        self._animator.end()

    def reverse(self):
        self._ensure_animator_set()
        if not self.canReverse():
            return
        self._animator.reverse()

    def canReverse(self):
        return self._animator.canReverse()

    def registerAnimationCallback(self, callback):
        if callback is None:
            return
        if self._animation_callbacks is None:
            self._animation_callbacks = []
        self._animation_callbacks.append(callback)
        if self._animator_listener is None:
            self._animator_listener = _CallbackListener(self)
        self._animator.setListener(self._animator_listener)

    def _remove_animator_set_listener(self):
        if self._animator_listener is not None:
            self._animator.removeListener(self._animator_listener)
            self._animator_listener = None

    def unregisterAnimationCallback(self, callback):
        if self._animation_callbacks is None or callback is None:
            return False
        removed = callback in self._animation_callbacks
        if removed:
            self._animation_callbacks.remove(callback)
        if not self._animation_callbacks:
            self._remove_animator_set_listener()
        return removed

    def clearAnimationCallbacks(self):
        self._remove_animator_set_listener()
        if self._animation_callbacks is None:
            return
        self._animation_callbacks.clear()


class _CallbackListener(AnimatorListenerAdapter):
    def __init__(self, owner):
        AnimatorListenerAdapter.__init__(self)
        self._owner = owner

    def onAnimationStart(self, *arguments):
        for callback in list(self._owner._animation_callbacks or ()):
            callback.onAnimationStart(self._owner)

    def onAnimationEnd(self, *arguments):
        for callback in list(self._owner._animation_callbacks or ()):
            callback.onAnimationEnd(self._owner)
