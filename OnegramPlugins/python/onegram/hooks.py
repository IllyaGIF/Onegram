import functools
import struct
import threading

from onegram import execution, scope, sink
from onegram.analysis import CAP_READ_UPDATES
from onegram.protected_updates import contains_protected_data

try:
    import _onegram
except ImportError:
    _onegram = None

ACTION_CONTINUE = 0
ACTION_CANCEL = 1
ACTION_REPLACE = 2

HOOK_REQUEST = 0
HOOK_UPDATE = 1
HOOK_UPDATES = 2
HOOK_SEND_MESSAGE = 3

_CANCELLED = object()


class _HookSpec(object):
    __slots__ = ('name', 'match_substring', 'priority', 'sequence')

    def __init__(self, name, match_substring, priority, sequence):
        self.name = name
        self.match_substring = match_substring
        self.priority = priority
        self.sequence = sequence

    def matching_constructors(self):
        from onegram.tl_registry import constructors_by_name
        index = constructors_by_name()
        if not self.match_substring:
            return index.get(self.name, ())
        return [entry for java_name, entries in index.items() if self.name in java_name for entry in entries]


def _result_value(result, field):
    value = getattr(result, field, None)
    return value if value is not None else getattr(result, 'result', None)


def _strategy_name(result):
    if result is None:
        return 'DEFAULT'
    strategy = getattr(result, 'strategy', result)
    name = getattr(strategy, 'name', strategy)
    return str(name).upper() if name is not None else 'DEFAULT'


def _read_result(record, result, field):
    try:
        strategy = _strategy_name(result)
        replacement = _result_value(result, field) if strategy in ('MODIFY', 'MODIFY_FINAL') else None
        if replacement is not None and field != 'params':
            if not isinstance(getattr(replacement, 'constructor', None), int) or not callable(getattr(replacement, 'toByteArray', None)):
                raise TypeError('Hook returned an invalid TL replacement')
    except (Exception, execution.PluginTimeoutError):
        record.logger.exception('Invalid hook result')
        return 'DEFAULT', None
    return strategy, replacement


def _sdk_name_matches(match, java_name):
    if match is None:
        return True
    name = java_name.rsplit('$', 1)[-1].rsplit('.', 1)[-1]
    if match in (java_name, name, 'TLRPC.' + name):
        return True
    if name.startswith('TL_'):
        parts = name[3:].split('_', 1)
        if len(parts) == 2 and match == parts[0] + '.' + parts[1]:
            return True
    return False


@functools.lru_cache(maxsize=64)
def _request_constructors(match):
    from onegram.tl_registry import hookable_constructors
    return tuple(constructor for constructor, java_name, category in hookable_constructors()
                 if category == 'request' and _sdk_name_matches(match, java_name))


def _sdk_request_constructors(match):
    if isinstance(match, type):
        match = match.__name__
    return _request_constructors(match if isinstance(match, str) else None)


