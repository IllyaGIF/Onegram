import contextlib
import collections
import threading
import time

from onegram import mvel, scope


class MethodHookParam(object):
    __slots__ = ('method', 'thisObject', 'args', '_result', '_throwable', 'returnEarly', '_extra')

    def __init__(self, method, this_object, args):
        self.method = method
        self.thisObject = this_object
        self.args = list(args)
        self._result = None
        self._throwable = None
        self.returnEarly = False
        self._extra = None

    def getResult(self):
        return self._result

    def setResult(self, result):
        self._result = result
        self._throwable = None
        self.returnEarly = True

    def getThrowable(self):
        return self._throwable

    def hasThrowable(self):
        return self._throwable is not None

    def setThrowable(self, throwable):
        self._throwable = throwable
        self._result = None
        self.returnEarly = True

    def getResultOrThrowable(self):
        if self._throwable is not None:
            raise self._throwable
        return self._result

    @property
    def result(self):
        return self._result

    @result.setter
    def result(self, value):
        self.setResult(value)

    @property
    def throwable(self):
        return self._throwable

    @throwable.setter
    def throwable(self, value):
        self.setThrowable(value)

    def getExtra(self):
        if self._extra is None:
            from onegram.emulation.android_os import Bundle
            self._extra = Bundle()
        return self._extra

    def getObjectExtra(self, key):
        return self.getExtra().get(key)

    def setObjectExtra(self, key, value):
        self.getExtra().putSerializable(key, value)


def _filters_pass(filters, param, phase):
    for item in filters or ():
        if not item.test(param, phase):
            return False
    return True


class _Filter(object):
    def __init__(self, predicate, description):
        self._predicate = predicate
        self._description = description

    def test(self, param, phase):
        return bool(self._predicate(param, phase))

    def __repr__(self):
        return 'HookFilter.%s' % self._description


def _argument(param, index):
    args = param.args
    return args[index] if 0 <= index < len(args) else None


def _class_check(value, clazz):
    if value is None:
        return False
    if isinstance(clazz, str):
        clazz = _resolve_class(clazz)
    python_class = getattr(clazz, '_python_class', clazz)
    if isinstance(python_class, type):
        return isinstance(value, python_class)
    checker = getattr(clazz, 'isInstance', None)
    return bool(checker(value)) if checker is not None else False


def _resolve_class(name):
    from onegram import jvm
    return jvm.find_class(name)


