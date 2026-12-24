import os
import re
import sqlite3
import threading

from onegram import jcollections, jvm, scope
from onegram.emulation import java_lang
from onegram.emulation.java_io import Closeable
from onegram.emulation.java_lang_core import Byte, Double, Float32, Integer, Long, Short, String, _FloatBox, _IntegerBox
from onegram.jvm import JavaObject, java_class, java_interface

FIELD_TYPE_NULL = 0
FIELD_TYPE_INTEGER = 1
FIELD_TYPE_FLOAT = 2
FIELD_TYPE_STRING = 3
FIELD_TYPE_BLOB = 4
_CONFLICT_VALUES = ('', ' OR ROLLBACK ', ' OR ABORT ', ' OR FAIL ', ' OR IGNORE ', ' OR REPLACE ')
_LIMIT = re.compile(r'\s*\d+\s*(,\s*\d+\s*)?\Z')
_TAG = 'SQLiteDatabase'


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _log_error(tag, message):
    from onegram.emulation.android_util import Log
    Log.e(tag, message)


def _bytes(value):
    if isinstance(value, (bytes, bytearray)):
        return bytes(value)
    java = getattr(type(value), '__javaclass__', None)
    if java is not None and java.isArray() and java.getComponentType().getName() == 'byte':
        return bytes(int(item) & 0xff for item in value)
    return None


def _byte_array(data):
    return jvm.array_type('byte')([byte - 256 if byte > 127 else byte for byte in data])


def _is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _number_long(value):
    if isinstance(value, float):
        return _to_long(value)
    return int(value)


def _to_long(value):
    from onegram.emulation.java_lang_core import Math
    return Math._to_int(float(value), 64)


def _is_array(value):
    java = getattr(type(value), '__javaclass__', None)
    return java is not None and java.isArray()


@java_class('android.database.SQLException')
class SQLException(java_lang.RuntimeException):
    java_name = 'android.database.SQLException'


@java_class('android.database.CursorIndexOutOfBoundsException')
class CursorIndexOutOfBoundsException(java_lang.IndexOutOfBoundsException):
    java_name = 'android.database.CursorIndexOutOfBoundsException'

    def __init__(self, *arguments):
        if len(arguments) == 2:
            java_lang.IndexOutOfBoundsException.__init__(self, 'Index %d requested, with a size of %d' % (arguments[0], arguments[1]))
        else:
            java_lang.IndexOutOfBoundsException.__init__(self, *arguments)


@java_class('android.database.StaleDataException')
class StaleDataException(java_lang.RuntimeException):
    java_name = 'android.database.StaleDataException'


def _sqlite_exception(name):
    return jvm.register(type(name, (SQLiteException,), {'java_name': 'android.database.sqlite.' + name, '__module__': __name__}),
                        'android.database.sqlite.' + name)


@java_class('android.database.sqlite.SQLiteException')
class SQLiteException(SQLException):
    java_name = 'android.database.sqlite.SQLiteException'


SQLiteConstraintException = _sqlite_exception('SQLiteConstraintException')
SQLiteDiskIOException = _sqlite_exception('SQLiteDiskIOException')
SQLiteFullException = _sqlite_exception('SQLiteFullException')
SQLiteDatabaseCorruptException = _sqlite_exception('SQLiteDatabaseCorruptException')
SQLiteCantOpenDatabaseException = _sqlite_exception('SQLiteCantOpenDatabaseException')
SQLiteReadOnlyDatabaseException = _sqlite_exception('SQLiteReadOnlyDatabaseException')
SQLiteDatabaseLockedException = _sqlite_exception('SQLiteDatabaseLockedException')
SQLiteAbortException = _sqlite_exception('SQLiteAbortException')
SQLiteDoneException = _sqlite_exception('SQLiteDoneException')
SQLiteMisuseException = _sqlite_exception('SQLiteMisuseException')
SQLiteBlobTooBigException = _sqlite_exception('SQLiteBlobTooBigException')
SQLiteOutOfMemoryException = _sqlite_exception('SQLiteOutOfMemoryException')
SQLiteTableLockedException = _sqlite_exception('SQLiteTableLockedException')
SQLiteBindOrColumnIndexOutOfRangeException = _sqlite_exception('SQLiteBindOrColumnIndexOutOfRangeException')
SQLiteDatatypeMismatchException = _sqlite_exception('SQLiteDatatypeMismatchException')
SQLiteAccessPermException = _sqlite_exception('SQLiteAccessPermException')
_ERROR_CLASSES = {
    'SQLITE_CONSTRAINT': SQLiteConstraintException, 'SQLITE_IOERR': SQLiteDiskIOException, 'SQLITE_FULL': SQLiteFullException,
    'SQLITE_CORRUPT': SQLiteDatabaseCorruptException, 'SQLITE_NOTADB': SQLiteDatabaseCorruptException, 'SQLITE_CANTOPEN': SQLiteCantOpenDatabaseException,
    'SQLITE_READONLY': SQLiteReadOnlyDatabaseException, 'SQLITE_BUSY': SQLiteDatabaseLockedException, 'SQLITE_LOCKED': SQLiteTableLockedException,
    'SQLITE_ABORT': SQLiteAbortException, 'SQLITE_MISUSE': SQLiteMisuseException, 'SQLITE_NOMEM': SQLiteOutOfMemoryException,
    'SQLITE_RANGE': SQLiteBindOrColumnIndexOutOfRangeException, 'SQLITE_MISMATCH': SQLiteDatatypeMismatchException, 'SQLITE_PERM': SQLiteAccessPermException,
    'SQLITE_TOOBIG': SQLiteBlobTooBigException,
}
_ERROR_CODES = {'SQLITE_CONSTRAINT': 19, 'SQLITE_IOERR': 10, 'SQLITE_FULL': 13, 'SQLITE_CORRUPT': 11, 'SQLITE_NOTADB': 26, 'SQLITE_CANTOPEN': 14,
                'SQLITE_READONLY': 8, 'SQLITE_BUSY': 5, 'SQLITE_LOCKED': 6, 'SQLITE_ABORT': 4, 'SQLITE_MISUSE': 21, 'SQLITE_NOMEM': 7,
                'SQLITE_RANGE': 25, 'SQLITE_MISMATCH': 20, 'SQLITE_PERM': 3, 'SQLITE_TOOBIG': 18, 'SQLITE_ERROR': 1}


def _translate(error, sql=None):
    name = getattr(error, 'sqlite_errorname', None) or 'SQLITE_ERROR'
    code = getattr(error, 'sqlite_errorcode', None)
    base = next((prefix for prefix in _ERROR_CLASSES if name == prefix or name.startswith(prefix + '_')), 'SQLITE_ERROR')
    if code is None:
        code = _ERROR_CODES.get(base, 1)
    kind = _ERROR_CLASSES.get(base, SQLiteException)
    detail = '%s (code %d %s)' % (error, code, name)
    if sql is not None and base == 'SQLITE_ERROR':
        detail += ', while compiling: ' + sql
    return kind(detail)


