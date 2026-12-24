import inspect
import os
import threading

from onegram import jcollections, jvm, lifecycle, scope, sink
from onegram.emulation import java_io, java_lang
from onegram.emulation.android_os import Bundle, Parcelable, UserHandle
from onegram.emulation.android_os_extra import ParcelFileDescriptor
from onegram.emulation.android_util_misc import AndroidException
from onegram.emulation.java_lang_core import AutoCloseable, Long
from onegram.jvm import JavaObject, java_class, java_interface

_TAG = 'ContentResolver'


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _uri():
    from onegram.emulation.android_net import Uri
    return Uri


def _string(value):
    return None if value is None else jcollections.jstr(value)


def _require(value, name):
    if value is None:
        raise _exc('java.lang.NullPointerException', name)
    return value


def _warn(tag, message):
    sink.write(5, tag, message)


def _positional_range(function):
    try:
        signature = inspect.signature(function)
    except (TypeError, ValueError):
        return None
    minimum = maximum = 0
    for parameter in signature.parameters.values():
        if parameter.kind == parameter.VAR_POSITIONAL:
            return minimum, None
        if parameter.kind in (parameter.POSITIONAL_ONLY, parameter.POSITIONAL_OR_KEYWORD):
            maximum += 1
            if parameter.default is parameter.empty:
                minimum += 1
    return minimum, maximum


def _accepts(function, count):
    bounds = _positional_range(function)
    if bounds is None:
        return True
    minimum, maximum = bounds
    return count >= minimum and (maximum is None or count <= maximum)


def _invoke_variant(target, name, *candidates):
    function = getattr(target, name)
    for arguments in candidates:
        if _accepts(function, len(arguments)):
            return function(*arguments)
    return function(*candidates[-1])


def _overrides(instance, name, base):
    function = getattr(type(instance), name, None)
    return function is not None and function is not getattr(base, name)


def compare_mime_types(concrete_type, desired_type):
    if concrete_type is None or desired_type is None:
        return False
    concrete_type = str(concrete_type)
    desired_type = str(desired_type)
    length = len(desired_type)
    if length == 3 and desired_type == '*/*':
        return True
    slash = desired_type.find('/')
    if slash > 0:
        if length == slash + 2 and desired_type[slash + 1] == '*':
            if concrete_type[:slash + 1] == desired_type[:slash + 1]:
                return True
        elif desired_type == concrete_type:
            return True
    return False


@java_class('android.content.OperationApplicationException')
class OperationApplicationException(AndroidException):
    java_name = 'android.content.OperationApplicationException'

    def __init__(self, *arguments):
        number = 0
        if arguments and isinstance(arguments[-1], int) and not isinstance(arguments[-1], bool):
            number = int(arguments[-1])
            arguments = arguments[:-1]
        AndroidException.__init__(self, *arguments)
        self._number_successful = number

    def getNumSuccessfulYieldPoints(self):
        return self._number_successful


@java_class('android.content.pm.ProviderInfo')
class ProviderInfo(Parcelable):
    FLAG_SINGLE_USER = 0x40000000

    def __init__(self, original=None):
        self.authority = None if original is None else original.authority
        self.name = None if original is None else original.name
        self.packageName = None if original is None else original.packageName
        self.readPermission = None if original is None else original.readPermission
        self.writePermission = None if original is None else original.writePermission
        self.grantUriPermissions = False if original is None else original.grantUriPermissions
        self.forceUriPermissions = False if original is None else original.forceUriPermissions
        self.uriPermissionPatterns = None if original is None else original.uriPermissionPatterns
        self.pathPermissions = None if original is None else original.pathPermissions
        self.multiprocess = False if original is None else original.multiprocess
        self.initOrder = 0 if original is None else original.initOrder
        self.flags = 0 if original is None else original.flags
        self.isSyncable = False if original is None else original.isSyncable
        self.exported = False if original is None else original.exported
        self.enabled = True if original is None else original.enabled

    def describeContents(self):
        return 0

    def toString(self):
        return 'ContentProviderInfo{name=%s className=%s}' % (self.authority, self.name)


@java_class('android.content.res.AssetFileDescriptor')
class AssetFileDescriptor(Parcelable, java_io.Closeable):
    UNKNOWN_LENGTH = -1

    def __init__(self, descriptor, start_offset, length, extras=None):
        if descriptor is None:
            raise _exc('java.lang.IllegalArgumentException', 'fd must not be null')
        start_offset = int(start_offset)
        length = int(length)
        if length < 0 and start_offset != 0:
            raise _exc('java.lang.IllegalArgumentException', 'startOffset must be 0 when using UNKNOWN_LENGTH')
        self._descriptor = descriptor
        self._start_offset = start_offset
        self._length = length
        self._extras = extras

    def getParcelFileDescriptor(self):
        return self._descriptor

    def getFileDescriptor(self):
        return self._descriptor.getFileDescriptor()

    def getStartOffset(self):
        return self._start_offset

    def getExtras(self):
        return self._extras

    def getLength(self):
        if self._length >= 0:
            return self._length
        size = self._descriptor.getStatSize()
        return size if size >= 0 else AssetFileDescriptor.UNKNOWN_LENGTH

    def getDeclaredLength(self):
        return self._length

    def close(self):
        self._descriptor.close()

    def createInputStream(self):
        if self._length < 0:
            return ParcelFileDescriptor.AutoCloseInputStream(self._descriptor)
        return AssetFileDescriptor.AutoCloseInputStream(self)

    def createOutputStream(self):
        if self._length < 0:
            return ParcelFileDescriptor.AutoCloseOutputStream(self._descriptor)
        return AssetFileDescriptor.AutoCloseOutputStream(self)

    def describeContents(self):
        return self._descriptor.describeContents()

    def writeToParcel(self, out, flags):
        self._descriptor.writeToParcel(out, flags)
        out.writeLong(self._start_offset)
        out.writeLong(self._length)
        if self._extras is not None:
            out.writeInt(1)
            out.writeBundle(self._extras)
        else:
            out.writeInt(0)

    def toString(self):
        return '{AssetFileDescriptor: %s start=%d len=%d}' % (self._descriptor.toString(), self._start_offset, self._length)

    @java_class('android.content.res.AssetFileDescriptor$AutoCloseInputStream')
    class AutoCloseInputStream(ParcelFileDescriptor.AutoCloseInputStream):
        def __init__(self, descriptor):
            ParcelFileDescriptor.AutoCloseInputStream.__init__(self, descriptor.getParcelFileDescriptor())
            os.lseek(descriptor.getFileDescriptor().fileno(), descriptor.getStartOffset(), os.SEEK_SET)
            self._handle.seek(descriptor.getStartOffset())
            self._remaining = descriptor.getLength()

        def available(self):
            available = ParcelFileDescriptor.AutoCloseInputStream.available(self)
            return available if self._remaining < 0 else min(available, self._remaining)

        def read(self, *arguments):
            if not arguments:
                if self._remaining == 0:
                    return -1
                value = ParcelFileDescriptor.AutoCloseInputStream.read(self)
                if value >= 0 and self._remaining > 0:
                    self._remaining -= 1
                return value
            buffer = arguments[0]
            offset = int(arguments[1]) if len(arguments) > 1 else 0
            count = int(arguments[2]) if len(arguments) > 2 else len(buffer)
            if self._remaining == 0:
                return -1
            if 0 <= self._remaining < count:
                count = self._remaining
            result = ParcelFileDescriptor.AutoCloseInputStream.read(self, buffer, offset, count)
            if result >= 0 and self._remaining > 0:
                self._remaining -= result
            return result

        def skip(self, count):
            count = int(count)
            if self._remaining == 0:
                return -1
            if 0 <= self._remaining < count:
                count = self._remaining
            result = ParcelFileDescriptor.AutoCloseInputStream.skip(self, count)
            if result >= 0 and self._remaining > 0:
                self._remaining -= result
            return result

        def markSupported(self):
            return False

    @java_class('android.content.res.AssetFileDescriptor$AutoCloseOutputStream')
    class AutoCloseOutputStream(ParcelFileDescriptor.AutoCloseOutputStream):
        def __init__(self, descriptor):
            ParcelFileDescriptor.AutoCloseOutputStream.__init__(self, descriptor.getParcelFileDescriptor())
            if os.lseek(descriptor.getFileDescriptor().fileno(), descriptor.getStartOffset(), os.SEEK_SET) < 0:
                raise java_io.IOException('Unable to seek')
            self._handle.seek(descriptor.getStartOffset())
            self._remaining = descriptor.getLength()

        def write(self, *arguments):
            if len(arguments) == 1 and isinstance(arguments[0], int):
                if self._remaining >= 0:
                    if self._remaining == 0:
                        return
                    ParcelFileDescriptor.AutoCloseOutputStream.write(self, arguments[0])
                    self._remaining -= 1
                    return
                ParcelFileDescriptor.AutoCloseOutputStream.write(self, arguments[0])
                return
            buffer = arguments[0]
            offset = int(arguments[1]) if len(arguments) > 1 else 0
            count = int(arguments[2]) if len(arguments) > 2 else len(buffer)
            if self._remaining >= 0:
                if self._remaining == 0:
                    return
                if count > self._remaining:
                    count = self._remaining
                ParcelFileDescriptor.AutoCloseOutputStream.write(self, buffer, offset, count)
                self._remaining -= count
                return
            ParcelFileDescriptor.AutoCloseOutputStream.write(self, buffer, offset, count)


class ClosingParcelFileDescriptor(ParcelFileDescriptor):
    def __init__(self, descriptor, listener):
        ParcelFileDescriptor.__init__(self, descriptor)
        self._close_listener = listener

    def close(self):
        closed = self._closed
        ParcelFileDescriptor.close(self)
        if not closed and self._close_listener is not None:
            listener, self._close_listener = self._close_listener, None
            try:
                listener(None)
            except Exception:
                sink.report_exception('ParcelFileDescriptor close listener')


@java_class('android.database.ContentObserver')
class ContentObserver(JavaObject):
    def __init__(self, handler=None):
        self._handler = handler
        self._executor = None

    def deliverSelfNotifications(self):
        return False

    def onChange(self, self_change, *arguments):
        pass

    def dispatchChange(self, self_change, *arguments):
        uris = None
        flags = 0
        user_id = UserHandle.myUserId()
        if arguments:
            first = arguments[0]
            uris = list(_iterate(first)) if _is_collection(first) else [first]
            if len(arguments) > 1:
                flags = int(arguments[1])
            if len(arguments) > 2:
                user_id = int(arguments[2])
        else:
            uris = [None]
        self._dispatch(bool(self_change), uris, flags, user_id)

    def _dispatch(self, self_change, uris, flags, user_id):
        if self._handler is None and self._executor is None:
            _deliver(self, self_change, uris, flags, user_id)
            return
        task = lambda: _deliver(self, self_change, uris, flags, user_id)
        if self._executor is not None:
            self._executor.execute(task)
        else:
            self._handler.post(task)


