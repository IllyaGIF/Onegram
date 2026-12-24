import threading

from onegram import jcollections, jvm
from onegram.emulation.android_animation import AnimatorListenerAdapter, ObjectAnimator, ValueAnimator, _Reference
from onegram.emulation.android_animation_values import KeyframeSet, PropertyValuesHolder, _abstract, _i, _l
from onegram.emulation.android_color_state import ConstantState
from onegram.emulation.android_view_animation import AccelerateDecelerateInterpolator, DecelerateInterpolator
from onegram.jvm import JavaObject, java_class, java_interface

_FLAG_APPEARING = 0x01
_FLAG_DISAPPEARING = 0x02
_FLAG_CHANGE_APPEARING = 0x04
_FLAG_CHANGE_DISAPPEARING = 0x08
_FLAG_CHANGING = 0x10
_VISIBLE = 0
_GONE = 8

_listener_classes = {}
_listener_lock = threading.Lock()


def _listener_class(python_name, java_suffix, interface_names, members):
    with _listener_lock:
        cls = _listener_classes.get(java_suffix)
        if cls is None:
            bases = tuple(jvm.python_class(name) for name in interface_names)
            cls = jvm.JavaType(python_name, bases, dict(members, __module__=__name__))
            jvm.register(cls, 'android.animation.LayoutTransition$' + java_suffix)
            _listener_classes[java_suffix] = cls
        return cls


def _view_group_class():
    return jvm.python_class('android.view.ViewGroup')


@java_interface('android.animation.LayoutTransition$TransitionListener')
class TransitionListener(JavaObject):
    def startTransition(self, transition, container, view, transitionType):
        raise _abstract('void android.animation.LayoutTransition$TransitionListener.startTransition(android.animation.LayoutTransition, android.view.ViewGroup, android.view.View, int)')

    def endTransition(self, transition, container, view, transitionType):
        raise _abstract('void android.animation.LayoutTransition$TransitionListener.endTransition(android.animation.LayoutTransition, android.view.ViewGroup, android.view.View, int)')


class _TransitionEndListener(AnimatorListenerAdapter):
    def __init__(self, on_end):
        self._on_end = on_end

    def onAnimationEnd(self, animation, *isReverse):
        self._on_end()


class _ChangeListener(AnimatorListenerAdapter):
    def __init__(self, transition, parent, child, change_reason, layout_listener):
        self._transition = transition
        self._parent = parent
        self._child = child
        self._change_reason = change_reason
        self._layout_listener = layout_listener

    def _transition_type(self):
        if self._change_reason == LayoutTransition.APPEARING:
            return LayoutTransition.CHANGE_APPEARING
        if self._change_reason == LayoutTransition.DISAPPEARING:
            return LayoutTransition.CHANGE_DISAPPEARING
        return LayoutTransition.CHANGING

    def onAnimationStart(self, animation, *isReverse):
        transition = self._transition
        if transition._has_listeners():
            for listener in list(transition._listeners):
                listener.startTransition(transition, self._parent, self._child, self._transition_type())

    def onAnimationCancel(self, animation):
        self._child.removeOnLayoutChangeListener(self._layout_listener)
        self._transition._layout_change_listener_map.pop(self._child, None)

    def onAnimationEnd(self, animation, *isReverse):
        transition = self._transition
        transition._current_changing_animations.pop(self._child, None)
        if transition._has_listeners():
            for listener in list(transition._listeners):
                listener.endTransition(transition, self._parent, self._child, self._transition_type())


jvm.register(_TransitionEndListener, 'android.animation.LayoutTransition$5')
jvm.register(_ChangeListener, 'android.animation.LayoutTransition$3')


def _layout_change(self, v, left, top, right, bottom, oldLeft, oldTop, oldRight, oldBottom):
    self._transition._on_layout_change(self)


def _cleanup(self):
    parent = self._parent
    parent.getViewTreeObserver().removeOnPreDrawListener(self)
    parent.removeOnAttachStateChangeListener(self)
    listeners = self._listener_map
    if len(listeners) > 0:
        for view, listener in list(listeners.items()):
            view.removeOnLayoutChangeListener(listener)
        listeners.clear()


