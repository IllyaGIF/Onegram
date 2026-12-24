from onegram import jcollections
from onegram.emulation.android_animation import AnimatorListener, AnimatorUpdateListener, ValueAnimator
from onegram.emulation.android_view_input import call
from onegram.emulation.java_lang_core import Runnable, float32
from onegram.jvm import JavaObject, java_class

NONE = 0x0000
TRANSLATION_X = 0x0001
TRANSLATION_Y = 0x0002
TRANSLATION_Z = 0x0004
SCALE_X = 0x0008
SCALE_Y = 0x0010
ROTATION = 0x0020
ROTATION_X = 0x0040
ROTATION_Y = 0x0080
X = 0x0100
Y = 0x0200
Z = 0x0400
ALPHA = 0x0800
TRANSFORM_MASK = TRANSLATION_X | TRANSLATION_Y | TRANSLATION_Z | SCALE_X | SCALE_Y | ROTATION | ROTATION_X | ROTATION_Y | X | Y | Z


def _exc(name, message=None):
    return jcollections._exc(name, message)


class _NameValuesHolder(object):
    __slots__ = ('mNameConstant', 'mFromValue', 'mDeltaValue')

    def __init__(self, name, from_value, delta_value):
        self.mNameConstant = name
        self.mFromValue = float32(from_value)
        self.mDeltaValue = float32(delta_value)


class _PropertyBundle(object):
    def __init__(self, mask, holders):
        self.mPropertyMask = mask
        self.mNameValuesHolder = holders

    def cancel(self, constant):
        if (self.mPropertyMask & constant) != 0 and self.mNameValuesHolder is not None:
            for index, holder in enumerate(self.mNameValuesHolder):
                if holder.mNameConstant == constant:
                    del self.mNameValuesHolder[index]
                    self.mPropertyMask &= ~constant
                    return True
        return False


class _AnimationStarter(Runnable):
    def __init__(self, owner):
        self._owner = owner

    def run(self):
        self._owner._start_animation()


class _LayerSetup(Runnable):
    def __init__(self, view):
        self._view = view

    def run(self):
        from onegram.emulation.android_view_view import View
        self._view.setLayerType(View.LAYER_TYPE_HARDWARE, None)
        if self._view.isAttachedToWindow():
            self._view.buildLayer()


class _LayerCleanup(Runnable):
    def __init__(self, view, layer_type):
        self._view = view
        self._layer_type = layer_type

    def run(self):
        self._view.setLayerType(self._layer_type, None)


