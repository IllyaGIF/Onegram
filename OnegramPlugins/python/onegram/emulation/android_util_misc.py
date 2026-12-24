import collections
import errno
import os
import struct
import threading
import time

from onegram import jcollections, jvm
from onegram.emulation import java_io, java_lang, java_lang_core
from onegram.emulation.android_util import Log, _println_native
from onegram.emulation.java_lang_core import Float32, Integer, Long, Math, value_string
from onegram.jcollections import _exc, _int32
from onegram.jvm import JavaObject, java_class, java_interface


@java_class('android.util.AndroidException')
class AndroidException(java_lang.Exception):
    java_name = 'android.util.AndroidException'


@java_class('android.util.AndroidRuntimeException')
class AndroidRuntimeException(java_lang.RuntimeException):
    java_name = 'android.util.AndroidRuntimeException'


@java_class('android.util.TimeFormatException')
class TimeFormatException(java_lang.RuntimeException):
    java_name = 'android.util.TimeFormatException'


@java_interface('android.util.Dumpable')
class Dumpable(JavaObject):
    def getDumpableName(self):
        return self.getClass().getName()

    def dump(self, writer, arguments):
        raise _exc('java.lang.AbstractMethodError', 'android.util.Dumpable.dump')


@java_interface('android.util.DumpableContainer')
class DumpableContainer(JavaObject):
    def addDumpable(self, dumpable):
        raise _exc('java.lang.AbstractMethodError', 'android.util.DumpableContainer.addDumpable')

    def removeDumpable(self, dumpable):
        raise _exc('java.lang.AbstractMethodError', 'android.util.DumpableContainer.removeDumpable')


_HUNDRED_DAY_FIELD_LEN = 19
_SECONDS_PER_MINUTE = 60
_SECONDS_PER_HOUR = 60 * 60
_SECONDS_PER_DAY = 24 * 60 * 60
_format_lock = threading.Lock()


def _java_divide(numerator, denominator):
    quotient = abs(numerator) // abs(denominator)
    return quotient if (numerator < 0) == (denominator < 0) else -quotient


def _java_remainder(numerator, denominator):
    return numerator - denominator * _java_divide(numerator, denominator)


def _accum_field(amount, suffix, always, zeropad):
    if amount > 999:
        digits = 0
        while amount != 0:
            digits += 1
            amount //= 10
        return digits + suffix
    if amount > 99 or (always and zeropad >= 3):
        return 3 + suffix
    if amount > 9 or (always and zeropad >= 2):
        return 2 + suffix
    if always or amount > 0:
        return 1 + suffix
    return 0


def _print_field(output, amount, suffix, always, zeropad):
    if always or amount > 0:
        start = len(output)
        if amount > 999:
            digits = []
            while amount != 0 and len(digits) < _HUNDRED_DAY_FIELD_LEN + 10:
                digits.append(chr(amount % 10 + 48))
                amount //= 10
            output.extend(reversed(digits))
        else:
            if (always and zeropad >= 3) or amount > 99:
                digit = amount // 100
                output.append(chr(digit + 48))
                amount -= digit * 100
            if (always and zeropad >= 2) or amount > 9 or start != len(output):
                digit = amount // 10
                output.append(chr(digit + 48))
                amount -= digit * 10
            output.append(chr(amount + 48))
        output.append(suffix)