@java_class('android.content.ContentValues')
class ContentValues(JavaObject):
    def __init__(self, *arguments):
        self._values = {}
        if arguments and isinstance(arguments[0], ContentValues):
            self._values = dict(arguments[0]._values)

    def _order(self):
        keys = list(self._values)
        return sorted(keys, key=lambda key: (jcollections._int32(String.hashCode(key)) & 0xffffffff if key is not None else 0, keys.index(key)))

    def put(self, key, value):
        self._values[key] = value

    def putAll(self, other):
        self._values.update(other._values)

    def putNull(self, key):
        self._values[key] = None

    def size(self):
        return len(self._values)

    def isEmpty(self):
        return not self._values

    def remove(self, key):
        self._values.pop(key, None)

    def clear(self):
        self._values.clear()

    def containsKey(self, key):
        return key in self._values

    def get(self, key):
        return self._values.get(key)

    def getAsString(self, key):
        value = self._values.get(key)
        return None if value is None else jcollections.jstr(value)

    def _number(self, key, kind, convert, parse):
        value = self._values.get(key)
        if value is None:
            return None
        if _is_number(value) or isinstance(value, (_IntegerBox, _FloatBox, Float32)):
            return convert(value)
        if isinstance(value, str):
            try:
                return parse(value)
            except java_lang.NumberFormatException:
                _log_error('ContentValues', 'Cannot parse %s value for %s at key %s' % (kind, value, key))
                return None
        _log_error('ContentValues', 'Cannot cast value for %s to a %s: %s' % (key, kind, jcollections.jstr(value)))
        return None

    def getAsLong(self, key):
        return self._number(key, 'Long', lambda value: Long(_number_long(value)), lambda text: Long(Long.parseLong(text)))

    def getAsInteger(self, key):
        return self._number(key, 'Integer', lambda value: Integer(jcollections._int32(_number_long(value))), lambda text: Integer(Integer.parseInt(text)))

    def getAsShort(self, key):
        return self._number(key, 'Short', lambda value: Short(((_number_long(value) + 0x8000) & 0xffff) - 0x8000), lambda text: Short(Short.parseShort(text)))

    def getAsByte(self, key):
        return self._number(key, 'Byte', lambda value: Byte(((_number_long(value) + 0x80) & 0xff) - 0x80), lambda text: Byte(Byte.parseByte(text)))

    def getAsDouble(self, key):
        return self._number(key, 'Double', lambda value: Double(float(value)), lambda text: Double(Double.parseDouble(text)))

    def getAsFloat(self, key):
        from onegram.emulation.java_lang_core import float32
        return self._number(key, 'Float', lambda value: Float32(float32(value)), lambda text: Float32(float32(Double.parseDouble(text))))

    def getAsBoolean(self, key):
        value = self._values.get(key)
        if value is None:
            return None
        if isinstance(value, bool):
            return value
        if isinstance(value, str):
            return value.lower() == 'true' or value == '1'
        if _is_number(value):
            return _number_long(value) != 0
        _log_error('ContentValues', 'Cannot cast value for %s to a Boolean: %s' % (key, jcollections.jstr(value)))
        return None

    def getAsByteArray(self, key):
        value = self._values.get(key)
        if _bytes(value) is not None:
            return value
        return None

    def keySet(self):
        return jcollections.LinkedHashSet(self._order())

    def valueSet(self):
        return jcollections.LinkedHashSet(jcollections.MapEntry(key, self._values[key]) for key in self._order())

    def equals(self, other):
        if not isinstance(other, ContentValues) or set(self._values) != set(other._values):
            return False
        return all(jcollections.jequals(value, other._values[key]) for key, value in self._values.items())

    def hashCode(self):
        result = 0
        for key, value in self._values.items():
            result = jcollections._int32(result + (jcollections.jhash(key) ^ jcollections.jhash(value)))
        return result

    def toString(self):
        return ' '.join('%s=%s' % (key, self.getAsString(key)) for key in self._order())


@java_interface('android.database.Cursor')
class Cursor(Closeable):
    FIELD_TYPE_NULL = FIELD_TYPE_NULL
    FIELD_TYPE_INTEGER = FIELD_TYPE_INTEGER
    FIELD_TYPE_FLOAT = FIELD_TYPE_FLOAT
    FIELD_TYPE_STRING = FIELD_TYPE_STRING
    FIELD_TYPE_BLOB = FIELD_TYPE_BLOB


@java_interface('android.database.CrossProcessCursor')
class CrossProcessCursor(Cursor):
    pass


@java_class('android.database.DataSetObserver')
class DataSetObserver(JavaObject):
    def onChanged(self):
        pass

    def onInvalidated(self):
        pass


@java_class('android.database.DataSetObservable')
class DataSetObservable(JavaObject):
    def __init__(self):
        self._observers = []
        self._lock = threading.Lock()

    def registerObserver(self, observer):
        if observer is None:
            raise _exc('java.lang.IllegalArgumentException', 'The observer is null.')
        with self._lock:
            if observer in self._observers:
                raise _exc('java.lang.IllegalStateException', 'Observer %s is already registered.' % jcollections.jstr(observer))
            self._observers.append(observer)

    def unregisterObserver(self, observer):
        if observer is None:
            raise _exc('java.lang.IllegalArgumentException', 'The observer is null.')
        with self._lock:
            if observer not in self._observers:
                raise _exc('java.lang.IllegalStateException', 'Observer %s was not registered.' % jcollections.jstr(observer))
            self._observers.remove(observer)

    def unregisterAll(self):
        with self._lock:
            self._observers = []

    def notifyChanged(self):
        with self._lock:
            observers = list(self._observers)
        for observer in reversed(observers):
            observer.onChanged()

    def notifyInvalidated(self):
        with self._lock:
            observers = list(self._observers)
        for observer in reversed(observers):
            observer.onInvalidated()


@java_class('android.database.AbstractCursor')
class AbstractCursor(CrossProcessCursor):
    def __init__(self):
        self.mPos = -1
        self.mClosed = False
        self._data_observers = DataSetObservable()
        self._content_observers = []
        self._notify_uris = []
        self._extras = None

    def getCount(self):
        raise _exc('java.lang.AbstractMethodError', 'android.database.AbstractCursor.getCount')

    def getColumnNames(self):
        raise _exc('java.lang.AbstractMethodError', 'android.database.AbstractCursor.getColumnNames')

    def getColumnCount(self):
        return len(self.getColumnNames())

    def getPosition(self):
        return self.mPos

    def moveToPosition(self, position):
        position = int(position)
        count = self.getCount()
        if position >= count:
            self.mPos = count
            return False
        if position < 0:
            self.mPos = -1
            return False
        if position == self.mPos:
            return True
        result = self.onMove(self.mPos, position)
        self.mPos = position if result else -1
        return result

    def onMove(self, old_position, new_position):
        return True

    def move(self, offset):
        return self.moveToPosition(self.mPos + int(offset))

    def moveToFirst(self):
        return self.moveToPosition(0)

    def moveToLast(self):
        return self.moveToPosition(self.getCount() - 1)

    def moveToNext(self):
        return self.moveToPosition(self.mPos + 1)

    def moveToPrevious(self):
        return self.moveToPosition(self.mPos - 1)

    def isFirst(self):
        return self.mPos == 0 and self.getCount() != 0

    def isLast(self):
        count = self.getCount()
        return self.mPos == count - 1 and count != 0

    def isBeforeFirst(self):
        return self.getCount() == 0 or self.mPos == -1

    def isAfterLast(self):
        count = self.getCount()
        return count == 0 or self.mPos == count

    def getColumnIndex(self, name):
        period = name.rfind('.')
        if period != -1:
            _log_error('Cursor', 'requesting column name with table name -- ' + name)
            name = name[period + 1:]
        lowered = name.lower()
        for index, column in enumerate(self.getColumnNames()):
            if column.lower() == lowered:
                return index
        return -1

    def getColumnIndexOrThrow(self, name):
        index = self.getColumnIndex(name)
        if index < 0:
            names = '[' + ', '.join(jcollections.jstr(column) for column in self.getColumnNames()) + ']'
            raise _exc('java.lang.IllegalArgumentException', "column '%s' does not exist. Available columns: %s" % (name, names))
        return index

    def getColumnName(self, index):
        return self.getColumnNames()[int(index)]

    def checkPosition(self):
        count = self.getCount()
        if self.mPos == -1 or count == self.mPos:
            raise CursorIndexOutOfBoundsException(self.mPos, count)

    def deactivate(self):
        self.onDeactivateOrClose()

    def onDeactivateOrClose(self):
        self._data_observers.notifyInvalidated()

    def requery(self):
        self._data_observers.notifyChanged()
        return True

    def isClosed(self):
        return self.mClosed

    def close(self):
        self.mClosed = True
        self._content_observers = []
        self.onDeactivateOrClose()

    def registerContentObserver(self, observer):
        self._content_observers.append(observer)

    def unregisterContentObserver(self, observer):
        if not self.mClosed and observer in self._content_observers:
            self._content_observers.remove(observer)

    def registerDataSetObserver(self, observer):
        self._data_observers.registerObserver(observer)

    def unregisterDataSetObserver(self, observer):
        self._data_observers.unregisterObserver(observer)

    def onChange(self, self_change):
        for observer in list(self._content_observers):
            observer.dispatchChange(self_change, None)

    def setNotificationUri(self, resolver, uri):
        self._notify_uris = [uri]

    def setNotificationUris(self, resolver, uris):
        self._notify_uris = list(uris)

    def getNotificationUri(self):
        return self._notify_uris[0] if self._notify_uris else None

    def getNotificationUris(self):
        return jcollections.ArrayList(self._notify_uris) if self._notify_uris else None

    def getWantsAllOnMoveCalls(self):
        return False

    def setExtras(self, extras):
        self._extras = extras

    def getExtras(self):
        from onegram.emulation.android_os import Bundle
        return self._extras if self._extras is not None else Bundle.EMPTY

    def respond(self, extras):
        from onegram.emulation.android_os import Bundle
        return Bundle.EMPTY

    def copyStringToBuffer(self, column, buffer):
        text = self.getString(column)
        if text is None:
            buffer.sizeCopied = 0
            return
        data = list(text)
        if buffer.data is None or len(buffer.data) < len(data):
            buffer.data = jvm.array_type('char')(data)
        else:
            for index, character in enumerate(data):
                buffer.data[index] = character
        buffer.sizeCopied = len(data)

    def getShort(self, column):
        return ((self.getLong(column) + 0x8000) & 0xffff) - 0x8000

    def getInt(self, column):
        return jcollections._int32(self.getLong(column))

    def getFloat(self, column):
        from onegram.emulation.java_lang_core import float32
        return Float32(float32(self.getDouble(column)))

    def getType(self, column):
        return FIELD_TYPE_STRING

    def getBlob(self, column):
        raise _exc('java.lang.UnsupportedOperationException', 'getBlob is not supported')