class _AnimatorEventListener(AnimatorListener, AnimatorUpdateListener):
    def __init__(self, owner):
        self._owner = owner

    def onAnimationStart(self, animation, *is_reverse):
        owner = self._owner
        if owner.mAnimatorSetupMap is not None:
            action = owner.mAnimatorSetupMap.pop(animation, None)
            if action is not None:
                call(action, 'run')
        if owner.mAnimatorOnStartMap is not None:
            action = owner.mAnimatorOnStartMap.pop(animation, None)
            if action is not None:
                call(action, 'run')
        if owner.mListener is not None:
            call(owner.mListener, 'onAnimationStart', animation)

    def onAnimationCancel(self, animation):
        owner = self._owner
        if owner.mListener is not None:
            call(owner.mListener, 'onAnimationCancel', animation)
        if owner.mAnimatorOnEndMap is not None:
            owner.mAnimatorOnEndMap.pop(animation, None)

    def onAnimationRepeat(self, animation):
        owner = self._owner
        if owner.mListener is not None:
            call(owner.mListener, 'onAnimationRepeat', animation)

    def onAnimationEnd(self, animation, *is_reverse):
        owner = self._owner
        owner.mView.setHasTransientState(False)
        if owner.mAnimatorCleanupMap is not None:
            action = owner.mAnimatorCleanupMap.pop(animation, None)
            if action is not None:
                call(action, 'run')
        if owner.mListener is not None:
            call(owner.mListener, 'onAnimationEnd', animation)
        if owner.mAnimatorOnEndMap is not None:
            action = owner.mAnimatorOnEndMap.pop(animation, None)
            if action is not None:
                call(action, 'run')
        owner.mAnimatorMap.pop(animation, None)

    def onAnimationUpdate(self, animation):
        owner = self._owner
        bundle = owner.mAnimatorMap.get(animation)
        if bundle is None:
            return
        view = owner.mView
        hardware = view.isHardwareAccelerated()
        alpha_handled = False
        if not hardware:
            view.invalidateParentCaches()
        fraction = animation.getAnimatedFraction()
        mask = bundle.mPropertyMask
        if (mask & TRANSFORM_MASK) != 0:
            view.invalidateViewProperty(hardware, False)
        if bundle.mNameValuesHolder is not None:
            for holder in list(bundle.mNameValuesHolder):
                value = float32(holder.mFromValue + fraction * holder.mDeltaValue)
                if holder.mNameConstant == ALPHA:
                    alpha_handled = view._set_alpha_no_invalidation(value)
                else:
                    owner._set_value(holder.mNameConstant, value)
        if (mask & TRANSFORM_MASK) != 0 and not hardware:
            from onegram.emulation.android_view_view import View
            view.mPrivateFlags |= View.PFLAG_DRAWN
        if alpha_handled:
            view.invalidate(True)
        else:
            view.invalidateViewProperty(False, False)
        if owner.mUpdateListener is not None:
            call(owner.mUpdateListener, 'onAnimationUpdate', animation)