def _is_collection(value):
    if value is None or isinstance(value, (str, bytes)):
        return False
    from onegram.emulation.android_net import Uri
    if isinstance(value, Uri):
        return False
    return isinstance(value, (list, tuple, set, frozenset)) or callable(getattr(value, 'iterator', None))


def _iterate(value):
    if isinstance(value, (list, tuple, set, frozenset)):
        return list(value)
    iterator = value.iterator()
    items = []
    while iterator.hasNext():
        items.append(iterator.next())
    return items


def _deliver_single(observer, self_change, uri, flags):
    function = observer.onChange
    if type(observer).onChange is ContentObserver.onChange:
        return
    bounds = _positional_range(function)
    if bounds is None or bounds[1] is None:
        function(self_change, uri)
        return
    minimum, maximum = bounds
    if maximum >= 3 and minimum <= 3:
        function(self_change, uri, flags)
    elif minimum <= 2 <= maximum:
        function(self_change, uri)
    else:
        function(self_change)


def _deliver(observer, self_change, uris, flags, user_id):
    if type(observer).onChange is ContentObserver.onChange:
        return
    function = observer.onChange
    bounds = _positional_range(function)
    if bounds is not None and bounds[1] is not None and bounds[0] <= 4 <= bounds[1]:
        from onegram.jcollections import ArrayList
        function(self_change, ArrayList(uris), flags, UserHandle.of(user_id))
        return
    for uri in uris:
        _deliver_single(observer, self_change, uri, flags)


class _ObserverEntry(object):
    __slots__ = ('observer', 'notify_for_descendants', 'user_handle', 'owner')

    def __init__(self, observer, notify_for_descendants, user_handle, owner):
        self.observer = observer
        self.notify_for_descendants = notify_for_descendants
        self.user_handle = user_handle
        self.owner = owner


def _count_segments(uri):
    return 0 if uri is None else uri.getPathSegments().size() + 1


def _segment(uri, index):
    if uri is None:
        return None
    if index == 0:
        return uri.getAuthority()
    return uri.getPathSegments().get(index - 1)


class _ObserverNode(object):
    def __init__(self, name):
        self.name = name
        self.children = []
        self.observers = []

    def add(self, uri, index, entry):
        if index == _count_segments(uri):
            self.observers.append(entry)
            return
        segment = _segment(uri, index)
        if segment is None:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid Uri (%s) used for observer' % uri.toString())
        for child in self.children:
            if child.name == segment:
                child.add(uri, index + 1, entry)
                return
        child = _ObserverNode(segment)
        self.children.append(child)
        child.add(uri, index + 1, entry)

    def remove(self, predicate):
        index = 0
        while index < len(self.children):
            if self.children[index].remove(predicate):
                del self.children[index]
                continue
            index += 1
        self.observers = [entry for entry in self.observers if not predicate(entry)]
        return not self.children and not self.observers

    def collect(self, uri, index, origin, wants_self, flags, target_user, collector):
        segment = None
        count = _count_segments(uri)
        if index >= count:
            self._collect_mine(uri, True, origin, wants_self, flags, target_user, collector)
        else:
            segment = _segment(uri, index)
            self._collect_mine(uri, False, origin, wants_self, flags, target_user, collector)
        for child in list(self.children):
            if segment is None or child.name == segment:
                child.collect(uri, index + 1, origin, wants_self, flags, target_user, collector)
                if segment is not None:
                    break

    def _collect_mine(self, uri, leaf, origin, wants_self, flags, target_user, collector):
        for entry in list(self.observers):
            self_change = entry.observer is origin
            if self_change and not wants_self:
                continue
            if not (target_user == UserHandle.USER_ALL or entry.user_handle == UserHandle.USER_ALL or target_user == entry.user_handle):
                continue
            if leaf:
                if flags & ContentResolver.NOTIFY_SKIP_NOTIFY_FOR_DESCENDANTS and entry.notify_for_descendants:
                    continue
            elif not entry.notify_for_descendants:
                continue
            collector.append((entry, self_change, uri))


_observer_lock = threading.RLock()
_observer_root = _ObserverNode('')


def _register_observer(uri, notify_for_descendants, observer, user_handle):
    entry = _ObserverEntry(observer, bool(notify_for_descendants), int(user_handle), scope.capture())
    with _observer_lock:
        _observer_root.add(uri, 0, entry)


def _unregister_observer(observer):
    with _observer_lock:
        _observer_root.remove(lambda entry: entry.observer is observer)


@lifecycle.on_release
def _release_observers(record):
    with _observer_lock:
        _observer_root.remove(lambda entry: lifecycle.owned_by(entry.owner, record))


def _notify(uris, origin, wants_self, flags, user_handle):
    collected = []
    with _observer_lock:
        for uri in uris:
            _observer_root.collect(uri, 0, origin, wants_self, flags, user_handle, collected)
    grouped = {}
    order = []
    for entry, self_change, uri in collected:
        key = (id(entry.observer), self_change)
        if key not in grouped:
            grouped[key] = (entry, self_change, [])
            order.append(key)
        if uri not in grouped[key][2]:
            grouped[key][2].append(uri)
    for key in order:
        entry, self_change, targets = grouped[key]
        try:
            entry.owner.copy().run(entry.observer._dispatch if isinstance(entry.observer, ContentObserver) else _foreign_dispatch(entry.observer),
                                   self_change, targets, flags, UserHandle.myUserId() if user_handle == UserHandle.USER_ALL else user_handle)
        except Exception:
            sink.report_exception('ContentObserver.dispatchChange')


def _foreign_dispatch(observer):
    def dispatch(self_change, uris, flags, user_id):
        for uri in uris:
            observer.dispatchChange(self_change, uri)
    return dispatch


_registry_lock = threading.RLock()
_registry = {}
_factories = {}


class _ProviderRecord(object):
    __slots__ = ('authority', 'factory', 'instance', 'info', 'owner', 'acquisitions')

    def __init__(self, authority, factory, info, owner):
        self.authority = authority
        self.factory = factory
        self.instance = None
        self.info = info
        self.owner = owner
        self.acquisitions = 0


def install_provider(authorities, factory, name=None, exported=False, grant_uri_permissions=False):
    from onegram.emulation import telegram_core
    info = ProviderInfo()
    info.authority = str(authorities)
    info.name = name
    info.packageName = telegram_core.application_context().getPackageName()
    info.exported = bool(exported)
    info.grantUriPermissions = bool(grant_uri_permissions)
    owner = scope.current_plugin()
    with _registry_lock:
        for authority in str(authorities).split(';'):
            _registry[authority] = _ProviderRecord(authority, factory, info, owner)
    return info


def register_factory(predicate, factory):
    with _registry_lock:
        _factories[predicate] = factory


def uninstall_provider(authority):
    with _registry_lock:
        record = _registry.pop(str(authority), None)
    if record is not None and record.instance is not None:
        record.instance.shutdown()


@lifecycle.on_release
def _release_providers(record):
    with _registry_lock:
        owned = [authority for authority, provider in _registry.items() if provider.owner is record and record is not None]
    for authority in owned:
        uninstall_provider(authority)


def _builtin(authority):
    from onegram.emulation import telegram_core
    if authority == 'settings':
        from onegram.emulation import android_provider
        return android_provider.SettingsProvider, 'com.android.providers.settings.SettingsProvider'
    if authority == 'media':
        from onegram.emulation import android_provider_media
        return android_provider_media.MediaProvider, 'com.android.providers.media.MediaProvider'
    package = telegram_core.application_context().getPackageName()
    if authority == package + '.provider':
        return _TelegramFileProvider, 'androidx.core.content.FileProvider'
    with _registry_lock:
        factories = list(_factories.items())
    for predicate, factory in factories:
        if predicate(authority):
            return factory, None
    return None


def provider_for(authority):
    if authority is None:
        return None
    authority = str(authority)
    if '@' in authority:
        authority = authority.rpartition('@')[2]
    with _registry_lock:
        record = _registry.get(authority)
        if record is None:
            builtin = _builtin(authority)
            if builtin is None:
                return None
            factory, name = builtin
            info = ProviderInfo()
            info.authority = authority
            info.name = name
            from onegram.emulation import telegram_core
            info.packageName = telegram_core.application_context().getPackageName()
            record = _ProviderRecord(authority, factory, info, None)
            _registry[authority] = record
        if record.instance is None:
            from onegram.emulation import telegram_core
            instance = record.factory()
            instance.attachInfo(telegram_core.application_context(), record.info)
            record.instance = instance
        return record.instance


@java_interface('android.content.ContentInterface')
class ContentInterface(JavaObject):
    pass