def _format_duration(duration, field_length):
    duration = java_lang_core.wrap(int(duration), 64)
    field_length = int(field_length)
    if duration == 0:
        return ' ' * max(field_length - 1, 0) + '0'
    if duration > 0:
        prefix = '+'
    else:
        prefix = '-'
        duration = java_lang_core.wrap(-duration, 64)
    millis = _int32(_java_remainder(duration, 1000))
    seconds = Math._to_int(float(_java_divide(duration, 1000)), 32)
    days = hours = minutes = 0
    if seconds >= _SECONDS_PER_DAY:
        days = seconds // _SECONDS_PER_DAY
        seconds -= days * _SECONDS_PER_DAY
    if seconds >= _SECONDS_PER_HOUR:
        hours = seconds // _SECONDS_PER_HOUR
        seconds -= hours * _SECONDS_PER_HOUR
    if seconds >= _SECONDS_PER_MINUTE:
        minutes = seconds // _SECONDS_PER_MINUTE
        seconds -= minutes * _SECONDS_PER_MINUTE
    output = []
    if field_length != 0:
        length = _accum_field(days, 1, False, 0)
        length += _accum_field(hours, 1, length > 0, 2)
        length += _accum_field(minutes, 1, length > 0, 2)
        length += _accum_field(seconds, 1, length > 0, 2)
        length += _accum_field(millis, 2, True, 3 if length > 0 else 0) + 1
        while length < field_length:
            output.append(' ')
            length += 1
    output.append(prefix)
    start = len(output)
    zeropad = field_length != 0
    _print_field(output, days, 'd', False, 0)
    _print_field(output, hours, 'h', len(output) != start, 2 if zeropad else 0)
    _print_field(output, minutes, 'm', len(output) != start, 2 if zeropad else 0)
    _print_field(output, seconds, 's', len(output) != start, 2 if zeropad else 0)
    _print_field(output, millis, 'm', True, 3 if zeropad and len(output) != start else 0)
    output.append('s')
    return ''.join(output)


def _emit(target, text):
    if isinstance(target, java_io.PrintWriter):
        target.print(text)
    else:
        target.append(text)


@java_class('android.util.TimeUtils')
class TimeUtils(JavaObject):
    HUNDRED_DAY_FIELD_LEN = _HUNDRED_DAY_FIELD_LEN
    NANOS_PER_MS = 1000000

    @staticmethod
    def formatDuration(*arguments):
        with _format_lock:
            if len(arguments) == 1:
                return _format_duration(arguments[0], 0)
            if len(arguments) == 2:
                _emit(arguments[1], _format_duration(arguments[0], 0))
                return None
            first, second, third = arguments
            if isinstance(second, int) and not isinstance(second, bool):
                if int(first) == 0:
                    _emit(third, '--')
                    return None
                _emit(third, _format_duration(int(first) - int(second), 0))
                return None
            _emit(second, _format_duration(first, third))
            return None

    @staticmethod
    def formatTime(time_value, reference):
        time_value = int(time_value)
        difference = time_value - int(reference)
        if difference > 0:
            return '%d (in %d ms)' % (time_value, difference)
        if difference < 0:
            return '%d (%d ms ago)' % (time_value, -difference)
        return '%d (now)' % time_value

    @staticmethod
    def formatUptime(time_value):
        return TimeUtils.formatTime(time_value, jvm.require_class('android.os.SystemClock')._python_class.uptimeMillis())

    @staticmethod
    def formatRealtime(time_value):
        return TimeUtils.formatTime(time_value, jvm.require_class('android.os.SystemClock')._python_class.elapsedRealtime())

    @staticmethod
    def isTimeBetween(reference, start, end):
        if ((reference.isBefore(start) and reference.isAfter(end))
                or (reference.isBefore(end) and reference.isBefore(start) and start.isBefore(end))
                or (reference.isAfter(end) and reference.isAfter(start)) and start.isBefore(end)):
            return False
        return True