@java_class('android.database.CharArrayBuffer')
class CharArrayBuffer(JavaObject):
    def __init__(self, data):
        if isinstance(data, int):
            self.data = jvm.array_type('char')(['\x00'] * data)
        else:
            self.data = data
        self.sizeCopied = 0


def _window_string(value):
    if value is None:
        return None
    if isinstance(value, bytes):
        raise SQLiteException('Unable to convert BLOB to string')
    if isinstance(value, float):
        return _percent_g(value)
    if isinstance(value, int):
        return str(value)
    return value


def _percent_g(value):
    return '%g' % value


def _strtoll(text):
    match = re.match(r'\s*([+-]?\d+)', text)
    if match is None:
        return 0
    value = int(match.group(1))
    return max(-(1 << 63), min((1 << 63) - 1, value))


def _strtod(text):
    match = re.match(r'\s*([+-]?(?:\d+\.?\d*(?:[eE][+-]?\d+)?|\.\d+(?:[eE][+-]?\d+)?|inf(?:inity)?|nan))', text, re.IGNORECASE)
    if match is None:
        return 0.0
    return float(match.group(1))


def _window_long(value):
    if value is None:
        return 0
    if isinstance(value, bytes):
        raise SQLiteException('Unable to convert BLOB to long')
    if isinstance(value, float):
        return _to_long(value)
    if isinstance(value, int):
        return value
    return _strtoll(value)


def _window_double(value):
    if value is None:
        return 0.0
    if isinstance(value, bytes):
        raise SQLiteException('Unable to convert BLOB to double')
    if isinstance(value, (int, float)):
        return float(value)
    return _strtod(value)


def _window_blob(value):
    if value is None:
        return None
    if isinstance(value, bytes):
        return _byte_array(value)
    if isinstance(value, str):
        return _byte_array(value.encode('utf-8', 'surrogatepass'))
    raise SQLiteException('%s data in nativeGetBlob ' % ('FLOAT' if isinstance(value, float) else 'INTEGER'))


def _window_type(value):
    if value is None:
        return FIELD_TYPE_NULL
    if isinstance(value, bytes):
        return FIELD_TYPE_BLOB
    if isinstance(value, float):
        return FIELD_TYPE_FLOAT
    if isinstance(value, int):
        return FIELD_TYPE_INTEGER
    return FIELD_TYPE_STRING


@java_class('android.database.CursorWindow')
class CursorWindow(Closeable):
    def __init__(self, *arguments):
        self._name = arguments[0] if arguments and isinstance(arguments[0], str) else '<unnamed>'
        self._rows = []
        self._columns = 0
        self._start = 0

    def getName(self):
        return self._name

    def clear(self):
        self._rows = []
        self._start = 0

    def close(self):
        self._rows = []

    def getStartPosition(self):
        return self._start

    def setStartPosition(self, position):
        self._start = int(position)

    def getNumRows(self):
        return len(self._rows)

    def setNumColumns(self, count):
        self._columns = int(count)
        return True

    def allocRow(self):
        self._rows.append([None] * self._columns)
        return True

    def freeLastRow(self):
        if self._rows:
            self._rows.pop()

    def _put(self, value, row, column):
        self._rows[int(row) - self._start][int(column)] = value
        return True

    def putBlob(self, value, row, column):
        return self._put(_bytes(value), row, column)

    def putString(self, value, row, column):
        return self._put(value, row, column)

    def putLong(self, value, row, column):
        return self._put(int(value), row, column)

    def putDouble(self, value, row, column):
        return self._put(float(value), row, column)

    def putNull(self, row, column):
        return self._put(None, row, column)

    def _value(self, row, column):
        return self._rows[int(row) - self._start][int(column)]

    def getType(self, row, column):
        return _window_type(self._value(row, column))

    def getBlob(self, row, column):
        return _window_blob(self._value(row, column))

    def getString(self, row, column):
        return _window_string(self._value(row, column))

    def getLong(self, row, column):
        return _window_long(self._value(row, column))

    def getDouble(self, row, column):
        return _window_double(self._value(row, column))

    def getInt(self, row, column):
        return jcollections._int32(self.getLong(row, column))

    def getShort(self, row, column):
        return ((self.getLong(row, column) + 0x8000) & 0xffff) - 0x8000

    def getFloat(self, row, column):
        from onegram.emulation.java_lang_core import float32
        return Float32(float32(self.getDouble(row, column)))

    def isNull(self, row, column):
        return self._value(row, column) is None

    def toString(self):
        return '%s {%x}' % (self._name, id(self) & 0xffffffff)


@java_class('android.database.AbstractWindowedCursor')
class AbstractWindowedCursor(AbstractCursor):
    def __init__(self):
        AbstractCursor.__init__(self)
        self.mWindow = None

    def _cell(self, column):
        self.checkPosition()
        return self.mWindow._value(self.mPos, int(column))

    def getBlob(self, column):
        return _window_blob(self._cell(column))

    def getString(self, column):
        return _window_string(self._cell(column))

    def getLong(self, column):
        return _window_long(self._cell(column))

    def getDouble(self, column):
        return _window_double(self._cell(column))

    def isNull(self, column):
        return self._cell(column) is None

    def getType(self, column):
        return _window_type(self._cell(column))

    def checkPosition(self):
        AbstractCursor.checkPosition(self)
        if self.mWindow is None:
            raise StaleDataException('Attempting to access a closed CursorWindow.Most probable cause: cursor is deactivated prior to calling this method.')

    def getWindow(self):
        return self.mWindow

    def setWindow(self, window):
        self.mWindow = window

    def hasWindow(self):
        return self.mWindow is not None


@java_class('android.database.sqlite.SQLiteCursor')
class SQLiteCursor(AbstractWindowedCursor):
    def __init__(self, *arguments):
        AbstractWindowedCursor.__init__(self)
        if len(arguments) == 4:
            arguments = arguments[1:]
        driver, edit_table, query = arguments
        if query is None:
            raise _exc('java.lang.IllegalArgumentException', 'query object cannot be null')
        self._driver = driver
        self._edit_table = edit_table
        self._query = query
        self._names = None
        self._count = -1
        self._fill()

    def _fill(self):
        rows, names = self._query._rows()
        window = CursorWindow(self._query._sql)
        window.setNumColumns(len(names))
        window._rows = [list(row) for row in rows]
        self.mWindow = window
        self._names = names
        self._count = len(rows)

    def getCount(self):
        return self._count

    def getColumnNames(self):
        return jvm.array_type('java.lang.String')(list(self._names))

    def getDatabase(self):
        return self._query._database

    def onMove(self, old_position, new_position):
        return True

    def deactivate(self):
        AbstractCursor.deactivate(self)
        if self._driver is not None:
            self._driver.cursorDeactivated()

    def close(self):
        AbstractCursor.close(self)
        self.mWindow = None
        self._query.close()
        if self._driver is not None:
            self._driver.cursorClosed()

    def requery(self):
        if self.isClosed():
            return False
        self._fill()
        self.mPos = -1
        if self._driver is not None:
            self._driver.cursorRequeried(self)
        return AbstractCursor.requery(self)

    def setSelectionArguments(self, arguments):
        if self._driver is not None:
            self._driver.setBindArguments(arguments)
        else:
            self._query.bindAllArgsAsStrings(arguments)

    def setFillWindowForwardOnly(self, value):
        pass