@java_class('android.content.ContentProvider')
class ContentProvider(ContentInterface):
    def __init__(self, *arguments):
        self._context = None
        self._authority = None
        self._authorities = None
        self._read_permission = None
        self._write_permission = None
        self._path_permissions = None
        self._exported = False
        self._no_perms = False
        self._single_user = False
        self._calling_package = threading.local()
        if len(arguments) == 4:
            self._context = arguments[0]
            self._read_permission = arguments[1]
            self._write_permission = arguments[2]
            self._path_permissions = arguments[3]

    def _state(self):
        if '_calling_package' not in self.__dict__:
            ContentProvider.__init__(self)

    def attachInfo(self, context, info):
        self._state()
        if self._context is None:
            self._context = context
            if info is not None:
                self.setReadPermission(info.readPermission)
                self.setWritePermission(info.writePermission)
                self.setPathPermissions(info.pathPermissions)
                self._exported = info.exported
                self._single_user = bool(info.flags & ProviderInfo.FLAG_SINGLE_USER)
                self.setAuthorities(info.authority)
            self.onCreate()

    def getContext(self):
        self._state()
        return self._context

    def requireContext(self):
        context = self.getContext()
        if context is None:
            raise _exc('java.lang.IllegalStateException', 'Cannot find context from the provider.')
        return context

    def getCallingPackage(self):
        self._state()
        return getattr(self._calling_package, 'value', None)

    def getCallingPackageUnchecked(self):
        return self.getCallingPackage()

    def getCallingAttributionTag(self):
        return None

    def getCallingFeatureId(self):
        return None

    def getCallingAttributionSource(self):
        return None

    def onCallingPackageChanged(self):
        pass

    def clearCallingIdentity(self):
        self._state()
        token = ContentProvider.CallingIdentity(getattr(self._calling_package, 'value', None))
        self._calling_package.value = None
        return token

    def restoreCallingIdentity(self, identity):
        self._state()
        self._calling_package.value = identity._package

    def _with_caller(self, package):
        self._state()
        return _CallerScope(self, package)

    def setAuthorities(self, authorities):
        self._state()
        if authorities is not None:
            authorities = str(authorities)
            if ';' in authorities:
                self._authority = None
                self._authorities = authorities.split(';')
            else:
                self._authority = authorities
                self._authorities = None

    def matchesOurAuthorities(self, authority):
        self._state()
        if self._authority is not None:
            return self._authority == authority
        return self._authorities is not None and authority in self._authorities

    def setReadPermission(self, permission):
        self._state()
        self._read_permission = permission

    def getReadPermission(self):
        self._state()
        return self._read_permission

    def setWritePermission(self, permission):
        self._state()
        self._write_permission = permission

    def getWritePermission(self):
        self._state()
        return self._write_permission

    def setPathPermissions(self, permissions):
        self._state()
        self._path_permissions = permissions

    def getPathPermissions(self):
        self._state()
        return self._path_permissions

    def setAppOps(self, read_op, write_op):
        pass

    def getAppOpsManager(self):
        return None

    def setTransportLoggingEnabled(self, enabled):
        pass

    def onCreate(self):
        raise java_lang.AbstractMethodError('android.content.ContentProvider.onCreate()')

    def onConfigurationChanged(self, configuration):
        pass

    def onLowMemory(self):
        pass

    def onTrimMemory(self, level):
        pass

    def query(self, uri, projection, *arguments):
        if len(arguments) == 2:
            query_arguments, signal = arguments
            if query_arguments is None:
                query_arguments = Bundle()
            sort = query_arguments.getString(ContentResolver.QUERY_ARG_SQL_SORT_ORDER)
            if sort is None and query_arguments.containsKey(ContentResolver.QUERY_ARG_SORT_COLUMNS):
                sort = ContentResolver.createSqlSortClause(query_arguments)
            selection = query_arguments.getString(ContentResolver.QUERY_ARG_SQL_SELECTION)
            selection_arguments = query_arguments.getStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS)
            return _invoke_variant(self, 'query', (uri, projection, selection, selection_arguments, sort, signal),
                                   (uri, projection, selection, selection_arguments, sort))
        if len(arguments) == 4:
            return _invoke_variant(self, 'query', (uri, projection) + tuple(arguments[:3]))
        raise java_lang.AbstractMethodError('android.content.ContentProvider.query(Uri, String[], String, String[], String)')

    def getType(self, uri):
        raise java_lang.AbstractMethodError('android.content.ContentProvider.getType(Uri)')

    def getTypeAnonymous(self, uri):
        return self.getType(uri)

    def canonicalize(self, uri):
        return None

    def uncanonicalize(self, uri):
        return uri

    def refresh(self, uri, extras, signal):
        return False

    def checkUriPermission(self, uri, uid, mode_flags):
        from onegram.emulation.android_content import PackageManager
        return PackageManager.PERMISSION_DENIED

    def insert(self, uri, values, *extras):
        if extras:
            return _invoke_variant(self, 'insert', (uri, values))
        raise java_lang.AbstractMethodError('android.content.ContentProvider.insert(Uri, ContentValues)')

    def bulkInsert(self, uri, values):
        count = 0
        for value in values:
            if _invoke_variant(self, 'insert', (uri, value, None), (uri, value)) is not None:
                count += 1
        return count

    def delete(self, uri, *arguments):
        if len(arguments) == 1:
            extras = arguments[0]
            selection = extras.getString(ContentResolver.QUERY_ARG_SQL_SELECTION) if extras is not None else None
            selection_arguments = extras.getStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS) if extras is not None else None
            return _invoke_variant(self, 'delete', (uri, selection, selection_arguments))
        raise java_lang.AbstractMethodError('android.content.ContentProvider.delete(Uri, String, String[])')

    def update(self, uri, values, *arguments):
        if len(arguments) == 1:
            extras = arguments[0]
            selection = extras.getString(ContentResolver.QUERY_ARG_SQL_SELECTION) if extras is not None else None
            selection_arguments = extras.getStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS) if extras is not None else None
            return _invoke_variant(self, 'update', (uri, values, selection, selection_arguments))
        raise java_lang.AbstractMethodError('android.content.ContentProvider.update(Uri, ContentValues, String, String[])')

    def openFile(self, uri, mode, *signal):
        if signal:
            return _invoke_variant(self, 'openFile', (uri, mode))
        raise java_io.FileNotFoundException('No files supported by provider at ' + uri.toString())

    def openAssetFile(self, uri, mode, *signal):
        if signal:
            return _invoke_variant(self, 'openAssetFile', (uri, mode))
        descriptor = _invoke_variant(self, 'openFile', (uri, mode))
        return AssetFileDescriptor(descriptor, 0, -1) if descriptor is not None else None

    def openFileHelper(self, uri, mode):
        cursor = _invoke_variant(self, 'query', (uri, jvm.array_type('java.lang.String')(['_data']), None, None, None))
        count = cursor.getCount() if cursor is not None else 0
        if count != 1:
            if cursor is not None:
                cursor.close()
            if count == 0:
                raise java_io.FileNotFoundException('No entry for ' + uri.toString())
            raise java_io.FileNotFoundException('Multiple items at ' + uri.toString())
        cursor.moveToFirst()
        index = cursor.getColumnIndex('_data')
        path = cursor.getString(index) if index >= 0 else None
        cursor.close()
        if path is None:
            raise java_io.FileNotFoundException('Column _data not found.')
        return ParcelFileDescriptor.open(java_io.File(path), ParcelFileDescriptor.parseMode(mode))

    def getStreamTypes(self, uri, mime_type_filter):
        return None

    def openTypedAssetFile(self, uri, mime_type_filter, options, *signal):
        if signal:
            return _invoke_variant(self, 'openTypedAssetFile', (uri, mime_type_filter, options))
        if mime_type_filter == '*/*':
            return _invoke_variant(self, 'openAssetFile', (uri, 'r'))
        base_type = self.getType(uri)
        if base_type is not None and compare_mime_types(base_type, mime_type_filter):
            return _invoke_variant(self, 'openAssetFile', (uri, 'r'))
        raise java_io.FileNotFoundException("Can't open %s as type %s" % (uri.toString(), mime_type_filter))

    def openPipeHelper(self, uri, mime_type, options, arguments, writer):
        pipe = ParcelFileDescriptor.createPipe()
        reader, sink_side = pipe[0], pipe[1]

        def run():
            try:
                writer.writeDataToPipe(sink_side, uri, mime_type, options, arguments)
            finally:
                sink_side.close()
        thread = threading.Thread(target=scope.capture().run, args=(run,), name='ContentProvider.openPipeHelper', daemon=True)
        thread.start()
        return reader

    def isTemporary(self):
        return False

    def getIContentProvider(self):
        return self

    def call(self, *arguments):
        if len(arguments) == 4:
            return _invoke_variant(self, 'call', tuple(arguments[1:]))
        return None

    def applyBatch(self, *arguments):
        operations = arguments[-1]
        items = list(_iterate(operations)) if _is_collection(operations) else list(operations)
        results = [None] * len(items)
        for index, operation in enumerate(items):
            results[index] = operation.apply(self, results, index)
        return jvm.array_type(ContentProviderResult)(results)

    def shutdown(self):
        _warn('ContentProvider', 'implement ContentProvider shutdown() to make sure all database connections are gracefully shutdown')

    def dump(self, descriptor, writer, arguments):
        writer.println('nothing to dump')

    @java_class('android.content.ContentProvider$CallingIdentity')
    class CallingIdentity(JavaObject):
        def __init__(self, package):
            self._package = package

    @java_interface('android.content.ContentProvider$PipeDataWriter')
    class PipeDataWriter(JavaObject):
        def writeDataToPipe(self, output, uri, mime_type, options, arguments):
            raise java_lang.AbstractMethodError('writeDataToPipe')


class _CallerScope(object):
    def __init__(self, provider, package):
        self._provider = provider
        self._package = package
        self._previous = None

    def __enter__(self):
        self._previous = getattr(self._provider._calling_package, 'value', None)
        self._provider._calling_package.value = self._package
        return self

    def __exit__(self, kind, value, traceback):
        self._provider._calling_package.value = self._previous
        return False


@java_class('android.content.ContentProviderResult')
class ContentProviderResult(Parcelable):
    def __init__(self, *arguments):
        self.uri = None
        self.count = None
        self.extras = None
        self.exception = None
        if len(arguments) == 1:
            value = arguments[0]
            from onegram.emulation.android_net import Uri
            if isinstance(value, Uri):
                self.uri = value
            elif isinstance(value, Bundle):
                self.extras = value
            elif isinstance(value, BaseException):
                self.exception = value
            elif isinstance(value, ContentProviderResult):
                self.uri, self.count, self.extras, self.exception = value.uri, value.count, value.extras, value.exception
            else:
                self.count = int(value)
        elif len(arguments) == 4:
            self.uri, self.count, self.extras, self.exception = arguments

    def describeContents(self):
        return 0

    def toString(self):
        parts = []
        if self.uri is not None:
            parts.append('uri=' + self.uri.toString())
        if self.count is not None:
            parts.append('count=' + str(self.count))
        if self.extras is not None:
            parts.append('extras=' + self.extras.toString())
        if self.exception is not None:
            parts.append('exception=' + jcollections.jstr(self.exception))
        return 'ContentProviderResult(' + ' '.join(parts) + ')'