@java_class('android.util.TimingLogger')
class TimingLogger(JavaObject):
    def __init__(self, tag, label):
        self._splits = None
        self._split_labels = None
        self.reset(tag, label)

    def reset(self, *arguments):
        if arguments:
            self._tag, self._label = arguments
        self._disabled = not Log.isLoggable(self._tag, Log.VERBOSE)
        if self._disabled:
            return
        if self._splits is None:
            self._splits = jcollections.ArrayList()
            self._split_labels = jcollections.ArrayList()
        else:
            self._splits.clear()
            self._split_labels.clear()
        self.addSplit(None)

    def addSplit(self, label):
        if self._disabled:
            return
        self._splits.add(jvm.require_class('android.os.SystemClock')._python_class.elapsedRealtime())
        self._split_labels.add(label)

    def dumpToLog(self):
        if self._disabled:
            return
        Log.d(self._tag, value_string(self._label) + ': begin')
        first = self._splits.get(0)
        now = first
        for index in range(1, self._splits.size()):
            now = self._splits.get(index)
            previous = self._splits.get(index - 1)
            Log.d(self._tag, '%s:      %d ms, %s' % (value_string(self._label), now - previous, value_string(self._split_labels.get(index))))
        Log.d(self._tag, '%s: end, %d ms' % (value_string(self._label), now - first))


@java_class('android.util.MonthDisplayHelper')
class MonthDisplayHelper(JavaObject):
    def __init__(self, year, month, week_start_day=1):
        calendar_class = jvm.require_class('java.util.Calendar')._python_class
        week_start_day = int(week_start_day)
        if week_start_day < calendar_class.SUNDAY or week_start_day > calendar_class.SATURDAY:
            raise _exc('java.lang.IllegalArgumentException')
        self._week_start_day = week_start_day
        self._calendar = calendar_class.getInstance()
        self._calendar.set(calendar_class.YEAR, int(year))
        self._calendar.set(calendar_class.MONTH, int(month))
        self._calendar.set(calendar_class.DAY_OF_MONTH, 1)
        self._calendar.set(calendar_class.HOUR_OF_DAY, 0)
        self._calendar.set(calendar_class.MINUTE, 0)
        self._calendar.set(calendar_class.SECOND, 0)
        self._calendar.getTimeInMillis()
        self._recalculate()

    def _fields(self):
        return jvm.require_class('java.util.Calendar')._python_class

    def getYear(self):
        return self._calendar.get(self._fields().YEAR)

    def getMonth(self):
        return self._calendar.get(self._fields().MONTH)

    def getWeekStartDay(self):
        return self._week_start_day

    def getFirstDayOfMonth(self):
        return self._calendar.get(self._fields().DAY_OF_WEEK)

    def getNumberOfDaysInMonth(self):
        return self._days_in_month

    def getOffset(self):
        return self._offset

    def getDigitsForRow(self, row):
        row = int(row)
        if row < 0 or row > 5:
            raise _exc('java.lang.IllegalArgumentException', 'row %d out of range (0-5)' % row)
        return jvm.array_type('int')([self.getDayAt(row, column) for column in range(7)])

    def getDayAt(self, row, column):
        row = int(row)
        column = int(column)
        if row == 0 and column < self._offset:
            return self._days_in_previous_month + column - self._offset + 1
        day = 7 * row + column - self._offset + 1
        return day - self._days_in_month if day > self._days_in_month else day

    def getRowOf(self, day):
        return _java_divide(int(day) + self._offset - 1, 7)

    def getColumnOf(self, day):
        return _java_remainder(int(day) + self._offset - 1, 7)

    def previousMonth(self):
        self._calendar.add(self._fields().MONTH, -1)
        self._recalculate()

    def nextMonth(self):
        self._calendar.add(self._fields().MONTH, 1)
        self._recalculate()

    def isWithinCurrentMonth(self, row, column):
        row = int(row)
        column = int(column)
        if row < 0 or column < 0 or row > 5 or column > 6:
            return False
        if row == 0 and column < self._offset:
            return False
        return 7 * row + column - self._offset + 1 <= self._days_in_month

    def _recalculate(self):
        fields = self._fields()
        self._days_in_month = self._calendar.getActualMaximum(fields.DAY_OF_MONTH)
        self._calendar.add(fields.MONTH, -1)
        self._days_in_previous_month = self._calendar.getActualMaximum(fields.DAY_OF_MONTH)
        self._calendar.add(fields.MONTH, 1)
        offset = self.getFirstDayOfMonth() - self._week_start_day
        if offset < 0:
            offset += 7
        self._offset = offset