@java_interface('android.database.sqlite.SQLiteCursorDriver')
class SQLiteCursorDriver(JavaObject):
    pass


@java_class('android.database.sqlite.SQLiteDirectCursorDriver')
class SQLiteDirectCursorDriver(SQLiteCursorDriver):
    def __init__(self, database, sql, edit_table, *signal):
        self._database = database
        self._sql = sql
        self._edit_table = edit_table
        self._query = None

    def query(self, factory, arguments):
        query = SQLiteQuery(self._database, self._sql)
        try:
            query.bindAllArgsAsStrings(arguments)
            if factory is None:
                cursor = SQLiteCursor(self, self._edit_table, query)
            else:
                cursor = factory.newCursor(self._database, self, self._edit_table, query)
        except BaseException:
            query.close()
            raise
        self._query = query
        return cursor

    def cursorClosed(self):
        pass

    def setBindArguments(self, arguments):
        self._query.bindAllArgsAsStrings(arguments)

    def cursorDeactivated(self):
        pass

    def cursorRequeried(self, cursor):
        pass

    def toString(self):
        return 'SQLiteDirectCursorDriver: ' + self._sql


@java_class('android.database.MatrixCursor$RowBuilder')
class _RowBuilder(JavaObject):
    def __init__(self, cursor, row):
        self._cursor = cursor
        self._row = row
        self._index = 0

    def add(self, *arguments):
        if len(arguments) == 2:
            name, value = arguments
            for index, column in enumerate(self._cursor._columns):
                if column == name:
                    self._cursor._data[self._row][index] = value
            return self
        if self._index == len(self._cursor._columns):
            raise CursorIndexOutOfBoundsException('No more columns left.')
        self._cursor._data[self._row][self._index] = arguments[0]
        self._index += 1
        return self


def _matrix_type(value):
    if value is None:
        return FIELD_TYPE_NULL
    if _bytes(value) is not None:
        return FIELD_TYPE_BLOB
    if isinstance(value, float):
        return FIELD_TYPE_FLOAT
    if isinstance(value, int) and not isinstance(value, bool):
        return FIELD_TYPE_INTEGER
    return FIELD_TYPE_STRING


@java_class('android.database.MatrixCursor')
class MatrixCursor(AbstractCursor):
    RowBuilder = _RowBuilder

    def __init__(self, columns, *capacity):
        AbstractCursor.__init__(self)
        self._columns = [str(column) for column in columns]
        self._data = []

    def getCount(self):
        return len(self._data)

    def getColumnNames(self):
        return jvm.array_type('java.lang.String')(list(self._columns))

    def newRow(self):
        self._data.append([None] * len(self._columns))
        return _RowBuilder(self, len(self._data) - 1)

    def addRow(self, values):
        items = list(values)
        if isinstance(values, (list, tuple)) or _is_array(values):
            if len(items) != len(self._columns):
                raise _exc('java.lang.IllegalArgumentException', 'columnNames.length = %d, columnValues.length = %d' % (len(self._columns), len(items)))
        elif len(items) != len(self._columns):
            raise _exc('java.lang.IllegalArgumentException', 'columnValues.size() != columnNames.length')
        self._data.append(items)

    def _get(self, column):
        column = int(column)
        if column < 0 or column >= len(self._columns):
            raise CursorIndexOutOfBoundsException('Requested column: %d, # of columns: %d' % (column, len(self._columns)))
        if self.mPos < 0:
            raise CursorIndexOutOfBoundsException('Before first row.')
        if self.mPos >= len(self._data):
            raise CursorIndexOutOfBoundsException('After last row.')
        return self._data[self.mPos][column]

    def getString(self, column):
        value = self._get(column)
        return None if value is None else jcollections.jstr(value)

    def getLong(self, column):
        value = self._get(column)
        if value is None:
            return 0
        if _is_number(value):
            return _number_long(value)
        return Long.parseLong(jcollections.jstr(value))

    def getShort(self, column):
        value = self._get(column)
        if value is None:
            return 0
        if _is_number(value):
            return ((_number_long(value) + 0x8000) & 0xffff) - 0x8000
        return Short.parseShort(jcollections.jstr(value))

    def getInt(self, column):
        value = self._get(column)
        if value is None:
            return 0
        if _is_number(value):
            return jcollections._int32(_number_long(value))
        return Integer.parseInt(jcollections.jstr(value))

    def getFloat(self, column):
        from onegram.emulation.java_lang_core import float32
        value = self._get(column)
        if value is None:
            return Float32(0.0)
        if _is_number(value):
            return Float32(float32(value))
        return Float32(float32(Double.parseDouble(jcollections.jstr(value))))

    def getDouble(self, column):
        value = self._get(column)
        if value is None:
            return 0.0
        if _is_number(value):
            return float(value)
        return float(Double.parseDouble(jcollections.jstr(value)))

    def getBlob(self, column):
        return self._get(column)

    def getType(self, column):
        return _matrix_type(self._get(column))

    def isNull(self, column):
        return self._get(column) is None


def _delegate(name):
    def method(self, *arguments):
        return getattr(self.mCursor, name)(*arguments)
    method.__name__ = name
    return method


@java_class('android.database.CursorWrapper')
class CursorWrapper(Cursor):
    def __init__(self, cursor):
        self.mCursor = cursor

    def getWrappedCursor(self):
        return self.mCursor

    getCount = _delegate('getCount')
    getPosition = _delegate('getPosition')
    move = _delegate('move')
    moveToPosition = _delegate('moveToPosition')
    moveToFirst = _delegate('moveToFirst')
    moveToLast = _delegate('moveToLast')
    moveToNext = _delegate('moveToNext')
    moveToPrevious = _delegate('moveToPrevious')
    isFirst = _delegate('isFirst')
    isLast = _delegate('isLast')
    isBeforeFirst = _delegate('isBeforeFirst')
    isAfterLast = _delegate('isAfterLast')
    getColumnIndex = _delegate('getColumnIndex')
    getColumnIndexOrThrow = _delegate('getColumnIndexOrThrow')
    getColumnName = _delegate('getColumnName')
    getColumnNames = _delegate('getColumnNames')
    getColumnCount = _delegate('getColumnCount')
    getBlob = _delegate('getBlob')
    getString = _delegate('getString')
    copyStringToBuffer = _delegate('copyStringToBuffer')
    getShort = _delegate('getShort')
    getInt = _delegate('getInt')
    getLong = _delegate('getLong')
    getFloat = _delegate('getFloat')
    getDouble = _delegate('getDouble')
    getType = _delegate('getType')
    isNull = _delegate('isNull')
    deactivate = _delegate('deactivate')
    requery = _delegate('requery')
    close = _delegate('close')
    isClosed = _delegate('isClosed')
    registerContentObserver = _delegate('registerContentObserver')
    unregisterContentObserver = _delegate('unregisterContentObserver')
    registerDataSetObserver = _delegate('registerDataSetObserver')
    unregisterDataSetObserver = _delegate('unregisterDataSetObserver')
    setNotificationUri = _delegate('setNotificationUri')
    setNotificationUris = _delegate('setNotificationUris')
    getNotificationUri = _delegate('getNotificationUri')
    getNotificationUris = _delegate('getNotificationUris')
    getWantsAllOnMoveCalls = _delegate('getWantsAllOnMoveCalls')
    setExtras = _delegate('setExtras')
    getExtras = _delegate('getExtras')
    respond = _delegate('respond')


