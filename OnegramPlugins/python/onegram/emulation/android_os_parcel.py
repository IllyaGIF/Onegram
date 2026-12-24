import errno
import mmap
import os
import stat
import struct
import tempfile
import threading
import weakref

from onegram import jcollections, jthreads, jvm
from onegram.emulation import java_lang
from onegram.emulation.android_os import (BadParcelableException, BadTypeParcelableException, Bundle, Parcelable, PersistableBundle, ServiceSpecificException,
                                          SystemClock, _ArrayMap)
from onegram.emulation.java_lang_core import Byte, Double, Float, Integer, Long, Short, utf16
from onegram.jcollections import _int32
from onegram.jvm import JavaObject, java_class, java_interface

_TAG = 'Parcel'
_INT32_MAX = 0x7fffffff
_POOL_SIZE = 32
_FLAT_SIZE = 24
_TYPE_BINDER = 0x73622a85
_TYPE_HANDLE = 0x73682a85
_TYPE_FD = 0x66642a85
_FLAG_ACCEPTS_FDS = 0x100
_SCHED_BITS = 0x13
_STABILITY_UNDECLARED = 0
_STABILITY_SYSTEM = 12
_HEADER = 0x53595354
_PENALTY_GATHER = 1 << 31
_UNSET_WORK_SOURCE = -1
_BLOB_INPLACE_LIMIT = 16 * 1024
_BLOB_INPLACE = 0
_BLOB_ASHMEM_IMMUTABLE = 1
_BLOB_ASHMEM_MUTABLE = 2

_OK = 0
_NO_MEMORY = -errno.ENOMEM
_BAD_VALUE = -errno.EINVAL
_BAD_TYPE = -0x7fffffff
_NOT_ENOUGH_DATA = -errno.ENODATA
_PERMISSION_DENIED = -errno.EPERM
_FDS_NOT_ALLOWED = -0x7ffffff9

VAL_NULL = -1
VAL_STRING = 0
VAL_INTEGER = 1
VAL_MAP = 2
VAL_BUNDLE = 3
VAL_PARCELABLE = 4
VAL_SHORT = 5
VAL_LONG = 6
VAL_FLOAT = 7
VAL_DOUBLE = 8
VAL_BOOLEAN = 9
VAL_CHARSEQUENCE = 10
VAL_LIST = 11
VAL_SPARSEARRAY = 12
VAL_BYTEARRAY = 13
VAL_STRINGARRAY = 14
VAL_IBINDER = 15
VAL_PARCELABLEARRAY = 16
VAL_OBJECTARRAY = 17
VAL_INTARRAY = 18
VAL_LONGARRAY = 19
VAL_BYTE = 20
VAL_SERIALIZABLE = 21
VAL_SPARSEBOOLEANARRAY = 22
VAL_BOOLEANARRAY = 23
VAL_CHARSEQUENCEARRAY = 24
VAL_PERSISTABLEBUNDLE = 25
VAL_SIZE = 26
VAL_SIZEF = 27
VAL_DOUBLEARRAY = 28
VAL_CHAR = 29
VAL_SHORTARRAY = 30
VAL_CHARARRAY = 31
VAL_FLOATARRAY = 32

EX_SECURITY = -1
EX_BAD_PARCELABLE = -2
EX_ILLEGAL_ARGUMENT = -3
EX_NULL_POINTER = -4
EX_ILLEGAL_STATE = -5
EX_NETWORK_MAIN_THREAD = -6
EX_UNSUPPORTED_OPERATION = -7
EX_SERVICE_SPECIFIC = -8
EX_PARCELABLE = -9
EX_HAS_NOTED_APPOPS_REPLY_HEADER = -127
EX_HAS_STRICTMODE_REPLY_HEADER = -128
EX_TRANSACTION_FAILED = -129

_LENGTH_PREFIXED = frozenset((VAL_MAP, VAL_PARCELABLE, VAL_LIST, VAL_SPARSEARRAY, VAL_PARCELABLEARRAY, VAL_OBJECTARRAY, VAL_SERIALIZABLE))
_VALUE_NAMES = {VAL_NULL: 'VAL_NULL', VAL_INTEGER: 'VAL_INTEGER', VAL_MAP: 'VAL_MAP', VAL_BUNDLE: 'VAL_BUNDLE', VAL_PERSISTABLEBUNDLE: 'VAL_PERSISTABLEBUNDLE',
                VAL_PARCELABLE: 'VAL_PARCELABLE', VAL_SHORT: 'VAL_SHORT', VAL_LONG: 'VAL_LONG', VAL_FLOAT: 'VAL_FLOAT', VAL_DOUBLE: 'VAL_DOUBLE',
                VAL_BOOLEAN: 'VAL_BOOLEAN', VAL_CHARSEQUENCE: 'VAL_CHARSEQUENCE', VAL_LIST: 'VAL_LIST', VAL_SPARSEARRAY: 'VAL_SPARSEARRAY',
                VAL_BOOLEANARRAY: 'VAL_BOOLEANARRAY', VAL_BYTEARRAY: 'VAL_BYTEARRAY', VAL_STRINGARRAY: 'VAL_STRINGARRAY',
                VAL_CHARSEQUENCEARRAY: 'VAL_CHARSEQUENCEARRAY', VAL_IBINDER: 'VAL_IBINDER', VAL_PARCELABLEARRAY: 'VAL_PARCELABLEARRAY',
                VAL_INTARRAY: 'VAL_INTARRAY', VAL_LONGARRAY: 'VAL_LONGARRAY', VAL_BYTE: 'VAL_BYTE', VAL_SIZE: 'VAL_SIZE', VAL_SIZEF: 'VAL_SIZEF',
                VAL_DOUBLEARRAY: 'VAL_DOUBLEARRAY', VAL_CHAR: 'VAL_CHAR', VAL_SHORTARRAY: 'VAL_SHORTARRAY', VAL_CHARARRAY: 'VAL_CHARARRAY',
                VAL_FLOATARRAY: 'VAL_FLOATARRAY', VAL_OBJECTARRAY: 'VAL_OBJECTARRAY', VAL_SERIALIZABLE: 'VAL_SERIALIZABLE'}
_PRIMITIVE_ARRAY_TYPES = {'boolean': VAL_BOOLEANARRAY, 'byte': VAL_BYTEARRAY, 'int': VAL_INTARRAY, 'long': VAL_LONGARRAY, 'double': VAL_DOUBLEARRAY,
                          'short': VAL_SHORTARRAY, 'char': VAL_CHARARRAY, 'float': VAL_FLOATARRAY}
_ERRNO_MESSAGES = {errno.EBADF: 'Bad file descriptor', errno.ENFILE: 'File table overflow', errno.EMFILE: 'Too many open files',
                   errno.EFBIG: 'File too large', errno.ENOSPC: 'No space left on device', errno.ESPIPE: 'Illegal seek',
                   errno.EROFS: 'Read-only file system', errno.EMLINK: 'Too many links'}
_SPAN_CLASSES = {1: 'android.text.style.AlignmentSpan$Standard', 2: 'android.text.style.ForegroundColorSpan', 3: 'android.text.style.RelativeSizeSpan',
                 4: 'android.text.style.ScaleXSpan', 5: 'android.text.style.StrikethroughSpan', 6: 'android.text.style.UnderlineSpan',
                 7: 'android.text.style.StyleSpan', 8: 'android.text.style.BulletSpan', 9: 'android.text.style.QuoteSpan',
                 10: 'android.text.style.LeadingMarginSpan$Standard', 11: 'android.text.style.URLSpan', 12: 'android.text.style.BackgroundColorSpan',
                 13: 'android.text.style.TypefaceSpan', 14: 'android.text.style.SuperscriptSpan', 15: 'android.text.style.SubscriptSpan',
                 16: 'android.text.style.AbsoluteSizeSpan', 17: 'android.text.style.TextAppearanceSpan', 18: 'android.text.Annotation',
                 19: 'android.text.style.SuggestionSpan', 20: 'android.text.style.SpellCheckSpan', 21: 'android.text.style.SuggestionRangeSpan',
                 22: 'android.text.style.EasyEditSpan', 23: 'android.text.style.LocaleSpan', 24: 'android.text.style.TtsSpan',
                 25: 'android.text.style.AccessibilityClickableSpan', 26: 'android.text.style.AccessibilityURLSpan',
                 27: 'android.text.style.LineBackgroundSpan$Standard', 28: 'android.text.style.LineHeightSpan$Standard',
                 29: 'android.text.style.AccessibilityReplacementSpan'}
_FIRST_SPAN = 1
_LAST_SPAN = 29

_INT = struct.Struct('<i')
_LONG = struct.Struct('<q')
_FLOAT = struct.Struct('<f')
_DOUBLE = struct.Struct('<d')
_FLAT = struct.Struct('<IIQQ')


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _dex():
    from onegram.dex import runtime
    return runtime


def _log():
    return jvm.python_class('android.util.Log')


def _is(value, name):
    java = jvm.find_class(name)
    return java is not None and _dex().is_instance(value, java)


def _pad(length):
    return (length + 3) & ~3


def _status_exception(status):
    if status == _NO_MEMORY:
        return _exc('java.lang.OutOfMemoryError')
    if status in (_BAD_VALUE, _BAD_TYPE):
        return _exc('java.lang.IllegalArgumentException')
    if status == _PERMISSION_DENIED:
        return _exc('java.lang.SecurityException')
    if status == _NOT_ENOUGH_DATA:
        return _exc('android.os.ParcelFormatException', 'Not enough data')
    if status == _FDS_NOT_ALLOWED:
        return _exc('java.lang.RuntimeException', 'Not allowed to write file descriptors here')
    if -status in _ERRNO_MESSAGES:
        return _exc('java.lang.RuntimeException', _ERRNO_MESSAGES[-status])
    return _exc('java.lang.RuntimeException', 'Unknown binder error code. 0x%x' % (status & 0xffffffff))


def _check_bounds(length, offset, count):
    if (offset | count) < 0 or offset > length - count:
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; regionStart=%d; regionLength=%d' % (length, offset, count))