_ATOMIC_TAG = 'AtomicFile'


def _rename(source, target):
    if target.isDirectory():
        if not target.delete():
            Log.e(_ATOMIC_TAG, 'Failed to delete file which is a directory ' + target.toString())
    if not source.renameTo(target):
        Log.e(_ATOMIC_TAG, 'Failed to rename %s to %s' % (source.toString(), target.toString()))


def _set_permissions(path, mode):
    try:
        os.chmod(path, mode)
    except OSError as error:
        _println_native(Log.LOG_ID_SYSTEM, Log.WARN, 'FileUtils', 'Failed to chmod(%s): chmod failed: %s (%s)' % (
            path, errno.errorcode.get(error.errno, str(error.errno)), os.strerror(error.errno)))
        return error.errno
    return 0


def _sync(stream):
    try:
        if stream is not None:
            stream.getFD().sync()
        return True
    except java_io.IOException:
        return False


@java_class('android.util.AtomicFile')
class AtomicFile(JavaObject):
    def __init__(self, base_name):
        self._base_name = base_name
        self._new_name = java_io.File(base_name.getPath() + '.new')
        self._legacy_backup_name = java_io.File(base_name.getPath() + '.bak')

    def getBaseFile(self):
        return self._base_name

    def delete(self):
        self._base_name.delete()
        self._new_name.delete()
        self._legacy_backup_name.delete()

    def startWrite(self):
        if self._legacy_backup_name.exists():
            _rename(self._legacy_backup_name, self._base_name)
        try:
            return java_io.FileOutputStream(self._new_name)
        except java_io.FileNotFoundException:
            parent = self._new_name.getParentFile()
            if not parent.mkdirs():
                raise java_io.IOException('Failed to create directory for ' + self._new_name.toString())
            _set_permissions(parent.getPath(), 0o771)
            try:
                return java_io.FileOutputStream(self._new_name)
            except java_io.FileNotFoundException as error:
                raise java_io.IOException('Failed to create new file ' + self._new_name.toString(), error)

    def finishWrite(self, stream):
        if stream is None:
            return
        if not _sync(stream):
            Log.e(_ATOMIC_TAG, 'Failed to sync file output stream')
        try:
            stream.close()
        except java_io.IOException as error:
            Log.e(_ATOMIC_TAG, 'Failed to close file output stream', error)
        _rename(self._new_name, self._base_name)

    def failWrite(self, stream):
        if stream is None:
            return
        if not _sync(stream):
            Log.e(_ATOMIC_TAG, 'Failed to sync file output stream')
        try:
            stream.close()
        except java_io.IOException as error:
            Log.e(_ATOMIC_TAG, 'Failed to close file output stream', error)
        if not self._new_name.delete():
            Log.e(_ATOMIC_TAG, 'Failed to delete new file ' + self._new_name.toString())

    def openRead(self):
        if self._legacy_backup_name.exists():
            _rename(self._legacy_backup_name, self._base_name)
        if self._new_name.exists() and self._base_name.exists():
            if not self._new_name.delete():
                Log.e(_ATOMIC_TAG, 'Failed to delete outdated new file ' + self._new_name.toString())
        return java_io.FileInputStream(self._base_name)

    def exists(self):
        return self._base_name.exists() or self._legacy_backup_name.exists()

    def getLastModifiedTime(self):
        if self._legacy_backup_name.exists():
            return self._legacy_backup_name.lastModified()
        return self._base_name.lastModified()

    def readFully(self):
        stream = self.openRead()
        try:
            position = 0
            data = jvm.array_type('byte')(stream.available())
            while True:
                count = stream.read(data, position, len(data) - position)
                if count <= 0:
                    return data
                position += count
                available = stream.available()
                if available > len(data) - position:
                    grown = jvm.array_type('byte')(position + available)
                    grown[0:position] = data[0:position]
                    data = grown
        finally:
            stream.close()

    def toString(self):
        return 'AtomicFile[' + self._base_name.toString() + ']'