def _cleanup_attached(self, v):
    pass


def _cleanup_detached(self, v):
    _cleanup(self)


def _cleanup_pre_draw(self):
    _cleanup(self)
    return True


def _cleanup_init(self, listener_map, parent):
    self._listener_map = listener_map
    self._parent = parent


def _layout_init(self, transition, parent, change_reason, animator, duration, child):
    self._transition = transition
    self._parent = parent
    self._change_reason = change_reason
    self._animator = animator
    self._duration = duration
    self._child = child


def _layout_listener_class():
    return _listener_class('_LayoutChangeListener', '2', ('android.view.View$OnLayoutChangeListener',), {'__init__': _layout_init, 'onLayoutChange': _layout_change})


def _cleanup_callback_class():
    return _listener_class('CleanupCallback', 'CleanupCallback', ('android.view.ViewTreeObserver$OnPreDrawListener', 'android.view.View$OnAttachStateChangeListener'), {
        '__init__': _cleanup_init, 'onViewAttachedToWindow': _cleanup_attached, 'onViewDetachedFromWindow': _cleanup_detached,
        'onPreDraw': _cleanup_pre_draw})


class _PendingRemover(AnimatorListenerAdapter):
    def __init__(self, transition, child):
        self._transition = transition
        self._child = child

    def onAnimationEnd(self, animation, *isReverse):
        self._transition._pending_animations.pop(self._child, None)


jvm.register(_PendingRemover, 'android.animation.LayoutTransition$1')


def _values_differ(animator):
    for holder in animator.getValues():
        keyframes = holder._keyframes
        if isinstance(keyframes, KeyframeSet):
            first = keyframes._first_keyframe
            last = keyframes._last_keyframe
            if first is None or last is None or not jcollections.jequals(first.getValue(), last.getValue()):
                return True
        elif not jcollections.jequals(keyframes.getValue(0.0), keyframes.getValue(1.0)):
            return True
    return False