@java_class('android.content.ContentProviderOperation')
class ContentProviderOperation(Parcelable):
    TYPE_INSERT = 1
    TYPE_UPDATE = 2
    TYPE_DELETE = 3
    TYPE_ASSERT = 4
    TYPE_CALL = 5

    def __init__(self, builder):
        self._type = builder._type
        self._uri = builder._uri
        self._method = builder._method
        self._arg = builder._arg
        self._values = dict(builder._values) if builder._values is not None else None
        self._extras = dict(builder._extras) if builder._extras is not None else None
        self._selection = builder._selection
        self._selection_arguments = dict(builder._selection_arguments) if builder._selection_arguments is not None else None
        self._expected_count = builder._expected_count
        self._yield_allowed = builder._yield_allowed
        self._exception_allowed = builder._exception_allowed

    @staticmethod
    def newInsert(uri):
        return ContentProviderOperation.Builder(ContentProviderOperation.TYPE_INSERT, uri)

    @staticmethod
    def newUpdate(uri):
        return ContentProviderOperation.Builder(ContentProviderOperation.TYPE_UPDATE, uri)

    @staticmethod
    def newDelete(uri):
        return ContentProviderOperation.Builder(ContentProviderOperation.TYPE_DELETE, uri)

    @staticmethod
    def newAssertQuery(uri):
        return ContentProviderOperation.Builder(ContentProviderOperation.TYPE_ASSERT, uri)

    @staticmethod
    def newCall(uri, method, arg):
        return ContentProviderOperation.Builder(ContentProviderOperation.TYPE_CALL, uri, method, arg)

    def getUri(self):
        return self._uri

    def isYieldAllowed(self):
        return self._yield_allowed

    def isExceptionAllowed(self):
        return self._exception_allowed

    def getType(self):
        return self._type

    def isInsert(self):
        return self._type == ContentProviderOperation.TYPE_INSERT

    def isDelete(self):
        return self._type == ContentProviderOperation.TYPE_DELETE

    def isUpdate(self):
        return self._type == ContentProviderOperation.TYPE_UPDATE

    def isAssertQuery(self):
        return self._type == ContentProviderOperation.TYPE_ASSERT

    def isCall(self):
        return self._type == ContentProviderOperation.TYPE_CALL

    def isWriteOperation(self):
        return self._type in (ContentProviderOperation.TYPE_DELETE, ContentProviderOperation.TYPE_INSERT, ContentProviderOperation.TYPE_UPDATE)

    def isReadOperation(self):
        return self._type == ContentProviderOperation.TYPE_ASSERT

    @staticmethod
    def _resolve(value, results, count):
        if isinstance(value, _BackReference):
            return value.resolve(results, count)
        return value

    def resolveValueBackReferences(self, results, count):
        from onegram.emulation.android_database import ContentValues
        if self._values is None:
            return None
        values = ContentValues()
        for key, value in self._values.items():
            resolved = ContentProviderOperation._resolve(value, results, count)
            if isinstance(value, _BackReference) and value._from_key is None:
                values.put(key, int(resolved))
            else:
                values.put(key, resolved)
        return values

    def resolveExtrasBackReferences(self, results, count):
        if self._extras is None:
            return None
        extras = Bundle()
        for key, value in self._extras.items():
            _bundle_put(extras, key, ContentProviderOperation._resolve(value, results, count))
        return extras

    def resolveSelectionArgsBackReferences(self, results, count):
        if self._selection_arguments is None:
            return None
        size = max(self._selection_arguments.keys()) + 1 if self._selection_arguments else 0
        values = [None] * size
        for index, value in self._selection_arguments.items():
            resolved = ContentProviderOperation._resolve(value, results, count)
            values[index] = None if resolved is None else jcollections.jstr(resolved)
        return jvm.array_type('java.lang.String')(values)

    def apply(self, provider, results, count):
        if self._exception_allowed:
            try:
                return self._apply(provider, results, count)
            except Exception as error:
                return ContentProviderResult(error)
        return self._apply(provider, results, count)

    def _apply(self, provider, results, count):
        values = self.resolveValueBackReferences(results, count)
        extras = self.resolveExtrasBackReferences(results, count)
        if self._selection is not None:
            extras = extras if extras is not None else Bundle()
            extras.putString(ContentResolver.QUERY_ARG_SQL_SELECTION, self._selection)
        if self._selection_arguments is not None:
            extras = extras if extras is not None else Bundle()
            extras.putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, self.resolveSelectionArgsBackReferences(results, count))
        if self._type == ContentProviderOperation.TYPE_INSERT:
            uri = _invoke_variant(provider, 'insert', (self._uri, values, extras), (self._uri, values))
            if uri is not None:
                return ContentProviderResult(uri)
            raise OperationApplicationException('Insert into %s returned no result' % self._uri.toString())
        if self._type == ContentProviderOperation.TYPE_CALL:
            return ContentProviderResult(_invoke_variant(provider, 'call', (self._uri.getAuthority(), self._method, self._arg, extras),
                                                         (self._method, self._arg, extras)))
        if self._type == ContentProviderOperation.TYPE_DELETE:
            number = _invoke_variant(provider, 'delete', (self._uri, extras))
        elif self._type == ContentProviderOperation.TYPE_UPDATE:
            number = _invoke_variant(provider, 'update', (self._uri, values, extras))
        elif self._type == ContentProviderOperation.TYPE_ASSERT:
            projection = None
            if values is not None:
                projection = jvm.array_type('java.lang.String')(list(values.keySet()))
            cursor = _invoke_variant(provider, 'query', (self._uri, projection, extras, None))
            if cursor is None:
                raise _exc('java.lang.NullPointerException', 'Cursor must not be null')
            try:
                number = cursor.getCount()
                if projection is not None:
                    while cursor.moveToNext():
                        for index, column in enumerate(projection):
                            cursor_value = cursor.getString(index)
                            expected = values.getAsString(column)
                            if cursor_value != expected:
                                raise OperationApplicationException('Found value %s when expected %s for column %s' % (cursor_value, expected, column))
            finally:
                cursor.close()
        else:
            raise _exc('java.lang.IllegalStateException', 'bad type, ' + str(self._type))
        if self._expected_count is not None and self._expected_count != number:
            raise OperationApplicationException('Expected %d rows but actual %d' % (self._expected_count, number))
        return ContentProviderResult(number)

    def describeContents(self):
        return 0

    def toString(self):
        parts = ['type=' + {1: 'insert', 2: 'update', 3: 'delete', 4: 'assert', 5: 'call'}.get(self._type, str(self._type)),
                 'uri=' + self._uri.toString()]
        if self._values is not None:
            parts.append('values=' + str(self._values))
        if self._selection is not None:
            parts.append('selection=' + self._selection)
        if self._expected_count is not None:
            parts.append('expectedCount=' + str(self._expected_count))
        if self._yield_allowed:
            parts.append('yieldAllowed=true')
        if self._exception_allowed:
            parts.append('exceptionAllowed=true')
        return 'ContentProviderOperation(' + ' '.join(parts) + ')'

    @java_class('android.content.ContentProviderOperation$Builder')
    class Builder(JavaObject):
        def __init__(self, kind, uri, method=None, arg=None):
            self._type = kind
            self._uri = _require(uri, 'uri')
            self._method = method
            self._arg = arg
            self._values = None
            self._extras = None
            self._selection = None
            self._selection_arguments = None
            self._expected_count = None
            self._yield_allowed = False
            self._exception_allowed = False

        def build(self):
            if self._type == ContentProviderOperation.TYPE_UPDATE and not self._values:
                raise _exc('java.lang.IllegalArgumentException', 'Empty values')
            if self._type == ContentProviderOperation.TYPE_ASSERT and not self._values and self._expected_count is None:
                raise _exc('java.lang.IllegalArgumentException', 'Empty values')
            return ContentProviderOperation(self)

        def _ensure_values(self, kinds, message):
            if self._type not in kinds:
                raise _exc('java.lang.IllegalArgumentException', message)
            if self._values is None:
                self._values = {}

        def withValueBackReferences(self, back_references):
            self._ensure_values((ContentProviderOperation.TYPE_INSERT, ContentProviderOperation.TYPE_UPDATE, ContentProviderOperation.TYPE_ASSERT),
                                'only inserts, updates, and asserts can have value back-references')
            for key in back_references.keySet():
                self._values[key] = _BackReference(back_references.getAsInteger(key), None)
            return self

        def withValueBackReference(self, key, previous_result, *from_key):
            self._ensure_values((ContentProviderOperation.TYPE_INSERT, ContentProviderOperation.TYPE_UPDATE, ContentProviderOperation.TYPE_ASSERT),
                                'only inserts, updates, and asserts can have value back-references')
            self._values[key] = _BackReference(int(previous_result), from_key[0] if from_key else None)
            return self

        def withExtraBackReference(self, key, previous_result, *from_key):
            if self._extras is None:
                self._extras = {}
            self._extras[key] = _BackReference(int(previous_result), from_key[0] if from_key else None)
            return self

        def withSelectionBackReference(self, index, previous_result, *from_key):
            if self._type not in (ContentProviderOperation.TYPE_UPDATE, ContentProviderOperation.TYPE_DELETE, ContentProviderOperation.TYPE_ASSERT):
                raise _exc('java.lang.IllegalArgumentException', 'only updates, deletes, and asserts can have selection back-references')
            if self._selection_arguments is None:
                self._selection_arguments = {}
            self._selection_arguments[int(index)] = _BackReference(int(previous_result), from_key[0] if from_key else None)
            return self

        def withValues(self, values):
            self._ensure_values((ContentProviderOperation.TYPE_INSERT, ContentProviderOperation.TYPE_UPDATE, ContentProviderOperation.TYPE_ASSERT),
                                'only inserts, updates, and asserts can have values')
            for key in values.keySet():
                self._values[key] = values.get(key)
            return self

        def withValue(self, key, value):
            self._ensure_values((ContentProviderOperation.TYPE_INSERT, ContentProviderOperation.TYPE_UPDATE, ContentProviderOperation.TYPE_ASSERT),
                                'only inserts and updates can have values')
            self._values[key] = value
            return self

        def withExtras(self, extras):
            if self._extras is None:
                self._extras = {}
            for key in extras.keySet():
                self._extras[key] = extras.get(key)
            return self

        def withExtra(self, key, value):
            if self._extras is None:
                self._extras = {}
            self._extras[key] = value
            return self

        def withSelection(self, selection, selection_arguments):
            if self._type not in (ContentProviderOperation.TYPE_UPDATE, ContentProviderOperation.TYPE_DELETE, ContentProviderOperation.TYPE_ASSERT):
                raise _exc('java.lang.IllegalArgumentException', 'only updates, deletes, and asserts can have selections')
            self._selection = selection
            if selection_arguments is None:
                self._selection_arguments = None
            else:
                self._selection_arguments = {index: value for index, value in enumerate(selection_arguments)}
            return self

        def withExpectedCount(self, count):
            if self._type not in (ContentProviderOperation.TYPE_UPDATE, ContentProviderOperation.TYPE_DELETE, ContentProviderOperation.TYPE_ASSERT):
                raise _exc('java.lang.IllegalArgumentException', 'only updates, deletes, and asserts can have expected counts')
            self._expected_count = int(count)
            return self

        def withYieldAllowed(self, allowed):
            self._yield_allowed = bool(allowed)
            return self

        def withExceptionAllowed(self, allowed):
            self._exception_allowed = bool(allowed)
            return self

        def withFailureAllowed(self, allowed):
            return self.withExceptionAllowed(allowed)


def _bundle_put(bundle, key, value):
    if value is None:
        bundle.putString(key, None)
    elif isinstance(value, bool):
        bundle.putBoolean(key, value)
    elif isinstance(value, int):
        bundle.putLong(key, value)
    elif isinstance(value, float):
        bundle.putDouble(key, value)
    elif isinstance(value, str):
        bundle.putString(key, value)
    elif isinstance(value, Parcelable):
        bundle.putParcelable(key, value)
    else:
        bundle.putString(key, jcollections.jstr(value))


class _BackReference(object):
    __slots__ = ('_from_index', '_from_key')

    def __init__(self, from_index, from_key):
        self._from_index = from_index
        self._from_key = from_key

    def resolve(self, results, count):
        if self._from_index >= count:
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'asked for back ref %d but there are only %d back refs' % (self._from_index, count))
        result = results[self._from_index]
        if self._from_key is not None:
            return result.extras.get(self._from_key)
        if result.uri is not None:
            return ContentUris.parseId(result.uri)
        return result.count