def _require_non_null(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return value


def _modified_utf8(text):
    if text.isascii() and '\x00' not in text:
        return text.encode('ascii')
    units = utf16(text)
    output = bytearray()
    index = 0
    count = len(units)
    while index < count:
        unit = ord(units[index])
        if 0 < unit < 0x80:
            output.append(unit)
        elif unit < 0x800:
            output.extend((0xc0 | (unit >> 6), 0x80 | (unit & 0x3f)))
        elif 0xd800 <= unit <= 0xdbff and index + 1 < count and 0xdc00 <= ord(units[index + 1]) <= 0xdfff:
            point = 0x10000 + ((unit - 0xd800) << 10) + (ord(units[index + 1]) - 0xdc00)
            output.extend((0xf0 | (point >> 18), 0x80 | ((point >> 12) & 0x3f), 0x80 | ((point >> 6) & 0x3f), 0x80 | (point & 0x3f)))
            index += 1
        else:
            output.extend((0xe0 | (unit >> 12), 0x80 | ((unit >> 6) & 0x3f), 0x80 | (unit & 0x3f)))
        index += 1
    return bytes(output)


def _decode_modified_utf8(data):
    end = data.find(b'\x00')
    if end >= 0:
        data = data[:end]
    if data.isascii():
        return data.decode('ascii')
    units = []
    index = 0
    count = len(data)
    while index < count:
        first = data[index]
        index += 1
        if first < 0x80:
            units.append(first)
        elif first & 0xe0 == 0xc0 and index < count:
            units.append(((first & 0x1f) << 6) | (data[index] & 0x3f))
            index += 1
        elif first & 0xf0 == 0xe0 and index + 1 < count:
            units.append(((first & 0x0f) << 12) | ((data[index] & 0x3f) << 6) | (data[index + 1] & 0x3f))
            index += 2
        elif first & 0xf8 == 0xf0 and index + 2 < count:
            point = ((first & 0x07) << 18) | ((data[index] & 0x3f) << 12) | ((data[index + 1] & 0x3f) << 6) | (data[index + 2] & 0x3f)
            point -= 0x10000
            units.extend((0xd800 + (point >> 10), 0xdc00 + (point & 0x3ff)))
            index += 3
        else:
            units.append(first)
    return struct.pack('<%dH' % len(units), *units).decode('utf-16-le', 'surrogatepass')


def _box_kind(value):
    if isinstance(value, bool):
        return 'java.lang.Boolean'
    if isinstance(value, int):
        kind = type(value)
        if kind in (Long, Short, Byte):
            return kind.__javaclass__.getName()
        if kind is Integer:
            return 'java.lang.Integer'
        return 'java.lang.Integer' if -(1 << 31) <= value <= _INT32_MAX else 'java.lang.Long'
    if isinstance(value, float):
        if isinstance(value, (Float, jvm.Float32)):
            return 'java.lang.Float'
        return 'java.lang.Double'
    return None


def _component_name(value):
    if not isinstance(value, jvm.JavaArray):
        return None
    return type(value).__javaclass__.getComponentType().getName()


def _array_of(value, name):
    return isinstance(value, jvm.JavaArray) and _dex().is_instance(value, jvm.array_type(name).__javaclass__)


def _value_text(value):
    return jcollections.jstr(value)


def _entries(values):
    if isinstance(values, _ArrayMap):
        return values._items()
    return [(entry.getKey(), entry.getValue()) for entry in values.entrySet()]


def _new_array_map(capacity):
    return jvm.python_class('android.util.ArrayMap')(int(capacity))


class _OwnedDescriptor(object):
    __slots__ = ('fd', '_finalizer', '__weakref__')

    def __init__(self, fd):
        self.fd = fd
        self._finalizer = weakref.finalize(self, _close_quietly, fd)

    def close(self):
        self._finalizer()


def _close_quietly(fd):
    try:
        os.close(fd)
    except OSError:
        pass


def _ashmem_key(fd):
    result = os.fstat(fd)
    return result.st_dev, result.st_ino


def _ashmem_create(size):
    fd, path = tempfile.mkstemp(prefix='ashmem')
    os.unlink(path)
    try:
        os.ftruncate(fd, size)
        with _pool_lock:
            _ashmem_regions[_ashmem_key(fd)] = mmap.PROT_READ | mmap.PROT_WRITE
    except OSError:
        _close_quietly(fd)
        raise
    return fd


def _ashmem_valid(fd):
    try:
        key = _ashmem_key(fd)
    except OSError:
        return False
    with _pool_lock:
        return key in _ashmem_regions


def _ashmem_size(fd):
    result = os.fstat(fd)
    return result.st_size if stat.S_ISREG(result.st_mode) else -1


def _duplicate(fd):
    try:
        return os.dup(fd), _OK
    except OSError as error:
        return -1, -error.errno


class _ObjectEntry(object):
    __slots__ = ('value', 'owned')

    def __init__(self, value, owned):
        self.value = value
        self.owned = owned


def write_char_sequence(text, parcel, flags):
    if text is not None and not isinstance(text, str) and _is(text, 'android.text.Spanned'):
        parcel.writeInt(0)
        parcel.writeString8(text.toString())
        spans = text.getSpans(0, text.length(), jvm.find_class('java.lang.Object'))
        for span in spans:
            target = span
            if _is(target, 'android.text.style.CharacterStyle'):
                target = target.getUnderlying()
            if not _is(target, 'android.text.ParcelableSpan'):
                continue
            identifier = int(target.getSpanTypeIdInternal())
            if identifier < _FIRST_SPAN or identifier > _LAST_SPAN:
                _log().e('TextUtils', 'External class "' + target.getClass().getSimpleName() + '" is attempting to use the frameworks-only ParcelableSpan interface')
                continue
            parcel.writeInt(identifier)
            target.writeToParcelInternal(parcel, flags)
            parcel.writeInt(text.getSpanStart(span))
            parcel.writeInt(text.getSpanEnd(span))
            parcel.writeInt(text.getSpanFlags(span))
        parcel.writeInt(0)
        return
    parcel.writeInt(1)
    parcel.writeString8(None if text is None else (text if isinstance(text, str) else text.toString()))


def read_char_sequence(parcel):
    kind = parcel.readInt()
    string = parcel.readString8()
    if string is None:
        return None
    if kind == 1:
        return string
    spannable = jvm.python_class('android.text.SpannableString')(string)
    while True:
        kind = parcel.readInt()
        if kind == 0:
            break
        name = _SPAN_CLASSES.get(kind)
        if name is None:
            raise _exc('java.lang.RuntimeException', 'bogus span encoding ' + str(kind))
        span = jvm.python_class(name)(parcel)
        spannable.setSpan(span, parcel.readInt(), parcel.readInt(), parcel.readInt())
    return spannable


@java_class('android.os.Parcel')
class Parcel(JavaObject):
    FLAG_IS_REPLY_FROM_BLOCKING_ALLOWED_OBJECT = 1 << 0
    FLAG_PROPAGATE_ALLOW_BLOCKING = 1 << 1
    EX_HAS_NOTED_APPOPS_REPLY_HEADER = EX_HAS_NOTED_APPOPS_REPLY_HEADER
    STRING_CREATOR = None

    @java_class('android.os.Parcel$ReadWriteHelper')
    class ReadWriteHelper(JavaObject):
        DEFAULT = None

        def writeString8(self, parcel, value):
            parcel.writeString8NoHelper(value)

        def writeString16(self, parcel, value):
            parcel.writeString16NoHelper(value)

        def readString8(self, parcel):
            return parcel.readString8NoHelper()

        def readString16(self, parcel):
            return parcel.readString16NoHelper()

    @java_interface('android.os.Parcel$SquashReadHelper')
    class SquashReadHelper(JavaObject):
        def readRawParceled(self, parcel):
            raise _exc('java.lang.AbstractMethodError', 'android.os.Parcel$SquashReadHelper.readRawParceled')

    def _initialize(self):
        self._data = bytearray()
        self._size = 0
        self._position = 0
        self._objects = []
        self._entries = {}
        self._has_fds = False
        self._fds_known = True
        self._allow_fds = True
        self._header_present = False
        self._work_source_position = 0
        self._sensitive = False
        self._recycled = False
        self._class_cookies = None
        self._flags = 0
        self._helper = Parcel.ReadWriteHelper.DEFAULT
        self._allow_squashing = False
        self._written_squashable = None
        self._read_squashable = None

    @staticmethod
    def _create():
        parcel = Parcel.__new__(Parcel)
        parcel._initialize()
        with _pool_lock:
            _live_parcels.add(parcel)
        return parcel

    @staticmethod
    def obtain(*binder):
        with _pool_lock:
            parcel = _owned_pool.pop() if _owned_pool else None
        if parcel is None:
            parcel = Parcel._create()
        else:
            parcel._recycled = False
            parcel._helper = Parcel.ReadWriteHelper.DEFAULT
        if binder:
            parcel._mark_for_binder(binder[0])
        return parcel

    def _mark_for_binder(self, binder):
        if binder is None:
            raise _exc('java.lang.NullPointerException', 'Null binder specified for markForBinder')

    def recycle(self):
        if self._recycled:
            log = _log()
            log.wtf(_TAG, 'Recycle called on unowned Parcel. (recycle twice?) Here: ' + log.getStackTraceString(_exc('java.lang.Throwable')) +
                    ' Original recycle call (if DEBUG_RECYCLE): ', None)
            return
        self._recycled = True
        self._class_cookies = None
        self._free_buffer()
        with _pool_lock:
            if len(_owned_pool) < _POOL_SIZE:
                _owned_pool.append(self)

    def _free_buffer(self):
        self._flags = 0
        self._reset_squashing_state()
        self._free_data()
        self._helper = Parcel.ReadWriteHelper.DEFAULT

    def _reset_squashing_state(self):
        if self._allow_squashing:
            jvm.python_class('android.util.Slog').wtf(_TAG, "allowSquashing wasn't restored.")
        self._written_squashable = None
        self._read_squashable = None
        self._allow_squashing = False

    def _free_data(self):
        self._release_objects(0)
        if self._sensitive:
            self._data[:] = bytes(len(self._data))
        self._data = bytearray()
        self._size = 0
        self._position = 0
        self._has_fds = False
        self._fds_known = True
        self._allow_fds = True
        self._header_present = False
        self._work_source_position = 0
        self._sensitive = False

    def _release_objects(self, start):
        kept = [offset for offset in self._objects if offset < start]
        for offset in self._objects[len(kept):]:
            entry = self._entries.pop(offset, None)
            if entry is not None and entry.owned:
                entry.value.close()
        self._objects = kept

    def setReadWriteHelper(self, helper):
        self._helper = helper if helper is not None else Parcel.ReadWriteHelper.DEFAULT

    def hasReadWriteHelper(self):
        return self._helper is not None and self._helper is not Parcel.ReadWriteHelper.DEFAULT

    @staticmethod
    def getGlobalAllocSize():
        with _pool_lock:
            return sum(len(parcel._data) for parcel in list(_live_parcels))

    @staticmethod
    def getGlobalAllocCount():
        with _pool_lock:
            return sum(1 for parcel in list(_live_parcels) if parcel._data)

    def markSensitive(self):
        self._sensitive = True

    def isForRpc(self):
        return False

    def getFlags(self):
        return self._flags

    def setFlags(self, flags):
        self._flags = int(flags)

    def addFlags(self, flags):
        self._flags |= int(flags)

    def _has_flags(self, flags):
        return self._flags & flags == flags

    def setPropagateAllowBlocking(self):
        self.addFlags(Parcel.FLAG_PROPAGATE_ALLOW_BLOCKING)

    def dataSize(self):
        return max(self._size, self._position)

    def dataAvail(self):
        return self.dataSize() - self._position

    def dataPosition(self):
        return self._position

    def dataCapacity(self):
        return len(self._data)

    def setDataSize(self, size):
        size = int(size)
        if size < 0:
            raise _status_exception(_BAD_VALUE)
        self._continue_write(size)
        self._size = size

    def setDataPosition(self, position):
        position = int(position)
        if position < 0:
            raise _exc('java.lang.RuntimeException', 'Parcel::setDataPosition: pos too large')
        self._position = position

    def setDataCapacity(self, size):
        size = int(size)
        if size < 0:
            raise _status_exception(_BAD_VALUE)
        if size > len(self._data):
            self._continue_write(size)

    def _continue_write(self, desired):
        if desired < self._size and self._objects:
            self._release_objects(desired)
            self._fds_known = False
        if desired > len(self._data):
            self._data.extend(bytes(desired - len(self._data)))
        else:
            if self._size > desired:
                self._size = desired
            if self._position > desired:
                self._position = desired

    def pushAllowFds(self, allow):
        previous = self._allow_fds
        if not allow:
            self._allow_fds = False
        return previous

    def restoreAllowFds(self, previous):
        self._allow_fds = bool(previous)

    def marshall(self):
        if self._objects:
            raise _exc('java.lang.RuntimeException', 'Tried to marshall a Parcel that contains objects (binders or FDs).')
        size = self.dataSize()
        return jvm.array_type('byte')(bytes(self._data[:size]).ljust(size, b'\x00'))

    def unmarshall(self, data, offset, length):
        offset, length = int(offset), int(length)
        if length < 0:
            return
        raw = bytes(data)
        self.setDataSize(length)
        self._position = 0
        start = self._write_inplace(length)
        self._data[start:start + length] = raw[offset:offset + length].ljust(length, b'\x00')

    def appendFrom(self, parcel, offset, length):
        status = self._append_from(parcel, int(offset), int(length))
        if status != _OK:
            raise _status_exception(status)

    def _append_from(self, source, offset, length):
        if length == 0:
            return _OK
        if length < 0 or offset < 0:
            return _BAD_VALUE
        if offset > source._size or length > source._size or offset + length > source._size:
            return _BAD_VALUE
        start = self._position
        if self._size + length > len(self._data):
            self._grow(length)
        self._data[start:start + length] = source._data[offset:offset + length]
        self._position += length
        self._size += length
        status = _OK
        for position in source._objects:
            if position < offset or position + _FLAT_SIZE > offset + length:
                continue
            target = position - offset + start
            entry = source._entries[position]
            kind = _FLAT.unpack_from(self._data, target)[0]
            if kind == _TYPE_FD:
                duplicate, failure = _duplicate(entry.value.fd)
                owned = _OwnedDescriptor(duplicate) if failure == _OK else _OwnedDescriptor(-1)
                _FLAT.pack_into(self._data, target, _TYPE_FD, 0, duplicate & 0xffffffff, 1)
                self._add_object(target, _ObjectEntry(owned, True))
                self._has_fds = self._fds_known = True
                if not self._allow_fds:
                    status = _FDS_NOT_ALLOWED
            else:
                self._add_object(target, _ObjectEntry(entry.value, False))
        return status

    def _add_object(self, offset, entry):
        previous = self._entries.get(offset)
        if previous is None:
            self._objects.append(offset)
        elif previous.owned:
            previous.value.close()
        self._entries[offset] = entry

    def compareData(self, other):
        size = self.dataSize()
        other_size = other.dataSize()
        if size != other_size:
            return -1 if size < other_size else 1
        return _compare(self._padded(size), 0, other._padded(size), 0, size)

    @staticmethod
    def _compare_ranges(first, first_offset, second, second_offset, length):
        first_offset, second_offset, length = int(first_offset), int(second_offset), int(length)
        if length < 0 or first_offset < 0 or second_offset < 0 or first_offset + length > first._size or second_offset + length > second._size:
            raise _status_exception(_BAD_VALUE)
        return _compare(first._data, first_offset, second._data, second_offset, length) == 0

    def _padded(self, size):
        data = self._data
        return data if len(data) >= size else data + bytes(size - len(data))

    def setClassCookie(self, clazz, cookie):
        if self._class_cookies is None:
            self._class_cookies = _ArrayMap()
        self._class_cookies.put(clazz, cookie)

    def getClassCookie(self, clazz):
        return self._class_cookies.get(clazz) if self._class_cookies is not None else None

    def adoptClassCookies(self, source):
        self._class_cookies = source._class_cookies

    def copyClassCookies(self):
        return _ArrayMap(self._class_cookies)

    def putClassCookies(self, cookies):
        if cookies is None:
            return
        if self._class_cookies is None:
            self._class_cookies = _ArrayMap()
        self._class_cookies.putAll(cookies)

    def _has_fds_instance(self, *range_arguments):
        if range_arguments:
            offset, length = int(range_arguments[0]), int(range_arguments[1])
            if length < 0 or offset < 0 or offset + length > self._size:
                raise _status_exception(_BAD_VALUE)
            for position in self._objects:
                if position < offset or position + _FLAT_SIZE > offset + length:
                    continue
                if _FLAT.unpack_from(self._data, position)[0] == _TYPE_FD:
                    return True
            return False
        if not self._fds_known:
            self._has_fds = any(_FLAT.unpack_from(self._data, position)[0] == _TYPE_FD for position in self._objects if position + _FLAT_SIZE <= len(self._data))
            self._fds_known = True
        return self._has_fds

    @staticmethod
    def _has_fds_static(value):
        if isinstance(value, Parcel):
            return value.hasFileDescriptors()
        if isinstance(value, LazyValue):
            return value.hasFileDescriptors()
        if value is None or isinstance(value, (str, bool, int, float)):
            return False
        runtime = _dex()
        if runtime.is_instance(value, Parcelable.__javaclass__):
            return bool(value.describeContents() & Parcelable.CONTENTS_FILE_DESCRIPTOR)
        if isinstance(value, _ArrayMap) or runtime.is_instance(value, jvm.require_class('java.util.Map')):
            return any(Parcel._has_fds_static(key) or Parcel._has_fds_static(item) for key, item in _entries(value))
        if not isinstance(value, jvm.JavaArray) and runtime.is_instance(value, jvm.require_class('java.util.List')):
            return any(Parcel._has_fds_static(value.get(index)) for index in range(value.size()))
        if _is(value, 'android.util.SparseArray'):
            return any(Parcel._has_fds_static(value.valueAt(index)) for index in range(value.size()))
        if isinstance(value, jvm.JavaArray) and not type(value).__javaclass__.getComponentType().isPrimitive():
            return any(Parcel._has_fds_static(item) for item in value)
        Parcel.getValueType(value)
        return False

    def writeInterfaceToken(self, name):
        policy = jvm.python_class('android.os.StrictMode').getThreadPolicyMask()
        self._write_int32(_int32(int(policy) | _PENALTY_GATHER))
        if not self._header_present:
            self._work_source_position = self._position
            self._header_present = True
        self._write_int32(_UNSET_WORK_SOURCE)
        self._write_int32(_HEADER)
        self._write_string16(name)

    def enforceInterface(self, name):
        self._read_int32()
        if not self._header_present:
            self._work_source_position = self._position
            self._header_present = True
        self._read_int32()
        header = self._read_int32()
        if header != _HEADER:
            _log().e(_TAG, 'Expecting header 0x%x but found 0x%x. Mixing copies of libbinder?' % (_HEADER, header & 0xffffffff))
            raise _exc('java.lang.SecurityException', 'Binder invocation to an incorrect interface')
        found = self._read_string16()
        if found != name:
            _log().w(_TAG, "**** enforceInterface() expected '%s' but read '%s'" % (name, '' if found is None else found))
            raise _exc('java.lang.SecurityException', 'Binder invocation to an incorrect interface')

    def enforceNoDataAvail(self):
        available = self.dataAvail()
        if available > 0:
            raise BadParcelableException('Parcel data not fully consumed, unread size: ' + str(available))

    def replaceCallingWorkSourceUid(self, uid):
        if not self._header_present:
            return False
        position = self._position
        self._position = self._work_source_position
        self._write_int32(int(uid))
        self._position = position
        return True

    def readCallingWorkSourceUid(self):
        if not self._header_present:
            return _UNSET_WORK_SOURCE
        position = self._position
        self._position = self._work_source_position
        uid = self._read_int32()
        self._position = position
        return uid

    def _grow(self, length):
        capacity = max(((self._size + length) * 3) // 2, 128)
        capacity = max(capacity, self._position + length)
        self._continue_write(capacity)

    def _finish_write(self, length):
        self._position += length
        if self._position > self._size:
            self._size = self._position

    def _reserve(self, length):
        if self._position + length > len(self._data):
            self._grow(length)
        return self._position

    def _write_struct(self, packer, value):
        start = self._reserve(packer.size)
        packer.pack_into(self._data, start, value)
        self._finish_write(packer.size)

    def _write_int32(self, value):
        self._write_struct(_INT, _int32(int(value)))

    def _write_inplace(self, length):
        padded = _pad(length)
        start = self._reserve(padded)
        if padded != length:
            self._data[start + length:start + padded] = bytes(padded - length)
        self._finish_write(padded)
        return start

    def _check_read(self, start, end):
        if self._objects:
            for offset in self._objects:
                if offset < end and start < offset + _FLAT_SIZE:
                    _log().e(_TAG, 'Attempt to read from protected data in Parcel 0x%x' % id(self))
                    return False
        return True

    def _read_struct(self, packer):
        start = self._position
        end = start + packer.size
        if end > self._size:
            return None
        self._position = end
        if not self._check_read(start, end):
            return None
        return packer.unpack_from(self._data, start)[0]

    def _read_int32(self):
        value = self._read_struct(_INT)
        return 0 if value is None else value

    def _read_inplace(self, length):
        padded = _pad(length)
        start = self._position
        if start + padded > self._size:
            return None
        self._position = start + padded
        if not self._check_read(start, start + padded):
            return None
        return start

    def writeByteArray(self, value, *region):
        if value is None:
            self.writeInt(-1)
            return
        offset, length = (int(region[0]), int(region[1])) if region else (0, len(value))
        _check_bounds(len(value), offset, length)
        self._write_int32(length)
        start = self._write_inplace(length)
        self._data[start:start + length] = bytes(value[offset:offset + length])

    def writeBlob(self, value, *region):
        if value is None:
            self.writeInt(-1)
            return
        offset, length = (int(region[0]), int(region[1])) if region else (0, len(value))
        _check_bounds(len(value), offset, length)
        self._write_int32(length)
        payload = bytes(value[offset:offset + length])
        if length <= _BLOB_INPLACE_LIMIT or not self._allow_fds:
            self._write_int32(_BLOB_INPLACE)
            start = self._write_inplace(length)
            self._data[start:start + length] = payload
            return
        try:
            fd = _ashmem_create(length)
            os.pwrite(fd, payload, 0)
            with _pool_lock:
                _ashmem_regions[_ashmem_key(fd)] = mmap.PROT_READ
        except OSError as error:
            raise _status_exception(-error.errno)
        self._write_int32(_BLOB_ASHMEM_IMMUTABLE)
        status = self._write_fd(fd, True)
        if status != _OK:
            raise _status_exception(status)

    def writeInt(self, value):
        self._write_int32(value)

    def writeLong(self, value):
        value = int(value) & 0xffffffffffffffff
        self._write_struct(_LONG, value - (1 << 64) if value >> 63 else value)

    def writeFloat(self, value):
        self._write_struct(_FLOAT, float(value))

    def writeDouble(self, value):
        self._write_struct(_DOUBLE, float(value))

    def writeString(self, value):
        self.writeString16(value)

    def writeString8(self, value):
        self._helper.writeString8(self, value)

    def writeString16(self, value):
        self._helper.writeString16(self, value)

    def writeStringNoHelper(self, value):
        self.writeString16NoHelper(value)

    def writeString8NoHelper(self, value):
        self._write_string8(value)

    def writeString16NoHelper(self, value):
        self._write_string16(value)

    def _write_string8(self, value):
        if value is None:
            self._write_int32(-1)
            return
        encoded = _modified_utf8(value)
        self._write_int32(len(encoded))
        start = self._write_inplace(len(encoded) + 1)
        self._data[start:start + len(encoded)] = encoded
        self._data[start + len(encoded)] = 0

    def _write_string16(self, value):
        if value is None:
            self._write_int32(-1)
            return
        encoded = value.encode('utf-16-le', 'surrogatepass')
        self._write_int32(len(encoded) // 2)
        start = self._write_inplace(len(encoded) + 2)
        self._data[start:start + len(encoded)] = encoded
        self._data[start + len(encoded):start + len(encoded) + 2] = b'\x00\x00'

    def writeBoolean(self, value):
        self.writeInt(1 if value else 0)

    def writeCharSequence(self, value):
        write_char_sequence(value, self, 0)

    def writeStrongBinder(self, binder):
        if binder is None:
            self._write_flat(_TYPE_BINDER, _SCHED_BITS, 0, 0, None)
            self._write_int32(_STABILITY_UNDECLARED)
            return
        token = id(binder)
        self._write_flat(_TYPE_BINDER, _FLAG_ACCEPTS_FDS | _SCHED_BITS, token, token, _ObjectEntry(binder, False))
        self._write_int32(_STABILITY_SYSTEM)

    def _write_flat(self, kind, flags, handle, cookie, entry):
        if kind == _TYPE_FD and not self._allow_fds:
            return _FDS_NOT_ALLOWED
        start = self._reserve(_FLAT_SIZE)
        _FLAT.pack_into(self._data, start, kind, flags, handle, cookie)
        if kind == _TYPE_FD:
            self._has_fds = self._fds_known = True
        if entry is not None:
            self._add_object(start, entry)
        self._finish_write(_FLAT_SIZE)
        return _OK

    def _write_fd(self, fd, take_ownership):
        owned = _OwnedDescriptor(fd)
        status = self._write_flat(_TYPE_FD, 0, fd & 0xffffffff, 1 if take_ownership else 0, _ObjectEntry(owned, True))
        if status != _OK:
            owned.close()
        return status

    def writeStrongInterface(self, value):
        self.writeStrongBinder(None if value is None else value.asBinder())

    def writeFileDescriptor(self, descriptor):
        duplicate, status = _duplicate(descriptor.fileno() if descriptor is not None else -1)
        if status == _OK:
            status = self._write_fd(duplicate, True)
        if status != _OK:
            raise _status_exception(status)

    def writeRawFileDescriptor(self, descriptor):
        self.writeFileDescriptor(descriptor)

    def writeRawFileDescriptorArray(self, values):
        if values is None:
            self.writeInt(-1)
            return
        self.writeInt(len(values))
        for value in values:
            self.writeRawFileDescriptor(value)

    def writeByte(self, value):
        self.writeInt(int(value))

    def writeMap(self, values):
        self._write_map(values)

    def _write_map(self, values):
        if values is None:
            self.writeInt(-1)
            return
        entries = values.entrySet()
        size = entries.size()
        self.writeInt(size)
        for entry in entries:
            self.writeValue(entry.getKey())
            self.writeValue(entry.getValue())
            size -= 1
        if size != 0:
            raise BadParcelableException('Map size does not match number of entries!')

    def _write_array_map(self, values):
        if values is None:
            self.writeInt(-1)
            return
        items = _entries(values)
        self.writeInt(len(items))
        for key, value in items:
            self.writeString(key)
            self.writeValue(value)

    def writeArrayMap(self, values):
        self._write_array_map(values)

    def writeTypedArrayMap(self, values, flags):
        if values is None:
            self.writeInt(-1)
            return
        items = _entries(values)
        self.writeInt(len(items))
        for key, value in items:
            self.writeString(key)
            self.writeTypedObject(value, flags)

    def writeArraySet(self, values):
        size = values.size() if values is not None else -1
        self.writeInt(size)
        for index in range(size):
            self.writeValue(values.valueAt(index))

    def writeBundle(self, value):
        if value is None:
            self.writeInt(-1)
            return
        value.writeToParcel(self, 0)

    def writePersistableBundle(self, value):
        if value is None:
            self.writeInt(-1)
            return
        value.writeToParcel(self, 0)

    def writeSize(self, value):
        self.writeInt(value.getWidth())
        self.writeInt(value.getHeight())

    def writeSizeF(self, value):
        self.writeFloat(value.getWidth())
        self.writeFloat(value.getHeight())

    def writeList(self, values):
        if values is None:
            self.writeInt(-1)
            return
        count = values.size()
        self.writeInt(count)
        for index in range(count):
            self.writeValue(values.get(index))

    def writeArray(self, values):
        if values is None:
            self.writeInt(-1)
            return
        self.writeInt(len(values))
        for value in values:
            self.writeValue(value)

    def writeSparseArray(self, values):
        if values is None:
            self.writeInt(-1)
            return
        count = values.size()
        self.writeInt(count)
        for index in range(count):
            self.writeInt(values.keyAt(index))
            self.writeValue(values.valueAt(index))

    def writeSparseBooleanArray(self, values):
        if values is None:
            self.writeInt(-1)
            return
        count = values.size()
        self.writeInt(count)
        for index in range(count):
            self.writeInt(values.keyAt(index))
            self.writeByte(1 if values.valueAt(index) else 0)

    def writeSparseIntArray(self, values):
        if values is None:
            self.writeInt(-1)
            return
        count = values.size()
        self.writeInt(count)
        for index in range(count):
            self.writeInt(values.keyAt(index))
            self.writeInt(values.valueAt(index))

    def _write_array(self, values, writer):
        if values is None:
            self.writeInt(-1)
            return
        self.writeInt(len(values))
        for value in values:
            writer(value)

    def writeBooleanArray(self, values):
        self._write_array(values, lambda value: self.writeInt(1 if value else 0))

    def writeShortArray(self, values):
        self._write_array(values, self.writeInt)

    def writeCharArray(self, values):
        self._write_array(values, lambda value: self.writeInt(ord(value) if isinstance(value, str) else int(value)))

    def writeIntArray(self, values):
        self._write_array(values, self.writeInt)

    def writeLongArray(self, values):
        self._write_array(values, self.writeLong)

    def writeFloatArray(self, values):
        self._write_array(values, self.writeFloat)

    def writeDoubleArray(self, values):
        self._write_array(values, self.writeDouble)

    def writeStringArray(self, values):
        self.writeString16Array(values)

    def writeString8Array(self, values):
        self._write_array(values, self.writeString8)

    def writeString16Array(self, values):
        self._write_array(values, self.writeString16)

    def writeBinderArray(self, values):
        self._write_array(values, self.writeStrongBinder)

    def writeInterfaceArray(self, values):
        self._write_array(values, self.writeStrongInterface)

    def writeCharSequenceArray(self, values):
        self._write_array(values, self.writeCharSequence)

    def writeCharSequenceList(self, values):
        self._write_list(values, self.writeCharSequence)

    def _write_list(self, values, writer):
        if values is None:
            self.writeInt(-1)
            return
        count = values.size()
        self.writeInt(count)
        for index in range(count):
            writer(values.get(index))

    def writeTypedList(self, values, flags=0):
        self._write_list(values, lambda value: self.writeTypedObject(value, flags))

    def writeTypedSparseArray(self, values, flags):
        if values is None:
            self.writeInt(-1)
            return
        count = values.size()
        self.writeInt(count)
        for index in range(count):
            self.writeInt(values.keyAt(index))
            self.writeTypedObject(values.valueAt(index), flags)

    def writeStringList(self, values):
        self._write_list(values, self.writeString)

    def writeBinderList(self, values):
        self._write_list(values, self.writeStrongBinder)

    def writeInterfaceList(self, values):
        self._write_list(values, self.writeStrongInterface)

    def writeParcelableList(self, values, flags):
        self._write_list(values, lambda value: self.writeParcelable(value, flags))

    def writeTypedArray(self, values, flags):
        self._write_array(values, lambda value: self.writeTypedObject(value, flags))

    def writeTypedObject(self, value, flags):
        if value is not None:
            self.writeInt(1)
            value.writeToParcel(self, flags)
        else:
            self.writeInt(0)

    def writeFixedArray(self, value, flags, *dimensions):
        if value is None:
            self.writeInt(-1)
            return
        if len(dimensions) == 1 and isinstance(dimensions[0], (list, tuple, jvm.JavaArray)):
            dimensions = tuple(dimensions[0])
        self._write_fixed_array(value, int(flags), 0, [int(item) for item in dimensions])

    def _write_fixed_array(self, value, flags, index, dimensions):
        if index >= len(dimensions):
            raise BadParcelableException('Array has more dimensions than expected: ' + str(len(dimensions)))
        length = dimensions[index]
        if value is None:
            raise BadParcelableException("Non-null array shouldn't have a null array.")
        if not isinstance(value, jvm.JavaArray):
            raise BadParcelableException('Not an array: ' + _value_text(value))
        if len(value) != length:
            raise BadParcelableException('bad length: expected %d, but got %d' % (length, len(value)))
        component = type(value).__javaclass__.getComponentType()
        if not component.isArray() and index + 1 != len(dimensions):
            raise BadParcelableException('Array has fewer dimensions than expected: ' + str(len(dimensions)))
        name = component.getName()
        writers = {'boolean': self.writeBooleanArray, 'byte': self.writeByteArray, 'char': self.writeCharArray, 'int': self.writeIntArray,
                   'long': self.writeLongArray, 'float': self.writeFloatArray, 'double': self.writeDoubleArray, 'android.os.IBinder': self.writeBinderArray}
        if name in writers:
            writers[name](value)
        elif jvm.require_class('android.os.IInterface').isAssignableFrom(component):
            self.writeInterfaceArray(value)
        elif Parcelable.__javaclass__.isAssignableFrom(component):
            self.writeTypedArray(value, flags)
        elif component.isArray():
            self.writeInt(length)
            for item in value:
                self._write_fixed_array(item, flags, index + 1, dimensions)
        else:
            raise BadParcelableException('unknown type for fixed-size array: ' + component.toString())

    def _write_value_object(self, value):
        if isinstance(value, LazyValue):
            value.writeToParcel(self)
            return
        kind = Parcel.getValueType(value)
        self.writeInt(kind)
        if kind in _LENGTH_PREFIXED:
            length_position = self._position
            self.writeInt(-1)
            start = self._position
            self._write_value_typed(kind, value)
            end = self._position
            self._position = length_position
            self.writeInt(end - start)
            self._position = end
        else:
            self._write_value_typed(kind, value)

    def writeValue(self, *arguments):
        if len(arguments) == 2:
            self._write_value_typed(int(arguments[0]), arguments[1])
            return
        self._write_value_object(arguments[0])

    @staticmethod
    def getValueType(value):
        if value is None:
            return VAL_NULL
        if isinstance(value, str):
            return VAL_STRING
        kind = _box_kind(value)
        if kind == 'java.lang.Integer':
            return VAL_INTEGER
        runtime = _dex()
        if kind is None:
            if isinstance(value, _ArrayMap) or runtime.is_instance(value, jvm.require_class('java.util.Map')):
                return VAL_MAP
            if isinstance(value, Bundle):
                return VAL_BUNDLE
            if isinstance(value, PersistableBundle):
                return VAL_PERSISTABLEBUNDLE
            if _is(value, 'android.util.SizeF'):
                return VAL_SIZEF
            if runtime.is_instance(value, Parcelable.__javaclass__):
                return VAL_PARCELABLE
        scalar = {'java.lang.Short': VAL_SHORT, 'java.lang.Long': VAL_LONG, 'java.lang.Float': VAL_FLOAT, 'java.lang.Double': VAL_DOUBLE,
                  'java.lang.Boolean': VAL_BOOLEAN}
        if kind in scalar:
            return scalar[kind]
        if kind is None:
            if runtime.is_instance(value, jvm.require_class('java.lang.CharSequence')):
                return VAL_CHARSEQUENCE
            if not isinstance(value, jvm.JavaArray) and runtime.is_instance(value, jvm.require_class('java.util.List')):
                return VAL_LIST
            if _is(value, 'android.util.SparseArray'):
                return VAL_SPARSEARRAY
            component = _component_name(value)
            if component == 'boolean':
                return VAL_BOOLEANARRAY
            if component == 'byte':
                return VAL_BYTEARRAY
            if _array_of(value, 'java.lang.String'):
                return VAL_STRINGARRAY
            if _array_of(value, 'java.lang.CharSequence'):
                return VAL_CHARSEQUENCEARRAY
            if _is(value, 'android.os.IBinder'):
                return VAL_IBINDER
            if _array_of(value, 'android.os.Parcelable'):
                return VAL_PARCELABLEARRAY
            if component == 'int':
                return VAL_INTARRAY
            if component == 'long':
                return VAL_LONGARRAY
        if kind == 'java.lang.Byte':
            return VAL_BYTE
        if kind is None:
            if _is(value, 'android.util.Size'):
                return VAL_SIZE
            component = _component_name(value)
            if component in ('double', 'short', 'char', 'float'):
                return _PRIMITIVE_ARRAY_TYPES[component]
            if component == 'java.lang.Object':
                return VAL_OBJECTARRAY
            from onegram.emulation.android_os import _serializable
            if isinstance(value, jvm.JavaArray) or _serializable(value):
                return VAL_SERIALIZABLE
        raise _exc('java.lang.IllegalArgumentException', 'Parcel: unknown type for value ' + _value_text(value))

    def _write_value_typed(self, kind, value):
        if kind == VAL_NULL:
            return
        writers = {VAL_STRING: self.writeString, VAL_INTEGER: self.writeInt, VAL_MAP: self.writeMap, VAL_BUNDLE: self.writeBundle,
                   VAL_PERSISTABLEBUNDLE: self.writePersistableBundle, VAL_PARCELABLE: lambda item: self.writeParcelable(item, 0),
                   VAL_SHORT: self.writeInt, VAL_LONG: self.writeLong, VAL_FLOAT: self.writeFloat, VAL_DOUBLE: self.writeDouble,
                   VAL_BOOLEAN: self.writeBoolean, VAL_CHARSEQUENCE: self.writeCharSequence, VAL_LIST: self.writeList,
                   VAL_SPARSEARRAY: self.writeSparseArray, VAL_BOOLEANARRAY: self.writeBooleanArray, VAL_BYTEARRAY: self.writeByteArray,
                   VAL_STRINGARRAY: self.writeStringArray, VAL_CHARSEQUENCEARRAY: self.writeCharSequenceArray, VAL_IBINDER: self.writeStrongBinder,
                   VAL_PARCELABLEARRAY: lambda item: self.writeParcelableArray(item, 0), VAL_INTARRAY: self.writeIntArray,
                   VAL_LONGARRAY: self.writeLongArray, VAL_BYTE: self.writeInt, VAL_SIZE: self.writeSize, VAL_SIZEF: self.writeSizeF,
                   VAL_DOUBLEARRAY: self.writeDoubleArray, VAL_CHAR: lambda item: self.writeInt(ord(item) if isinstance(item, str) else int(item)),
                   VAL_SHORTARRAY: self.writeShortArray, VAL_CHARARRAY: self.writeCharArray, VAL_FLOATARRAY: self.writeFloatArray,
                   VAL_OBJECTARRAY: self.writeArray, VAL_SERIALIZABLE: self.writeSerializable}
        writer = writers.get(kind)
        if writer is None:
            raise _exc('java.lang.RuntimeException', 'Parcel: unable to marshal value ' + _value_text(value))
        writer(value)

    def writeParcelable(self, value, flags):
        if value is None:
            self.writeString(None)
            return
        self.writeParcelableCreator(value)
        value.writeToParcel(self, flags)

    def writeParcelableCreator(self, value):
        self.writeString(_dex().class_of(value).getName())

    def allowSquashing(self):
        previous = self._allow_squashing
        self._allow_squashing = True
        return previous

    def restoreAllowSquashing(self, previous):
        self._allow_squashing = bool(previous)
        if not self._allow_squashing:
            self._written_squashable = None

    def maybeWriteSquashed(self, value):
        if not self._allow_squashing:
            self.writeInt(0)
            return False
        if self._written_squashable is None:
            self._written_squashable = {}
        first = self._written_squashable.get(id(value))
        if first is not None:
            self.writeInt(self._position - first[0] + 4)
            return True
        self.writeInt(0)
        self._written_squashable[id(value)] = (self._position, value)
        return False

    def readSquashed(self, reader):
        offset = self.readInt()
        position = self._position
        if offset == 0:
            value = reader.readRawParceled(self)
            if self._read_squashable is None:
                self._read_squashable = {}
            self._read_squashable[position] = value
            return value
        first = position - offset
        value = (self._read_squashable or {}).get(first)
        if value is None:
            contains = ''.join('%d ' % key for key in sorted(self._read_squashable or {}))
            jvm.python_class('android.util.Slog').wtfStack(_TAG, "Map doesn't contain offset " + str(first) + ' : contains=' + contains)
        return value

    def writeSerializable(self, value):
        if value is None:
            self.writeString(None)
            return
        name = _dex().class_of(value).getName()
        self.writeString(name)
        buffer = jvm.python_class('java.io.ByteArrayOutputStream')()
        try:
            stream = jvm.python_class('java.io.ObjectOutputStream')(buffer)
            stream.writeObject(value)
            stream.close()
            self.writeByteArray(buffer.toByteArray())
        except jvm.python_class('java.io.IOException') as error:
            raise BadParcelableException('Parcelable encountered IOException writing serializable object (name = ' + name + ')', error)

    @staticmethod
    def setStackTraceParceling(enabled):
        _exception_state['stack_traces'] = bool(enabled)

    def writeException(self, error):
        code = Parcel.getExceptionCode(error)
        self.writeInt(code)
        if code == 0:
            if _dex().is_instance(error, jvm.require_class('java.lang.RuntimeException')):
                raise error
            raise java_lang.RuntimeException(error)
        self.writeString(error.getMessage())
        now = SystemClock.elapsedRealtime() if _exception_state['stack_traces'] else 0
        if _exception_state['stack_traces'] and now - _exception_state['last_stack_trace'] > 1000:
            _exception_state['last_stack_trace'] = now
            self.writeStackTrace(error)
        else:
            self.writeInt(0)
        if code == EX_SERVICE_SPECIFIC:
            self.writeInt(error.errorCode)
        elif code == EX_PARCELABLE:
            size_position = self._position
            self.writeInt(0)
            self.writeParcelable(error, Parcelable.PARCELABLE_WRITE_RETURN_VALUE)
            payload_position = self._position
            self._position = size_position
            self.writeInt(payload_position - size_position)
            self._position = payload_position

    @staticmethod
    def getExceptionCode(error):
        runtime = _dex()
        java = runtime.class_of(error)
        if runtime.is_instance(error, Parcelable.__javaclass__) and java.getClassLoader() is Parcelable.__javaclass__.getClassLoader():
            return EX_PARCELABLE
        for name, code in (('java.lang.SecurityException', EX_SECURITY), ('android.os.BadParcelableException', EX_BAD_PARCELABLE),
                           ('java.lang.IllegalArgumentException', EX_ILLEGAL_ARGUMENT), ('java.lang.NullPointerException', EX_NULL_POINTER),
                           ('java.lang.IllegalStateException', EX_ILLEGAL_STATE), ('android.os.NetworkOnMainThreadException', EX_NETWORK_MAIN_THREAD),
                           ('java.lang.UnsupportedOperationException', EX_UNSUPPORTED_OPERATION),
                           ('android.os.ServiceSpecificException', EX_SERVICE_SPECIFIC)):
            if _is(error, name):
                return code
        return 0

    def writeStackTrace(self, error):
        size_position = self._position
        self.writeInt(0)
        trace = error.getStackTrace()
        text = ''.join('\tat ' + element.toString() + '\n' for element in list(trace)[:5])
        self.writeString(text)
        payload_position = self._position
        self._position = size_position
        self.writeInt(payload_position - size_position)
        self._position = payload_position

    def writeNoException(self):
        self.writeInt(0)

    def readException(self, *arguments):
        if arguments:
            self._raise_exception(int(arguments[0]), arguments[1])
            return
        code = self.readExceptionCode()
        if code != 0:
            self._raise_exception(code, self.readString())

    def readExceptionCode(self):
        code = self.readInt()
        if code == EX_HAS_NOTED_APPOPS_REPLY_HEADER:
            self._skip_header()
            code = self.readInt()
        if code == EX_HAS_STRICTMODE_REPLY_HEADER:
            if self.readInt() == 0:
                _log().e(_TAG, 'Unexpected zero-sized Parcel reply header.')
            else:
                self._skip_strict_mode_violations()
            return 0
        return code

    def _skip_header(self):
        start = self._position
        size = self.readInt()
        if size > 0:
            self._position = start + size

    def _skip_strict_mode_violations(self):
        count = self.readInt()
        for _index in range(max(count, 0)):
            self.readSerializable()

    def _raise_exception(self, code, message):
        trace = None
        if self.readInt() > 0:
            trace = self.readString()
        error = self._create_exception(code, message)
        if trace is not None:
            remote = jvm.python_class('android.os.RemoteException')('Remote stack trace:\n' + trace, None, False, False)
            root = error
            while root.getCause() is not None and root.getCause() is not root:
                root = root.getCause()
            root.initCause(remote)
        raise error

    def _create_exception(self, code, message):
        error = self.createExceptionOrNull(code, message)
        if error is not None:
            return error
        return java_lang.RuntimeException('Unknown exception code: ' + str(code) + ' msg ' + jcollections.jstr(message))

    def createExceptionOrNull(self, code, message):
        code = int(code)
        if code == EX_PARCELABLE:
            if self.readInt() > 0:
                return self.readParcelable(Parcelable.__javaclass__.getClassLoader(), jvm.require_class('java.lang.Exception'))
            return java_lang.RuntimeException(jcollections.jstr(message) + ' [missing Parcelable]')
        if code == EX_SERVICE_SPECIFIC:
            return ServiceSpecificException(self.readInt(), message)
        if code == EX_NETWORK_MAIN_THREAD:
            return _exc('android.os.NetworkOnMainThreadException')
        names = {EX_SECURITY: 'java.lang.SecurityException', EX_BAD_PARCELABLE: 'android.os.BadParcelableException',
                 EX_ILLEGAL_ARGUMENT: 'java.lang.IllegalArgumentException', EX_NULL_POINTER: 'java.lang.NullPointerException',
                 EX_ILLEGAL_STATE: 'java.lang.IllegalStateException', EX_UNSUPPORTED_OPERATION: 'java.lang.UnsupportedOperationException'}
        name = names.get(code)
        if name is None:
            return None
        return jvm.python_class(name)(message)

    def readInt(self):
        return self._read_int32()

    def readLong(self):
        value = self._read_struct(_LONG)
        return 0 if value is None else value

    def readFloat(self):
        value = self._read_struct(_FLOAT)
        return jvm.Float32(0.0 if value is None else value)

    def readDouble(self):
        value = self._read_struct(_DOUBLE)
        return 0.0 if value is None else value

    def readString(self):
        return self.readString16()

    def readString8(self):
        return self._helper.readString8(self)

    def readString16(self):
        return self._helper.readString16(self)

    def readStringNoHelper(self):
        return self.readString16NoHelper()

    def readString8NoHelper(self):
        return self._read_string8()

    def readString16NoHelper(self):
        return self._read_string16()

    def _read_string8(self):
        size = self._read_int32()
        if 0 <= size < _INT32_MAX:
            start = self._read_inplace(size + 1)
            if start is not None:
                if self._data[start + size] == 0:
                    return _decode_modified_utf8(bytes(self._data[start:start + size]))
                _log().e('SafetyNet', '172655291')
        return None

    def _read_string16(self):
        size = self._read_int32()
        if 0 <= size < _INT32_MAX:
            start = self._read_inplace((size + 1) * 2)
            if start is not None:
                end = start + size * 2
                if self._data[end] == 0 and self._data[end + 1] == 0:
                    return bytes(self._data[start:end]).decode('utf-16-le', 'surrogatepass')
                _log().e('SafetyNet', '172655291')
        return None

    def readBoolean(self):
        return self.readInt() != 0

    def readCharSequence(self):
        return read_char_sequence(self)

    def _read_object(self, null_metadata):
        start = self._position
        if start + _FLAT_SIZE > self._size:
            return None, None
        kind, flags, handle, cookie = _FLAT.unpack_from(self._data, start)
        self._position = start + _FLAT_SIZE
        if not null_metadata and cookie == 0 and handle == 0:
            return kind, None
        entry = self._entries.get(start)
        if entry is None:
            _log().w(_TAG, 'Attempt to read object from Parcel 0x%x at offset %d that is not in the object list' % (id(self), start))
            return None, None
        return kind, entry

    def readStrongBinder(self):
        kind, entry = self._read_object(False)
        if kind != _TYPE_BINDER or self._read_struct(_INT) is None:
            return None
        binder = entry.value if entry is not None else None
        if binder is not None and self._has_flags(Parcel.FLAG_IS_REPLY_FROM_BLOCKING_ALLOWED_OBJECT | Parcel.FLAG_PROPAGATE_ALLOW_BLOCKING):
            jvm.python_class('android.os.Binder').allowBlocking(binder)
        return binder

    def _read_descriptor(self):
        kind, entry = self._read_object(True)
        if kind != _TYPE_FD or entry is None:
            return None
        duplicate, status = _duplicate(entry.value.fd)
        if status != _OK:
            return None
        return jvm.python_class('java.io.FileDescriptor')(duplicate)

    def readFileDescriptor(self):
        descriptor = self._read_descriptor()
        return jvm.python_class('android.os.ParcelFileDescriptor')(descriptor) if descriptor is not None else None

    def readRawFileDescriptor(self):
        return self._read_descriptor()

    def createRawFileDescriptorArray(self):
        count = self.readInt()
        if count < 0:
            return None
        return jvm.array_type('java.io.FileDescriptor')([self.readRawFileDescriptor() for _index in range(count)])

    def readRawFileDescriptorArray(self, values):
        self._read_into(values, self.readRawFileDescriptor)

    def readByte(self):
        value = self.readInt() & 0xff
        return value - 0x100 if value & 0x80 else value

    def readMap(self, values, loader, *types):
        if types:
            _require_non_null(types[0])
            _require_non_null(types[1])
        self._read_map_into(values, self.readInt(), loader, types[0] if types else None, types[1] if types else None)

    def _read_map_into(self, values, count, loader, key_type, value_type):
        while count > 0:
            key = self._read_value(loader, key_type, ())
            value = self._read_value(loader, value_type, ())
            values.put(key, value)
            count -= 1

    def readList(self, values, loader, *clazz):
        if clazz:
            _require_non_null(clazz[0])
        self._read_list_into(values, self.readInt(), loader, clazz[0] if clazz else None)

    def _read_list_into(self, values, count, loader, clazz):
        while count > 0:
            values.add(self._read_value(loader, clazz, ()))
            count -= 1

    def readHashMap(self, loader, *types):
        if types:
            _require_non_null(types[0])
            _require_non_null(types[1])
        return self._read_hash_map(loader, types[0] if types else None, types[1] if types else None)

    def _read_hash_map(self, loader, key_type, value_type):
        count = self.readInt()
        if count < 0:
            return None
        values = jcollections.HashMap()
        self._read_map_into(values, count, loader, key_type, value_type)
        return values

    def readBundle(self, loader=None):
        length = self.readInt()
        if length < 0:
            return None
        bundle = Bundle._from_parcel(self, length)
        if loader is not None:
            bundle.setClassLoader(loader)
        return bundle

    def readPersistableBundle(self, loader=None):
        length = self.readInt()
        if length < 0:
            return None
        bundle = PersistableBundle._from_parcel(self, length)
        if loader is not None:
            bundle.setClassLoader(loader)
        return bundle

    def readSize(self):
        width = self.readInt()
        height = self.readInt()
        return jvm.python_class('android.util.Size')(width, height)

    def readSizeF(self):
        width = self.readFloat()
        height = self.readFloat()
        return jvm.python_class('android.util.SizeF')(width, height)

    def createByteArray(self):
        length = self.readInt()
        if 0 <= length <= self.dataAvail():
            start = self._read_inplace(length)
            if start is not None:
                return jvm.array_type('byte')(bytes(self._data[start:start + length]))
        return None

    def readByteArray(self, values):
        length = self.readInt()
        if 0 <= length <= self.dataAvail() and length == len(values):
            start = self._read_inplace(length)
            if start is not None:
                values[:] = jvm.array_type('byte')(bytes(self._data[start:start + length]))
                return
        raise _exc('java.lang.RuntimeException', 'bad array lengths')

    def readBlob(self):
        length = self.readInt()
        if length < 0:
            return None
        kind = self.readInt()
        if kind == _BLOB_INPLACE:
            start = self._read_inplace(length)
            if start is None:
                raise _status_exception(_BAD_VALUE)
            return jvm.array_type('byte')(bytes(self._data[start:start + length]))
        kind, entry = self._read_object(True)
        if kind != _TYPE_FD or entry is None:
            raise _status_exception(_BAD_VALUE)
        fd = entry.value.fd
        if not _ashmem_valid(fd):
            raise _status_exception(_BAD_VALUE)
        size = _ashmem_size(fd)
        if size < 0 or size < length:
            raise _status_exception(_BAD_VALUE)
        return jvm.array_type('byte')(os.pread(fd, length, 0))

    def readStringArray(self, *values):
        if values:
            self.readString16Array(values[0])
            return None
        return self.createString16Array()

    def readCharSequenceArray(self):
        length = self.readInt()
        if length < 0:
            return None
        return jvm.array_type('java.lang.CharSequence')([self.readCharSequence() for _index in range(length)])

    def readCharSequenceList(self):
        length = self.readInt()
        if length < 0:
            return None
        values = jcollections.ArrayList()
        for _index in range(length):
            values.add(self.readCharSequence())
        return values

    def readArrayList(self, loader, *clazz):
        if clazz:
            _require_non_null(clazz[0])
        return self._read_array_list(loader, clazz[0] if clazz else None)

    def _read_array_list(self, loader, clazz):
        count = self.readInt()
        if count < 0:
            return None
        values = jcollections.ArrayList()
        self._read_list_into(values, count, loader, clazz)
        return values

    def readArray(self, loader, *clazz):
        if clazz:
            _require_non_null(clazz[0])
        return self._read_object_array(loader, clazz[0] if clazz else None)

    def _read_object_array(self, loader, clazz):
        count = self.readInt()
        if count < 0:
            return None
        values = jvm.array_type(clazz if clazz is not None else 'java.lang.Object')(count)
        for index in range(count):
            values[index] = self._read_value(loader, clazz, ())
        return values

    def readSparseArray(self, loader, *clazz):
        if clazz:
            _require_non_null(clazz[0])
        return self._read_sparse_array(loader, clazz[0] if clazz else None)

    def _read_sparse_array(self, loader, clazz):
        count = self.readInt()
        if count < 0:
            return None
        values = jvm.python_class('android.util.SparseArray')(count)
        while count > 0:
            key = self.readInt()
            values.append(key, self._read_value(loader, clazz, ()))
            count -= 1
        return values

    def readSparseBooleanArray(self):
        count = self.readInt()
        if count < 0:
            return None
        values = jvm.python_class('android.util.SparseBooleanArray')(count)
        while count > 0:
            key = self.readInt()
            values.append(key, self.readByte() == 1)
            count -= 1
        return values

    def readSparseIntArray(self):
        count = self.readInt()
        if count < 0:
            return None
        values = jvm.python_class('android.util.SparseIntArray')(count)
        while count > 0:
            key = self.readInt()
            values.append(key, self.readInt())
            count -= 1
        return values

    def _create_array(self, element, limit, reader):
        count = self.readInt()
        if count < 0 or (limit is not None and count > self.dataAvail() >> limit):
            return None
        return jvm.array_type(element)([reader() for _index in range(count)])

    def _read_into(self, values, reader):
        count = self.readInt()
        if count != len(values):
            raise _exc('java.lang.RuntimeException', 'bad array lengths')
        for index in range(count):
            values[index] = reader()

    def createBooleanArray(self):
        return self._create_array('boolean', 2, lambda: self.readInt() != 0)

    def readBooleanArray(self, values):
        self._read_into(values, lambda: self.readInt() != 0)

    def createShortArray(self):
        return self._create_array('short', 2, self.readInt)

    def readShortArray(self, values):
        self._read_into(values, self.readInt)

    def createCharArray(self):
        return self._create_array('char', 2, lambda: chr(self.readInt() & 0xffff))

    def readCharArray(self, values):
        self._read_into(values, lambda: chr(self.readInt() & 0xffff))

    def createIntArray(self):
        return self._create_array('int', 2, self.readInt)

    def readIntArray(self, values):
        self._read_into(values, self.readInt)

    def createLongArray(self):
        return self._create_array('long', 3, self.readLong)

    def readLongArray(self, values):
        self._read_into(values, self.readLong)

    def createFloatArray(self):
        return self._create_array('float', 2, self.readFloat)

    def readFloatArray(self, values):
        self._read_into(values, self.readFloat)

    def createDoubleArray(self):
        return self._create_array('double', 3, self.readDouble)

    def readDoubleArray(self, values):
        self._read_into(values, self.readDouble)

    def createStringArray(self):
        return self.createString16Array()

    def createString8Array(self):
        return self._create_array('java.lang.String', None, self.readString8)

    def readString8Array(self, values):
        self._read_into(values, self.readString8)

    def createString16Array(self):
        return self._create_array('java.lang.String', None, self.readString16)

    def readString16Array(self, values):
        self._read_into(values, self.readString16)

    def createBinderArray(self):
        return self._create_array('android.os.IBinder', None, self.readStrongBinder)

    def readBinderArray(self, values):
        self._read_into(values, self.readStrongBinder)

    def createInterfaceArray(self, new_array, as_interface):
        count = self.readInt()
        if count < 0:
            return None
        values = new_array.apply(count)
        for index in range(count):
            values[index] = as_interface.apply(self.readStrongBinder())
        return values

    def readInterfaceArray(self, values, as_interface):
        count = self.readInt()
        if count != len(values):
            raise BadParcelableException('bad array lengths')
        for index in range(count):
            values[index] = as_interface.apply(self.readStrongBinder())

    def createTypedArrayList(self, creator):
        count = self.readInt()
        if count < 0:
            return None
        values = jcollections.ArrayList()
        while count > 0:
            values.add(self.readTypedObject(creator))
            count -= 1
        return values

    def _replace_list(self, values, reader):
        existing = values.size()
        count = self.readInt()
        index = 0
        while index < existing and index < count:
            values.set(index, reader())
            index += 1
        while index < count:
            values.add(reader())
            index += 1
        while index < existing:
            values.remove(count)
            index += 1

    def readTypedList(self, values, creator):
        self._replace_list(values, lambda: self.readTypedObject(creator))

    def createTypedSparseArray(self, creator):
        count = self.readInt()
        if count < 0:
            return None
        values = jvm.python_class('android.util.SparseArray')(count)
        for _index in range(count):
            key = self.readInt()
            values.append(key, self.readTypedObject(creator))
        return values

    def createTypedArrayMap(self, creator):
        count = self.readInt()
        if count < 0:
            return None
        values = _new_array_map(count)
        for _index in range(count):
            key = self.readString()
            values.append(key, self.readTypedObject(creator))
        return values

    def createStringArrayList(self):
        return self._create_list(self.readString)

    def _create_list(self, reader):
        count = self.readInt()
        if count < 0:
            return None
        values = jcollections.ArrayList()
        while count > 0:
            values.add(reader())
            count -= 1
        return values

    def createBinderArrayList(self):
        return self._create_list(self.readStrongBinder)

    def createInterfaceArrayList(self, as_interface):
        return self._create_list(lambda: as_interface.apply(self.readStrongBinder()))

    def readStringList(self, values):
        self._replace_list(values, self.readString)

    def readBinderList(self, values):
        self._replace_list(values, self.readStrongBinder)

    def readInterfaceList(self, values, as_interface):
        self._replace_list(values, lambda: as_interface.apply(self.readStrongBinder()))

    def readParcelableList(self, values, loader, *clazz):
        if clazz:
            _require_non_null(values)
            _require_non_null(clazz[0])
        clazz = clazz[0] if clazz else None
        count = self.readInt()
        if count == -1:
            values.clear()
            return values
        existing = values.size()
        index = 0
        while index < existing and index < count:
            values.set(index, self._read_parcelable(loader, clazz))
            index += 1
        while index < count:
            values.add(self._read_parcelable(loader, clazz))
            index += 1
        while index < existing:
            values.remove(count)
            index += 1
        return values

    def createTypedArray(self, creator):
        count = self.readInt()
        if count < 0:
            return None
        values = creator.newArray(count)
        for index in range(count):
            values[index] = self.readTypedObject(creator)
        return values

    def readTypedArray(self, *arguments):
        if len(arguments) == 1:
            return self.createTypedArray(arguments[0])
        values, creator = arguments
        self._read_into(values, lambda: self.readTypedObject(creator))
        return None

    def readTypedObject(self, creator):
        if self.readInt() != 0:
            return creator.createFromParcel(self)
        return None

    def readFixedArray(self, values, *helper):
        component = type(values).__javaclass__.getComponentType()
        if helper:
            return self._read_fixed_with(values, helper[0], component)
        readers = {'boolean': self.readBooleanArray, 'byte': self.readByteArray, 'char': self.readCharArray, 'int': self.readIntArray,
                   'long': self.readLongArray, 'float': self.readFloatArray, 'double': self.readDoubleArray, 'android.os.IBinder': self.readBinderArray}
        name = component.getName()
        if name in readers:
            readers[name](values)
        elif component.isArray():
            self._read_fixed_nested(values, lambda item: self.readFixedArray(item))
        else:
            raise BadParcelableException('Unknown type for fixed-size array: ' + component.toString())
        return None

    def _read_fixed_with(self, values, helper, component):
        if _dex().is_instance(helper, Parcelable.Creator.__javaclass__):
            if Parcelable.__javaclass__.isAssignableFrom(component):
                self.readTypedArray(values, helper)
                return None
        elif jvm.require_class('android.os.IInterface').isAssignableFrom(component):
            self.readInterfaceArray(values, helper)
            return None
        if component.isArray():
            self._read_fixed_nested(values, lambda item: self.readFixedArray(item, helper))
            return None
        raise BadParcelableException('Unknown type for fixed-size array: ' + component.toString())

    def _read_fixed_nested(self, values, reader):
        length = self.readInt()
        if length != len(values):
            raise BadParcelableException('Bad length: expected %d, but got %d' % (len(values), length))
        for item in values:
            reader(item)

    @staticmethod
    def _check_dimensions(clazz, count):
        if count <= 0:
            raise BadParcelableException('Fixed-size array should have dimensions.')
        for _index in range(count):
            if not clazz.isArray():
                raise BadParcelableException('Array has fewer dimensions than expected: ' + str(count))
            clazz = clazz.getComponentType()
        if clazz.isArray():
            raise BadParcelableException('Array has more dimensions than expected: ' + str(count))

    def createFixedArray(self, clazz, *arguments):
        helper = None
        if arguments and not isinstance(arguments[0], (int, list, tuple, jvm.JavaArray)):
            helper = arguments[0]
            arguments = arguments[1:]
        if len(arguments) == 1 and isinstance(arguments[0], (list, tuple, jvm.JavaArray)):
            arguments = tuple(arguments[0])
        dimensions = [int(item) for item in arguments]
        Parcel._check_dimensions(clazz, len(dimensions))
        component = clazz.getComponentType()
        value = self._create_fixed_leaf(component, helper)
        if value is _NESTED:
            length = self.readInt()
            if length < 0:
                return None
            if length != dimensions[0]:
                raise BadParcelableException('Bad length: expected %d, but got %d' % (dimensions[0], length))
            value = _new_multi_array(component, dimensions)
            for item in value:
                if helper is None:
                    self.readFixedArray(item)
                else:
                    self.readFixedArray(item, helper)
            return value
        if value is not None and len(value) != dimensions[0]:
            raise BadParcelableException('Bad length: expected %d, but got %d' % (dimensions[0], len(value)))
        return value

    def _create_fixed_leaf(self, component, helper):
        name = component.getName()
        if helper is None:
            creators = {'boolean': self.createBooleanArray, 'byte': self.createByteArray, 'char': self.createCharArray, 'int': self.createIntArray,
                        'long': self.createLongArray, 'float': self.createFloatArray, 'double': self.createDoubleArray,
                        'android.os.IBinder': self.createBinderArray}
            if name in creators:
                return creators[name]()
        elif _dex().is_instance(helper, Parcelable.Creator.__javaclass__):
            if Parcelable.__javaclass__.isAssignableFrom(component):
                return self.createTypedArray(helper)
        elif jvm.require_class('android.os.IInterface').isAssignableFrom(component):
            count = self.readInt()
            if count < 0:
                return None
            values = jvm.array_type(component)(count)
            for index in range(count):
                values[index] = helper.apply(self.readStrongBinder())
            return values
        if component.isArray():
            return _NESTED
        raise BadParcelableException('Unknown type for fixed-size array: ' + component.toString())

    def writeParcelableArray(self, values, flags):
        self._write_array(values, lambda value: self.writeParcelable(value, flags))

    def readValue(self, loader):
        return self._read_value(loader, None, ())

    def _read_value(self, loader, clazz, item_types):
        kind = self.readInt()
        if kind in _LENGTH_PREFIXED:
            length = self.readInt()
            start = self._position
            value = self._read_typed(kind, loader, clazz, item_types)
            actual = self._position - start
            if actual != length:
                jvm.python_class('android.util.Slog').wtfStack(_TAG, 'Unparcelling of ' + _value_text(value) + ' of type ' + Parcel._value_type_name(kind) +
                                                              '  consumed ' + str(actual) + ' bytes, but ' + str(length) + ' expected.')
            return value
        return self._read_typed(kind, loader, clazz, item_types)

    def readLazyValue(self, loader):
        start = self._position
        kind = self.readInt()
        if kind in _LENGTH_PREFIXED:
            length = self.readInt()
            if length < 0:
                return None
            end = self._position + length
            if end > _INT32_MAX:
                raise _exc('java.lang.ArithmeticException', 'integer overflow')
            self._position = end
            return LazyValue(self, start, end - start, kind, loader)
        return self._read_typed(kind, loader, None, ())

    @staticmethod
    def _check_type(required, actual):
        if required is not None and not required.isAssignableFrom(actual):
            raise BadTypeParcelableException('About to unparcel a ' + actual.getCanonicalName() + ', which is not a subtype of type ' +
                                             required.getCanonicalName() + ' required by caller.')

    @staticmethod
    def _check_array_type(required, component):
        if required is not None:
            required_component = required.getComponentType()
            if required_component is None:
                raise BadTypeParcelableException('About to unparcel an array but type ' + required.getCanonicalName() + ' required by caller is not an array.')
            Parcel._check_type(required_component, component)

    def _read_typed(self, kind, loader, clazz, item_types):
        item_types = tuple(item_types or ())
        first = item_types[0] if item_types else None
        if kind == VAL_NULL:
            value = None
        elif kind == VAL_STRING:
            value = self.readString()
        elif kind == VAL_INTEGER:
            value = Integer(self.readInt())
        elif kind == VAL_MAP:
            Parcel._check_type(clazz, jvm.require_class('java.util.HashMap'))
            second = item_types[1] if len(item_types) > 1 else None
            if (first is None) != (second is None):
                raise _exc('java.lang.IllegalArgumentException')
            value = self._read_hash_map(loader, first, second)
        elif kind == VAL_PARCELABLE:
            value = self._read_parcelable(loader, clazz)
        elif kind == VAL_SHORT:
            value = Short(self.readInt())
        elif kind == VAL_LONG:
            value = Long(self.readLong())
        elif kind == VAL_FLOAT:
            value = Float(self.readFloat())
        elif kind == VAL_DOUBLE:
            value = Double(self.readDouble())
        elif kind == VAL_BOOLEAN:
            value = self.readInt() == 1
        elif kind == VAL_CHARSEQUENCE:
            value = self.readCharSequence()
        elif kind == VAL_LIST:
            Parcel._check_type(clazz, jvm.require_class('java.util.ArrayList'))
            value = self._read_array_list(loader, first)
        elif kind == VAL_BOOLEANARRAY:
            value = self.createBooleanArray()
        elif kind == VAL_BYTEARRAY:
            value = self.createByteArray()
        elif kind == VAL_STRINGARRAY:
            value = self.readStringArray()
        elif kind == VAL_CHARSEQUENCEARRAY:
            value = self.readCharSequenceArray()
        elif kind == VAL_IBINDER:
            value = self.readStrongBinder()
        elif kind == VAL_OBJECTARRAY:
            Parcel._check_array_type(clazz, first if first is not None else jvm.require_class('java.lang.Object'))
            value = self._read_object_array(loader, first)
        elif kind == VAL_INTARRAY:
            value = self.createIntArray()
        elif kind == VAL_LONGARRAY:
            value = self.createLongArray()
        elif kind == VAL_BYTE:
            value = Byte(self.readByte())
        elif kind == VAL_SERIALIZABLE:
            value = self._read_serializable(loader, clazz)
        elif kind == VAL_PARCELABLEARRAY:
            Parcel._check_array_type(clazz, first if first is not None else Parcelable.__javaclass__)
            value = self._read_parcelable_array(loader, first)
        elif kind == VAL_SPARSEARRAY:
            Parcel._check_type(clazz, jvm.require_class('android.util.SparseArray'))
            value = self._read_sparse_array(loader, first)
        elif kind == VAL_SPARSEBOOLEANARRAY:
            value = self.readSparseBooleanArray()
        elif kind == VAL_BUNDLE:
            value = self.readBundle(loader)
        elif kind == VAL_PERSISTABLEBUNDLE:
            value = self.readPersistableBundle(loader)
        elif kind == VAL_SIZE:
            value = self.readSize()
        elif kind == VAL_SIZEF:
            value = self.readSizeF()
        elif kind == VAL_DOUBLEARRAY:
            value = self.createDoubleArray()
        elif kind == VAL_CHAR:
            value = chr(self.readInt() & 0xffff)
        elif kind == VAL_SHORTARRAY:
            value = self.createShortArray()
        elif kind == VAL_CHARARRAY:
            value = self.createCharArray()
        elif kind == VAL_FLOATARRAY:
            value = self.createFloatArray()
        else:
            offset = self._position - 4
            raise BadParcelableException('Parcel ' + self.toString() + ': Unmarshalling unknown type code ' + str(kind) + ' at offset ' + str(offset))
        if value is not None and clazz is not None and not _dex().is_instance(value, clazz):
            raise BadTypeParcelableException('Unparcelled object ' + _value_text(value) + ' is not an instance of required class ' + clazz.getName() +
                                             ' provided in the parameter')
        return value

    @staticmethod
    def _value_type_name(kind):
        return _VALUE_NAMES.get(kind, 'UNKNOWN(' + str(kind) + ')')

    def readParcelable(self, loader, *clazz):
        if clazz:
            _require_non_null(clazz[0])
        return self._read_parcelable(loader, clazz[0] if clazz else None)

    def _read_parcelable(self, loader, clazz):
        creator = self._read_creator(loader, clazz)
        if creator is None:
            return None
        return self.readCreator(creator, loader)

    def readCreator(self, creator, loader):
        if _dex().is_instance(creator, Parcelable.ClassLoaderCreator.__javaclass__):
            return creator.createFromParcel(self, loader)
        return creator.createFromParcel(self)

    def readParcelableCreator(self, loader, *clazz):
        if clazz:
            _require_non_null(clazz[0])
        return self._read_creator(loader, clazz[0] if clazz else None)

    def _read_creator(self, loader, clazz):
        name = self.readString()
        if name is None:
            return None
        with _creators_lock:
            cache = _paired_creators.get(loader)
            if cache is None:
                _paired_creators[loader] = {}
                cached = None
            else:
                cached = cache.get(name)
        if cached is not None:
            creator, parcelable_class = cached
            if clazz is not None and not clazz.isAssignableFrom(parcelable_class):
                raise BadTypeParcelableException('Parcelable creator ' + name + ' is not a subclass of required class ' + clazz.getName() +
                                                 ' provided in the parameter')
            return creator
        try:
            parcelable_loader = loader if loader is not None else Parcel.__javaclass__.getClassLoader()
            parcelable_class = java_lang.Class.forName(name, False, parcelable_loader)
            if not Parcelable.__javaclass__.isAssignableFrom(parcelable_class):
                raise BadParcelableException('Parcelable protocol requires subclassing from Parcelable on class ' + name)
            if clazz is not None and not clazz.isAssignableFrom(parcelable_class):
                raise BadTypeParcelableException('Parcelable creator ' + name + ' is not a subclass of required class ' + clazz.getName() +
                                                 ' provided in the parameter')
            field = parcelable_class.getField('CREATOR')
            if not field.getModifiers() & jvm.Modifier.STATIC:
                raise BadParcelableException('Parcelable protocol requires the CREATOR object to be static on class ' + name)
            creator = field.get(None)
        except jvm.ClassNotFoundException as error:
            _log().e(_TAG, 'Class not found when unmarshalling: ' + name, error)
            raise BadParcelableException('ClassNotFoundException when unmarshalling: ' + name, error)
        except jvm.NoSuchFieldException as error:
            raise BadParcelableException('Parcelable protocol requires a Parcelable.Creator object called CREATOR on class ' + name, error)
        if creator is not None and not _dex().is_instance(creator, Parcelable.Creator.__javaclass__):
            raise BadParcelableException('Parcelable protocol requires a Parcelable.Creator object called CREATOR on class ' + name)
        if creator is None:
            raise BadParcelableException('Parcelable protocol requires a non-null Parcelable.Creator object called CREATOR on class ' + name)
        with _creators_lock:
            _paired_creators.setdefault(loader, {})[name] = (creator, parcelable_class)
        return creator

    def readParcelableArray(self, loader, *clazz):
        if clazz:
            _require_non_null(clazz[0])
        return self._read_parcelable_array(loader, clazz[0] if clazz else None)

    def _read_parcelable_array(self, loader, clazz):
        count = self.readInt()
        if count < 0:
            return None
        values = jvm.array_type(clazz if clazz is not None else Parcelable.__javaclass__)(count)
        for index in range(count):
            values[index] = self._read_parcelable(loader, clazz)
        return values

    def readSerializable(self, *arguments):
        if not arguments:
            return self._read_serializable(None, None)
        loader, clazz = arguments
        _require_non_null(clazz)
        return self._read_serializable(loader if loader is not None else Parcel.__javaclass__.getClassLoader(), clazz)

    def _read_serializable(self, loader, clazz):
        name = self.readString()
        if name is None:
            return None
        try:
            if clazz is not None and loader is not None:
                found = java_lang.Class.forName(name, False, loader)
                if not clazz.isAssignableFrom(found):
                    raise BadTypeParcelableException('Serializable object ' + found.getName() + ' is not a subclass of required class ' + clazz.getName() +
                                                     ' provided in the parameter')
            data = self.createByteArray()
            stream = jvm.python_class('java.io.ObjectInputStream')(jvm.python_class('java.io.ByteArrayInputStream')(data))
            value = stream.readObject()
            if clazz is not None and loader is None and not clazz.isAssignableFrom(_dex().class_of(value)):
                raise BadTypeParcelableException('Serializable object ' + _dex().class_of(value).getName() + ' is not a subclass of required class ' +
                                                 clazz.getName() + ' provided in the parameter')
            return value
        except jvm.python_class('java.io.IOException') as error:
            raise BadParcelableException('Parcelable encountered IOException reading a Serializable object (name = ' + name + ')', error)
        except jvm.ClassNotFoundException as error:
            raise BadParcelableException('Parcelable encountered ClassNotFoundException reading a Serializable object (name = ' + name + ')', error)

    def _read_array_map(self, values, size, sort, lazy, loader, counter):
        raw = isinstance(values, _ArrayMap)
        previous_hash = None
        while size > 0:
            key = self.readString()
            value = self.readLazyValue(loader) if lazy else self._read_value(loader, None, ())
            if isinstance(value, LazyValue):
                counter[0] += 1
            if not raw:
                if sort:
                    values.append(key, value)
                else:
                    values.put(key, value)
            elif sort:
                code = jcollections.jhash(key)
                if previous_hash is not None and code < previous_hash:
                    _log().w('ArrayMap', 'New hash ' + str(code) + ' is before end of array hash ' + str(previous_hash) + ' at index ' + str(len(values)),
                             java_lang.RuntimeException('here'))
                elif dict.__contains__(values, key):
                    raise _exc('java.lang.IllegalArgumentException', 'Duplicate key in ArrayMap: ' + jcollections.jstr(key))
                else:
                    previous_hash = code
                dict.__setitem__(values, key, value)
            else:
                dict.__setitem__(values, key, value)
            size -= 1
        if sort and not raw:
            values.validate()

    def readArrayMap(self, values, loader):
        count = self.readInt()
        if count < 0:
            return
        self._read_array_map(values, count, True, False, loader, [0])

    def readArraySet(self, loader):
        size = self.readInt()
        if size < 0:
            return None
        values = jvm.python_class('android.util.ArraySet')(size)
        for _index in range(size):
            values.append(self.readValue(loader))
        return values

    def getOpenAshmemSize(self):
        total = 0
        for position in self._objects:
            entry = self._entries[position]
            if entry.owned and _FLAT.unpack_from(self._data, position)[0] == _TYPE_FD and _ashmem_valid(entry.value.fd):
                total += _ashmem_size(entry.value.fd)
        return total


_NESTED = object()


def _new_multi_array(component, dimensions):
    if len(dimensions) == 1:
        innermost = component
        return jvm.array_type(innermost)(dimensions[0])
    inner = component.getComponentType()
    return jvm.array_type(component)([_new_multi_array(inner, dimensions[1:]) for _index in range(dimensions[0])])


def _compare(first, first_offset, second, second_offset, length):
    for index in range(length):
        difference = first[first_offset + index] - second[second_offset + index]
        if difference:
            return difference
    return 0


Parcel.hasFileDescriptors = jvm.StaticOrInstance(Parcel._has_fds_static, Parcel._has_fds_instance, (0, 2))
Parcel.compareData = jvm.StaticOrInstance(Parcel._compare_ranges, Parcel.__dict__['compareData'], (1,))


@java_class('android.os.Parcel$LazyValue')
class LazyValue(JavaObject):
    def __init__(self, source, position, length, kind, loader):
        self._source = _require_non_null(source)
        self._position = position
        self._length = length
        self._type = kind
        self._loader = loader
        self._object = None

    def apply(self, clazz, item_types):
        source = self._source
        if source is not None:
            with jthreads.monitor(source):
                if self._source is not None:
                    restore = source.dataPosition()
                    try:
                        source.setDataPosition(self._position)
                        self._object = source._read_value(self._loader, clazz, item_types)
                    finally:
                        source.setDataPosition(restore)
                    self._source = None
        return self._object

    def writeToParcel(self, out):
        source = self._source
        if source is not None:
            with jthreads.monitor(source):
                if self._source is not None:
                    out.appendFrom(source, self._position, self._length)
                    return
        out.writeValue(self._object)

    def hasFileDescriptors(self):
        source = self._source
        if source is not None:
            with jthreads.monitor(source):
                if self._source is not None:
                    return source.hasFileDescriptors(self._position, self._length)
        return Parcel.hasFileDescriptors(self._object)

    def toString(self):
        if self._source is not None:
            return 'Supplier{' + Parcel._value_type_name(self._type) + '@' + str(self._position) + '+' + str(self._length) + '}'
        return 'Supplier{' + _value_text(self._object) + '}'

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, LazyValue):
            return False
        source = self._source
        other_source = other._source
        if (source is None) != (other_source is None):
            return False
        if source is None:
            return jcollections.jequals(self._object, other._object)
        if not jcollections.jequals(self._loader, other._loader):
            return False
        if self._type != other._type or self._length != other._length:
            return False
        return Parcel.compareData(source, self._position, other_source, other._position, self._length)

    def hashCode(self):
        result = 1
        for item in (self._source is None, self._object, self._loader, self._type, self._length):
            result = _int32(31 * result + jcollections.jhash(item))
        return result


class _StringCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        return source.readString()

    def newArray(self, size):
        return jvm.array_type('java.lang.String')(int(size))


Parcel.ReadWriteHelper.DEFAULT = Parcel.ReadWriteHelper()
Parcel.STRING_CREATOR = jvm.register(_StringCreator, 'android.os.Parcel$1')()

_pool_lock = threading.Lock()
_owned_pool = []
_live_parcels = weakref.WeakSet()
_ashmem_regions = {}
_creators_lock = threading.Lock()
_paired_creators = {}
_exception_state = {'stack_traces': False, 'last_stack_trace': 0}
_EMPTY_PARCEL = Parcel.obtain()


def empty_parcel():
    return _EMPTY_PARCEL


def is_empty_parcel(parcel):
    return parcel is _EMPTY_PARCEL


def recycle_parcel(parcel):
    if parcel is not None and not is_empty_parcel(parcel):
        parcel.recycle()