@java_class('android.animation.LayoutTransition')
class LayoutTransition(JavaObject):
    CHANGE_APPEARING = 0
    CHANGE_DISAPPEARING = 1
    APPEARING = 2
    DISAPPEARING = 3
    CHANGING = 4
    TransitionListener = TransitionListener
    _DEFAULT_DURATION = 300
    _defaults = None
    _defaults_lock = threading.Lock()
    _accelerate_decelerate = AccelerateDecelerateInterpolator()
    _decelerate = DecelerateInterpolator()
    _appearing_interpolator = _accelerate_decelerate
    _disappearing_interpolator = _accelerate_decelerate
    _changing_appearing_interpolator = _decelerate
    _changing_disappearing_interpolator = _decelerate
    _changing_interpolator = _decelerate

    def __init__(self):
        duration = LayoutTransition._DEFAULT_DURATION
        self._changing_appearing_duration = duration
        self._changing_disappearing_duration = duration
        self._changing_duration = duration
        self._appearing_duration = duration
        self._disappearing_duration = duration
        self._appearing_delay = duration
        self._disappearing_delay = 0
        self._changing_appearing_delay = 0
        self._changing_disappearing_delay = duration
        self._changing_delay = 0
        self._changing_appearing_stagger = 0
        self._changing_disappearing_stagger = 0
        self._changing_stagger = 0
        self._appearing_interpolator_value = LayoutTransition._appearing_interpolator
        self._disappearing_interpolator_value = LayoutTransition._disappearing_interpolator
        self._changing_appearing_interpolator_value = LayoutTransition._changing_appearing_interpolator
        self._changing_disappearing_interpolator_value = LayoutTransition._changing_disappearing_interpolator
        self._changing_interpolator_value = LayoutTransition._changing_interpolator
        self._pending_animations = {}
        self._current_changing_animations = {}
        self._current_appearing_animations = {}
        self._current_disappearing_animations = {}
        self._layout_change_listener_map = {}
        self._stagger_delay = 0
        self._transition_types = _FLAG_CHANGE_APPEARING | _FLAG_CHANGE_DISAPPEARING | _FLAG_APPEARING | _FLAG_DISAPPEARING
        self._listeners = None
        self._animate_parent_hierarchy = True
        with LayoutTransition._defaults_lock:
            if LayoutTransition._defaults is None:
                LayoutTransition._defaults = self._create_defaults()
        defaults = LayoutTransition._defaults
        self._changing_appearing_anim = defaults['change_in']
        self._changing_disappearing_anim = defaults['change_out']
        self._changing_anim = defaults['change']
        self._appearing_anim = defaults['fade_in']
        self._disappearing_anim = defaults['fade_out']

    def _create_defaults(self):
        holders = [PropertyValuesHolder.ofInt(name, 0, 1) for name in ('left', 'top', 'right', 'bottom', 'scrollX', 'scrollY')]
        change_in = ObjectAnimator.ofPropertyValuesHolder(None, *holders)
        change_in.setDuration(LayoutTransition._DEFAULT_DURATION)
        change_in.setStartDelay(self._changing_appearing_delay)
        change_in.setInterpolator(self._changing_appearing_interpolator_value)
        change_out = change_in.clone()
        change_out.setStartDelay(self._changing_disappearing_delay)
        change_out.setInterpolator(self._changing_disappearing_interpolator_value)
        change = change_in.clone()
        change.setStartDelay(self._changing_delay)
        change.setInterpolator(self._changing_interpolator_value)
        fade_in = ObjectAnimator.ofFloat(None, 'alpha', 0.0, 1.0)
        fade_in.setDuration(LayoutTransition._DEFAULT_DURATION)
        fade_in.setStartDelay(self._appearing_delay)
        fade_in.setInterpolator(self._appearing_interpolator_value)
        fade_out = ObjectAnimator.ofFloat(None, 'alpha', 1.0, 0.0)
        fade_out.setDuration(LayoutTransition._DEFAULT_DURATION)
        fade_out.setStartDelay(self._disappearing_delay)
        fade_out.setInterpolator(self._disappearing_interpolator_value)
        return {'change_in': change_in, 'change_out': change_out, 'change': change, 'fade_in': fade_in, 'fade_out': fade_out}

    def setDuration(self, *arguments):
        if len(arguments) == 1:
            duration = _l(arguments[0])
            self._changing_appearing_duration = duration
            self._changing_disappearing_duration = duration
            self._changing_duration = duration
            self._appearing_duration = duration
            self._disappearing_duration = duration
            return
        transition_type, duration = _i(arguments[0]), _l(arguments[1])
        if transition_type == LayoutTransition.CHANGE_APPEARING:
            self._changing_appearing_duration = duration
        elif transition_type == LayoutTransition.CHANGE_DISAPPEARING:
            self._changing_disappearing_duration = duration
        elif transition_type == LayoutTransition.CHANGING:
            self._changing_duration = duration
        elif transition_type == LayoutTransition.APPEARING:
            self._appearing_duration = duration
        elif transition_type == LayoutTransition.DISAPPEARING:
            self._disappearing_duration = duration

    @staticmethod
    def _flag(transition_type):
        return {LayoutTransition.APPEARING: _FLAG_APPEARING, LayoutTransition.DISAPPEARING: _FLAG_DISAPPEARING,
                LayoutTransition.CHANGE_APPEARING: _FLAG_CHANGE_APPEARING, LayoutTransition.CHANGE_DISAPPEARING: _FLAG_CHANGE_DISAPPEARING,
                LayoutTransition.CHANGING: _FLAG_CHANGING}.get(_i(transition_type), 0)

    def enableTransitionType(self, transitionType):
        self._transition_types |= LayoutTransition._flag(transitionType)

    def disableTransitionType(self, transitionType):
        self._transition_types &= ~LayoutTransition._flag(transitionType)

    def isTransitionTypeEnabled(self, transitionType):
        flag = LayoutTransition._flag(transitionType)
        return flag != 0 and (self._transition_types & flag) == flag

    def setStartDelay(self, transitionType, delay):
        transition_type, delay = _i(transitionType), _l(delay)
        if transition_type == LayoutTransition.CHANGE_APPEARING:
            self._changing_appearing_delay = delay
        elif transition_type == LayoutTransition.CHANGE_DISAPPEARING:
            self._changing_disappearing_delay = delay
        elif transition_type == LayoutTransition.CHANGING:
            self._changing_delay = delay
        elif transition_type == LayoutTransition.APPEARING:
            self._appearing_delay = delay
        elif transition_type == LayoutTransition.DISAPPEARING:
            self._disappearing_delay = delay

    def getStartDelay(self, transitionType):
        return {LayoutTransition.CHANGE_APPEARING: self._changing_appearing_delay, LayoutTransition.CHANGE_DISAPPEARING: self._changing_disappearing_delay,
                LayoutTransition.CHANGING: self._changing_delay, LayoutTransition.APPEARING: self._appearing_delay,
                LayoutTransition.DISAPPEARING: self._disappearing_delay}.get(_i(transitionType), 0)

    def getDuration(self, transitionType):
        return {LayoutTransition.CHANGE_APPEARING: self._changing_appearing_duration, LayoutTransition.CHANGE_DISAPPEARING: self._changing_disappearing_duration,
                LayoutTransition.CHANGING: self._changing_duration, LayoutTransition.APPEARING: self._appearing_duration,
                LayoutTransition.DISAPPEARING: self._disappearing_duration}.get(_i(transitionType), 0)

    def setStagger(self, transitionType, duration):
        transition_type, duration = _i(transitionType), _l(duration)
        if transition_type == LayoutTransition.CHANGE_APPEARING:
            self._changing_appearing_stagger = duration
        elif transition_type == LayoutTransition.CHANGE_DISAPPEARING:
            self._changing_disappearing_stagger = duration
        elif transition_type == LayoutTransition.CHANGING:
            self._changing_stagger = duration

    def getStagger(self, transitionType):
        return {LayoutTransition.CHANGE_APPEARING: self._changing_appearing_stagger, LayoutTransition.CHANGE_DISAPPEARING: self._changing_disappearing_stagger,
                LayoutTransition.CHANGING: self._changing_stagger}.get(_i(transitionType), 0)

    def setInterpolator(self, transitionType, interpolator):
        transition_type = _i(transitionType)
        if transition_type == LayoutTransition.CHANGE_APPEARING:
            self._changing_appearing_interpolator_value = interpolator
        elif transition_type == LayoutTransition.CHANGE_DISAPPEARING:
            self._changing_disappearing_interpolator_value = interpolator
        elif transition_type == LayoutTransition.CHANGING:
            self._changing_interpolator_value = interpolator
        elif transition_type == LayoutTransition.APPEARING:
            self._appearing_interpolator_value = interpolator
        elif transition_type == LayoutTransition.DISAPPEARING:
            self._disappearing_interpolator_value = interpolator

    def getInterpolator(self, transitionType):
        return {LayoutTransition.CHANGE_APPEARING: self._changing_appearing_interpolator_value,
                LayoutTransition.CHANGE_DISAPPEARING: self._changing_disappearing_interpolator_value,
                LayoutTransition.CHANGING: self._changing_interpolator_value, LayoutTransition.APPEARING: self._appearing_interpolator_value,
                LayoutTransition.DISAPPEARING: self._disappearing_interpolator_value}.get(_i(transitionType))

    def setAnimator(self, transitionType, animator):
        transition_type = _i(transitionType)
        if transition_type == LayoutTransition.CHANGE_APPEARING:
            self._changing_appearing_anim = animator
        elif transition_type == LayoutTransition.CHANGE_DISAPPEARING:
            self._changing_disappearing_anim = animator
        elif transition_type == LayoutTransition.CHANGING:
            self._changing_anim = animator
        elif transition_type == LayoutTransition.APPEARING:
            self._appearing_anim = animator
        elif transition_type == LayoutTransition.DISAPPEARING:
            self._disappearing_anim = animator

    def getAnimator(self, transitionType):
        return {LayoutTransition.CHANGE_APPEARING: self._changing_appearing_anim, LayoutTransition.CHANGE_DISAPPEARING: self._changing_disappearing_anim,
                LayoutTransition.CHANGING: self._changing_anim, LayoutTransition.APPEARING: self._appearing_anim,
                LayoutTransition.DISAPPEARING: self._disappearing_anim}.get(_i(transitionType))

    def _run_change_transition(self, parent, new_view, change_reason):
        defaults = LayoutTransition._defaults
        if change_reason == LayoutTransition.APPEARING:
            base, duration, parent_animator = self._changing_appearing_anim, self._changing_appearing_duration, defaults['change_in']
        elif change_reason == LayoutTransition.DISAPPEARING:
            base, duration, parent_animator = self._changing_disappearing_anim, self._changing_disappearing_duration, defaults['change_out']
        elif change_reason == LayoutTransition.CHANGING:
            base, duration, parent_animator = self._changing_anim, self._changing_duration, defaults['change']
        else:
            base, duration, parent_animator = None, 0, None
        if base is None:
            return
        self._stagger_delay = 0
        observer = parent.getViewTreeObserver()
        if not observer.isAlive():
            return
        for index in range(parent.getChildCount()):
            child = parent.getChildAt(index)
            if child is not new_view:
                self._setup_change_animation(parent, change_reason, base, duration, child)
        if self._animate_parent_hierarchy:
            view_group = _view_group_class()
            current = parent
            while current is not None:
                grand_parent = current.getParent()
                if isinstance(grand_parent, view_group):
                    self._setup_change_animation(grand_parent, change_reason, parent_animator, duration, current)
                    current = grand_parent
                else:
                    current = None
        callback = _cleanup_callback_class()(self._layout_change_listener_map, parent)
        observer.addOnPreDrawListener(callback)
        parent.addOnAttachStateChangeListener(callback)

    def setAnimateParentHierarchy(self, animateParentHierarchy):
        self._animate_parent_hierarchy = bool(animateParentHierarchy)

    def _setup_change_animation(self, parent, change_reason, base_animator, duration, child):
        if self._layout_change_listener_map.get(child) is not None:
            return
        if child.getWidth() == 0 and child.getHeight() == 0:
            return
        animator = base_animator.clone()
        animator.setTarget(child)
        animator.setupStartValues()
        current = self._pending_animations.get(child)
        if current is not None:
            current.cancel()
            self._pending_animations.pop(child, None)
        self._pending_animations[child] = animator
        remover = ValueAnimator.ofFloat(0.0, 1.0).setDuration(duration + 100)
        remover.addListener(_PendingRemover(self, child))
        remover.start()
        listener = _layout_listener_class()(self, parent, change_reason, animator, duration, child)
        animator.addListener(_ChangeListener(self, parent, child, change_reason, listener))
        child.addOnLayoutChangeListener(listener)
        self._layout_change_listener_map[child] = listener

    def _on_layout_change(self, listener):
        animator = listener._animator
        child = listener._child
        change_reason = listener._change_reason
        animator.setupEndValues()
        if isinstance(animator, ValueAnimator) and not _values_differ(animator):
            return
        start_delay = 0
        if change_reason == LayoutTransition.APPEARING:
            start_delay = self._changing_appearing_delay + self._stagger_delay
            self._stagger_delay += self._changing_appearing_stagger
            if self._changing_appearing_interpolator_value is not LayoutTransition._changing_appearing_interpolator:
                animator.setInterpolator(self._changing_appearing_interpolator_value)
        elif change_reason == LayoutTransition.DISAPPEARING:
            start_delay = self._changing_disappearing_delay + self._stagger_delay
            self._stagger_delay += self._changing_disappearing_stagger
            if self._changing_disappearing_interpolator_value is not LayoutTransition._changing_disappearing_interpolator:
                animator.setInterpolator(self._changing_disappearing_interpolator_value)
        elif change_reason == LayoutTransition.CHANGING:
            start_delay = self._changing_delay + self._stagger_delay
            self._stagger_delay += self._changing_stagger
            if self._changing_interpolator_value is not LayoutTransition._changing_interpolator:
                animator.setInterpolator(self._changing_interpolator_value)
        animator.setStartDelay(start_delay)
        animator.setDuration(listener._duration)
        previous = self._current_changing_animations.get(child)
        if previous is not None:
            previous.cancel()
        if self._pending_animations.get(child) is not None:
            self._pending_animations.pop(child, None)
        self._current_changing_animations[child] = animator
        listener._parent.requestTransitionStart(self)
        child.removeOnLayoutChangeListener(listener)
        self._layout_change_listener_map.pop(child, None)

    def startChangingAnimations(self):
        for animator in list(self._current_changing_animations.values()):
            if isinstance(animator, ObjectAnimator):
                animator.setCurrentPlayTime(0)
            animator.start()

    def endChangingAnimations(self):
        for animator in list(self._current_changing_animations.values()):
            animator.start()
            animator.end()
        self._current_changing_animations.clear()

    def isChangingLayout(self):
        return len(self._current_changing_animations) > 0

    def isRunning(self):
        return len(self._current_changing_animations) > 0 or len(self._current_appearing_animations) > 0 or len(self._current_disappearing_animations) > 0

    def cancel(self, *transitionType):
        if transitionType:
            kind = _i(transitionType[0])
            if kind in (LayoutTransition.CHANGE_APPEARING, LayoutTransition.CHANGE_DISAPPEARING, LayoutTransition.CHANGING):
                self._cancel_changing()
            elif kind == LayoutTransition.APPEARING:
                self._end_all(self._current_appearing_animations)
            elif kind == LayoutTransition.DISAPPEARING:
                self._end_all(self._current_disappearing_animations)
            return
        self._cancel_changing()
        self._end_all(self._current_appearing_animations)
        self._end_all(self._current_disappearing_animations)

    def _cancel_changing(self):
        if len(self._current_changing_animations) > 0:
            for animator in list(self._current_changing_animations.values()):
                animator.cancel()
            self._current_changing_animations.clear()

    @staticmethod
    def _end_all(animations):
        if len(animations) > 0:
            for animator in list(animations.values()):
                animator.end()
            animations.clear()

    def _notify_end(self, parent, child, transition_type):
        if self._has_listeners():
            for listener in list(self._listeners):
                listener.endTransition(self, parent, child, transition_type)

    def _run_appearing_transition(self, parent, child):
        current = self._current_disappearing_animations.get(child)
        if current is not None:
            current.cancel()
        if self._appearing_anim is None:
            self._notify_end(parent, child, LayoutTransition.APPEARING)
            return
        animator = self._appearing_anim.clone()
        animator.setTarget(child)
        animator.setStartDelay(self._appearing_delay)
        animator.setDuration(self._appearing_duration)
        if self._appearing_interpolator_value is not LayoutTransition._appearing_interpolator:
            animator.setInterpolator(self._appearing_interpolator_value)
        if isinstance(animator, ObjectAnimator):
            animator.setCurrentPlayTime(0)

        def finished():
            self._current_appearing_animations.pop(child, None)
            self._notify_end(parent, child, LayoutTransition.APPEARING)
        animator.addListener(_TransitionEndListener(finished))
        self._current_appearing_animations[child] = animator
        animator.start()

    def _run_disappearing_transition(self, parent, child):
        current = self._current_appearing_animations.get(child)
        if current is not None:
            current.cancel()
        if self._disappearing_anim is None:
            self._notify_end(parent, child, LayoutTransition.DISAPPEARING)
            return
        animator = self._disappearing_anim.clone()
        animator.setStartDelay(self._disappearing_delay)
        animator.setDuration(self._disappearing_duration)
        if self._disappearing_interpolator_value is not LayoutTransition._disappearing_interpolator:
            animator.setInterpolator(self._disappearing_interpolator_value)
        animator.setTarget(child)
        pre_animation_alpha = child.getAlpha()

        def finished():
            self._current_disappearing_animations.pop(child, None)
            child.setAlpha(pre_animation_alpha)
            self._notify_end(parent, child, LayoutTransition.DISAPPEARING)
        animator.addListener(_TransitionEndListener(finished))
        if isinstance(animator, ObjectAnimator):
            animator.setCurrentPlayTime(0)
        self._current_disappearing_animations[child] = animator
        animator.start()

    def _add_child(self, parent, child, changes_layout):
        if parent.getWindowVisibility() != _VISIBLE:
            return
        if (self._transition_types & _FLAG_APPEARING) == _FLAG_APPEARING:
            self.cancel(LayoutTransition.DISAPPEARING)
        if changes_layout and (self._transition_types & _FLAG_CHANGE_APPEARING) == _FLAG_CHANGE_APPEARING:
            self.cancel(LayoutTransition.CHANGE_APPEARING)
            self.cancel(LayoutTransition.CHANGING)
        if self._has_listeners() and (self._transition_types & _FLAG_APPEARING) == _FLAG_APPEARING:
            for listener in list(self._listeners):
                listener.startTransition(self, parent, child, LayoutTransition.APPEARING)
        if changes_layout and (self._transition_types & _FLAG_CHANGE_APPEARING) == _FLAG_CHANGE_APPEARING:
            self._run_change_transition(parent, child, LayoutTransition.APPEARING)
        if (self._transition_types & _FLAG_APPEARING) == _FLAG_APPEARING:
            self._run_appearing_transition(parent, child)

    def _has_listeners(self):
        return self._listeners is not None and self._listeners.size() > 0

    def layoutChange(self, parent):
        if parent.getWindowVisibility() != _VISIBLE:
            return
        if (self._transition_types & _FLAG_CHANGING) == _FLAG_CHANGING and not self.isRunning():
            self._run_change_transition(parent, None, LayoutTransition.CHANGING)

    def addChild(self, parent, child):
        self._add_child(parent, child, True)

    def showChild(self, parent, child, *oldVisibility):
        self._add_child(parent, child, True if not oldVisibility else _i(oldVisibility[0]) == _GONE)

    def _remove_child(self, parent, child, changes_layout):
        if parent.getWindowVisibility() != _VISIBLE:
            return
        if (self._transition_types & _FLAG_DISAPPEARING) == _FLAG_DISAPPEARING:
            self.cancel(LayoutTransition.APPEARING)
        if changes_layout and (self._transition_types & _FLAG_CHANGE_DISAPPEARING) == _FLAG_CHANGE_DISAPPEARING:
            self.cancel(LayoutTransition.CHANGE_DISAPPEARING)
            self.cancel(LayoutTransition.CHANGING)
        if self._has_listeners() and (self._transition_types & _FLAG_DISAPPEARING) == _FLAG_DISAPPEARING:
            for listener in list(self._listeners):
                listener.startTransition(self, parent, child, LayoutTransition.DISAPPEARING)
        if changes_layout and (self._transition_types & _FLAG_CHANGE_DISAPPEARING) == _FLAG_CHANGE_DISAPPEARING:
            self._run_change_transition(parent, child, LayoutTransition.DISAPPEARING)
        if (self._transition_types & _FLAG_DISAPPEARING) == _FLAG_DISAPPEARING:
            self._run_disappearing_transition(parent, child)

    def removeChild(self, parent, child):
        self._remove_child(parent, child, True)

    def hideChild(self, parent, child, *newVisibility):
        self._remove_child(parent, child, True if not newVisibility else _i(newVisibility[0]) == _GONE)

    def addTransitionListener(self, listener):
        if self._listeners is None:
            self._listeners = jcollections.ArrayList()
        self._listeners.add(listener)

    def removeTransitionListener(self, listener):
        if self._listeners is None:
            return
        self._listeners.remove(listener)

    def getTransitionListeners(self):
        return self._listeners