@java_class('android.content.ContentUris')
class ContentUris(JavaObject):
    @staticmethod
    def parseId(content_uri):
        last = content_uri.getLastPathSegment()
        return -1 if last is None else Long.parseLong(last)

    @staticmethod
    def appendId(builder, identifier):
        return builder.appendEncodedPath(str(int(identifier)))

    @staticmethod
    def withAppendedId(content_uri, identifier):
        return ContentUris.appendId(content_uri.buildUpon(), identifier).build()

    @staticmethod
    def removeId(content_uri):
        last = content_uri.getLastPathSegment()
        if last is None:
            raise _exc('java.lang.IllegalArgumentException', 'No path segments to remove')
        Long.parseLong(last)
        segments = content_uri.getPathSegments()
        builder = content_uri.buildUpon()
        builder.path(None)
        for index in range(segments.size() - 1):
            builder.appendPath(segments.get(index))
        return builder.build()


@java_class('android.content.UriMatcher')
class UriMatcher(JavaObject):
    NO_MATCH = -1
    _EXACT = 0
    _NUMBER = 1
    _TEXT = 2

    def __init__(self, code=-1):
        self._code = int(code)
        self._which = -1
        self._children = []
        self._text = None

    def addURI(self, authority, path, code):
        code = int(code)
        if code < 0:
            raise _exc('java.lang.IllegalArgumentException', 'code %d is invalid: it must be positive' % code)
        tokens = None
        if path is not None:
            path = str(path)
            new_path = path[1:] if len(path) > 1 and path[0] == '/' else path
            tokens = _java_split(new_path, '/')
        count = len(tokens) if tokens is not None else 0
        node = self
        for index in range(-1, count):
            token = authority if index < 0 else tokens[index]
            child = next((item for item in node._children if item._text == token), None)
            if child is None:
                child = UriMatcher._create_child(token)
                node._children.append(child)
            node = child
        node._code = code

    @staticmethod
    def _create_child(token):
        node = UriMatcher()
        if token == '#':
            node._which = UriMatcher._NUMBER
        elif token == '*':
            node._which = UriMatcher._TEXT
        else:
            node._which = UriMatcher._EXACT
        node._text = token
        return node

    def match(self, uri):
        segments = uri.getPathSegments()
        length = segments.size()
        node = self
        if length == 0 and uri.getAuthority() is None:
            return self._code
        for index in range(-1, length):
            value = uri.getAuthority() if index < 0 else segments.get(index)
            children = node._children
            if children is None:
                break
            node = None
            for child in children:
                if child._which == UriMatcher._EXACT:
                    if child._text == value:
                        node = child
                elif child._which == UriMatcher._NUMBER:
                    if value is not None and all('0' <= character <= '9' for character in value):
                        node = child
                elif child._which == UriMatcher._TEXT:
                    node = child
                if node is not None:
                    break
            if node is None:
                return UriMatcher.NO_MATCH
        return node._code


def _java_split(text, separator):
    if text == '':
        return ['']
    parts = text.split(separator)
    while parts and parts[-1] == '':
        parts.pop()
    return parts


@java_class('android.content.UriPermission')
class UriPermission(Parcelable):
    INVALID_TIME = -0x8000000000000000

    def __init__(self, uri, mode_flags, persisted_time):
        self._uri = uri
        self._mode_flags = int(mode_flags)
        self._persisted_time = int(persisted_time)

    def getUri(self):
        return self._uri

    def isReadPermission(self):
        return bool(self._mode_flags & 1)

    def isWritePermission(self):
        return bool(self._mode_flags & 2)

    def getPersistedTime(self):
        return self._persisted_time

    def describeContents(self):
        return 0

    def toString(self):
        return 'UriPermission {uri=%s, modeFlags=%d, persistedTime=%d}' % (self._uri.toString(), self._mode_flags, self._persisted_time)


_persisted_lock = threading.Lock()


def _persisted_path():
    from onegram import paths
    directory = os.path.join(paths.get('data'), 'content')
    os.makedirs(directory, exist_ok=True)
    return os.path.join(directory, 'persisted_uri_permissions.json')


def _load_persisted():
    import json
    try:
        with open(_persisted_path(), 'r', encoding='utf-8') as handle:
            return json.load(handle)
    except (OSError, ValueError):
        return {}


def _store_persisted(data):
    import json
    path = _persisted_path()
    temporary = path + '.tmp'
    with open(temporary, 'w', encoding='utf-8') as handle:
        json.dump(data, handle)
    os.replace(temporary, path)