@java_class('android.database.MergeCursor')
class MergeCursor(AbstractCursor):
    def __init__(self, cursors):
        AbstractCursor.__init__(self)
        self._cursors = list(cursors)
        self._current = None
        for cursor in self._cursors:
            if cursor is not None:
                self._current = cursor
                break

    def getCount(self):
        return sum(cursor.getCount() for cursor in self._cursors if cursor is not None)

    def onMove(self, old_position, new_position):
        self._current = None
        start = 0
        for cursor in self._cursors:
            if cursor is None:
                continue
            if new_position < start + cursor.getCount():
                self._current = cursor
                break
            start += cursor.getCount()
        if self._current is not None:
            return self._current.moveToPosition(new_position - start)
        return False

    def getColumnNames(self):
        if self._current is not None:
            return self._current.getColumnNames()
        return jvm.array_type('java.lang.String')([])

    def getString(self, column):
        return self._current.getString(column)

    def getShort(self, column):
        return self._current.getShort(column)

    def getInt(self, column):
        return self._current.getInt(column)

    def getLong(self, column):
        return self._current.getLong(column)

    def getFloat(self, column):
        return self._current.getFloat(column)

    def getDouble(self, column):
        return self._current.getDouble(column)

    def getType(self, column):
        return self._current.getType(column)

    def isNull(self, column):
        return self._current.isNull(column)

    def getBlob(self, column):
        return self._current.getBlob(column)

    def close(self):
        for cursor in self._cursors:
            if cursor is not None:
                cursor.close()
        AbstractCursor.close(self)


@java_class('android.database.DatabaseUtils')
class DatabaseUtils(JavaObject):
    STATEMENT_SELECT = 1
    STATEMENT_UPDATE = 2
    STATEMENT_ATTACH = 3
    STATEMENT_BEGIN = 4
    STATEMENT_COMMIT = 5
    STATEMENT_ABORT = 6
    STATEMENT_PRAGMA = 7
    STATEMENT_DDL = 8
    STATEMENT_UNPREPARED = 9
    STATEMENT_OTHER = 99

    @staticmethod
    def sqlEscapeString(value):
        return "'" + value.replace("'", "''") + "'"

    @staticmethod
    def appendEscapedSQLString(builder, value):
        builder.append(DatabaseUtils.sqlEscapeString(value))

    @staticmethod
    def appendValueToSql(builder, value):
        if value is None:
            builder.append('NULL')
        elif isinstance(value, bool):
            builder.append('1' if value else '0')
        else:
            DatabaseUtils.appendEscapedSQLString(builder, jcollections.jstr(value))

    @staticmethod
    def concatenateWhere(first, second):
        if not first:
            return second
        if not second:
            return first
        return '(' + first + ') AND (' + second + ')'

    @staticmethod
    def appendSelectionArgs(original, extra):
        if original is None or len(original) == 0:
            return extra
        return jvm.array_type('java.lang.String')(list(original) + list(extra))

    @staticmethod
    def getSqlStatementType(sql):
        sql = sql.strip()
        if len(sql) < 3:
            return DatabaseUtils.STATEMENT_OTHER
        prefix = sql[:3].upper()
        mapping = {'SEL': DatabaseUtils.STATEMENT_SELECT, 'INS': DatabaseUtils.STATEMENT_UPDATE, 'UPD': DatabaseUtils.STATEMENT_UPDATE,
                   'REP': DatabaseUtils.STATEMENT_UPDATE, 'DEL': DatabaseUtils.STATEMENT_UPDATE, 'ATT': DatabaseUtils.STATEMENT_ATTACH,
                   'COM': DatabaseUtils.STATEMENT_COMMIT, 'END': DatabaseUtils.STATEMENT_COMMIT, 'ROL': DatabaseUtils.STATEMENT_ABORT,
                   'BEG': DatabaseUtils.STATEMENT_BEGIN, 'PRA': DatabaseUtils.STATEMENT_PRAGMA, 'CRE': DatabaseUtils.STATEMENT_DDL,
                   'DRO': DatabaseUtils.STATEMENT_DDL, 'ALT': DatabaseUtils.STATEMENT_DDL, 'ANA': DatabaseUtils.STATEMENT_UNPREPARED,
                   'DET': DatabaseUtils.STATEMENT_UNPREPARED}
        if prefix == 'ROL' and 'SAVEPOINT' in sql.upper():
            return DatabaseUtils.STATEMENT_OTHER
        return mapping.get(prefix, DatabaseUtils.STATEMENT_OTHER)

    @staticmethod
    def queryNumEntries(database, table, *arguments):
        selection = arguments[0] if arguments else None
        where = (' where ' + selection) if selection else ''
        return DatabaseUtils.longForQuery(database, 'select count(*) from ' + table + where, arguments[1] if len(arguments) > 1 else None)

    @staticmethod
    def longForQuery(database, query, arguments):
        statement = database.compileStatement(query)
        try:
            return statement._simple_long(arguments)
        finally:
            statement.close()

    @staticmethod
    def stringForQuery(database, query, arguments):
        statement = database.compileStatement(query)
        try:
            return statement._simple_string(arguments)
        finally:
            statement.close()

    @staticmethod
    def dumpCursorToString(cursor):
        lines = ['>>>>> Dumping cursor ' + jcollections.jstr(cursor)]
        if cursor is not None:
            start = cursor.getPosition()
            cursor.moveToPosition(-1)
            while cursor.moveToNext():
                lines.append(DatabaseUtils._row(cursor))
            cursor.moveToPosition(start)
        lines.append('<<<<<')
        return '\n'.join(lines) + '\n'

    @staticmethod
    def _row(cursor):
        parts = ['%d {' % cursor.getPosition()]
        for index, name in enumerate(cursor.getColumnNames()):
            try:
                value = cursor.getString(index)
            except SQLiteException:
                value = '<unprintable>'
            parts.append('   %s=%s' % (name, jcollections.jstr(value)))
        parts.append('}')
        return '\n'.join(parts)

    @staticmethod
    def dumpCurrentRowToString(cursor):
        return DatabaseUtils._row(cursor) + '\n'

    @staticmethod
    def cursorRowToContentValues(cursor, values):
        for index, name in enumerate(cursor.getColumnNames()):
            if cursor.getType(index) == FIELD_TYPE_BLOB:
                values.put(name, cursor.getBlob(index))
            else:
                values.put(name, cursor.getString(index))


def bind_value(value):
    if value is None:
        return None
    if isinstance(value, bool):
        return 1 if value else 0
    data = _bytes(value)
    if data is not None:
        return data
    if isinstance(value, float):
        return float(value)
    if isinstance(value, int):
        return int(value)
    return jcollections.jstr(value)


def _localized_collation(left, right):
    from onegram.emulation.java_locale import Locale
    from onegram.emulation.java_text_collator import Collator
    return Collator.getInstance(Locale.getDefault()).compare(left, right)


@java_interface('android.database.sqlite.SQLiteDatabase$CursorFactory')
class CursorFactory(JavaObject):
    pass


@java_interface('android.database.sqlite.SQLiteTransactionListener')
class SQLiteTransactionListener(JavaObject):
    pass


class _Transaction(object):
    __slots__ = ('successful', 'child_failed', 'listener')

    def __init__(self, listener):
        self.successful = False
        self.child_failed = False
        self.listener = listener


@java_class('android.database.sqlite.SQLiteClosable')
class SQLiteClosable(Closeable):
    def __init__(self):
        self._references = 1
        self._closable_lock = threading.Lock()

    def acquireReference(self):
        with self._closable_lock:
            if self._references <= 0:
                raise _exc('java.lang.IllegalStateException', 'attempt to re-open an already-closed object: ' + jcollections.jstr(self))
            self._references += 1

    def releaseReference(self):
        with self._closable_lock:
            self._references -= 1
            last = self._references == 0
        if last:
            self.onAllReferencesReleased()

    def onAllReferencesReleased(self):
        pass

    def close(self):
        self.releaseReference()