class HookFilter(object):
    RESULT_IS_NULL = _Filter(lambda param, phase: param.getResult() is None, 'RESULT_IS_NULL')
    RESULT_NOT_NULL = _Filter(lambda param, phase: param.getResult() is not None, 'RESULT_NOT_NULL')
    RESULT_IS_TRUE = _Filter(lambda param, phase: param.getResult() is True, 'RESULT_IS_TRUE')
    RESULT_IS_FALSE = _Filter(lambda param, phase: param.getResult() is False, 'RESULT_IS_FALSE')

    @staticmethod
    def ResultIsInstanceOf(clazz):
        return _Filter(lambda param, phase: _class_check(param.getResult(), clazz), 'ResultIsInstanceOf(%r)' % (clazz,))

    @staticmethod
    def ResultEqual(value):
        return _Filter(lambda param, phase: mvel._equal(param.getResult(), value), 'ResultEqual(%r)' % (value,))

    @staticmethod
    def ResultNotEqual(value):
        return _Filter(lambda param, phase: not mvel._equal(param.getResult(), value), 'ResultNotEqual(%r)' % (value,))

    @staticmethod
    def ArgumentIsNull(index):
        return _Filter(lambda param, phase: _argument(param, index) is None, 'ArgumentIsNull(%d)' % index)

    @staticmethod
    def ArgumentNotNull(index):
        return _Filter(lambda param, phase: _argument(param, index) is not None, 'ArgumentNotNull(%d)' % index)

    @staticmethod
    def ArgumentIsFalse(index):
        return _Filter(lambda param, phase: _argument(param, index) is False, 'ArgumentIsFalse(%d)' % index)

    @staticmethod
    def ArgumentIsTrue(index):
        return _Filter(lambda param, phase: _argument(param, index) is True, 'ArgumentIsTrue(%d)' % index)

    @staticmethod
    def ArgumentIsInstanceOf(index, clazz):
        return _Filter(lambda param, phase: _class_check(_argument(param, index), clazz), 'ArgumentIsInstanceOf(%d, %r)' % (index, clazz))

    @staticmethod
    def ArgumentEqual(index, value):
        return _Filter(lambda param, phase: mvel._equal(_argument(param, index), value), 'ArgumentEqual(%d, %r)' % (index, value))

    @staticmethod
    def ArgumentNotEqual(index, value):
        return _Filter(lambda param, phase: not mvel._equal(_argument(param, index), value), 'ArgumentNotEqual(%d, %r)' % (index, value))

    @staticmethod
    def Condition(condition, object=None):
        expression = str(condition)
        mvel.compile_expression(expression)

        def predicate(param, phase):
            variables = {'param': param, 'this': param.thisObject, 'object': object, 'args': param.args,
                         'result': param.getResult(), 'method': param.method}
            return mvel._truth(mvel.evaluate(expression, variables, _resolve_class))
        return _Filter(predicate, 'Condition(%r)' % expression)

    @staticmethod
    def Or(*filters):
        items = tuple(filters)
        return _Filter(lambda param, phase: any(item.test(param, phase) for item in items), 'Or(%s)' % ', '.join(repr(item) for item in items))

    @staticmethod
    def ResultIsNull():
        return HookFilter.RESULT_IS_NULL

    @staticmethod
    def ResultNotNull():
        return HookFilter.RESULT_NOT_NULL

    @staticmethod
    def ResultIsTrue():
        return HookFilter.RESULT_IS_TRUE

    @staticmethod
    def ResultIsFalse():
        return HookFilter.RESULT_IS_FALSE

    argument_is_null = ArgumentIsNull
    argument_not_null = ArgumentNotNull
    argument_is_true = ArgumentIsTrue
    argument_is_false = ArgumentIsFalse
    argument_equal = ArgumentEqual
    argument_not_equal = ArgumentNotEqual
    argument_is_instance_of = ArgumentIsInstanceOf
    result_is_null = ResultIsNull
    result_not_null = ResultNotNull
    result_is_true = ResultIsTrue
    result_is_false = ResultIsFalse
    result_equal = ResultEqual
    result_not_equal = ResultNotEqual
    result_is_instance_of = ResultIsInstanceOf
    condition = Condition
    or_ = Or


def hook_filters(*filters, before=None, after=None):
    items = tuple(filters) if before is None and after is None else {'before': tuple(before or ()) + tuple(filters), 'after': tuple(after or ())}

    def decorate(function):
        function.__hook_filters__ = items
        return function
    return decorate


class MethodHook(object):
    def before_hooked_method(self, param):
        pass

    def after_hooked_method(self, param):
        pass


class MethodReplacement(MethodHook):
    def replace_hooked_method(self, param):
        return None

    def before_hooked_method(self, param):
        try:
            param.setResult(self.replace_hooked_method(param))
        except Exception as error:
            param.setThrowable(error)

    def after_hooked_method(self, param):
        pass


class BaseHook(MethodHook):
    def __init__(self, before=None, after=None, before_filters=None, after_filters=None):
        self._before = before
        self._after = after
        self._before_filters = _filter_items(before_filters)
        self._after_filters = _filter_items(after_filters)

    def before_hooked_method(self, param):
        if self._before is not None and _filters_pass(self._before_filters, param, 'before'):
            self._before(param)

    def after_hooked_method(self, param):
        if self._after is not None and _filters_pass(self._after_filters, param, 'after'):
            self._after(param)


class Unhook(object):
    __slots__ = ('_member', '_entry', '_record', '_active')

    def __init__(self, member, entry, record):
        self._member = member
        self._entry = entry
        self._record = record
        self._active = True

    def getHookedMethod(self):
        return self._member

    def getCallback(self):
        return self._entry.handler

    def unhook(self):
        with _lock:
            if not self._active:
                return
            self._active = False
        try:
            _remove(self._member, self._entry)
        finally:
            self._record.remove_cleanup(self.unhook)

    def __repr__(self):
        return 'Unhook(%r)' % (self._member,)