@java_class('android.view.ViewPropertyAnimator')
class ViewPropertyAnimator(JavaObject):
    def __init__(self, view):
        self.mView = view
        self.mDuration = 0
        self.mDurationSet = False
        self.mStartDelay = 0
        self.mStartDelaySet = False
        self.mInterpolator = None
        self.mInterpolatorSet = False
        self.mListener = None
        self.mUpdateListener = None
        self.mTempValueAnimator = None
        self.mAnimatorEventListener = _AnimatorEventListener(self)
        self.mPendingAnimations = []
        self.mPendingSetupAction = None
        self.mPendingCleanupAction = None
        self.mPendingOnStartAction = None
        self.mPendingOnEndAction = None
        self.mAnimationStarter = _AnimationStarter(self)
        self.mAnimatorMap = {}
        self.mAnimatorSetupMap = None
        self.mAnimatorCleanupMap = None
        self.mAnimatorOnStartMap = None
        self.mAnimatorOnEndMap = None
        view._ensure_transformation_info()

    def setDuration(self, duration):
        if duration < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Animators cannot have negative duration: %d' % duration)
        self.mDurationSet = True
        self.mDuration = int(duration)
        return self

    def getDuration(self):
        if self.mDurationSet:
            return self.mDuration
        if self.mTempValueAnimator is None:
            self.mTempValueAnimator = ValueAnimator()
        return self.mTempValueAnimator.getDuration()

    def getStartDelay(self):
        return self.mStartDelay if self.mStartDelaySet else 0

    def setStartDelay(self, start_delay):
        if start_delay < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Animators cannot have negative start delay: %d' % start_delay)
        self.mStartDelaySet = True
        self.mStartDelay = int(start_delay)
        return self

    def setInterpolator(self, interpolator):
        self.mInterpolatorSet = True
        self.mInterpolator = interpolator
        return self

    def getInterpolator(self):
        if self.mInterpolatorSet:
            return self.mInterpolator
        if self.mTempValueAnimator is None:
            self.mTempValueAnimator = ValueAnimator()
        return self.mTempValueAnimator.getInterpolator()

    def setListener(self, listener):
        self.mListener = listener
        return self

    def getListener(self):
        return self.mListener

    def setUpdateListener(self, listener):
        self.mUpdateListener = listener
        return self

    def getUpdateListener(self):
        return self.mUpdateListener

    def start(self):
        self.mView.removeCallbacks(self.mAnimationStarter)
        self._start_animation()

    def cancel(self):
        if self.mAnimatorMap:
            for animator in list(self.mAnimatorMap.keys()):
                animator.cancel()
        self.mPendingAnimations = []
        self.mPendingSetupAction = None
        self.mPendingCleanupAction = None
        self.mPendingOnStartAction = None
        self.mPendingOnEndAction = None
        self.mView.removeCallbacks(self.mAnimationStarter)

    def x(self, value):
        self._animate_property(X, value)
        return self

    def xBy(self, value):
        self._animate_property_by(X, value)
        return self

    def y(self, value):
        self._animate_property(Y, value)
        return self

    def yBy(self, value):
        self._animate_property_by(Y, value)
        return self

    def z(self, value):
        self._animate_property(Z, value)
        return self

    def zBy(self, value):
        self._animate_property_by(Z, value)
        return self

    def rotation(self, value):
        self._animate_property(ROTATION, value)
        return self

    def rotationBy(self, value):
        self._animate_property_by(ROTATION, value)
        return self

    def rotationX(self, value):
        self._animate_property(ROTATION_X, value)
        return self

    def rotationXBy(self, value):
        self._animate_property_by(ROTATION_X, value)
        return self

    def rotationY(self, value):
        self._animate_property(ROTATION_Y, value)
        return self

    def rotationYBy(self, value):
        self._animate_property_by(ROTATION_Y, value)
        return self

    def translationX(self, value):
        self._animate_property(TRANSLATION_X, value)
        return self

    def translationXBy(self, value):
        self._animate_property_by(TRANSLATION_X, value)
        return self

    def translationY(self, value):
        self._animate_property(TRANSLATION_Y, value)
        return self

    def translationYBy(self, value):
        self._animate_property_by(TRANSLATION_Y, value)
        return self

    def translationZ(self, value):
        self._animate_property(TRANSLATION_Z, value)
        return self

    def translationZBy(self, value):
        self._animate_property_by(TRANSLATION_Z, value)
        return self

    def scaleX(self, value):
        self._animate_property(SCALE_X, value)
        return self

    def scaleXBy(self, value):
        self._animate_property_by(SCALE_X, value)
        return self

    def scaleY(self, value):
        self._animate_property(SCALE_Y, value)
        return self

    def scaleYBy(self, value):
        self._animate_property_by(SCALE_Y, value)
        return self

    def alpha(self, value):
        self._animate_property(ALPHA, value)
        return self

    def alphaBy(self, value):
        self._animate_property_by(ALPHA, value)
        return self

    def withLayer(self):
        self.mPendingSetupAction = _LayerSetup(self.mView)
        self.mPendingCleanupAction = _LayerCleanup(self.mView, self.mView.getLayerType())
        if self.mAnimatorSetupMap is None:
            self.mAnimatorSetupMap = {}
        if self.mAnimatorCleanupMap is None:
            self.mAnimatorCleanupMap = {}
        return self

    def withStartAction(self, runnable):
        self.mPendingOnStartAction = runnable
        if runnable is not None and self.mAnimatorOnStartMap is None:
            self.mAnimatorOnStartMap = {}
        return self

    def withEndAction(self, runnable):
        self.mPendingOnEndAction = runnable
        if runnable is not None and self.mAnimatorOnEndMap is None:
            self.mAnimatorOnEndMap = {}
        return self

    def hasActions(self):
        return any(action is not None for action in (self.mPendingSetupAction, self.mPendingCleanupAction, self.mPendingOnStartAction,
                                                     self.mPendingOnEndAction))

    def _start_animation(self):
        self.mView.setHasTransientState(True)
        animator = ValueAnimator.ofFloat(1.0)
        holders = list(self.mPendingAnimations)
        self.mPendingAnimations = []
        mask = 0
        for holder in holders:
            mask |= holder.mNameConstant
        self.mAnimatorMap[animator] = _PropertyBundle(mask, holders)
        if self.mPendingSetupAction is not None:
            self.mAnimatorSetupMap[animator] = self.mPendingSetupAction
            self.mPendingSetupAction = None
        if self.mPendingCleanupAction is not None:
            self.mAnimatorCleanupMap[animator] = self.mPendingCleanupAction
            self.mPendingCleanupAction = None
        if self.mPendingOnStartAction is not None:
            self.mAnimatorOnStartMap[animator] = self.mPendingOnStartAction
            self.mPendingOnStartAction = None
        if self.mPendingOnEndAction is not None:
            self.mAnimatorOnEndMap[animator] = self.mPendingOnEndAction
            self.mPendingOnEndAction = None
        animator.addUpdateListener(self.mAnimatorEventListener)
        animator.addListener(self.mAnimatorEventListener)
        if self.mStartDelaySet:
            animator.setStartDelay(self.mStartDelay)
        if self.mDurationSet:
            animator.setDuration(self.mDuration)
        if self.mInterpolatorSet:
            animator.setInterpolator(self.mInterpolator)
        animator.start()

    def _animate_property(self, constant, to_value):
        from_value = self._get_value(constant)
        self._animate_property_from(constant, from_value, float32(to_value) - from_value)

    def _animate_property_by(self, constant, by_value):
        self._animate_property_from(constant, self._get_value(constant), by_value)

    def _animate_property_from(self, constant, start_value, by_value):
        if self.mAnimatorMap:
            to_cancel = None
            for animator, bundle in list(self.mAnimatorMap.items()):
                if bundle.cancel(constant) and bundle.mPropertyMask == NONE:
                    to_cancel = animator
                    break
            if to_cancel is not None:
                to_cancel.cancel()
        self.mPendingAnimations.append(_NameValuesHolder(constant, start_value, by_value))
        self.mView.removeCallbacks(self.mAnimationStarter)
        self.mView.postOnAnimation(self.mAnimationStarter)

    def _set_value(self, constant, value):
        node = self.mView.mRenderNode
        if constant == TRANSLATION_X:
            node.setTranslationX(value)
        elif constant == TRANSLATION_Y:
            node.setTranslationY(value)
        elif constant == TRANSLATION_Z:
            node.setTranslationZ(value)
        elif constant == ROTATION:
            node.setRotationZ(value)
        elif constant == ROTATION_X:
            node.setRotationX(value)
        elif constant == ROTATION_Y:
            node.setRotationY(value)
        elif constant == SCALE_X:
            node.setScaleX(value)
        elif constant == SCALE_Y:
            node.setScaleY(value)
        elif constant == X:
            node.setTranslationX(value - self.mView.mLeft)
        elif constant == Y:
            node.setTranslationY(value - self.mView.mTop)
        elif constant == Z:
            node.setTranslationZ(value - node.getElevation())
        elif constant == ALPHA:
            self.mView._set_alpha_internal(value)
            node.setAlpha(value)

    def _get_value(self, constant):
        node = self.mView.mRenderNode
        if constant == TRANSLATION_X:
            return node.getTranslationX()
        if constant == TRANSLATION_Y:
            return node.getTranslationY()
        if constant == TRANSLATION_Z:
            return node.getTranslationZ()
        if constant == ROTATION:
            return node.getRotationZ()
        if constant == ROTATION_X:
            return node.getRotationX()
        if constant == ROTATION_Y:
            return node.getRotationY()
        if constant == SCALE_X:
            return node.getScaleX()
        if constant == SCALE_Y:
            return node.getScaleY()
        if constant == X:
            return float32(self.mView.mLeft + node.getTranslationX())
        if constant == Y:
            return float32(self.mView.mTop + node.getTranslationY())
        if constant == Z:
            return float32(node.getElevation() + node.getTranslationZ())
        if constant == ALPHA:
            return self.mView.getAlpha()
        return float32(0.0)