@java_class('android.content.ContentResolver')
class ContentResolver(ContentInterface):
    DEPRECATE_DATA_COLUMNS = True
    DEPRECATE_DATA_PREFIX = '/mnt/content/'
    SYNC_EXTRAS_ACCOUNT = 'account'
    SYNC_EXTRAS_EXPEDITED = 'expedited'
    SYNC_EXTRAS_REQUIRE_CHARGING = 'require_charging'
    SYNC_EXTRAS_SCHEDULE_AS_EXPEDITED_JOB = 'schedule_as_expedited_job'
    SYNC_EXTRAS_FORCE = 'force'
    SYNC_EXTRAS_IGNORE_SETTINGS = 'ignore_settings'
    SYNC_EXTRAS_IGNORE_BACKOFF = 'ignore_backoff'
    SYNC_EXTRAS_DO_NOT_RETRY = 'do_not_retry'
    SYNC_EXTRAS_MANUAL = 'force'
    SYNC_EXTRAS_UPLOAD = 'upload'
    SYNC_EXTRAS_OVERRIDE_TOO_MANY_DELETIONS = 'deletions_override'
    SYNC_EXTRAS_DISCARD_LOCAL_DELETIONS = 'discard_deletions'
    SYNC_EXTRAS_INITIALIZE = 'initialize'
    SCHEME_CONTENT = 'content'
    SCHEME_ANDROID_RESOURCE = 'android.resource'
    SCHEME_FILE = 'file'
    EXTRA_SIZE = 'android.content.extra.SIZE'
    EXTRA_REFRESH_SUPPORTED = 'android.content.extra.REFRESH_SUPPORTED'
    QUERY_ARG_SQL_SELECTION = 'android:query-arg-sql-selection'
    QUERY_ARG_SQL_SELECTION_ARGS = 'android:query-arg-sql-selection-args'
    QUERY_ARG_SQL_SORT_ORDER = 'android:query-arg-sql-sort-order'
    QUERY_ARG_SQL_GROUP_BY = 'android:query-arg-sql-group-by'
    QUERY_ARG_SQL_HAVING = 'android:query-arg-sql-having'
    QUERY_ARG_SQL_LIMIT = 'android:query-arg-sql-limit'
    QUERY_ARG_SORT_COLUMNS = 'android:query-arg-sort-columns'
    QUERY_ARG_SORT_DIRECTION = 'android:query-arg-sort-direction'
    QUERY_ARG_SORT_COLLATION = 'android:query-arg-sort-collation'
    QUERY_ARG_SORT_LOCALE = 'android:query-arg-sort-locale'
    QUERY_ARG_GROUP_COLUMNS = 'android:query-arg-group-columns'
    EXTRA_HONORED_ARGS = 'android.content.extra.HONORED_ARGS'
    QUERY_SORT_DIRECTION_ASCENDING = 0
    QUERY_SORT_DIRECTION_DESCENDING = 1
    QUERY_ARG_OFFSET = 'android:query-arg-offset'
    QUERY_ARG_LIMIT = 'android:query-arg-limit'
    EXTRA_TOTAL_COUNT = 'android.content.extra.TOTAL_COUNT'
    CURSOR_ITEM_BASE_TYPE = 'vnd.android.cursor.item'
    CURSOR_DIR_BASE_TYPE = 'vnd.android.cursor.dir'
    ANY_CURSOR_ITEM_TYPE = 'vnd.android.cursor.item/*'
    MIME_TYPE_DEFAULT = 'application/octet-stream'
    SYNC_ERROR_SYNC_ALREADY_IN_PROGRESS = 1
    SYNC_ERROR_AUTHENTICATION = 2
    SYNC_ERROR_IO = 3
    SYNC_ERROR_PARSE = 4
    SYNC_ERROR_CONFLICT = 5
    SYNC_ERROR_TOO_MANY_DELETIONS = 6
    SYNC_ERROR_TOO_MANY_RETRIES = 7
    SYNC_ERROR_INTERNAL = 8
    SYNC_OBSERVER_TYPE_SETTINGS = 1
    SYNC_OBSERVER_TYPE_PENDING = 2
    SYNC_OBSERVER_TYPE_ACTIVE = 4
    NOTIFY_SYNC_TO_NETWORK = 1
    NOTIFY_SKIP_NOTIFY_FOR_DESCENDANTS = 2
    NOTIFY_INSERT = 4
    NOTIFY_UPDATE = 8
    NOTIFY_DELETE = 16
    NOTIFY_NO_DELAY = 1 << 15

    def __init__(self, context=None, wrapped=None):
        self._context = context
        self._wrapped = wrapped
        self._cache = {}

    @staticmethod
    def wrap(wrapped):
        _require(wrapped, 'wrapped')
        return _WrappedResolver(wrapped)

    def _provider(self, authority):
        return provider_for(authority)

    def _package(self):
        from onegram.emulation import telegram_core
        context = self._context or telegram_core.application_context()
        return context.getPackageName()

    def getPackageName(self):
        return self._package()

    def getAttributionTag(self):
        return None

    def getAttributionSource(self):
        return None

    def getUserId(self):
        return UserHandle.myUserId()

    def resolveUserId(self, uri):
        return self.getUserId()

    def getTargetSdkVersion(self):
        from onegram.emulation.android_content import ApplicationInfo
        return ApplicationInfo().targetSdkVersion

    def _target(self, uri):
        if self._wrapped is not None:
            return self._wrapped
        if uri is None or uri.getScheme() != ContentResolver.SCHEME_CONTENT:
            return None
        return self._provider(uri.getAuthority())

    def _call(self, provider, function, *arguments):
        if isinstance(provider, ContentProvider):
            with provider._with_caller(self._package()):
                return function(*arguments)
        return function(*arguments)

    def acquireProvider(self, target):
        from onegram.emulation.android_net import Uri
        if isinstance(target, Uri):
            if target.getScheme() != ContentResolver.SCHEME_CONTENT:
                return None
            target = target.getAuthority()
        if target is None:
            return None
        return self._provider(target)

    def acquireExistingProvider(self, uri):
        if uri.getScheme() != ContentResolver.SCHEME_CONTENT:
            return None
        authority = uri.getAuthority()
        if authority is None:
            return None
        with _registry_lock:
            record = _registry.get(authority)
            return record.instance if record is not None else None

    def acquireUnstableProvider(self, target):
        return self.acquireProvider(target)

    def releaseProvider(self, provider):
        return True

    def releaseUnstableProvider(self, provider):
        return True

    def unstableProviderDied(self, provider):
        pass

    def appNotRespondingViaProvider(self, provider):
        raise _exc('java.lang.UnsupportedOperationException', 'appNotRespondingViaProvider')

    def acquireContentProviderClient(self, target):
        _require(target, 'name' if isinstance(target, str) else 'uri')
        provider = self.acquireProvider(target)
        return ContentProviderClient(self, provider, True) if provider is not None else None

    def acquireUnstableContentProviderClient(self, target):
        _require(target, 'name' if isinstance(target, str) else 'uri')
        provider = self.acquireUnstableProvider(target)
        return ContentProviderClient(self, provider, False) if provider is not None else None

    def getType(self, url):
        _require(url, 'url')
        provider = self._target(url)
        if provider is not None:
            return self._call(provider, provider.getType, url)
        if url.getScheme() != ContentResolver.SCHEME_CONTENT:
            return None
        return None

    def getStreamTypes(self, url, mime_type_filter):
        _require(url, 'url')
        _require(mime_type_filter, 'mimeTypeFilter')
        provider = self._target(url)
        if provider is None:
            return None
        return self._call(provider, provider.getStreamTypes, url, mime_type_filter)

    def query(self, uri, projection, *arguments):
        _require(uri, 'uri')
        if len(arguments) in (3, 4):
            query_arguments = ContentResolver.createSqlQueryBundle(arguments[0], arguments[1], arguments[2])
            signal = arguments[3] if len(arguments) == 4 else None
        elif len(arguments) == 2:
            query_arguments, signal = arguments
        else:
            raise _exc('java.lang.IllegalArgumentException', 'wrong number of arguments')
        provider = self._target(uri)
        if provider is None:
            return None
        if signal is not None:
            signal.throwIfCanceled()
        cursor = self._call(provider, _invoke_variant, provider, 'query', (uri, projection, query_arguments, signal))
        if cursor is None:
            return None
        cursor.getCount()
        return cursor

    def canonicalize(self, url):
        _require(url, 'url')
        provider = self._target(url)
        if provider is None:
            return None
        return self._call(provider, provider.canonicalize, url)

    def canonicalizeOrElse(self, uri):
        result = self.canonicalize(uri)
        return result if result is not None else uri

    def uncanonicalize(self, url):
        _require(url, 'url')
        provider = self._target(url)
        if provider is None:
            return None
        return self._call(provider, provider.uncanonicalize, url)

    def refresh(self, url, extras, signal):
        _require(url, 'url')
        provider = self._target(url)
        if provider is None:
            return False
        return bool(self._call(provider, provider.refresh, url, extras, signal))

    def checkUriPermission(self, uri, uid, mode_flags):
        _require(uri, 'uri')
        provider = self._target(uri)
        from onegram.emulation.android_content import PackageManager
        if provider is None:
            return PackageManager.PERMISSION_DENIED
        return self._call(provider, provider.checkUriPermission, uri, uid, mode_flags)

    def openInputStream(self, uri):
        _require(uri, 'uri')
        scheme = uri.getScheme()
        if scheme == ContentResolver.SCHEME_ANDROID_RESOURCE:
            resources, identifier = self._resource(uri)
            try:
                return resources.openRawResource(identifier)
            except Exception as error:
                if _is_not_found(error):
                    raise java_io.FileNotFoundException('Resource does not exist: ' + uri.toString())
                raise
        if scheme == ContentResolver.SCHEME_FILE:
            return java_io.FileInputStream(uri.getPath())
        descriptor = self.openAssetFileDescriptor(uri, 'r', None)
        try:
            return descriptor.createInputStream() if descriptor is not None else None
        except java_io.IOException:
            raise java_io.FileNotFoundException('Unable to create stream')

    def openOutputStream(self, uri, mode='w'):
        descriptor = self.openAssetFileDescriptor(uri, mode, None)
        try:
            return descriptor.createOutputStream() if descriptor is not None else None
        except java_io.IOException:
            raise java_io.FileNotFoundException('Unable to create stream')

    def openFile(self, uri, mode, signal):
        if self._wrapped is not None:
            return _invoke_variant(self._wrapped, 'openFile', (uri, mode, signal), (uri, mode))
        return self.openFileDescriptor(uri, mode, signal)

    def openFileDescriptor(self, uri, mode, signal=None):
        if self._wrapped is not None and not isinstance(self._wrapped, (ContentProvider, ContentProviderClient)):
            return self._wrapped.openFile(uri, mode, signal)
        descriptor = self.openAssetFileDescriptor(uri, mode, signal)
        if descriptor is None:
            return None
        if descriptor.getDeclaredLength() < 0:
            return descriptor.getParcelFileDescriptor()
        try:
            descriptor.close()
        except java_io.IOException:
            pass
        raise java_io.FileNotFoundException('Not a whole file')

    def openAssetFile(self, uri, mode, signal):
        return self.openAssetFileDescriptor(uri, mode, signal)

    def openAssetFileDescriptor(self, uri, mode, signal=None):
        _require(uri, 'uri')
        _require(mode, 'mode')
        if self._wrapped is not None:
            return _invoke_variant(self._wrapped, 'openAssetFile', (uri, mode, signal), (uri, mode))
        scheme = uri.getScheme()
        if scheme == ContentResolver.SCHEME_ANDROID_RESOURCE:
            if mode != 'r':
                raise java_io.FileNotFoundException("Can't write resources: " + uri.toString())
            resources, identifier = self._resource(uri)
            try:
                return resources.openRawResourceFd(identifier)
            except Exception as error:
                if _is_not_found(error):
                    raise java_io.FileNotFoundException('Resource does not exist: ' + uri.toString())
                raise
        if scheme == ContentResolver.SCHEME_FILE:
            descriptor = ParcelFileDescriptor.open(java_io.File(uri.getPath()), ParcelFileDescriptor.parseMode(mode))
            return AssetFileDescriptor(descriptor, 0, -1)
        if mode == 'r':
            return self.openTypedAssetFileDescriptor(uri, '*/*', None, signal)
        provider = self.acquireUnstableProvider(uri)
        if provider is None:
            raise java_io.FileNotFoundException('No content provider: ' + uri.toString())
        if signal is not None:
            signal.throwIfCanceled()
        return self._call(provider, _invoke_variant, provider, 'openAssetFile', (uri, mode, signal), (uri, mode))

    def openTypedAssetFile(self, uri, mime_type_filter, options, signal):
        return self.openTypedAssetFileDescriptor(uri, mime_type_filter, options, signal)

    def openTypedAssetFileDescriptor(self, uri, mime_type, options, signal=None):
        _require(uri, 'uri')
        _require(mime_type, 'mimeType')
        if self._wrapped is not None:
            return _invoke_variant(self._wrapped, 'openTypedAssetFile', (uri, mime_type, options, signal), (uri, mime_type, options))
        provider = self.acquireUnstableProvider(uri)
        if provider is None:
            raise java_io.FileNotFoundException('No content provider: ' + uri.toString())
        if signal is not None:
            signal.throwIfCanceled()
        return self._call(provider, _invoke_variant, provider, 'openTypedAssetFile', (uri, mime_type, options, signal),
                          (uri, mime_type, options))

    def _resource(self, uri):
        from onegram.emulation import telegram_core
        authority = uri.getAuthority()
        if not authority:
            raise java_io.FileNotFoundException('No authority: ' + uri.toString())
        context = self._context or telegram_core.application_context()
        resources = context.getResources()
        segments = uri.getPathSegments()
        if segments is None or segments.size() == 0:
            raise java_io.FileNotFoundException('No path: ' + uri.toString())
        length = segments.size()
        if length == 1:
            try:
                identifier = int(segments.get(0))
            except ValueError:
                raise java_io.FileNotFoundException('Single path segment is not a resource ID: ' + uri.toString())
        elif length == 2:
            identifier = resources.getIdentifier(segments.get(1), segments.get(0), authority)
        else:
            raise java_io.FileNotFoundException('More than two path segments: ' + uri.toString())
        if identifier == 0:
            raise java_io.FileNotFoundException('No resource found for: ' + uri.toString())
        return resources, identifier

    def getResourceId(self, uri):
        resources, identifier = self._resource(uri)
        result = ContentResolver.OpenResourceIdResult()
        result.r = resources
        result.id = identifier
        return result

    def insert(self, url, values, extras=None):
        _require(url, 'url')
        provider = self._target(url)
        if provider is None:
            raise _exc('java.lang.IllegalArgumentException', 'Unknown URL ' + url.toString())
        return self._call(provider, _invoke_variant, provider, 'insert', (url, values, extras), (url, values))

    def applyBatch(self, authority, operations):
        _require(authority, 'authority')
        _require(operations, 'operations')
        provider = self._wrapped if self._wrapped is not None else self._provider(authority)
        if provider is None:
            raise _exc('java.lang.IllegalArgumentException', 'Unknown authority ' + str(authority))
        return self._call(provider, _invoke_variant, provider, 'applyBatch', (authority, operations), (operations,))

    def bulkInsert(self, url, values):
        _require(url, 'url')
        _require(values, 'values')
        provider = self._target(url)
        if provider is None:
            raise _exc('java.lang.IllegalArgumentException', 'Unknown URL ' + url.toString())
        return self._call(provider, provider.bulkInsert, url, values)

    def delete(self, url, *arguments):
        _require(url, 'url')
        if len(arguments) == 2:
            extras = ContentResolver.createSqlQueryBundle(arguments[0], arguments[1])
        elif len(arguments) == 1:
            extras = arguments[0]
        else:
            raise _exc('java.lang.IllegalArgumentException', 'wrong number of arguments')
        provider = self._target(url)
        if provider is None:
            raise _exc('java.lang.IllegalArgumentException', 'Unknown URL ' + url.toString())
        return self._call(provider, _invoke_variant, provider, 'delete', (url, extras))

    def update(self, uri, values, *arguments):
        _require(uri, 'uri')
        if len(arguments) == 2:
            extras = ContentResolver.createSqlQueryBundle(arguments[0], arguments[1])
        elif len(arguments) == 1:
            extras = arguments[0]
        else:
            raise _exc('java.lang.IllegalArgumentException', 'wrong number of arguments')
        provider = self._target(uri)
        if provider is None:
            raise _exc('java.lang.IllegalArgumentException', 'Unknown URI ' + uri.toString())
        return self._call(provider, _invoke_variant, provider, 'update', (uri, values, extras))

    def call(self, target, method, arg, extras):
        from onegram.emulation.android_net import Uri
        authority = target.getAuthority() if isinstance(target, Uri) else target
        _require(authority, 'authority')
        _require(method, 'method')
        provider = self._wrapped if self._wrapped is not None else self._provider(authority)
        if provider is None:
            raise _exc('java.lang.IllegalArgumentException', 'Unknown authority ' + str(authority))
        return self._call(provider, _invoke_variant, provider, 'call', (authority, method, arg, extras), (method, arg, extras))

    def registerContentObserver(self, uri, notify_for_descendants, observer, *user_handle):
        _require(uri, 'uri')
        _require(observer, 'observer')
        _register_observer(uri, notify_for_descendants, observer, int(user_handle[0]) if user_handle else self.getUserId())

    def registerContentObserverAsUser(self, uri, notify_for_descendants, observer, user):
        self.registerContentObserver(uri, notify_for_descendants, observer, user.getIdentifier())

    def unregisterContentObserver(self, observer):
        _require(observer, 'observer')
        _unregister_observer(observer)

    def notifyChange(self, uri, observer=None, *arguments):
        flags = 0
        user_handle = self.getUserId()
        if arguments:
            first = arguments[0]
            if isinstance(first, bool):
                flags = ContentResolver.NOTIFY_SYNC_TO_NETWORK if first else 0
            else:
                flags = int(first)
            if len(arguments) > 1:
                user_handle = int(arguments[1])
        if _is_collection(uri) or isinstance(uri, jvm.JavaArray):
            uris = list(_iterate(uri)) if _is_collection(uri) else list(uri)
        else:
            uris = [uri]
        for item in uris:
            _require(item, 'uri')
        _notify(uris, observer, observer is not None and observer.deliverSelfNotifications(), flags, user_handle)

    def takePersistableUriPermission(self, *arguments):
        uri, mode_flags = arguments[-2], int(arguments[-1])
        _require(uri, 'uri')
        import time
        with _persisted_lock:
            data = _load_persisted()
            key = uri.toString()
            data[key] = [int(data.get(key, [0, 0])[0]) | (mode_flags & 3), int(time.time() * 1000)]
            _store_persisted(data)

    def releasePersistableUriPermission(self, uri, mode_flags):
        _require(uri, 'uri')
        with _persisted_lock:
            data = _load_persisted()
            key = uri.toString()
            if key in data:
                remaining = int(data[key][0]) & ~(int(mode_flags) & 3)
                if remaining:
                    data[key][0] = remaining
                else:
                    del data[key]
                _store_persisted(data)

    def getPersistedUriPermissions(self):
        from onegram.emulation.android_net import Uri
        from onegram.jcollections import ArrayList
        with _persisted_lock:
            data = _load_persisted()
        return ArrayList([UriPermission(Uri.parse(key), value[0], value[1]) for key, value in data.items()])

    def getOutgoingPersistedUriPermissions(self):
        from onegram.jcollections import ArrayList
        return ArrayList()

    def getOutgoingUriPermissions(self):
        from onegram.jcollections import ArrayList
        return ArrayList()

    def putCache(self, key, value):
        self._cache[key.toString()] = value

    def getCache(self, key):
        return self._cache.get(key.toString())

    def loadThumbnail(self, uri, size, signal):
        _require(uri, 'uri')
        _require(size, 'size')
        point = jvm.python_class('android.graphics.Point')(size.getWidth(), size.getHeight())
        options = Bundle()
        options.putParcelable(ContentResolver.EXTRA_SIZE, point)
        descriptor = self.openTypedAssetFileDescriptor(uri, 'image/*', options, signal)
        stream = descriptor.createInputStream()
        try:
            data = bytes(int(value) & 0xff for value in stream.readAllBytes())
        finally:
            stream.close()
        factory = jvm.python_class('android.graphics.BitmapFactory')
        bitmap = factory.decodeByteArray(jvm.array_type('byte')(data), 0, len(data))
        if bitmap is None:
            raise java_io.IOException('Failed to decode image: ' + uri.toString())
        width, height = bitmap.getWidth(), bitmap.getHeight()
        if width > size.getWidth() or height > size.getHeight():
            scale = min(size.getWidth() / float(width), size.getHeight() / float(height))
            bitmap = jvm.python_class('android.graphics.Bitmap').createScaledBitmap(bitmap, max(1, int(width * scale)), max(1, int(height * scale)), True)
        return bitmap

    @staticmethod
    def createSqlQueryBundle(selection, selection_arguments, sort_order=None):
        if selection is None and selection_arguments is None and sort_order is None:
            return None
        bundle = Bundle()
        if selection is not None:
            bundle.putString(ContentResolver.QUERY_ARG_SQL_SELECTION, selection)
        if selection_arguments is not None:
            bundle.putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, selection_arguments)
        if sort_order is not None:
            bundle.putString(ContentResolver.QUERY_ARG_SQL_SORT_ORDER, sort_order)
        return bundle

    @staticmethod
    def includeSqlSelectionArgs(query_arguments, selection, selection_arguments):
        if selection is not None:
            query_arguments.putString(ContentResolver.QUERY_ARG_SQL_SELECTION, selection)
        if selection_arguments is not None:
            query_arguments.putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, selection_arguments)
        return query_arguments

    @staticmethod
    def createSqlSortClause(query_arguments):
        from onegram.emulation.java_text_collator import Collator
        columns = query_arguments.getStringArray(ContentResolver.QUERY_ARG_SORT_COLUMNS)
        if columns is None or len(columns) == 0:
            raise _exc('java.lang.IllegalArgumentException', "Can't create sort clause without columns.")
        query = ', '.join(str(column) for column in columns)
        collation = query_arguments.getInt(ContentResolver.QUERY_ARG_SORT_COLLATION, Collator.IDENTICAL)
        if collation in (Collator.PRIMARY, Collator.SECONDARY):
            query += ' COLLATE NOCASE'
        direction = query_arguments.getInt(ContentResolver.QUERY_ARG_SORT_DIRECTION, -0x80000000)
        if direction != -0x80000000:
            if direction == ContentResolver.QUERY_SORT_DIRECTION_ASCENDING:
                query += ' ASC'
            elif direction == ContentResolver.QUERY_SORT_DIRECTION_DESCENDING:
                query += ' DESC'
            else:
                raise _exc('java.lang.IllegalArgumentException', 'Unsupported sort direction value. See ContentResolver documentation for details.')
        return query

    @staticmethod
    def syncErrorToString(error):
        names = ('already-in-progress', 'authentication-error', 'io-error', 'parse-error', 'conflict', 'too-many-deletions',
                 'too-many-retries', 'internal-error')
        error = int(error)
        if error < 1 or error > len(names):
            return str(error)
        return names[error - 1]

    @staticmethod
    def syncErrorStringToInt(error):
        names = ('already-in-progress', 'authentication-error', 'io-error', 'parse-error', 'conflict', 'too-many-deletions',
                 'too-many-retries', 'internal-error')
        for index, name in enumerate(names):
            if name == error:
                return index + 1
        if error is not None:
            try:
                return int(error)
            except ValueError:
                _warn(_TAG, 'error parsing sync error: ' + error)
        return 0

    @java_class('android.content.ContentResolver$OpenResourceIdResult')
    class OpenResourceIdResult(JavaObject):
        def __init__(self):
            self.r = None
            self.id = 0