@java_class('android.database.sqlite.SQLiteDatabase')
class SQLiteDatabase(SQLiteClosable):
    CONFLICT_NONE = 0
    CONFLICT_ROLLBACK = 1
    CONFLICT_ABORT = 2
    CONFLICT_FAIL = 3
    CONFLICT_IGNORE = 4
    CONFLICT_REPLACE = 5
    OPEN_READWRITE = 0
    OPEN_READONLY = 1
    NO_LOCALIZED_COLLATORS = 0x10
    CREATE_IF_NECESSARY = 0x10000000
    ENABLE_WRITE_AHEAD_LOGGING = 0x20000000
    MAX_SQL_CACHE_SIZE = 100
    SQLITE_MAX_LIKE_PATTERN_LENGTH = 50000
    CursorFactory = CursorFactory

    def __init__(self, path, flags, factory):
        SQLiteClosable.__init__(self)
        self._path = path
        self._flags = int(flags)
        self._factory = factory
        self._lock = threading.RLock()
        self._transactions = []
        self._transaction_owner = None
        self._cleanup_pending = False
        self._connection = None
        self._open()

    def _open(self):
        path = self._path
        memory = path == ':memory:'
        if not memory:
            directory = os.path.dirname(path)
            if self._flags & SQLiteDatabase.CREATE_IF_NECESSARY and directory and not os.path.isdir(directory):
                os.makedirs(directory, exist_ok=True)
        mode = 'ro' if self._flags & SQLiteDatabase.OPEN_READONLY else ('rwc' if self._flags & SQLiteDatabase.CREATE_IF_NECESSARY else 'rw')
        try:
            if memory:
                connection = sqlite3.connect(':memory:', isolation_level=None, check_same_thread=False)
            else:
                connection = sqlite3.connect('file:%s?mode=%s' % (_uri_path(path), mode), uri=True, isolation_level=None, check_same_thread=False)
        except sqlite3.Error as error:
            raise _translate(error)
        if not self._flags & SQLiteDatabase.NO_LOCALIZED_COLLATORS:
            connection.create_collation('LOCALIZED', _localized_collation)
        connection.create_collation('UNICODE', _localized_collation)
        self._connection = connection
        if self._flags & SQLiteDatabase.ENABLE_WRITE_AHEAD_LOGGING:
            self._execute('PRAGMA journal_mode=WAL', ())
        record = scope.current_plugin()
        if record is not None:
            try:
                record.add_cleanup(self._cleanup_on_unload)
            except BaseException:
                connection.close()
                self._connection = None
                raise

    def _cleanup_on_unload(self):
        if not self._lock.acquire(blocking=False):
            self._cleanup_pending = True
            if self._connection is not None:
                self._connection.interrupt()
            return
        try:
            if self._connection is not None:
                self.onAllReferencesReleased()
            self._cleanup_pending = False
        finally:
            self._lock.release()

    @staticmethod
    def openDatabase(path, factory, flags, *handler):
        if hasattr(path, 'getPath') and not isinstance(path, str):
            path = path.getPath()
        return SQLiteDatabase(str(path), int(flags), factory)

    @staticmethod
    def openOrCreateDatabase(path, factory, *handler):
        if not isinstance(path, str):
            path = path.getPath()
        return SQLiteDatabase(str(path), SQLiteDatabase.CREATE_IF_NECESSARY, factory)

    @staticmethod
    def create(factory):
        return SQLiteDatabase(':memory:', SQLiteDatabase.CREATE_IF_NECESSARY, factory)

    @staticmethod
    def deleteDatabase(file):
        path = file.getPath()
        deleted = False
        for suffix in ('', '-journal', '-shm', '-wal'):
            try:
                os.remove(path + suffix)
                deleted = True
            except OSError:
                pass
        directory = os.path.dirname(path) or '.'
        prefix = os.path.basename(path) + '-mj'
        if os.path.isdir(directory):
            for name in os.listdir(directory):
                if name.startswith(prefix):
                    try:
                        os.remove(os.path.join(directory, name))
                        deleted = True
                    except OSError:
                        pass
        return deleted

    @staticmethod
    def releaseMemory():
        return 0

    def _require_open(self):
        if self._connection is None:
            raise _exc('java.lang.IllegalStateException', 'attempt to re-open an already-closed object: SQLiteDatabase: ' + self._path)

    def _execute(self, sql, arguments):
        with self._lock:
            self._require_open()
            try:
                cursor = self._connection.execute(sql, tuple(arguments))
            except sqlite3.Error as error:
                raise _translate(error, sql)
            except sqlite3.Warning as error:
                raise SQLiteException(str(error))
            return cursor

    def _select(self, sql, arguments):
        with self._lock:
            cursor = self._execute(sql, arguments or ())
            try:
                rows = cursor.fetchall()
            except sqlite3.Error as error:
                raise _translate(error, sql)
            names = [description[0] for description in (cursor.description or ())]
            return rows, names

    def onAllReferencesReleased(self):
        with self._lock:
            if self._connection is not None:
                self._connection.close()
                self._connection = None

    def isOpen(self):
        return self._connection is not None

    def getPath(self):
        return self._path

    def isReadOnly(self):
        return bool(self._flags & SQLiteDatabase.OPEN_READONLY)

    def isInMemoryDatabase(self):
        return self._path == ':memory:'

    def isDatabaseIntegrityOk(self):
        rows, _names = self._select('PRAGMA integrity_check', ())
        return bool(rows) and rows[0][0] == 'ok'

    def getVersion(self):
        return int(self._select('PRAGMA user_version;', ())[0][0][0])

    def setVersion(self, version):
        self.execSQL('PRAGMA user_version = %d' % int(version))

    def getMaximumSize(self):
        page_count = self._select('PRAGMA max_page_count;', ())[0][0][0]
        return int(page_count) * self.getPageSize()

    def setMaximumSize(self, size):
        page = self.getPageSize()
        pages = int(size) // page
        if int(size) % page:
            pages += 1
        return int(self._select('PRAGMA max_page_count = %d;' % pages, ())[0][0][0]) * page

    def getPageSize(self):
        return int(self._select('PRAGMA page_size;', ())[0][0][0])

    def setPageSize(self, size):
        self.execSQL('PRAGMA page_size = %d' % int(size))

    def setForeignKeyConstraintsEnabled(self, enabled):
        if self._transactions:
            raise _exc('java.lang.IllegalStateException', 'Foreign key constraints may not be changed while in a transaction')
        self.execSQL('PRAGMA foreign_keys = ' + ('ON' if enabled else 'OFF'))

    def enableWriteAheadLogging(self):
        if self.isReadOnly() or self.isInMemoryDatabase():
            return False
        self._execute('PRAGMA journal_mode=WAL', ())
        self._flags |= SQLiteDatabase.ENABLE_WRITE_AHEAD_LOGGING
        return True

    def disableWriteAheadLogging(self):
        self._execute('PRAGMA journal_mode=DELETE', ())
        self._flags &= ~SQLiteDatabase.ENABLE_WRITE_AHEAD_LOGGING

    def isWriteAheadLoggingEnabled(self):
        return bool(self._flags & SQLiteDatabase.ENABLE_WRITE_AHEAD_LOGGING)

    def setLocale(self, locale):
        if locale is None:
            raise _exc('java.lang.IllegalArgumentException', 'locale must not be null.')

    def setMaxSqlCacheSize(self, size):
        if int(size) > SQLiteDatabase.MAX_SQL_CACHE_SIZE or int(size) < 0:
            raise _exc('java.lang.IllegalStateException', 'expected value between 0 and %d' % SQLiteDatabase.MAX_SQL_CACHE_SIZE)

    def beginTransaction(self):
        self._begin(None, 'BEGIN EXCLUSIVE;')

    def beginTransactionNonExclusive(self):
        self._begin(None, 'BEGIN IMMEDIATE;')

    def beginTransactionWithListener(self, listener):
        self._begin(listener, 'BEGIN EXCLUSIVE;')

    def beginTransactionWithListenerNonExclusive(self, listener):
        self._begin(listener, 'BEGIN IMMEDIATE;')

    def beginTransactionReadOnly(self):
        self._begin(None, 'BEGIN DEFERRED;')

    def _begin(self, listener, statement):
        self._require_open()
        self._lock.acquire()
        try:
            if not self._transactions:
                self._execute(statement, ())
                self._transaction_owner = threading.get_ident()
            if listener is not None:
                try:
                    listener.onBegin()
                except BaseException:
                    if not self._transactions:
                        self._execute('ROLLBACK;', ())
                    raise
            self._transactions.append(_Transaction(listener))
        except BaseException:
            if not self._transactions:
                self._transaction_owner = None
            self._lock.release()
            raise

    def _throw_if_no_transaction(self):
        if not self._transactions:
            raise _exc('java.lang.IllegalStateException', 'Cannot perform this operation because there is no current transaction.')
        if self._transaction_owner != threading.get_ident():
            raise _exc('java.lang.IllegalStateException', 'Transaction belongs to another thread.')

    def setTransactionSuccessful(self):
        self._throw_if_no_transaction()
        top = self._transactions[-1]
        if top.successful:
            raise _exc('java.lang.IllegalStateException', 'Cannot perform this operation because the transaction has already been marked successful.  '
                                                          'The only thing you can do now is call endTransaction().')
        top.successful = True

    def endTransaction(self):
        self._throw_if_no_transaction()
        top = self._transactions.pop()
        try:
            successful = top.successful and not top.child_failed
            if top.listener is not None:
                try:
                    if successful:
                        top.listener.onCommit()
                    else:
                        top.listener.onRollback()
                except BaseException:
                    successful = False
                    raise
            if self._transactions:
                if not successful:
                    self._transactions[-1].child_failed = True
            else:
                self._execute('COMMIT;' if successful else 'ROLLBACK;', ())
        finally:
            if not self._transactions:
                self._transaction_owner = None
            self._lock.release()
            if not self._transactions and self._cleanup_pending:
                self._cleanup_on_unload()

    def inTransaction(self):
        return bool(self._transactions)

    def isDbLockedByCurrentThread(self):
        return bool(self._transactions) and self._transaction_owner == threading.get_ident()

    def yieldIfContendedSafely(self, *sleep):
        return False

    def execSQL(self, sql, *arguments):
        values = [bind_value(value) for value in arguments[0]] if arguments and arguments[0] is not None else []
        self._execute(sql, values)

    def execPerConnectionSQL(self, sql, arguments):
        self.execSQL(sql, arguments)

    def rawQuery(self, sql, arguments, *signal):
        return self.rawQueryWithFactory(None, sql, arguments, None)

    def rawQueryWithFactory(self, factory, sql, arguments, table, *signal):
        self._require_open()
        driver = SQLiteDirectCursorDriver(self, sql, table)
        return driver.query(factory if factory is not None else self._factory, arguments)

    def query(self, *arguments):
        if isinstance(arguments[0], bool):
            distinct, table, columns, selection, selection_args, group_by, having, order_by, limit = (list(arguments) + [None] * 9)[:9]
        else:
            table, columns, selection, selection_args, group_by, having, order_by = arguments[:7]
            limit = arguments[7] if len(arguments) > 7 else None
            distinct = False
        sql = SQLiteQueryBuilder.buildQueryString(bool(distinct), table, columns, selection, group_by, having, order_by, limit)
        return self.rawQuery(sql, selection_args)

    def queryWithFactory(self, factory, distinct, table, columns, selection, selection_args, group_by, having, order_by, limit, *signal):
        sql = SQLiteQueryBuilder.buildQueryString(bool(distinct), table, columns, selection, group_by, having, order_by, limit)
        return self.rawQueryWithFactory(factory, sql, selection_args, table)

    def insert(self, table, null_column_hack, values):
        try:
            return self.insertWithOnConflict(table, null_column_hack, values, SQLiteDatabase.CONFLICT_NONE)
        except SQLException as error:
            _log_error(_TAG, 'Error inserting %s\n%s' % (jcollections.jstr(values), error.getMessage()))
            return -1

    def insertOrThrow(self, table, null_column_hack, values):
        return self.insertWithOnConflict(table, null_column_hack, values, SQLiteDatabase.CONFLICT_NONE)

    def replace(self, table, null_column_hack, values):
        try:
            return self.insertWithOnConflict(table, null_column_hack, values, SQLiteDatabase.CONFLICT_REPLACE)
        except SQLException as error:
            _log_error(_TAG, 'Error inserting %s\n%s' % (jcollections.jstr(values), error.getMessage()))
            return -1

    def replaceOrThrow(self, table, null_column_hack, values):
        return self.insertWithOnConflict(table, null_column_hack, values, SQLiteDatabase.CONFLICT_REPLACE)

    def insertWithOnConflict(self, table, null_column_hack, values, conflict):
        sql = ['INSERT', _CONFLICT_VALUES[int(conflict)], ' INTO ', table, '(']
        bind = []
        if values is not None and values.size() > 0:
            keys = list(values._order())
            sql.append(','.join(keys))
            sql.append(') VALUES (')
            sql.append(','.join('?' for _key in keys))
            bind = [bind_value(values._values[key]) for key in keys]
        else:
            sql.append(jcollections.jstr(null_column_hack) + ') VALUES (NULL')
        sql.append(')')
        statement = ''.join(sql)
        with self._lock:
            cursor = self._execute(statement, bind)
            return cursor.lastrowid if cursor.rowcount > 0 else -1

    def update(self, table, values, where, where_args):
        return self.updateWithOnConflict(table, values, where, where_args, SQLiteDatabase.CONFLICT_NONE)

    def updateWithOnConflict(self, table, values, where, where_args, conflict):
        if values is None or values.size() == 0:
            raise _exc('java.lang.IllegalArgumentException', 'Empty values')
        keys = list(values._order())
        sql = 'UPDATE ' + _CONFLICT_VALUES[int(conflict)] + table + ' SET ' + ','.join(key + '=?' for key in keys)
        if where:
            sql += ' WHERE ' + where
        bind = [bind_value(values._values[key]) for key in keys] + ([] if where_args is None else [_string_argument(value) for value in where_args])
        return self._execute(sql, bind).rowcount

    def delete(self, table, where, where_args):
        sql = 'DELETE FROM ' + table + ((' WHERE ' + where) if where else '')
        return self._execute(sql, [] if where_args is None else [_string_argument(value) for value in where_args]).rowcount

    def compileStatement(self, sql):
        self._require_open()
        return SQLiteStatement(self, sql)

    def getAttachedDbs(self):
        rows, _names = self._select('pragma database_list;', ())
        return jcollections.ArrayList(jvm.require_class('android.util.Pair')._python_class(row[1], row[2]) for row in rows)

    def toString(self):
        return 'SQLiteDatabase: ' + self._path