class _Entry(object):
    __slots__ = ('handler', 'priority', 'record', 'sequence', 'before', 'after')

    def __init__(self, handler, priority, record, sequence):
        self.handler = handler
        self.priority = priority
        self.record = record
        self.sequence = sequence
        before = getattr(handler, 'before_hooked_method', None)
        after = getattr(handler, 'after_hooked_method', None)
        self.before = _Callback(before, _callback_filters(before, 'before'), 'before') if before is not None else None
        self.after = _Callback(after, _callback_filters(after, 'after'), 'after') if after is not None else None


class _Callback(object):
    __slots__ = ('callback', 'filters', 'phase')

    def __init__(self, callback, filters, phase):
        self.callback = callback
        self.filters = filters
        self.phase = phase

    def __call__(self, param):
        if _filters_pass(self.filters, param, self.phase):
            self.callback(param)


_lock = threading.RLock()
_sequence = [0]
_observer = None


def set_observer(observer):
    global _observer
    previous = _observer
    _observer = observer
    return previous


def _on_ui_thread():
    from onegram.native import native_views
    if native_views.available():
        return native_views.on_main()
    return threading.current_thread() is threading.main_thread()


_RENDER_METHODS = frozenset((
    'draw', 'drawRect', 'dispatchDraw', 'onDraw', 'drawChild', 'drawSectionBackground',
    'drawSegmentedSectionBackground', 'clipChild', 'measure', 'onMeasure',
    'layout', 'onLayout', 'buildLayout', 'onSizeChanged'))


def _render_hook(member):
    return member.name in _RENDER_METHODS and _on_ui_thread()


def _hook_target(member):
    return member.getDeclaringClass().getName() + '.' + member.getName()


def _hooks_of(member):
    return getattr(member, '_xposed_hooks', ())


def _install(member, entry):
    with _lock:
        hooks = list(_hooks_of(member))
        hooks.append(entry)
        hooks.sort(key=lambda item: (-item.priority, item.sequence))
        member._xposed_hooks = tuple(hooks)
        notify = getattr(member, '_hooks_changed', None)
    if notify is not None:
        notify()


def _remove(member, entry):
    with _lock:
        hooks = tuple(item for item in _hooks_of(member) if item is not entry)
        member._xposed_hooks = hooks
        notify = getattr(member, '_hooks_changed', None)
    if notify is not None:
        notify()


def has_hooks(member):
    return bool(getattr(member, '_xposed_hooks', ()))


def hook_identities(member):
    return frozenset(entry.sequence for entry in _hooks_of(member))