def _is_not_found(error):
    java = getattr(error, 'getClass', None)
    name = java().getName() if callable(java) else ''
    return name.endswith('Resources$NotFoundException')


class _WrappedResolver(ContentResolver):
    def __init__(self, wrapped):
        ContentResolver.__init__(self, None, wrapped)

    def releaseProvider(self, provider):
        raise _exc('java.lang.UnsupportedOperationException')

    def releaseUnstableProvider(self, provider):
        raise _exc('java.lang.UnsupportedOperationException')

    def unstableProviderDied(self, provider):
        raise _exc('java.lang.UnsupportedOperationException')

    def acquireProvider(self, target):
        raise _exc('java.lang.UnsupportedOperationException')

    def acquireUnstableProvider(self, target):
        raise _exc('java.lang.UnsupportedOperationException')


class ApplicationContentResolver(ContentResolver):
    pass


jvm.register(ApplicationContentResolver, 'android.app.ContextImpl$ApplicationContentResolver')


def application_resolver(context):
    resolver = context.__dict__.get('_application_content_resolver')
    if resolver is None:
        resolver = ApplicationContentResolver(context)
        context.__dict__['_application_content_resolver'] = resolver
    return resolver


@java_class('android.content.ContentProviderClient')
class ContentProviderClient(ContentInterface, AutoCloseable):
    def __init__(self, resolver, provider, stable):
        self._resolver = resolver
        self._provider = provider
        self._stable = bool(stable)
        self._closed = False
        self._package = resolver._package()

    def _require_open(self):
        if self._closed:
            raise _exc('java.lang.IllegalStateException', 'Client is closed')

    def _call(self, function, *arguments):
        self._require_open()
        provider = self._provider
        if isinstance(provider, ContentProvider):
            with provider._with_caller(self._package):
                return function(*arguments)
        return function(*arguments)

    def setDetectNotResponding(self, timeout_millis):
        pass

    def query(self, uri, projection, *arguments):
        _require(uri, 'url')
        if len(arguments) in (3, 4):
            query_arguments = ContentResolver.createSqlQueryBundle(arguments[0], arguments[1], arguments[2])
            signal = arguments[3] if len(arguments) == 4 else None
        else:
            query_arguments, signal = arguments
        if signal is not None:
            signal.throwIfCanceled()
        return self._call(_invoke_variant, self._provider, 'query', (uri, projection, query_arguments, signal))

    def getType(self, url):
        _require(url, 'url')
        return self._call(self._provider.getType, url)

    def getStreamTypes(self, url, mime_type_filter):
        return self._call(self._provider.getStreamTypes, url, mime_type_filter)

    def canonicalize(self, url):
        return self._call(self._provider.canonicalize, url)

    def uncanonicalize(self, url):
        return self._call(self._provider.uncanonicalize, url)

    def refresh(self, url, extras, signal):
        return self._call(self._provider.refresh, url, extras, signal)

    def checkUriPermission(self, uri, uid, mode_flags):
        return self._call(self._provider.checkUriPermission, uri, uid, mode_flags)

    def insert(self, url, values, extras=None):
        _require(url, 'url')
        return self._call(_invoke_variant, self._provider, 'insert', (url, values, extras), (url, values))

    def bulkInsert(self, url, values):
        return self._call(self._provider.bulkInsert, url, values)

    def delete(self, url, *arguments):
        extras = arguments[0] if len(arguments) == 1 else ContentResolver.createSqlQueryBundle(arguments[0], arguments[1])
        return self._call(_invoke_variant, self._provider, 'delete', (url, extras))

    def update(self, url, values, *arguments):
        extras = arguments[0] if len(arguments) == 1 else ContentResolver.createSqlQueryBundle(arguments[0], arguments[1])
        return self._call(_invoke_variant, self._provider, 'update', (url, values, extras))

    def openFile(self, url, mode, signal=None):
        return self._call(_invoke_variant, self._provider, 'openFile', (url, mode, signal), (url, mode))

    def openAssetFile(self, url, mode, signal=None):
        return self._call(_invoke_variant, self._provider, 'openAssetFile', (url, mode, signal), (url, mode))

    def openTypedAssetFileDescriptor(self, uri, mime_type, options, signal=None):
        return self._call(_invoke_variant, self._provider, 'openTypedAssetFile', (uri, mime_type, options, signal), (uri, mime_type, options))

    def openTypedAssetFile(self, uri, mime_type_filter, options, signal):
        return self.openTypedAssetFileDescriptor(uri, mime_type_filter, options, signal)

    def applyBatch(self, *arguments):
        operations = arguments[-1]
        authority = arguments[0] if len(arguments) == 2 else None
        return self._call(_invoke_variant, self._provider, 'applyBatch', (authority, operations), (operations,))

    def call(self, *arguments):
        if len(arguments) == 3:
            arguments = (None,) + tuple(arguments)
        authority, method, arg, extras = arguments
        _require(method, 'method')
        return self._call(_invoke_variant, self._provider, 'call', (authority, method, arg, extras), (method, arg, extras))

    def close(self):
        self._closed = True

    def release(self):
        if self._closed:
            raise _exc('java.lang.IllegalStateException', 'Already released')
        self.close()
        return True

    def getLocalContentProvider(self):
        return self._provider if isinstance(self._provider, ContentProvider) else None

    @staticmethod
    def closeQuietly(client):
        if client is not None:
            try:
                client.close()
            except Exception:
                pass

    @staticmethod
    def releaseQuietly(client):
        ContentProviderClient.closeQuietly(client)