def _string_argument(value):
    if value is None:
        raise _exc('java.lang.IllegalArgumentException', 'the bind value is null')
    return jcollections.jstr(value)


def _uri_path(path):
    from urllib.parse import quote
    return quote(os.path.abspath(path))


@java_class('android.database.sqlite.SQLiteProgram')
class SQLiteProgram(SQLiteClosable):
    def __init__(self, database, sql):
        SQLiteClosable.__init__(self)
        self._database = database
        self._sql = sql.strip()
        self._count = sum(1 for _token in re.finditer(r'\?\d*|[:@$][A-Za-z_]\w*', _strip_literals(self._sql)))
        self._bindings = [None] * self._count

    def _check(self, index):
        index = int(index)
        if index < 1 or index > self._count:
            raise _exc('java.lang.IllegalArgumentException', 'Cannot bind argument at index %d because the index is out of range.  The statement has %d parameters.'
                       % (index, self._count))
        return index - 1

    def bindNull(self, index):
        self._bindings[self._check(index)] = None

    def bindLong(self, index, value):
        self._bindings[self._check(index)] = int(value)

    def bindDouble(self, index, value):
        self._bindings[self._check(index)] = float(value)

    def bindString(self, index, value):
        if value is None:
            raise _exc('java.lang.IllegalArgumentException', 'the bind value at index %d is null' % int(index))
        self._bindings[self._check(index)] = jcollections.jstr(value)

    def bindBlob(self, index, value):
        if value is None:
            raise _exc('java.lang.IllegalArgumentException', 'the bind value at index %d is null' % int(index))
        self._bindings[self._check(index)] = _bytes(value)

    def bindAllArgsAsStrings(self, arguments):
        if arguments is not None:
            for index in range(len(arguments), 0, -1):
                self.bindString(index, arguments[index - 1])

    def clearBindings(self):
        self._bindings = [None] * self._count

    def onAllReferencesReleased(self):
        self.clearBindings()


def _strip_literals(sql):
    return re.sub(r"'(?:[^']|'')*'|\"(?:[^\"]|\"\")*\"", '', sql)


@java_class('android.database.sqlite.SQLiteQuery')
class SQLiteQuery(SQLiteProgram):
    def _rows(self):
        return self._database._select(self._sql, self._bindings)

    def toString(self):
        return 'SQLiteQuery: ' + self._sql