_LOG_ID_EVENTS = 2
_LOGGER_ENTRY_MAX_PAYLOAD = 4068
_MAX_EVENT_PAYLOAD = _LOGGER_ENTRY_MAX_PAYLOAD - 4
_EVENT_HEADER_SIZE = 28
_EVENT_BUFFER_CAPACITY = 256 * 1024
_INT_TYPE = 0
_LONG_TYPE = 1
_STRING_TYPE = 2
_LIST_TYPE = 3
_FLOAT_TYPE = 4
_event_lock = threading.Lock()
_event_entries = collections.deque()
_event_bytes = [0]
_TAGS_FILE = '/system/etc/event-log-tags'
_EVENT_TAG = 'EventLog'


def _is_long(value):
    if isinstance(value, Long):
        return True
    if isinstance(value, java_lang_core._IntegerBox):
        return False
    return not -(1 << 31) <= int(value) < (1 << 31)


class _EventList(object):
    def __init__(self):
        self._payload = bytearray()
        self._count = 0
        self.overflow = False

    def add(self, value):
        if self.overflow:
            return
        if value is None:
            value = 'NULL'
        if isinstance(value, str):
            data = java_io.encode_modified_utf8(value)
            position = len(self._payload) + 2
            if position + 1 + 4 + len(data) > _MAX_EVENT_PAYLOAD:
                allowed = _MAX_EVENT_PAYLOAD - position - 1 - 4
                if allowed <= 0:
                    self.overflow = True
                    return
                data = data[:allowed]
            self._payload += struct.pack('<Bi', _STRING_TYPE, len(data)) + data
        elif isinstance(value, float):
            self._append(struct.pack('<Bf', _FLOAT_TYPE, jvm.float32(value)))
        elif _is_long(value):
            self._append(struct.pack('<Bq', _LONG_TYPE, java_lang_core.wrap(int(value), 64)))
        else:
            self._append(struct.pack('<Bi', _INT_TYPE, int(value)))
        if not self.overflow:
            self._count += 1

    def _append(self, data):
        if len(self._payload) + 2 + len(data) > _MAX_EVENT_PAYLOAD:
            self.overflow = True
            return
        self._payload += data

    def payload(self):
        if self._count <= 1:
            return bytes(self._payload)
        return struct.pack('<BB', _LIST_TYPE, self._count) + bytes(self._payload)