class HookRegistry(object):
    def __init__(self, manager):
        self._manager = manager
        self._lock = threading.RLock()
        self._specs = {}
        self._send = {}
        self._sequence = 0
        self._requests = {}
        self._updates = {}
        self._containers = {}
        self._send_entries = ()
        self._observers = {}
        self._observed_updates = {}
        self._observed_containers = {}
        self._observed_requests = {}
        self._container_ids = frozenset()
        self._update_markers = ()
        self._sdk = {}
        self._sdk_requests = {}
        self._sdk_responses = {}
        self._sdk_send = ()

    def add_sdk(self, record, kind, match, callback):
        token = object()
        with self._lock:
            self._sdk[token] = (record, kind, match, callback)
        self.refresh()
        return token

    def remove_sdk(self, token):
        with self._lock:
            removed = self._sdk.pop(token, None)
        if removed is not None:
            self.refresh()

    def expensive_request_count(self, record):
        with self._lock:
            return sum(1 for owner, kind, match, callback in self._sdk.values()
                       if owner is record and kind == 'request' and callable(match) and not isinstance(match, type))

    def _sdk_call(self, record, callback, account, arguments):
        try:
            with scope.account(account), scope.plugin(record):
                from onegram import execution
                return execution.invoke(record, 'sdk_hook', callback, *arguments,
                                        timeout=execution.HOOK_TIMEOUT), True
        except BaseException:
            record.logger.exception('SDK hook failed')
            return None, False

    def _sdk_dispatch(self, kind, account, request, value=None, error=None):
        entries = self._sdk_requests if kind == 'request' else self._sdk_responses
        current = request if kind == 'request' else value
        handled = False
        for record, match, callback in entries.get(request.constructor & 0xffffffff, ()):
            if not isinstance(match, (str, type)):
                accepted, ok = self._sdk_call(record, match, account, (request,))
                if not ok or not accepted:
                    continue
            arguments = (current,) if kind == 'request' else (request, current, error)
            replacement, ok = self._sdk_call(record, callback, account, arguments)
            if not ok:
                continue
            try:
                cancelled = getattr(replacement, '_onegram_sdk_cancel', False)
                modified = replacement is not None and hasattr(replacement, 'toByteArray')
            except (Exception, execution.PluginTimeoutError):
                record.logger.exception('Invalid SDK hook result')
                continue
            handled = True
            if cancelled:
                return None, True, True
            if modified:
                current = replacement
        return current, handled, False

    def set_observer(self, key, callback, update_names, container_names, request_names=(), response_callback=None):
        with self._lock:
            if callback is None or not (update_names or container_names or request_names):
                if self._observers.pop(key, None) is None:
                    return
            else:
                self._observers[key] = (callback, frozenset(update_names), frozenset(container_names), frozenset(request_names), response_callback)
        self.refresh()

    def _next_sequence(self):
        self._sequence += 1
        return self._sequence

    def add(self, record, name, match_substring=False, priority=0):
        with self._lock:
            specs = self._specs.setdefault(record.id, [])
            for spec in specs:
                if spec.name == name and spec.match_substring == match_substring:
                    spec.priority = priority
                    break
            else:
                specs.append(_HookSpec(name, match_substring, priority, self._next_sequence()))
        if record.state != 'loading':
            self.refresh()

    def remove(self, record, name):
        with self._lock:
            specs = self._specs.get(record.id, [])
            self._specs[record.id] = [spec for spec in specs if spec.name != name]
        self.refresh()

    def add_send_message(self, record, priority=0):
        with self._lock:
            self._send[record.id] = _HookSpec('', False, priority, self._next_sequence())
        if record.state != 'loading':
            self.refresh()

    def remove_all(self, record):
        with self._lock:
            self._specs.pop(record.id, None)
            self._send.pop(record.id, None)
            self._sdk = {token: entry for token, entry in self._sdk.items() if entry[0] is not record}
        self.refresh()

    def refresh(self):
        from onegram.tl_registry import constructors_by_name, hookable_constructors
        with self._lock:
            records = {record.id: record for record in self._manager.loaded_records()}
            loading = [record for record in self._manager.records() if record.state == 'loading']
            for record in loading:
                records.setdefault(record.id, record)
            requests = {}
            updates = {}
            containers = {}
            for identifier, specs in self._specs.items():
                record = records.get(identifier)
                if record is None or not specs:
                    continue
                selected = {}
                for spec in specs:
                    for entry in spec.matching_constructors():
                        best = selected.get(entry)
                        if best is None or spec.priority > best.priority:
                            selected[entry] = spec
                reads_updates = (any(category != 'request' for _, _, category in selected) and
                                 CAP_READ_UPDATES in self._manager.allowed_capabilities(record))
                for (constructor, _, category), best in selected.items():
                    if category != 'request' and not reads_updates:
                        continue
                    target = requests if category == 'request' else (updates if category == 'update' else containers)
                    target.setdefault(constructor, []).append((best.priority, best.sequence, record))
            observed_updates = {}
            observed_containers = {}
            observed_requests = {}
            for callback, update_names, container_names, request_names, response_callback in self._observers.values():
                index = constructors_by_name()
                for names, expected, target, receiver in (
                        (update_names, 'update', observed_updates, callback),
                        (container_names, 'updates', observed_containers, callback),
                        (request_names, 'request', observed_requests, response_callback)):
                    if receiver is None:
                        continue
                    for java_name in names:
                        for constructor, _, category in index.get(java_name, ()):
                            if category == expected:
                                target.setdefault(constructor, []).append(receiver)
            self._observed_updates = {key: tuple(value) for key, value in observed_updates.items()}
            self._observed_containers = {key: tuple(value) for key, value in observed_containers.items()}
            self._observed_requests = {key: tuple(value) for key, value in observed_requests.items()}
            send = [(spec.priority, spec.sequence, records[identifier]) for identifier, spec in self._send.items() if identifier in records]
            self._requests = {key: tuple(item[2] for item in sorted(value, key=lambda entry: (-entry[0], entry[1]))) for key, value in requests.items()}
            self._updates = {key: tuple(item[2] for item in sorted(value, key=lambda entry: (-entry[0], entry[1]))) for key, value in updates.items()}
            self._containers = {key: tuple(item[2] for item in sorted(value, key=lambda entry: (-entry[0], entry[1]))) for key, value in containers.items()}
            self._send_entries = tuple(item[2] for item in sorted(send, key=lambda entry: (-entry[0], entry[1])))
            sdk_requests = {}
            sdk_responses = {}
            sdk_send = []
            for record, kind, match, callback in self._sdk.values():
                if record.id not in records:
                    continue
                if kind == 'send':
                    sdk_send.append((record, match, callback))
                    continue
                target = sdk_requests if kind == 'request' else sdk_responses
                for constructor in _sdk_request_constructors(match):
                    target.setdefault(constructor, []).append((record, match, callback))
            self._sdk_requests = {key: tuple(value) for key, value in sdk_requests.items()}
            self._sdk_responses = {key: tuple(value) for key, value in sdk_responses.items()}
            self._sdk_send = tuple(sdk_send)
            request_ids = sorted(set(self._requests) | set(self._observed_requests) | set(self._sdk_requests) | set(self._sdk_responses))
            update_ids = sorted(set(self._updates) | set(self._observed_updates))
            if self._updates or self._containers or self._observed_updates or self._observed_containers:
                container_ids = sorted(constructor for constructor, java_name, category in hookable_constructors() if category == 'updates')
            else:
                container_ids = []
            self._container_ids = frozenset(container_ids)
            self._update_markers = tuple(struct.pack('<I', constructor) for constructor in update_ids)
            has_send = bool(self._send_entries or self._sdk_send)
            if _onegram is not None:
                _onegram.set_hook_filter(HOOK_REQUEST, request_ids)
                _onegram.set_hook_filter(HOOK_UPDATE, update_ids)
                _onegram.set_hook_filter(HOOK_UPDATES, container_ids)
                _onegram.set_hook_filter(HOOK_SEND_MESSAGE, [1] if has_send else [])

    def _call(self, record, account, method, arguments):
        instance = record.instance
        if instance is None:
            return None, False
        if method in ('on_update_hook', 'on_updates_hook') and CAP_READ_UPDATES not in self._manager.allowed_capabilities(record):
            return None, False
        try:
            with scope.account(account), scope.plugin(record):
                from onegram import execution
                return execution.invoke(record, method, getattr(instance, method), *arguments,
                                        timeout=execution.hook_timeout(record, network=method != 'on_send_message_hook')), True
        except (Exception, execution.PluginTimeoutError):
            record.logger.exception('%s failed', method)
            return None, False

    def _tl_module(self):
        if any(record.platform == 'exteragram' for record in self._manager.loaded_records()):
            from onegram import tl
            return tl
        from onegram_sdk.telegram import native_tl
        return native_tl

    def dispatch_request(self, account, payload):
        tl = self._tl_module()
        entries = self._requests
        if not entries and not self._sdk_requests:
            return None
        request = tl.deserialize_request(payload, exception=False)
        if request is None or contains_protected_data(request):
            return None
        targets = entries.get(request.constructor & 0xffffffff, ())
        if not targets and request.constructor & 0xffffffff not in self._sdk_requests:
            return None
        name = type(request).__name__
        current = request
        called = False
        final = False
        for record in targets:
            result, ok = self._call(record, account, 'pre_request_hook', (name, account, current))
            if not ok:
                continue
            called = True
            strategy, replacement = _read_result(record, result, 'request')
            if strategy == 'CANCEL':
                return (ACTION_CANCEL, None)
            if replacement is not None:
                current = replacement
            if strategy == 'MODIFY_FINAL':
                final = True
                break
        if not final:
            current, sdk_called, cancelled = self._sdk_dispatch('request', account, current)
            if cancelled:
                return (ACTION_CANCEL, None)
            called = called or sdk_called
        if not called:
            return None
        try:
            data = current.toByteArray()
        except Exception as error:
            sink.write(6, 'pysdk', 'Unable to serialize modified request %s: %s' % (name, error))
            return None
        if data != bytes(payload):
            return (ACTION_REPLACE, data)
        return None

    def _wants_updates_payload(self, data):
        if data is None or len(data) < 4:
            return False
        constructor = int.from_bytes(data[:4], 'little')
        if constructor not in self._container_ids:
            return False
        if constructor in self._containers or constructor in self._observed_containers:
            return True
        return any(marker in data for marker in self._update_markers)

    def _notify_observers(self, account, updates):
        containers = self._observed_containers
        observers = self._observed_updates
        if not containers and not observers:
            return
        delivered = {}
        order = []

        def deliver(callback, item):
            key = id(callback)
            if key not in delivered:
                delivered[key] = (callback, [])
                order.append(key)
            delivered[key][1].append(item)
        for callback in containers.get(updates.constructor & 0xffffffff, ()):
            deliver(callback, updates)
        inner = getattr(updates, 'updates', None)
        items = list(inner) if inner is not None else []
        single = getattr(updates, 'update', None)
        if single is not None and hasattr(single, 'constructor'):
            items.append(single)
        for update in items:
            for callback in observers.get(getattr(update, 'constructor', 0) & 0xffffffff, ()):
                deliver(callback, update)
        for key in order:
            callback, matched = delivered[key]
            try:
                callback(account, updates, matched)
            except (Exception, execution.PluginTimeoutError):
                sink.report_exception('Update observer')

    def dispatch_response(self, account, request_payload, data, error_code, error_text):
        request_entries = self._requests
        updates_wanted = self._wants_updates_payload(data)
        observed_requests = self._observed_requests
        if not request_entries and not updates_wanted and not observed_requests and not self._sdk_responses:
            return None
        tl = self._tl_module()
        request = tl.deserialize_request(request_payload, exception=False)
        if request is None or contains_protected_data(request):
            return None
        targets = request_entries.get(request.constructor & 0xffffffff, ())
        watchers = observed_requests.get(request.constructor & 0xffffffff, ())
        if not targets and not watchers and request.constructor & 0xffffffff not in self._sdk_responses and not updates_wanted:
            return None
        name = type(request).__name__
        response = None
        if data is not None:
            try:
                response = tl.deserialize_response(request, data)
            except Exception as error:
                sink.write(5, 'pysdk', 'Unable to decode response for %s: %s' % (name, error))
                return None
        if contains_protected_data(response):
            return None
        error = tl.make_error(error_code, error_text) if error_text is not None else None
        current = response
        called = False
        final = False
        for record in targets:
            result, ok = self._call(record, account, 'post_request_hook', (name, account, current, error))
            if not ok:
                continue
            called = True
            strategy, replacement = _read_result(record, result, 'response')
            if strategy == 'CANCEL':
                return (ACTION_CANCEL, None, 0, None)
            if replacement is not None:
                current = replacement
            if strategy == 'MODIFY_FINAL':
                final = True
                break
        if not final:
            current, sdk_called, cancelled = self._sdk_dispatch('response', account, request, current, error)
            if cancelled:
                return (ACTION_CANCEL, None, 0, None)
            called = called or sdk_called
        if updates_wanted and current is not None and getattr(type(current), '_tl_type', None) == 'Updates':
            replacement, touched = self._process_updates(account, current, cancellable=False)
            called = called or touched
            if replacement is not None:
                current = replacement
            self._notify_observers(account, current)
        if current is not None:
            for watcher in watchers:
                try:
                    watcher(account, request, current)
                except (Exception, execution.PluginTimeoutError):
                    sink.report_exception('Response observer')
        if not called or current is None:
            return None
        try:
            encoded = current.toByteArray()
        except Exception as failure:
            sink.write(6, 'pysdk', 'Unable to serialize modified response for %s: %s' % (name, failure))
            return None
        if data is None or encoded != bytes(data):
            return (ACTION_REPLACE, encoded, 0, None)
        return None

    def dispatch_updates(self, account, data):
        if not self._wants_updates_payload(data):
            return None
        tl = self._tl_module()
        try:
            updates = tl.deserialize(data, exception=True)
        except Exception as error:
            sink.write(5, 'pysdk', 'Unable to decode updates: %s' % error)
            return None
        if updates is None or contains_protected_data(updates):
            return None
        replacement, called = self._process_updates(account, updates, cancellable=True)
        if replacement is _CANCELLED:
            return (ACTION_CANCEL, None)
        self._notify_observers(account, replacement)
        if not called:
            return None
        try:
            encoded = replacement.toByteArray()
        except Exception as error:
            sink.write(6, 'pysdk', 'Unable to serialize modified updates: %s' % error)
            return None
        if encoded != bytes(data):
            return (ACTION_REPLACE, encoded)
        return None

    def _process_updates(self, account, updates, cancellable):
        container_entries = self._containers
        update_entries = self._updates
        called = False
        container_name = type(updates).__name__
        for record in container_entries.get(updates.constructor & 0xffffffff, ()):
            result, ok = self._call(record, account, 'on_updates_hook', (container_name, account, updates))
            if not ok:
                continue
            called = True
            strategy, replacement = _read_result(record, result, 'updates')
            if strategy == 'CANCEL':
                if cancellable:
                    return _CANCELLED, True
                record.logger.warning('Cancelling the updates of a request response is not supported; the updates were kept')
                continue
            if replacement is not None:
                updates = replacement
            if strategy == 'MODIFY_FINAL':
                break
        if update_entries:
            inner = getattr(updates, 'updates', None)
            if hasattr(inner, 'objects'):
                inner = inner.objects
            if isinstance(inner, list):
                kept = []
                for update in list(inner):
                    replacement, touched = self._dispatch_update(account, update, update_entries)
                    called = called or touched
                    if replacement is not None:
                        kept.append(replacement)
                if len(kept) != len(inner) or any(left is not right for left, right in zip(kept, inner)):
                    del inner[:]
                    inner.extend(kept)
            single = getattr(updates, 'update', None)
            if single is not None and hasattr(single, 'constructor'):
                replacement, touched = self._dispatch_update(account, single, update_entries)
                called = called or touched
                if replacement is None:
                    if cancellable:
                        return _CANCELLED, True
                else:
                    updates.update = replacement
        return updates, called

    def _dispatch_update(self, account, update, entries):
        targets = entries.get(getattr(update, 'constructor', 0) & 0xffffffff)
        if not targets:
            return update, False
        name = type(update).__name__
        current = update
        called = False
        for record in targets:
            result, ok = self._call(record, account, 'on_update_hook', (name, account, current))
            if not ok:
                continue
            called = True
            strategy, replacement = _read_result(record, result, 'update')
            if strategy == 'CANCEL':
                return None, True
            if replacement is not None:
                current = replacement
            if strategy == 'MODIFY_FINAL':
                break
        return current, called

    def dispatch_send_message(self, account, parameters):
        targets = self._send_entries
        from onegram_sdk.ui import _input
        if not targets and not self._sdk_send and not _input._has_processors():
            return None
        snapshot = dict(parameters)
        encoded = dict(parameters)
        called = False
        for record, match, callback in self._sdk_send:
            passed = dict(encoded)
            replacement, ok = self._sdk_call(record, callback, account, (passed,))
            if not ok:
                continue
            try:
                cancelled = getattr(replacement, '_onegram_sdk_cancel', False)
            except (Exception, execution.PluginTimeoutError):
                record.logger.exception('Invalid SDK send hook result')
                continue
            called = True
            if cancelled:
                return (ACTION_CANCEL, None)
            encoded = replacement if isinstance(replacement, dict) else passed
        if encoded.get('kind') == 'text' and isinstance(encoded.get('message'), str) and _input._has_processors():
            try:
                with scope.account(account):
                    text, consumed = _input._process_outgoing(encoded['message'])
            except Exception:
                sink.report_exception('SDK outgoing text')
            else:
                if consumed:
                    return (ACTION_CANCEL, None)
                if text != encoded['message']:
                    encoded['message'] = text
                    encoded['entities'] = []
                    called = True
        if targets:
            from onegram import send_params
            current = send_params.from_native(encoded)
            for record in targets:
                result, ok = self._call(record, account, 'on_send_message_hook', (account, current))
                if not ok:
                    continue
                called = True
                strategy, replacement = _read_result(record, result, 'params')
                if strategy == 'CANCEL':
                    return (ACTION_CANCEL, None)
                if replacement is not None:
                    current = replacement
                if strategy == 'MODIFY_FINAL':
                    break
            encoded = send_params.to_native(current)
        if not called:
            return None
        if encoded != snapshot:
            return (ACTION_REPLACE, encoded)
        return None