@java_class('android.database.sqlite.SQLiteStatement')
class SQLiteStatement(SQLiteProgram):
    def execute(self):
        self._database._execute(self._sql, self._bindings)

    def executeUpdateDelete(self):
        return self._database._execute(self._sql, self._bindings).rowcount

    def executeInsert(self):
        with self._database._lock:
            cursor = self._database._execute(self._sql, self._bindings)
            return cursor.lastrowid if cursor.rowcount > 0 else -1

    def _first(self, arguments):
        values = self._bindings if arguments is None else [_string_argument(value) for value in arguments]
        rows, _names = self._database._select(self._sql, values)
        if not rows:
            raise SQLiteDoneException()
        return rows[0][0]

    def _simple_long(self, arguments):
        return _window_long(self._first(arguments))

    def _simple_string(self, arguments):
        return _window_string(self._first(arguments))

    def simpleQueryForLong(self):
        return self._simple_long(None)

    def simpleQueryForString(self):
        return self._simple_string(None)

    def simpleQueryForBlobFileDescriptor(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def toString(self):
        return 'SQLiteProgram: ' + self._sql


@java_class('android.database.sqlite.SQLiteQueryBuilder')
class SQLiteQueryBuilder(JavaObject):
    def __init__(self):
        self._tables = ''
        self._where = None
        self._distinct = False
        self._projection = None
        self._strict = False

    @staticmethod
    def buildQueryString(distinct, tables, columns, where, group_by, having, order_by, limit):
        if not group_by and having:
            raise _exc('java.lang.IllegalArgumentException', 'HAVING clauses are only permitted when using a groupBy clause')
        if limit and _LIMIT.match(limit) is None:
            raise _exc('java.lang.IllegalArgumentException', 'invalid LIMIT clauses:' + limit)
        query = ['SELECT ']
        if distinct:
            query.append('DISTINCT ')
        if columns is not None and len(columns):
            SQLiteQueryBuilder._columns(query, columns)
        else:
            query.append('* ')
        query.append('FROM ')
        query.append(tables)
        for keyword, clause in ((' WHERE ', where), (' GROUP BY ', group_by), (' HAVING ', having), (' ORDER BY ', order_by), (' LIMIT ', limit)):
            if clause:
                query.append(keyword)
                query.append(clause)
        return ''.join(query)

    @staticmethod
    def _columns(query, columns):
        first = True
        for column in columns:
            if column is not None:
                if not first:
                    query.append(', ')
                query.append(column)
                first = False
        query.append(' ')

    @staticmethod
    def appendColumns(builder, columns):
        parts = []
        SQLiteQueryBuilder._columns(parts, columns)
        builder.append(''.join(parts))

    def setDistinct(self, distinct):
        self._distinct = bool(distinct)

    def isDistinct(self):
        return self._distinct

    def getTables(self):
        return self._tables

    def setTables(self, tables):
        self._tables = tables

    def appendWhere(self, text):
        if self._where is None:
            self._where = ''
        self._where += jcollections.jstr(text)

    def appendWhereEscapeString(self, text):
        self.appendWhere(DatabaseUtils.sqlEscapeString(text))

    def setProjectionMap(self, projection):
        self._projection = projection

    def getProjectionMap(self):
        return self._projection

    def setStrict(self, strict):
        self._strict = bool(strict)

    def isStrict(self):
        return self._strict

    def _project(self, columns):
        if columns is None or self._projection is None:
            return columns
        result = []
        for column in columns:
            mapped = self._projection.get(column)
            if mapped is not None:
                result.append(mapped)
            elif ' AS ' in column or ' as ' in column:
                result.append(column)
            else:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid column ' + column)
        return result

    def buildQuery(self, columns, selection, *arguments):
        if len(arguments) == 5:
            _selection_args, group_by, having, order_by, limit = arguments
        else:
            group_by, having, order_by, limit = arguments
        where = selection
        if self._where:
            where = '(' + self._where + ')' + ((' AND (' + selection + ')') if selection else '')
        return SQLiteQueryBuilder.buildQueryString(self._distinct, self._tables, self._project(columns), where, group_by, having, order_by, limit)

    def query(self, database, columns, selection, selection_args, group_by, having, order_by, *rest):
        limit = rest[0] if rest else None
        sql = self.buildQuery(columns, selection, group_by, having, order_by, limit)
        return database.rawQuery(sql, selection_args)


@java_class('android.database.sqlite.SQLiteOpenHelper')
class SQLiteOpenHelper(JavaObject):
    def __init__(self, context, name, *arguments):
        factory = None
        version = 1
        rest = list(arguments)
        if rest and not isinstance(rest[0], int):
            factory = rest.pop(0)
        if rest:
            version = int(rest.pop(0))
        if version < 1:
            raise _exc('java.lang.IllegalArgumentException', 'Version must be >= 1, was %d' % version)
        self._context = context
        self._name = name
        self._factory = factory
        self._version = version
        self._minimum = 0
        self._database = None
        self._initializing = False
        self._write_ahead = False
        self._lock = threading.RLock()

    def getDatabaseName(self):
        return self._name

    def setWriteAheadLoggingEnabled(self, enabled):
        with self._lock:
            self._write_ahead = bool(enabled)
            if self._database is not None and self._database.isOpen() and not self._database.isReadOnly():
                if enabled:
                    self._database.enableWriteAheadLogging()
                else:
                    self._database.disableWriteAheadLogging()

    def getWritableDatabase(self):
        with self._lock:
            return self._get_database(True)

    def getReadableDatabase(self):
        with self._lock:
            return self._get_database(False)

    def _path(self):
        if self._name is None:
            return ':memory:'
        if os.path.isabs(str(self._name)):
            return str(self._name)
        return self._context.getDatabasePath(self._name).getPath()

    def _get_database(self, writable):
        if self._database is not None:
            if not self._database.isOpen():
                self._database = None
            elif not writable or not self._database.isReadOnly():
                return self._database
        if self._initializing:
            raise _exc('java.lang.IllegalStateException', 'getDatabase called recursively')
        database = self._database
        try:
            self._initializing = True
            if database is None:
                flags = SQLiteDatabase.CREATE_IF_NECESSARY | (SQLiteDatabase.ENABLE_WRITE_AHEAD_LOGGING if self._write_ahead else 0)
                database = SQLiteDatabase(self._path(), flags, self._factory)
            self.onConfigure(database)
            version = database.getVersion()
            if version != self._version:
                if database.isReadOnly():
                    raise SQLiteException("Can't upgrade read-only database from version %d to %d: %s" % (version, self._version, self._path()))
                if 0 < version < self._minimum:
                    database.close()
                    SQLiteDatabase.deleteDatabase(jvm.require_class('java.io.File')._python_class(self._path()))
                    self._database = None
                    self._initializing = False
                    return self._get_database(writable)
                database.beginTransaction()
                try:
                    if version == 0:
                        self.onCreate(database)
                    elif version > self._version:
                        self.onDowngrade(database, version, self._version)
                    else:
                        self.onUpgrade(database, version, self._version)
                    database.setVersion(self._version)
                    database.setTransactionSuccessful()
                finally:
                    database.endTransaction()
            self.onOpen(database)
            self._database = database
            return database
        finally:
            self._initializing = False
            if database is not None and database is not self._database:
                database.close()

    def close(self):
        with self._lock:
            if self._initializing:
                raise _exc('java.lang.IllegalStateException', 'Closed during initialization')
            if self._database is not None and self._database.isOpen():
                self._database.close()
                self._database = None

    def onConfigure(self, database):
        pass

    def onCreate(self, database):
        raise _exc('java.lang.AbstractMethodError', 'android.database.sqlite.SQLiteOpenHelper.onCreate')

    def onUpgrade(self, database, old_version, new_version):
        raise _exc('java.lang.AbstractMethodError', 'android.database.sqlite.SQLiteOpenHelper.onUpgrade')

    def onDowngrade(self, database, old_version, new_version):
        raise SQLiteException("Can't downgrade database from version %d to %d" % (old_version, new_version))

    def onOpen(self, database):
        pass


def open_context_database(context, name, mode, factory):
    flags = SQLiteDatabase.CREATE_IF_NECESSARY
    if int(mode) & 0x8:
        flags |= SQLiteDatabase.ENABLE_WRITE_AHEAD_LOGGING
    if int(mode) & 0x10:
        flags |= SQLiteDatabase.NO_LOCALIZED_COLLATORS
    return SQLiteDatabase(context.getDatabasePath(name).getPath(), flags, factory)