def _write_event(tag, events):
    payload = events.payload()
    entry_length = 4 + len(payload)
    now = time.time_ns()
    header = struct.pack('<HHiIIIII', entry_length, _EVENT_HEADER_SIZE, os.getpid(), threading.get_native_id() & 0xffffffff,
                         (now // 1000000000) & 0xffffffff, now % 1000000000, _LOG_ID_EVENTS, os.getuid() & 0xffffffff)
    entry = header + struct.pack('<i', _int32(int(tag))) + payload
    with _event_lock:
        _event_entries.append(entry)
        _event_bytes[0] += len(entry)
        while _event_bytes[0] > _EVENT_BUFFER_CAPACITY and _event_entries:
            _event_bytes[0] -= len(_event_entries.popleft())
    return entry_length


def _byte_buffer(data):
    nio = jvm.require_class('java.nio.ByteBuffer')._python_class
    order = jvm.require_class('java.nio.ByteOrder')._python_class
    buffer = nio.wrap(data)
    buffer.order(order.nativeOrder())
    return buffer


def _encode_object(value):
    if value is None:
        return b''
    if isinstance(value, str):
        data = value.encode('utf-8', 'replace')
        return struct.pack('<Bi', _STRING_TYPE, len(data)) + data
    if isinstance(value, Float32) or isinstance(value, java_lang_core.Float):
        return struct.pack('<Bf', _FLOAT_TYPE, float(value))
    if isinstance(value, int) and not isinstance(value, bool) and not isinstance(value, java_lang_core._FloatBox):
        if _is_long(value):
            return struct.pack('<Bq', _LONG_TYPE, java_lang_core.wrap(int(value), 64))
        return struct.pack('<Bi', _INT_TYPE, int(value))
    java = getattr(type(value), '__javaclass__', None)
    if java is not None and java.isArray() and not java.getComponentType().isPrimitive():
        if len(value) > 255:
            raise _exc('java.lang.IllegalArgumentException', 'Object array too long')
        return struct.pack('<BB', _LIST_TYPE, len(value)) + b''.join(_encode_object(item) for item in value)
    raise _exc('java.lang.IllegalArgumentException', 'Unknown object type ' + value_string(value))


@java_class('android.util.EventLog')
class EventLog(JavaObject):
    _tag_codes = None
    _tag_names = None

    @java_class('android.util.EventLog$Event')
    class Event(JavaObject):
        def __init__(self, data):
            self._data = java_io.read_bytes(data, 0, len(data))
            self._buffer = _byte_buffer(_signed_array(self._data))
            self._last_error = None

        def getProcessId(self):
            return self._buffer.getInt(4)

        def getUid(self):
            try:
                return self._buffer.getInt(24)
            except java_lang.IndexOutOfBoundsException:
                return -1

        def getThreadId(self):
            return self._buffer.getInt(8)

        def getTimeNanos(self):
            return self._buffer.getInt(12) * 1000000000 + self._buffer.getInt(16)

        def getTag(self):
            return self._buffer.getInt(self._header_size())

        def _header_size(self):
            length = self._buffer.getShort(2)
            return length if length != 0 else 20

        def getData(self):
            underflow = jvm.require_class('java.nio.BufferUnderflowException')._python_class
            try:
                offset = self._header_size()
                self._buffer.limit(offset + self._buffer.getShort(0))
                if offset + 4 >= self._buffer.limit():
                    return None
                self._buffer.position(offset + 4)
                return self._decode_object()
            except java_lang.IllegalArgumentException as error:
                Log.wtf(_EVENT_TAG, 'Illegal entry payload: tag=%d' % self.getTag(), error)
                self._last_error = error
                return None
            except underflow as error:
                Log.wtf(_EVENT_TAG, 'Truncated entry payload: tag=%d' % self.getTag(), error)
                self._last_error = error
                return None

        def _decode_object(self):
            kind = self._buffer.get()
            if kind == _INT_TYPE:
                return Integer(self._buffer.getInt())
            if kind == _LONG_TYPE:
                return Long(self._buffer.getLong())
            if kind == _FLOAT_TYPE:
                return java_lang_core.Float(self._buffer.getFloat())
            if kind == _STRING_TYPE:
                length = self._buffer.getInt()
                start = self._buffer.position()
                self._buffer.position(start + length)
                return self._data[start:start + length].decode('utf-8', 'replace')
            if kind == _LIST_TYPE:
                length = self._buffer.get() & 0xff
                return jvm.array_type('java.lang.Object')([self._decode_object() for _index in range(length)])
            raise _exc('java.lang.IllegalArgumentException', 'Unknown entry type: %d' % kind)

        def withNewData(self, value):
            payload = _encode_object(value)
            if len(payload) > 65535 - 4:
                raise _exc('java.lang.IllegalArgumentException', 'Payload too long')
            header_length = self._header_size()
            data = bytearray(self._data[:header_length + 4]) + payload
            data[0:2] = struct.pack('<h', java_lang_core.wrap(len(payload) + 4, 16))
            return EventLog.Event(bytes(data))

        @staticmethod
        def fromBytes(data):
            return EventLog.Event(data)

        def getBytes(self):
            return _signed_array(self._data)

        def getLastError(self):
            return self._last_error

        def clearError(self):
            self._last_error = None

        def equals(self, other):
            if self is other:
                return True
            if other is None or type(other) is not type(self):
                return False
            return self._data == other._data

        def hashCode(self):
            result = 1
            for value in self._data:
                result = _int32(31 * result + (value - 256 if value > 127 else value))
            return result

    @staticmethod
    def writeEvent(tag, *values):
        events = _EventList()
        if len(values) == 1 and not _is_object_array(values[0]):
            events.add(values[0])
            return _write_event(tag, events)
        items = values[0] if len(values) == 1 else values
        if items is None:
            events.add('[NULL]')
            return _write_event(tag, events)
        for index, item in enumerate(items):
            if index >= 255 or events.overflow:
                break
            if not _valid_payload_item(item):
                raise _exc('java.lang.IllegalArgumentException', 'Invalid payload item type')
            events.add(item)
        return _write_event(tag, events)

    @staticmethod
    def readEvents(tags, output):
        if tags is None or output is None:
            raise _exc('java.lang.NullPointerException')
        wanted = set(_int32(int(tag)) for tag in tags)
        with _event_lock:
            entries = list(_event_entries)
        for entry in entries:
            tag = struct.unpack_from('<i', entry, _EVENT_HEADER_SIZE)[0]
            if tag in wanted:
                output.add(EventLog.Event(entry))

    @staticmethod
    def getTagName(tag):
        EventLog._read_tags_file()
        return EventLog._tag_names.get(_int32(int(tag)))

    @staticmethod
    def getTagCode(name):
        EventLog._read_tags_file()
        code = EventLog._tag_codes.get(name)
        return code if code is not None else -1

    @staticmethod
    def _read_tags_file():
        with _event_lock:
            if EventLog._tag_codes is not None and EventLog._tag_names is not None:
                return
            EventLog._tag_codes = {}
            EventLog._tag_names = {}
        pattern = jvm.require_class('java.util.regex.Pattern')._python_class
        comment = pattern.compile('^\\s*(#.*)?$')
        entry = pattern.compile('^\\s*(\\d+)\\s+(\\w+)\\s*(\\(.*\\))?\\s*$')
        reader = None
        try:
            reader = java_io.BufferedReader(java_io.FileReader(_TAGS_FILE), 256)
            while True:
                line = reader.readLine()
                if line is None:
                    break
                if comment.matcher(line).matches():
                    continue
                matcher = entry.matcher(line)
                if not matcher.matches():
                    Log.wtf(_EVENT_TAG, 'Bad entry in %s: %s' % (_TAGS_FILE, line))
                    continue
                try:
                    number = Integer.parseInt(matcher.group(1))
                    name = matcher.group(2)
                    EventLog._tag_codes[name] = number
                    EventLog._tag_names[number] = name
                except java_lang.NumberFormatException as error:
                    Log.wtf(_EVENT_TAG, 'Error in %s: %s' % (_TAGS_FILE, line), error)
        except java_io.IOException as error:
            Log.wtf(_EVENT_TAG, 'Error reading ' + _TAGS_FILE, error)
        finally:
            if reader is not None:
                try:
                    reader.close()
                except java_io.IOException:
                    pass


def _valid_payload_item(item):
    if item is None or isinstance(item, str):
        return True
    if isinstance(item, bool):
        return False
    if isinstance(item, float):
        return isinstance(item, (Float32, java_lang_core.Float))
    return isinstance(item, int)


def _signed_array(data):
    return jvm.array_type('byte')([value - 256 if value > 127 else value for value in data])


def _is_object_array(value):
    if isinstance(value, (list, tuple)) and not isinstance(value, jvm.JavaArray):
        return True
    java = getattr(type(value), '__javaclass__', None)
    return java is not None and java.isArray() and not java.getComponentType().isPrimitive()


_CLOSE_GUARD_MESSAGE = ('A resource was acquired at attached stack trace but never released. '
                        'See java.io.Closeable for information on avoiding resource leaks.')


def _system_log_w(message, throwable=None):
    _println_native(Log.LOG_ID_MAIN, Log.WARN, 'System', message)
    if throwable is not None:
        _println_native(Log.LOG_ID_MAIN, Log.WARN, 'System', Log.getStackTraceString(throwable))


@java_class('dalvik.system.CloseGuard')
class DalvikCloseGuard(JavaObject):
    _enabled = True
    _reporter = None
    _tracker = None

    @java_interface('dalvik.system.CloseGuard$Tracker')
    class Tracker(JavaObject):
        def open(self, allocation_site):
            raise _exc('java.lang.AbstractMethodError', 'dalvik.system.CloseGuard$Tracker.open')

        def close(self, allocation_site):
            raise _exc('java.lang.AbstractMethodError', 'dalvik.system.CloseGuard$Tracker.close')

    @java_interface('dalvik.system.CloseGuard$Reporter')
    class Reporter(JavaObject):
        def report(self, message, *allocation_site):
            if allocation_site:
                raise _exc('java.lang.AbstractMethodError', 'dalvik.system.CloseGuard$Reporter.report')

    def __init__(self):
        self._closer = None

    @staticmethod
    def get():
        return DalvikCloseGuard()

    @staticmethod
    def setEnabled(enabled):
        DalvikCloseGuard._enabled = bool(enabled)

    @staticmethod
    def isEnabled():
        return DalvikCloseGuard._enabled

    @staticmethod
    def setReporter(reporter):
        if reporter is None:
            raise _exc('java.lang.NullPointerException', 'reporter == null')
        DalvikCloseGuard._reporter = reporter

    @staticmethod
    def getReporter():
        return DalvikCloseGuard._reporter

    @staticmethod
    def setTracker(tracker):
        DalvikCloseGuard._tracker = tracker

    @staticmethod
    def getTracker():
        return DalvikCloseGuard._tracker

    def open(self, closer):
        self.openWithCallSite(closer, None)

    def openWithCallSite(self, closer, callsite):
        if closer is None:
            raise _exc('java.lang.NullPointerException', 'closer == null')
        if not DalvikCloseGuard._enabled:
            self._closer = closer
            return
        tracker = DalvikCloseGuard._tracker
        if callsite is None or tracker is not None:
            stack = java_lang.Throwable("Explicit termination method '%s' not called" % closer)
            self._closer = stack
            if tracker is not None:
                tracker.open(stack)
        else:
            self._closer = callsite

    def close(self):
        tracker = DalvikCloseGuard._tracker
        if tracker is not None and isinstance(self._closer, BaseException):
            tracker.close(self._closer)
        self._closer = None

    def warnIfOpen(self):
        if self._closer is None:
            return
        reporter = DalvikCloseGuard._reporter
        if isinstance(self._closer, BaseException):
            reporter.report(_CLOSE_GUARD_MESSAGE, self._closer)
        elif DalvikCloseGuard._enabled:
            reporter.report(_CLOSE_GUARD_MESSAGE + ' Callsite: ' + value_string(self._closer))
        else:
            _system_log_w('A resource failed to call %s. ' % value_string(self._closer))


class _DefaultReporter(DalvikCloseGuard.Reporter):
    def report(self, message, *allocation_site):
        _system_log_w(message, allocation_site[0] if allocation_site else None)


jvm.register(_DefaultReporter, 'dalvik.system.CloseGuard$DefaultReporter')
DalvikCloseGuard._reporter = _DefaultReporter()


@java_class('android.util.CloseGuard')
class CloseGuard(JavaObject):
    def __init__(self):
        self._impl = DalvikCloseGuard.get()

    def open(self, close_method_name):
        self._impl.open(close_method_name)

    def close(self):
        self._impl.close()

    def warnIfOpen(self):
        self._impl.warnIfOpen()