def _invoke_callback(entry, callback, param, phase):
    from onegram import execution
    record = entry.record
    key = (entry.sequence, phase)
    if key in getattr(record, 'suspended_hooks', ()) and not record.settings.get('allow_slow_render', False):
        return
    render = _render_hook(param.method)
    observer = _observer
    if not render and observer is None:
        return execution.invoke(record, phase + '_hooked_method', callback, param,
                                timeout=execution.hook_timeout(record),
                                failure_key=('method', entry.sequence, phase))
    started = time.perf_counter()
    error = None
    try:
        with contextlib.ExitStack() as transaction:
            if render:
                for canvas in (param.thisObject, *param.args):
                    if callable(getattr(canvas, '_hook_transaction', None)):
                        transaction.enter_context(canvas._hook_transaction())
            return execution.invoke(record, phase + '_hooked_method', callback, param,
                                    timeout=execution.HOOK_TIMEOUT if render else execution.hook_timeout(record),
                                    failure_key=('method', entry.sequence, phase),
                                    quarantine_on_timeout=not render)
    except BaseException as failure:
        error = failure
        raise
    finally:
        elapsed = time.perf_counter() - started
        if render and (error is None or isinstance(error, execution.PluginTimeoutError)):
            samples = record.render_hook_times.setdefault(key, collections.deque(maxlen=execution.RENDER_HOOK_WINDOW))
            samples.append(elapsed)
            slow = elapsed > execution.RENDER_HOOK_THRESHOLD and len(samples) == execution.RENDER_HOOK_WINDOW
            median = sorted(samples)[len(samples) // 2] if slow else 0
            if (median > execution.RENDER_HOOK_THRESHOLD and
                    not record.settings.get('allow_slow_render', False) and key not in record.suspended_hooks):
                target = _hook_target(param.method)
                record.suspended_hooks[key] = {
                    'target': target, 'phase': phase, 'reason': 'measured_render_cost',
                    'median_ms': round(median * 1000, 2),
                    'threshold_ms': execution.RENDER_HOOK_THRESHOLD * 1000,
                    'samples': len(samples)}
                record.logger.error('Suspended slow render hook %s (%s): median %.2f ms', target, phase, median * 1000)
        if observer is not None:
            observer(record, _hook_target(param.method), phase, elapsed * 1000, error)


def invoke(member, this_object, args, original):
    from onegram import execution
    hooks = getattr(member, '_xposed_hooks', ())
    if not hooks:
        return original(this_object, list(args))
    param = MethodHookParam(member, this_object, args)
    executed = []
    for entry in hooks:
        if entry.record.quarantined or entry.record.state not in ('loaded', 'loading'):
            continue
        callback = entry.before
        executed.append(entry)
        if callback is None:
            continue
        last = (param._result, param._throwable, param.returnEarly, list(param.args))
        try:
            _invoke_callback(entry, callback, param, 'before')
        except (Exception, execution.PluginTimeoutError):
            entry.record.logger.exception('before_hooked_method failed for %r', member)
            param._result, param._throwable, param.returnEarly, param.args = last
            continue
        if param.returnEarly:
            break
    if not param.returnEarly:
        try:
            param._result = original(param.thisObject, param.args)
            param._throwable = None
        except Exception as error:
            param._result = None
            param._throwable = error
    for entry in reversed(executed):
        if entry.record.quarantined:
            continue
        callback = entry.after
        if callback is None:
            continue
        last = (param._result, param._throwable, param.returnEarly)
        try:
            _invoke_callback(entry, callback, param, 'after')
        except (Exception, execution.PluginTimeoutError):
            entry.record.logger.exception('after_hooked_method failed for %r', member)
            param._result, param._throwable, param.returnEarly = last
    if param._throwable is not None:
        raise param._throwable
    return param._result


def _callback_filters(callback, phase):
    spec = getattr(callback, '__hook_filters__', ())
    return _filter_items(spec.get(phase)) if isinstance(spec, dict) else _filter_items(spec)


def _declared_filters(handler, phase):
    result = ()
    for name in ('before_hooked_method', 'replace_hooked_method', 'after_hooked_method'):
        callback = getattr(handler, name, None)
        spec = getattr(callback, '__hook_filters__', None)
        if isinstance(spec, dict):
            result += _filter_items(spec.get(phase))
        elif spec and ((phase == 'before' and name != 'after_hooked_method') or (phase == 'after' and name == 'after_hooked_method')):
            result += _filter_items(spec)
    return result


def _filter_items(filters):
    if filters is None:
        return ()
    if hasattr(filters, 'test'):
        return (filters,)
    items = tuple(filters)
    if any(not callable(getattr(item, 'test', None)) for item in items):
        raise TypeError('Hook filters must provide test(param, phase)')
    return items


class _FilteredHook(MethodHook):
    def __init__(self, handler, filters, before_filters, after_filters):
        self._handler = handler
        self._before = _filter_items(filters) + _filter_items(before_filters) + _declared_filters(handler, 'before')
        self._after = _filter_items(filters) + _filter_items(after_filters) + _declared_filters(handler, 'after')

    def before_hooked_method(self, param):
        callback = getattr(self._handler, 'before_hooked_method', None)
        if callback is not None and _filters_pass(self._before, param, 'before'):
            callback(param)

    def after_hooked_method(self, param):
        callback = getattr(self._handler, 'after_hooked_method', None)
        if callback is not None and _filters_pass(self._after, param, 'after'):
            callback(param)


def _handler(handler, before, after, before_filters, after_filters, filters=None):
    if handler is not None:
        if before is not None or after is not None:
            raise TypeError('Pass either a hook handler or before/after callables, not both')
        return _FilteredHook(handler, filters, before_filters, after_filters) if filters or before_filters or after_filters or _declared_filters(handler, 'before') or _declared_filters(handler, 'after') else handler
    if before is None and after is None:
        raise TypeError('A hook handler or before/after callables are required')
    return BaseHook(before, after, _filter_items(filters) + _filter_items(before_filters), _filter_items(filters) + _filter_items(after_filters))


def _hookable(member):
    from onegram import jvm
    if not jvm.is_hookable_member(member):
        raise TypeError('%r is not a hookable Java method or constructor' % (member,))


def hook_method(record, member, handler=None, priority=50, before=None, after=None, before_filters=None, after_filters=None, filters=None):
    if isinstance(member, (tuple, list)) and len(member) == 2:
        matches = hook_all_methods(record, member[0], member[1], handler, priority, before, after, before_filters, after_filters, filters)
        if not matches:
            raise LookupError('No declared method %s' % member[1])
        return matches[0] if len(matches) == 1 else matches
    _hookable(member)
    callback = _handler(handler, before, after, before_filters, after_filters, filters)
    if getattr(record, 'state', None) == 'loaded' and getattr(member, 'name', '') in ('draw', 'onDraw', 'dispatchDraw'):
        from onegram.dex import warmup
        if not _on_ui_thread():
            warmup.prepare_critical(record, callback)
    with _lock:
        _sequence[0] += 1
        entry = _Entry(callback, int(priority), record, _sequence[0])
    _install(member, entry)
    unhook = Unhook(member, entry, record)
    record.add_cleanup(unhook.unhook)
    from onegram.plugins import PluginRecord
    if isinstance(record, PluginRecord):
        from onegram import ui_bridge
        owner = member.getDeclaringClass().getName()
        name = '<init>' if member.name == '<init>' else member.getName()
        with record.lock:
            (record.bridged_hooks if ui_bridge.is_bridged(owner, name) else record.unbridged_hooks).add(owner + '.' + name)
    if getattr(record, 'state', None) == 'loaded':
        from onegram.dex import warmup
        warmup.schedule(record, (callback,))
    return unhook


def warmup_hooks(record):
    with record.lock:
        callbacks = []
        for cleanup in record.cleanups:
            unhook = getattr(cleanup, '__self__', None)
            if isinstance(unhook, Unhook) and unhook._active:
                name = getattr(unhook._member, 'name', '')
                hot = name in ('draw', 'onDraw', 'dispatchDraw', 'onBindViewHolder', 'onMeasure', 'onLayout', 'setText', 'setMessageObject')
                callbacks.append((not hot, unhook._entry.handler))
    if callbacks:
        from onegram.dex import warmup
        callbacks.sort(key=lambda item: item[0])
        warmup.schedule(record, (callback for _, callback in callbacks))


def hook_all_methods(record, clazz, method_name, handler=None, priority=50, before=None, after=None, before_filters=None, after_filters=None, filters=None):
    from onegram import jvm
    callback = _handler(handler, before, after, before_filters, after_filters, filters)
    members = [member for member in jvm.declared_methods(clazz) if member.getName() == method_name]
    return [hook_method(record, member, callback, priority) for member in members]


def hook_all_constructors(record, clazz, handler=None, priority=50, before=None, after=None, before_filters=None, after_filters=None, filters=None):
    from onegram import jvm
    callback = _handler(handler, before, after, before_filters, after_filters, filters)
    return [hook_method(record, member, callback, priority) for member in jvm.declared_constructors(clazz)]


def unhook(record, value):
    if value is None:
        return False
    if isinstance(value, (list, tuple)):
        results = [unhook(record, item) for item in value]
        return all(results)
    if isinstance(value, Unhook):
        value.unhook()
        return True
    method = getattr(value, 'unhook', None)
    if callable(method):
        method()
        return True
    return False