def local_file(uri):
    if uri is None:
        return None
    scheme = uri.getScheme()
    if scheme is None or scheme == ContentResolver.SCHEME_FILE:
        return uri.getPath()
    if scheme != ContentResolver.SCHEME_CONTENT:
        return None
    provider = provider_for(uri.getAuthority())
    resolver = getattr(provider, '_local_file', None)
    if resolver is None:
        return None
    return resolver(uri)


_COLUMNS = ('_display_name', '_size')


@java_class('androidx.core.content.FileProvider')
class FileProvider(ContentProvider):
    _TAG_ROOT_PATH = 'root-path'
    _TAG_FILES_PATH = 'files-path'
    _TAG_CACHE_PATH = 'cache-path'
    _TAG_EXTERNAL = 'external-path'
    _TAG_EXTERNAL_FILES = 'external-files-path'
    _TAG_EXTERNAL_CACHE = 'external-cache-path'
    _TAG_EXTERNAL_MEDIA = 'external-media-path'
    _strategies = {}
    _strategies_lock = threading.Lock()

    def __init__(self, *resource):
        ContentProvider.__init__(self)
        self._resource_id = resource[0] if resource else 0
        self._strategy = None
        self._authority_value = None

    def onCreate(self):
        return True

    def attachInfo(self, context, info):
        if '_strategy' not in self.__dict__:
            FileProvider.__init__(self)
        ContentProvider.attachInfo(self, context, info)
        if info.exported:
            raise _exc('java.lang.SecurityException', 'Provider must not be exported')
        self._authority_value = info.authority.split(';')[0]
        with FileProvider._strategies_lock:
            FileProvider._strategies.pop(self._authority_value, None)

    def _path_strategy(self):
        if self._strategy is None:
            self._strategy = FileProvider._get_path_strategy(self.getContext(), self._authority_value, self._resource_id)
        return self._strategy

    @staticmethod
    def getUriForFile(context, authority, file, display_name=None):
        strategy = FileProvider._get_path_strategy(context, authority, 0)
        uri = strategy.getUriForFile(file)
        if display_name is not None:
            return uri.buildUpon().appendQueryParameter('displayName', display_name).build()
        return uri

    @staticmethod
    def _get_path_strategy(context, authority, resource_id):
        with FileProvider._strategies_lock:
            strategy = FileProvider._strategies.get(authority)
            if strategy is None:
                definitions = _provider_paths(context, authority, resource_id)
                if definitions is None:
                    raise _exc('java.lang.IllegalArgumentException', "Couldn't find meta-data for provider with authority " + str(authority))
                strategy = _SimplePathStrategy(authority)
                for tag, name, path in definitions:
                    target = FileProvider._root_for(context, tag)
                    if target is not None:
                        strategy.addRoot(name, _build_path(target, path))
                FileProvider._strategies[authority] = strategy
            return strategy

    @staticmethod
    def _root_for(context, tag):
        from onegram.emulation.android_os import Environment
        if tag == FileProvider._TAG_ROOT_PATH:
            return java_io.File('/')
        if tag == FileProvider._TAG_FILES_PATH:
            return context.getFilesDir()
        if tag == FileProvider._TAG_CACHE_PATH:
            return context.getCacheDir()
        if tag == FileProvider._TAG_EXTERNAL:
            return Environment.getExternalStorageDirectory()
        if tag == FileProvider._TAG_EXTERNAL_FILES:
            directories = context.getExternalFilesDirs(None)
            return directories[0] if directories else None
        if tag == FileProvider._TAG_EXTERNAL_CACHE:
            return context.getExternalCacheDir()
        if tag == FileProvider._TAG_EXTERNAL_MEDIA:
            return context.getExternalFilesDir(None)
        return None

    def query(self, uri, projection, *arguments):
        if len(arguments) not in (3, 4):
            return ContentProvider.query(self, uri, projection, *arguments)
        from onegram.emulation.android_database import MatrixCursor
        file = self._path_strategy().getFileForUri(uri)
        display_name = uri.getQueryParameter('displayName')
        if projection is None:
            projection = list(_COLUMNS)
        columns = []
        values = []
        for column in projection:
            if column == '_display_name':
                columns.append('_display_name')
                values.append(file.getName() if display_name is None else display_name)
            elif column == '_size':
                columns.append('_size')
                values.append(file.length())
        cursor = MatrixCursor(jvm.array_type('java.lang.String')(columns), 1)
        cursor.addRow(values)
        return cursor

    def getType(self, uri):
        from onegram.emulation.android_webkit_mime import MimeTypeMap
        file = self._path_strategy().getFileForUri(uri)
        name = file.getName()
        index = name.rfind('.')
        if index >= 0:
            mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(name[index + 1:])
            if mime is not None:
                return mime
        return 'application/octet-stream'

    def getTypeAnonymous(self, uri):
        return 'application/octet-stream'

    def insert(self, uri, values, *extras):
        raise _exc('java.lang.UnsupportedOperationException', 'No external inserts')

    def update(self, uri, values, *arguments):
        raise _exc('java.lang.UnsupportedOperationException', 'No external updates')

    def delete(self, uri, *arguments):
        if len(arguments) == 1:
            return ContentProvider.delete(self, uri, *arguments)
        return 1 if self._path_strategy().getFileForUri(uri).delete() else 0

    def openFile(self, uri, mode, *signal):
        file = self._path_strategy().getFileForUri(uri)
        return ParcelFileDescriptor.open(file, FileProvider._mode_to_mode(mode))

    def _local_file(self, uri):
        return self._path_strategy().getFileForUri(uri).getPath()

    @staticmethod
    def _mode_to_mode(mode):
        table = {'r': ParcelFileDescriptor.MODE_READ_ONLY,
                 'w': ParcelFileDescriptor.MODE_WRITE_ONLY | ParcelFileDescriptor.MODE_CREATE | ParcelFileDescriptor.MODE_TRUNCATE,
                 'wt': ParcelFileDescriptor.MODE_WRITE_ONLY | ParcelFileDescriptor.MODE_CREATE | ParcelFileDescriptor.MODE_TRUNCATE,
                 'wa': ParcelFileDescriptor.MODE_WRITE_ONLY | ParcelFileDescriptor.MODE_CREATE | ParcelFileDescriptor.MODE_APPEND,
                 'rw': ParcelFileDescriptor.MODE_READ_WRITE | ParcelFileDescriptor.MODE_CREATE,
                 'rwt': ParcelFileDescriptor.MODE_READ_WRITE | ParcelFileDescriptor.MODE_CREATE | ParcelFileDescriptor.MODE_TRUNCATE}
        if mode not in table:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid mode: ' + str(mode))
        return table[mode]


_TELEGRAM_PROVIDER_PATHS = (('external-path', 'media', '.'), ('files-path', 'logs', '/logs/'), ('files-path', 'cache', '/cache/'),
                            ('root-path', 'external_files', '/storage/'))


def _provider_paths(context, authority, resource_id):
    with _registry_lock:
        record = _registry.get(str(authority))
    if record is not None and record.instance is not None and hasattr(record.instance, '_path_definitions'):
        return record.instance._path_definitions()
    builtin = _builtin(str(authority))
    if builtin is not None and builtin[0] is _TelegramFileProvider:
        return _TELEGRAM_PROVIDER_PATHS
    return None


class _TelegramFileProvider(FileProvider):
    def _path_definitions(self):
        return _TELEGRAM_PROVIDER_PATHS


def _build_path(base, path):
    result = java_io.File(base, path) if path else base
    return result


class _SimplePathStrategy(object):
    def __init__(self, authority):
        self._authority = authority
        self._roots = {}

    def addRoot(self, name, root):
        if not name:
            raise _exc('java.lang.IllegalArgumentException', 'Name must not be empty')
        self._roots[name] = java_io.File(os.path.realpath(root.getPath()))

    def getUriForFile(self, file):
        from onegram.emulation.android_net import Uri
        path = os.path.realpath(file.getPath())
        best = None
        for name, root in self._roots.items():
            root_path = root.getPath()
            if _belongs(path, root_path) and (best is None or len(root_path) > len(best[1].getPath())):
                best = (name, root)
        if best is None:
            raise _exc('java.lang.IllegalArgumentException', 'Failed to find configured root that contains ' + path)
        root_path = best[1].getPath()
        if root_path.endswith('/'):
            path = path[len(root_path):]
        else:
            path = path[len(root_path) + 1:]
        path = Uri.encode(best[0]) + '/' + Uri.encode(path, '/')
        return Uri.Builder().scheme('content').authority(self._authority).encodedPath(path).build()

    def getFileForUri(self, uri):
        path = uri.getEncodedPath()
        from onegram.emulation.android_net import Uri
        split = path.find('/', 1)
        tag = Uri.decode(path[1:split])
        path = Uri.decode(path[split + 1:])
        root = self._roots.get(tag)
        if root is None:
            raise _exc('java.lang.IllegalArgumentException', 'Unable to find configured root for ' + uri.toString())
        file = java_io.File(root, path)
        canonical = os.path.realpath(file.getPath())
        if not _belongs(canonical, root.getPath()):
            raise _exc('java.lang.SecurityException', 'Resolved path jumped beyond configured root')
        return java_io.File(canonical)


def _belongs(path, root):
    root = root.rstrip('/')
    return path == root or path.startswith(root + '/') or root == ''