@java_class('android.animation.StateListAnimator')
class StateListAnimator(JavaObject):
    def __init__(self):
        self._tuples = jcollections.ArrayList()
        self._last_match = None
        self._running_animator = None
        self._view_reference = None
        self._constant_state = None
        self._changing_configurations = 0
        self._init_animator_listener()

    def _init_animator_listener(self):
        self._animator_listener = _StateListEndListener(self)

    def addState(self, specs, animator):
        entry = StateListAnimator.Tuple(specs, animator)
        entry._animator.addListener(self._animator_listener)
        self._tuples.add(entry)
        self._changing_configurations |= animator.getChangingConfigurations()

    def getRunningAnimator(self):
        return self._running_animator

    def getTarget(self):
        return None if self._view_reference is None else self._view_reference.get()

    def setTarget(self, view):
        current = self.getTarget()
        if current is view:
            return
        if current is not None:
            self._clear_target()
        if view is not None:
            self._view_reference = _Reference(view)

    def _clear_target(self):
        for index in range(self._tuples.size()):
            self._tuples.get(index)._animator.setTarget(None)
        self._view_reference = None
        self._last_match = None
        self._running_animator = None

    def clone(self):
        clone = type(self).__new__(type(self))
        clone.__dict__.update(self.__dict__)
        clone._tuples = jcollections.ArrayList()
        clone._last_match = None
        clone._running_animator = None
        clone._view_reference = None
        clone._animator_listener = None
        clone._init_animator_listener()
        for index in range(self._tuples.size()):
            entry = self._tuples.get(index)
            animator_clone = entry._animator.clone()
            animator_clone.removeListener(self._animator_listener)
            clone.addState(entry._specs, animator_clone)
        clone.setChangingConfigurations(self.getChangingConfigurations())
        return clone

    def setState(self, state):
        state_set = jvm.python_class('android.util.StateSet')
        match = None
        for index in range(self._tuples.size()):
            entry = self._tuples.get(index)
            if state_set.stateSetMatches(entry._specs, state):
                match = entry
                break
        if match is self._last_match:
            return
        if self._last_match is not None:
            self._cancel()
        self._last_match = match
        if match is not None:
            self._start(match)

    def _start(self, match):
        match._animator.setTarget(self.getTarget())
        self._running_animator = match._animator
        self._running_animator.start()

    def _cancel(self):
        if self._running_animator is not None:
            self._running_animator.cancel()
            self._running_animator = None

    def getTuples(self):
        return self._tuples

    def jumpToCurrentState(self):
        if self._running_animator is not None:
            self._running_animator.end()

    def getChangingConfigurations(self):
        return self._changing_configurations

    def setChangingConfigurations(self, configs):
        self._changing_configurations = _i(configs)

    def appendChangingConfigurations(self, configs):
        self._changing_configurations |= _i(configs)

    def createConstantState(self):
        return StateListAnimatorConstantState(self)

    @java_class('android.animation.StateListAnimator$Tuple')
    class Tuple(JavaObject):
        def __init__(self, specs, animator):
            self._specs = specs
            self._animator = animator

        def getSpecs(self):
            return self._specs

        def getAnimator(self):
            return self._animator


class _StateListEndListener(AnimatorListenerAdapter):
    def __init__(self, owner):
        self._owner = owner

    def onAnimationEnd(self, animation, *isReverse):
        animation.setTarget(None)
        if self._owner._running_animator is animation:
            self._owner._running_animator = None


jvm.register(_StateListEndListener, 'android.animation.StateListAnimator$1')


@java_class('android.animation.StateListAnimator$StateListAnimatorConstantState')
class StateListAnimatorConstantState(ConstantState):
    def __init__(self, animator):
        self._animator = animator
        animator._constant_state = self
        self._changing_configurations = animator.getChangingConfigurations()

    def getChangingConfigurations(self):
        return self._changing_configurations

    def newInstance(self, *arguments):
        clone = self._animator.clone()
        clone._constant_state = self
        return clone
