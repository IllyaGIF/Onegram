import errno
import fcntl
import math
import os
import select
import socket
import struct
import termios
import threading
import time
import weakref

from onegram import host, jcollections, jthreads, jvm
from onegram.emulation import android_strictmode, java_io, java_lang, java_net, java_nio
from onegram.emulation.java_lang_core import Enum, Object, define_enum
from onegram.emulation.java_nio_file import (AbstractInterruptibleChannel, AsynchronousCloseException, ByteChannel, Channel,
                                             ClosedByInterruptException, ClosedChannelException, GatheringByteChannel,
                                             ReadableByteChannel, ScatteringByteChannel, WritableByteChannel)
from onegram.jvm import JavaObject, java_class, java_interface


def _exception(name, base):
    return jvm.register(type(name.rsplit('.', 1)[-1], (base,), {'java_name': name, '__module__': __name__}), name)


NotYetConnectedException = _exception('java.nio.channels.NotYetConnectedException', java_lang.IllegalStateException)
AlreadyConnectedException = _exception('java.nio.channels.AlreadyConnectedException', java_lang.IllegalStateException)
ConnectionPendingException = _exception('java.nio.channels.ConnectionPendingException', java_lang.IllegalStateException)
NoConnectionPendingException = _exception('java.nio.channels.NoConnectionPendingException', java_lang.IllegalStateException)
IllegalBlockingModeException = _exception('java.nio.channels.IllegalBlockingModeException', java_lang.IllegalStateException)
ClosedSelectorException = _exception('java.nio.channels.ClosedSelectorException', java_lang.IllegalStateException)
CancelledKeyException = _exception('java.nio.channels.CancelledKeyException', java_lang.IllegalStateException)
NotYetBoundException = _exception('java.nio.channels.NotYetBoundException', java_lang.IllegalStateException)
AlreadyBoundException = _exception('java.nio.channels.AlreadyBoundException', java_lang.IllegalStateException)
UnresolvedAddressException = _exception('java.nio.channels.UnresolvedAddressException', java_lang.IllegalArgumentException)
UnsupportedAddressTypeException = _exception('java.nio.channels.UnsupportedAddressTypeException', java_lang.IllegalArgumentException)
IllegalSelectorException = _exception('java.nio.channels.IllegalSelectorException', java_lang.IllegalArgumentException)


@java_interface('java.net.ProtocolFamily')
class ProtocolFamily(JavaObject):
    pass


@java_class('java.net.StandardProtocolFamily')
class StandardProtocolFamily(Enum, ProtocolFamily):
    pass


define_enum(StandardProtocolFamily, ('INET', 'INET6'))


@java_interface('java.nio.channels.NetworkChannel')
class NetworkChannel(Channel):
    pass


_EOF = -1
_UNAVAILABLE = -2
_IOV_MAX = 1024
_MAPPED_PREFIX = b'\x00' * 10 + b'\xff\xff'
_POLL_CONNECT = select.POLLOUT
_CONNECT_PENDING = (errno.EINPROGRESS, errno.EALREADY, errno.EINTR)
_UNCONNECTED = 0
_PENDING = 1
_CONNECTED = 2


def _npe():
    return java_lang.NullPointerException()


def _check_network():
    android_strictmode.check_network()


def _normalize(count):
    return 0 if count == _UNAVAILABLE else count


def _deadline(timeout):
    return time.monotonic() + timeout / 1000.0 if timeout else None


def _milliseconds(seconds):
    return min(0x7fffffff, max(0, int(math.ceil(seconds * 1000.0))))


def _io_failure(error):
    code = error.errno
    return java_io.IOException(os.strerror(code) if code else str(error))


_SOCKET_FAILURES = {errno.ECONNREFUSED: java_net.ConnectException, errno.ETIMEDOUT: java_net.ConnectException,
                    errno.EHOSTUNREACH: java_net.NoRouteToHostException, errno.EADDRINUSE: java_net.BindException,
                    errno.EADDRNOTAVAIL: java_net.BindException, errno.EPROTO: java_net.ProtocolException}


def _socket_failure(error):
    code = error if isinstance(error, int) else error.errno
    return _SOCKET_FAILURES.get(code, java_net.SocketException)(os.strerror(code) if code else str(error))


def _datagram_failure(error):
    if error.errno == errno.ECONNREFUSED:
        return java_net.PortUnreachableException()
    return _socket_failure(error)


def _datagram_io_failure(error):
    if error.errno == errno.ECONNREFUSED:
        return java_net.PortUnreachableException()
    return _io_failure(error)


def _close_descriptors(*descriptors):
    for descriptor in descriptors:
        try:
            os.close(descriptor)
        except OSError:
            pass


class _Waker(object):
    def __init__(self):
        self.fd, self._write_fd = os.pipe()
        os.set_blocking(self.fd, False)
        os.set_blocking(self._write_fd, False)
        weakref.finalize(self, _close_descriptors, self.fd, self._write_fd)

    def signal(self):
        try:
            os.write(self._write_fd, b'\x01')
        except BlockingIOError:
            pass

    def drain(self):
        try:
            while os.read(self.fd, 256):
                pass
        except BlockingIOError:
            pass


_thread_local = threading.local()


def _thread_waker():
    waker = vars(_thread_local).get('waker')
    if waker is None:
        waker = _Waker()
        _thread_local.waker = waker
    return waker


_preclose_lock = threading.Lock()
_preclose_holder = []


def _preclose_descriptor():
    with _preclose_lock:
        if not _preclose_holder:
            left, right = socket.socketpair()
            right.close()
            _preclose_holder.append(left.detach())
        return _preclose_holder[0]


class _Interruptible(object):
    def __init__(self, action, thread):
        self._action = action
        self._thread = thread

    def __enter__(self):
        return self

    def __exit__(self, kind, value, traceback):
        return False

    def notify_all(self):
        self._action(self._thread)


def _blocked_on(interruptible):
    current = jthreads.state()
    with current.wake:
        current.blocker = interruptible


def _check_writable(buffer):
    if buffer.isReadOnly():
        raise java_lang.IllegalArgumentException('Read-only buffer')


def _receive_into(buffer, receive):
    remaining = buffer._limit - buffer._position
    store = buffer._store
    start = buffer._offset + buffer._position
    if type(store) is java_nio._ByteStore:
        count = receive(memoryview(store.data)[start:start + remaining])
    else:
        scratch = bytearray(remaining)
        count = receive(memoryview(scratch))
        if count > 0:
            store.write(start, scratch[:count])
    if count > 0:
        buffer._position += count
    return count


def _send_from(buffer, send):
    remaining = buffer._limit - buffer._position
    store = buffer._store
    start = buffer._offset + buffer._position
    if type(store) is java_nio._ByteStore:
        count = send(memoryview(store.data)[start:start + remaining])
    else:
        count = send(store.read(start, remaining))
    if count > 0:
        buffer._position += count
    return count


def _util_read(buffer, receive):
    _check_writable(buffer)
    if buffer._limit <= buffer._position:
        return 0
    return _receive_into(buffer, receive)


def _util_write(buffer, send):
    if buffer._limit <= buffer._position:
        return 0
    return _send_from(buffer, send)


def _stream_read(buffer, receive):
    _check_writable(buffer)
    if buffer._limit <= buffer._position:
        return 0
    count = _receive_into(buffer, receive)
    return count if count > 0 else _EOF


def _buffer_range(buffers, arguments):
    buffers = list(buffers)
    if not arguments:
        return buffers
    offset, length = int(arguments[0]), int(arguments[1])
    if offset < 0 or length < 0 or offset > len(buffers) - length:
        raise java_lang.IndexOutOfBoundsException()
    return buffers[offset:offset + length]


def _scatter_targets(buffers):
    targets = []
    for buffer in buffers:
        if len(targets) == _IOV_MAX:
            break
        _check_writable(buffer)
        remaining = buffer._limit - buffer._position
        if remaining <= 0:
            continue
        store = buffer._store
        start = buffer._offset + buffer._position
        if type(store) is java_nio._ByteStore:
            targets.append((buffer, memoryview(store.data)[start:start + remaining], None))
        else:
            scratch = bytearray(remaining)
            targets.append((buffer, memoryview(scratch), scratch))
    return targets


def _scatter(buffers, receive, stream):
    targets = _scatter_targets(buffers)
    if not targets:
        return 0
    count = receive([view for _buffer, view, _scratch in targets])
    left = count
    for buffer, view, scratch in targets:
        if left <= 0:
            break
        taken = min(left, len(view))
        if scratch is not None:
            buffer._store.write(buffer._offset + buffer._position, scratch[:taken])
        buffer._position += taken
        left -= taken
    if stream and count == 0:
        return _EOF
    return count


def _gather(buffers, send):
    sources = []
    for buffer in buffers:
        if len(sources) == _IOV_MAX:
            break
        remaining = buffer._limit - buffer._position
        if remaining <= 0:
            continue
        store = buffer._store
        start = buffer._offset + buffer._position
        if type(store) is java_nio._ByteStore:
            sources.append((buffer, memoryview(store.data)[start:start + remaining]))
        else:
            sources.append((buffer, store.read(start, remaining)))
    if not sources:
        return 0
    count = send([data for _buffer, data in sources])
    left = count
    for buffer, data in sources:
        if left <= 0:
            break
        taken = min(left, len(data))
        buffer._position += taken
        left -= taken
    return count


def _has_remaining(buffers):
    return any(buffer.hasRemaining() for buffer in buffers)


def _check_address(address):
    if address is None:
        raise _npe()
    if not isinstance(address, java_net.InetSocketAddress):
        raise UnsupportedAddressTypeException()
    if address.isUnresolved():
        raise UnresolvedAddressException()
    return address


def _sockaddr(handle, address, port):
    raw = address._address
    if handle.family == socket.AF_INET6:
        if len(raw) == 16:
            return (socket.inet_ntop(socket.AF_INET6, raw), port, 0, address.getScopeId())
        if raw == b'\x00\x00\x00\x00':
            return ('::', port, 0, 0)
        return ('::ffff:' + socket.inet_ntop(socket.AF_INET, raw), port, 0, 0)
    if len(raw) == 16:
        if raw != b'\x00' * 16:
            raise java_net.SocketException('Protocol family unavailable')
        return ('0.0.0.0', port)
    return (socket.inet_ntop(socket.AF_INET, raw), port)


def _socket_address(handle, name):
    return java_net.InetSocketAddress(java_net._peer_address(handle.family, name[0]), name[1])


def _open_socket(kind, family=None):
    family = java_net.default_family() if family is None else family
    try:
        handle = socket.socket(family, kind)
    except OSError as error:
        raise _socket_failure(error)
    try:
        if family == socket.AF_INET6:
            handle.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
        handle.setblocking(False)
    except OSError as error:
        handle.close()
        raise _socket_failure(error)
    return handle


_reuse_port_state = []


def _reuse_port_available():
    if not _reuse_port_state:
        option = getattr(socket, 'SO_REUSEPORT', None)
        available = False
        if option is not None:
            probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            try:
                probe.getsockopt(socket.SOL_SOCKET, option)
                available = True
            except OSError:
                available = False
            finally:
                probe.close()
        _reuse_port_state.append(available)
    return _reuse_port_state[0]


def _options(*names):
    options = java_net.StandardSocketOptions
    selected = [getattr(options, name) for name in names]
    if _reuse_port_available():
        selected.append(options.SO_REUSEPORT)
    return tuple(selected)


_option_sets = {}


def _option_set(kind):
    if kind not in _option_sets:
        if kind == 'socket':
            _option_sets[kind] = _options('SO_SNDBUF', 'SO_RCVBUF', 'SO_KEEPALIVE', 'SO_REUSEADDR', 'SO_LINGER', 'TCP_NODELAY', 'IP_TOS')
        elif kind == 'server':
            _option_sets[kind] = _options('SO_RCVBUF', 'SO_REUSEADDR', 'IP_TOS')
        else:
            _option_sets[kind] = _options('SO_SNDBUF', 'SO_RCVBUF', 'SO_REUSEADDR', 'SO_BROADCAST', 'IP_TOS', 'IP_MULTICAST_TTL',
                                          'IP_MULTICAST_LOOP')
    return _option_sets[kind]


def _require_option(option, supported):
    if option is None:
        raise _npe()
    if not any(option is candidate for candidate in supported):
        raise java_lang.UnsupportedOperationException("'%s' not supported" % jcollections.jstr(option))


def _option_level(handle, option):
    name = option.name()
    if handle.family == socket.AF_INET6:
        if name == 'IP_TOS':
            return socket.IPPROTO_IPV6, socket.IPV6_TCLASS
        if name == 'IP_MULTICAST_TTL':
            return socket.IPPROTO_IPV6, socket.IPV6_MULTICAST_HOPS
        if name == 'IP_MULTICAST_LOOP':
            return socket.IPPROTO_IPV6, socket.IPV6_MULTICAST_LOOP
    return option._level, option._option


def _apply_option(handle, option, value):
    if value is None:
        raise java_lang.IllegalArgumentException('Invalid option value')
    name = option.name()
    boolean = option._kind == 'java.lang.Boolean'
    if not isinstance(value, int) or isinstance(value, bool) != boolean:
        raise java_lang.IllegalArgumentException("Invalid value '%s'" % jcollections.jstr(value))
    value = int(value)
    if name in ('SO_RCVBUF', 'SO_SNDBUF') and value < 0:
        raise java_lang.IllegalArgumentException('Invalid send/receive buffer size')
    if name == 'IP_TOS' and not 0 <= value <= 255:
        raise java_lang.IllegalArgumentException('Invalid IP_TOS value')
    if name == 'IP_MULTICAST_TTL' and not 0 <= value <= 255:
        raise java_lang.IllegalArgumentException('Invalid TTL/hop value')
    level, identifier = _option_level(handle, option)
    try:
        if name == 'SO_LINGER':
            handle.setsockopt(level, identifier, struct.pack('ii', 1 if value >= 0 else 0, min(max(value, 0), 65535)))
            return
        handle.setsockopt(level, identifier, value)
    except OSError as error:
        raise _socket_failure(error)
    if name == 'IP_TOS' and handle.family == socket.AF_INET6 and host.LINUX:
        try:
            handle.setsockopt(socket.IPPROTO_IP, socket.IP_TOS, value)
        except OSError:
            pass


def _read_option(handle, option):
    level, identifier = _option_level(handle, option)
    try:
        if option.name() == 'SO_LINGER':
            enabled, seconds = struct.unpack('ii', handle.getsockopt(level, identifier, 8))
            return seconds if enabled else -1
        value = handle.getsockopt(level, identifier)
    except OSError as error:
        raise _socket_failure(error)
    return bool(value) if option._kind == 'java.lang.Boolean' else int(value)


def _translate_to_socket_exception(error):
    if isinstance(error, java_net.SocketException):
        return error
    for kind, message in ((ClosedChannelException, 'Socket is closed'), (NotYetConnectedException, 'Socket is not connected'),
                          (AlreadyBoundException, 'Already bound'), (NotYetBoundException, 'Socket is not bound yet'),
                          (UnsupportedAddressTypeException, 'Unsupported address type'), (UnresolvedAddressException, 'Unresolved address')):
        if isinstance(error, kind):
            translated = java_net.SocketException(message)
            translated.initCause(error)
            return translated
    if isinstance(error, java_lang.RuntimeException):
        return error
    return java_lang.Error('Untranslated exception', error)


def _translate_exception(error, unknown_host=False):
    if isinstance(error, java_io.IOException):
        return error
    if unknown_host and isinstance(error, UnresolvedAddressException):
        return java_net.UnknownHostException()
    return _translate_to_socket_exception(error)


@java_class('java.nio.channels.SelectionKey')
class SelectionKey(JavaObject):
    OP_READ = 1
    OP_WRITE = 4
    OP_CONNECT = 8
    OP_ACCEPT = 16

    def __init__(self):
        self._attachment = None
        self._attachment_lock = threading.Lock()

    def interestOpsOr(self, ops):
        with jthreads.monitor(self):
            previous = self.interestOps()
            self.interestOps(previous | int(ops))
            return previous

    def interestOpsAnd(self, ops):
        with jthreads.monitor(self):
            previous = self.interestOps()
            self.interestOps(previous & int(ops))
            return previous

    def isReadable(self):
        return (self.readyOps() & SelectionKey.OP_READ) != 0

    def isWritable(self):
        return (self.readyOps() & SelectionKey.OP_WRITE) != 0

    def isConnectable(self):
        return (self.readyOps() & SelectionKey.OP_CONNECT) != 0

    def isAcceptable(self):
        return (self.readyOps() & SelectionKey.OP_ACCEPT) != 0

    def attach(self, attachment):
        with self._attachment_lock:
            previous = self._attachment
            self._attachment = attachment
            return previous

    def attachment(self):
        return self._attachment


@java_class('java.nio.channels.spi.AbstractSelectionKey')
class AbstractSelectionKey(SelectionKey):
    def __init__(self):
        SelectionKey.__init__(self)
        self._valid = True

    def isValid(self):
        return self._valid

    def _invalidate(self):
        self._valid = False

    def cancel(self):
        with jthreads.monitor(self):
            if self._valid:
                self._valid = False
                self.selector()._cancel_key(self)


@java_class('sun.nio.ch.SelectionKeyImpl')
class _SelectionKeyImpl(AbstractSelectionKey):
    def __init__(self, channel, selector):
        AbstractSelectionKey.__init__(self)
        self._channel = channel
        self._selector = selector
        self._interest = 0
        self._ready = 0
        self._fd = channel._fileno()

    def channel(self):
        return self._channel

    def selector(self):
        return self._selector

    def _ensure_valid(self):
        if not self.isValid():
            raise CancelledKeyException()

    def interestOps(self, *arguments):
        self._ensure_valid()
        if not arguments:
            return self._interest
        return self._nio_interest_ops(int(arguments[0]))

    def _nio_interest_ops(self, ops):
        if ops & ~self._channel.validOps():
            raise java_lang.IllegalArgumentException()
        self._selector._put_event_ops(self, self._channel._translate_interest_ops(ops))
        self._interest = ops
        return self

    def readyOps(self):
        self._ensure_valid()
        return self._ready


@java_class('java.nio.channels.Selector')
class Selector(java_io.Closeable):
    @staticmethod
    def open():
        return SelectorProvider.provider().openSelector()


@java_class('java.nio.channels.spi.AbstractSelector')
class AbstractSelector(Selector):
    def __init__(self, provider):
        self._provider = provider
        self._selector_open = True
        self._open_lock = threading.Lock()
        self._cancelled = jcollections.HashSet()
        self._cancelled_lock = threading.Lock()

    def close(self):
        with self._open_lock:
            if not self._selector_open:
                return
            self._selector_open = False
        self.implCloseSelector()

    def implCloseSelector(self):
        raise java_lang.AbstractMethodError('implCloseSelector')

    def isOpen(self):
        return self._selector_open

    def provider(self):
        return self._provider

    def cancelledKeys(self):
        return self._cancelled

    def _cancel_key(self, key):
        with self._cancelled_lock:
            self._cancelled.add(key)

    def deregister(self, key):
        key.channel()._remove_key(key)

    def begin(self):
        thread = threading.current_thread()
        _blocked_on(_Interruptible(self._interrupted, thread))
        if jthreads.is_interrupted(thread):
            self.wakeup()

    def _interrupted(self, thread):
        self.wakeup()

    def end(self):
        _blocked_on(None)


class _UngrowableSet(jcollections.LinkedHashSet):
    def add(self, element):
        raise java_lang.UnsupportedOperationException()

    def addAll(self, elements):
        raise java_lang.UnsupportedOperationException()

    def _insert(self, element):
        jcollections.LinkedHashSet.add(self, element)


@java_class('sun.nio.ch.PollSelectorImpl')
class _PollSelectorImpl(AbstractSelector):
    def __init__(self, provider):
        AbstractSelector.__init__(self, provider)
        self._keys = jcollections.LinkedHashSet()
        self._selected = _UngrowableSet()
        self._public_keys = jcollections.UnmodifiableSet(self._keys)
        self._fd_keys = {}
        self._select_lock = threading.RLock()
        self._close_lock = threading.RLock()
        self._interrupt_lock = threading.Lock()
        self._interrupt_triggered = False
        self._closed = False
        try:
            self._wake_read, self._wake_write = os.pipe()
        except OSError as error:
            raise _io_failure(error)
        os.set_blocking(self._wake_read, False)
        os.set_blocking(self._wake_write, False)
        self._poller = select.poll()
        self._poller.register(self._wake_read, select.POLLIN)

    def keys(self):
        if not self.isOpen():
            raise ClosedSelectorException()
        return self._public_keys

    def selectedKeys(self):
        if not self.isOpen():
            raise ClosedSelectorException()
        return self._selected

    def select(self, *arguments):
        action = None
        timeout = 0
        if arguments and not isinstance(arguments[0], int):
            action = arguments[0]
            if action is None:
                raise _npe()
            arguments = arguments[1:]
        if arguments:
            timeout = int(arguments[0])
        if timeout < 0:
            raise java_lang.IllegalArgumentException('Negative timeout')
        return self._lock_and_do_select(action, -1 if timeout == 0 else timeout)

    def selectNow(self, *arguments):
        action = arguments[0] if arguments else None
        if arguments and action is None:
            raise _npe()
        return self._lock_and_do_select(action, 0)

    def wakeup(self):
        with self._interrupt_lock:
            if not self._interrupt_triggered:
                try:
                    os.write(self._wake_write, b'\x01')
                except BlockingIOError:
                    pass
                self._interrupt_triggered = True
        return self

    def register(self, channel, ops, attachment=None):
        if not isinstance(channel, _SelChImpl):
            raise IllegalSelectorException()
        key = _SelectionKeyImpl(channel, self)
        key.attach(attachment)
        with self._close_lock:
            if self._closed:
                raise ClosedSelectorException()
            self._fd_keys[key._fd] = key
            self._poller.register(key._fd, 0)
            self._keys.add(key)
        key.interestOps(ops)
        return key

    def _put_event_ops(self, key, events):
        with self._close_lock:
            if self._closed:
                raise ClosedSelectorException()
            if self._fd_keys.get(key._fd) is key:
                self._poller.modify(key._fd, events)

    def _lock_and_do_select(self, action, timeout):
        with self._select_lock:
            if not self.isOpen():
                raise ClosedSelectorException()
            return self._do_select(action, timeout)

    def _do_select(self, action, timeout):
        if self._closed:
            raise ClosedSelectorException()
        self._process_deregister_queue()
        try:
            self.begin()
            try:
                events = self._poller.poll(None if timeout < 0 else min(timeout, 0x7fffffff))
            except OSError as error:
                raise _io_failure(error)
        finally:
            self.end()
        self._process_deregister_queue()
        count = 0
        woken = False
        for descriptor, ready in events:
            if descriptor == self._wake_read:
                woken = True
                continue
            key = self._fd_keys.get(descriptor)
            if key is not None:
                count += self._process_ready_events(ready, key, action)
        if woken:
            with self._interrupt_lock:
                if not self._closed:
                    try:
                        while os.read(self._wake_read, 256):
                            pass
                    except BlockingIOError:
                        pass
                self._interrupt_triggered = self._closed
        return count

    def _process_ready_events(self, ready, key, action):
        channel = key._channel
        if action is not None:
            channel._translate_ready_ops(ready, 0, key)
            if key._ready & key._interest:
                jcollections._call(action, key, method='accept')
                if not self.isOpen():
                    raise ClosedSelectorException()
                return 1
            return 0
        if self._selected.contains(key):
            return 1 if channel._translate_ready_ops(ready, key._ready, key) else 0
        channel._translate_ready_ops(ready, 0, key)
        if key._ready & key._interest:
            self._selected._insert(key)
            return 1
        return 0

    def _process_deregister_queue(self):
        with self._cancelled_lock:
            if not self._cancelled:
                return
            keys = list(self._cancelled)
            self._cancelled.clear()
        for key in keys:
            self._impl_dereg(key)

    def _impl_dereg(self, key):
        with self._close_lock:
            if self._fd_keys.get(key._fd) is key:
                del self._fd_keys[key._fd]
                self._poller.unregister(key._fd)
            self._keys.remove(key)
        self._selected.remove(key)
        self.deregister(key)
        channel = key.channel()
        if not channel.isOpen() and not channel.isRegistered():
            channel._kill()

    def implCloseSelector(self):
        self.wakeup()
        with self._select_lock:
            with self._close_lock:
                if self._closed:
                    return
                self._closed = True
                keys = list(self._fd_keys.values())
                self._fd_keys.clear()
                self._keys.clear()
            self._selected.clear()
            for key in keys:
                self.deregister(key)
                channel = key.channel()
                if not channel.isOpen() and not channel.isRegistered():
                    channel._kill()
            with self._interrupt_lock:
                self._interrupt_triggered = True
                _close_descriptors(self._wake_read, self._wake_write)


@java_class('java.nio.channels.SelectableChannel')
class SelectableChannel(AbstractInterruptibleChannel, Channel):
    pass


@java_class('java.nio.channels.spi.AbstractSelectableChannel')
class AbstractSelectableChannel(SelectableChannel):
    def __init__(self, provider):
        AbstractInterruptibleChannel.__init__(self)
        self._provider = provider
        self._keys = []
        self._key_lock = threading.RLock()
        self._registration_lock = Object()
        self._blocking = True
        self._interrupted_thread = None

    def provider(self):
        return self._provider

    def isRegistered(self):
        with self._key_lock:
            return bool(self._keys)

    def keyFor(self, selector):
        with self._key_lock:
            return self._find_key(selector)

    def _find_key(self, selector):
        for key in self._keys:
            if key.selector() is selector:
                return key
        return None

    def _remove_key(self, key):
        with self._key_lock:
            if key in self._keys:
                self._keys.remove(key)
            key._invalidate()

    def register(self, selector, ops, attachment=None):
        ops = int(ops)
        with jthreads.monitor(self._registration_lock):
            if not self.isOpen():
                raise ClosedChannelException()
            if ops & ~self.validOps():
                raise java_lang.IllegalArgumentException()
            if self._blocking:
                raise IllegalBlockingModeException()
            key = self._find_key(selector)
            if key is not None:
                key.interestOps(ops)
                key.attach(attachment)
                return key
            with self._key_lock:
                if not self.isOpen():
                    raise ClosedChannelException()
                key = selector.register(self, ops, attachment)
                self._keys.append(key)
            return key

    def implCloseChannel(self):
        self.implCloseSelectableChannel()
        with self._key_lock:
            keys = list(self._keys)
        for key in keys:
            key.cancel()

    def implCloseSelectableChannel(self):
        raise java_lang.AbstractMethodError('implCloseSelectableChannel')

    def isBlocking(self):
        return self._blocking

    def blockingLock(self):
        return self._registration_lock

    def configureBlocking(self, block):
        block = bool(block)
        with jthreads.monitor(self._registration_lock):
            if not self.isOpen():
                raise ClosedChannelException()
            if self._blocking == block:
                return self
            if block and any(key.isValid() for key in list(self._keys)):
                raise IllegalBlockingModeException()
            self.implConfigureBlocking(block)
            self._blocking = block
        return self

    def implConfigureBlocking(self, block):
        raise java_lang.AbstractMethodError('implConfigureBlocking')

    def begin(self):
        thread = threading.current_thread()
        _blocked_on(_Interruptible(self._close_by_interrupt, thread))
        if jthreads.is_interrupted(thread):
            self._close_by_interrupt(thread)

    def _close_by_interrupt(self, thread):
        with self._close_lock:
            if not self._open:
                return
            self._open = False
            self._interrupted_thread = thread
        try:
            self.implCloseChannel()
        except java_io.IOException:
            pass

    def end(self, completed):
        _blocked_on(None)
        interrupted = self._interrupted_thread
        if interrupted is not None and interrupted is threading.current_thread():
            self._interrupted_thread = None
            raise ClosedByInterruptException()
        if not completed and not self._open:
            raise AsynchronousCloseException()


class _SelChImpl(object):
    def _setup_native(self, descriptor):
        self._fd = descriptor
        self._state_lock = threading.RLock()
        self._threads = {}
        self._killed = False
        self._kill_pending = False

    def _fileno(self):
        return self._fd

    def _enter(self, role):
        waker = _thread_waker()
        with self._state_lock:
            self._threads[role] = waker
        return waker

    def _leave(self, role):
        with self._state_lock:
            self._threads.pop(role, None)
            if self._kill_pending and not self._threads:
                self._kill()

    def _signal(self, *roles):
        with self._state_lock:
            for role in roles:
                waker = self._threads.get(role)
                if waker is not None:
                    waker.signal()

    def _preclose(self):
        if not self._killed:
            try:
                os.dup2(_preclose_descriptor(), self._fd, inheritable=False)
            except OSError as error:
                raise _io_failure(error)
        for waker in list(self._threads.values()):
            waker.signal()

    def _kill(self):
        with self._state_lock:
            if self._killed:
                return
            if self._threads:
                self._kill_pending = True
                return
            self._killed = True
            self._kill_pending = False
            self._release()

    def _close_native(self):
        with self._state_lock:
            self._preclose()
            if not self.isRegistered():
                self._kill()

    def implConfigureBlocking(self, block):
        with self._io_locks():
            with self._state_lock:
                if not self._open:
                    raise ClosedChannelException()

    def _open_guard(self):
        return self._open

    def _translate_ready_ops(self, ops, initial, key):
        interest = key._interest
        previous = key._ready
        if ops & select.POLLNVAL:
            return False
        if ops & (select.POLLERR | select.POLLHUP):
            ready = interest
        else:
            ready = initial | self._ready_bits(ops, interest)
        key._ready = ready
        return (ready & ~previous) != 0

    def _park(self, waker, events, timeout):
        poller = select.poll()
        poller.register(self._fd, events)
        poller.register(waker.fd, select.POLLIN)
        try:
            poller.poll(None if timeout is None else _milliseconds(timeout))
        except OSError as error:
            raise _io_failure(error)

    def _perform(self, waker, events, operation, guard, deadline, failure):
        while True:
            waker.drain()
            if not guard():
                return 0
            try:
                return operation()
            except jvm.JavaException:
                raise
            except (BlockingIOError, InterruptedError):
                pass
            except OSError as error:
                raise failure(error)
            if not self._blocking:
                return _UNAVAILABLE
            timeout = None
            if deadline is not None:
                timeout = deadline - time.monotonic()
                if timeout <= 0:
                    raise java_net.SocketTimeoutException()
            self._park(waker, events, timeout)

    def _io(self, role, events, operation, guard, timeout, failure, repeat=None, strict=False, unavailable_completes=True):
        deadline = _deadline(timeout)
        count = 0
        error = None
        try:
            self.begin()
            waker = self._enter(role)
            if strict or self._blocking:
                _check_network()
            count = self._perform(waker, events, operation, guard, deadline, failure)
            if count > 0 and repeat is not None and self._blocking:
                while repeat():
                    try:
                        more = self._perform(waker, events, operation, guard, deadline, failure)
                    except java_io.IOException:
                        break
                    if more <= 0:
                        break
                    count += more
        except BaseException as caught:
            error = caught
        self._leave(role)
        self.end(count > 0 or (unavailable_completes and count == _UNAVAILABLE))
        return count, error


class _NetChImpl(_SelChImpl):
    def _setup_socket(self, handle):
        self._handle = handle
        self._setup_native(handle.fileno())

    def _release(self):
        self._handle.close()

    def _local_address(self):
        try:
            return _socket_address(self._handle, self._handle.getsockname())
        except OSError as error:
            raise _socket_failure(error)

    def _set_socket_option(self, option, value, supported):
        _require_option(option, supported)
        with self._state_lock:
            if not self._open:
                raise ClosedChannelException()
            _apply_option(self._handle, option, value)
        return self

    def _get_socket_option(self, option, supported):
        _require_option(option, supported)
        with self._state_lock:
            if not self._open:
                raise ClosedChannelException()
            return _read_option(self._handle, option)


class _IoLocks(object):
    def __init__(self, *locks):
        self._locks = locks

    def __enter__(self):
        for lock in self._locks:
            lock.acquire()
        return self

    def __exit__(self, kind, value, traceback):
        for lock in reversed(self._locks):
            lock.release()
        return False


@java_class('java.nio.channels.SocketChannel')
class SocketChannel(AbstractSelectableChannel, ByteChannel, ScatteringByteChannel, GatheringByteChannel, NetworkChannel):
    def __init__(self, provider):
        AbstractSelectableChannel.__init__(self, provider)

    @staticmethod
    def open(*arguments):
        channel = SelectorProvider.provider().openSocketChannel()
        if not arguments:
            return channel
        try:
            channel.connect(arguments[0])
        except BaseException as error:
            try:
                channel.close()
            except jvm.JavaException as suppressed:
                if isinstance(error, jvm.JavaException):
                    error.addSuppressed(suppressed)
            raise
        return channel

    def validOps(self):
        return SelectionKey.OP_READ | SelectionKey.OP_WRITE | SelectionKey.OP_CONNECT


@java_class('sun.nio.ch.SocketChannelImpl')
class _SocketChannelImpl(_NetChImpl, SocketChannel):
    def __init__(self, provider, handle=None, remote=None):
        SocketChannel.__init__(self, provider)
        self._setup_socket(_open_socket(socket.SOCK_STREAM) if handle is None else handle)
        self._read_lock = threading.RLock()
        self._write_lock = threading.RLock()
        self._input_open = True
        self._output_open = True
        self._adaptor = None
        self._remote = remote
        self._local = None
        self._state = _UNCONNECTED
        if remote is not None:
            self._state = _CONNECTED
            self._local = self._local_address()

    def _io_locks(self):
        return _IoLocks(self._read_lock, self._write_lock)

    def socket(self):
        with self._state_lock:
            if self._adaptor is None:
                self._adaptor = _SocketAdaptor(self)
            return self._adaptor

    def bind(self, local):
        with self._io_locks():
            with self._state_lock:
                if not self._open:
                    raise ClosedChannelException()
                if self._state == _PENDING:
                    raise ConnectionPendingException()
                if self._local is not None:
                    raise AlreadyBoundException()
                address = java_net.InetSocketAddress(0) if local is None else _check_address(local)
                try:
                    self._handle.bind(_sockaddr(self._handle, address.getAddress(), address.getPort()))
                except OSError as error:
                    raise _socket_failure(error)
                self._local = self._local_address()
        return self

    def setOption(self, option, value):
        return self._set_socket_option(option, value, _option_set('socket'))

    def getOption(self, option):
        return self._get_socket_option(option, _option_set('socket'))

    def supportedOptions(self):
        return jcollections.UnmodifiableSet(jcollections.HashSet(_option_set('socket')))

    def isConnected(self):
        with self._state_lock:
            return self._state == _CONNECTED

    def isConnectionPending(self):
        with self._state_lock:
            return self._state == _PENDING

    def _is_input_open(self):
        with self._state_lock:
            return self._input_open

    def _is_output_open(self):
        with self._state_lock:
            return self._output_open

    def getLocalAddress(self):
        with self._state_lock:
            if not self._open:
                raise ClosedChannelException()
            return self._local

    def getRemoteAddress(self):
        with self._state_lock:
            if not self._open:
                raise ClosedChannelException()
            return self._remote

    def shutdownInput(self):
        with self._state_lock:
            if not self._open:
                raise ClosedChannelException()
            if self._state != _CONNECTED:
                raise NotYetConnectedException()
            if self._input_open:
                self._shutdown(socket.SHUT_RD)
                self._input_open = False
                self._signal('reader')
        return self

    def shutdownOutput(self):
        with self._state_lock:
            if not self._open:
                raise ClosedChannelException()
            if self._state != _CONNECTED:
                raise NotYetConnectedException()
            if self._output_open:
                self._shutdown(socket.SHUT_WR)
                self._output_open = False
                self._signal('writer')
        return self

    def _shutdown(self, how):
        try:
            self._handle.shutdown(how)
        except OSError as error:
            if error.errno != errno.ENOTCONN:
                raise _socket_failure(error)

    def _ensure_read_open(self):
        with self._state_lock:
            if not self._open:
                raise ClosedChannelException()
            if self._state != _CONNECTED:
                raise NotYetConnectedException()
            return self._input_open

    def _ensure_write_open(self):
        with self._state_lock:
            if not self._open:
                raise ClosedChannelException()
            if not self._output_open:
                raise ClosedChannelException()
            if self._state != _CONNECTED:
                raise NotYetConnectedException()

    def _can_read(self):
        return self._open and self._input_open

    def _can_write(self):
        return self._open and self._output_open

    def read(self, target, *arguments):
        if target is None:
            raise _npe()
        if isinstance(target, java_nio.ByteBuffer):
            return self._read_buffer(target, 0)
        buffers = _buffer_range(target, arguments)

        def operation():
            return _scatter(buffers, self._receive_vector, True)
        return self._read_with(operation, 0)

    def _receive_vector(self, views):
        return self._handle.recvmsg_into(views)[0]

    def _read_buffer(self, target, timeout):
        def operation():
            return _stream_read(target, self._handle.recv_into)
        return self._read_with(operation, timeout)

    def _read_with(self, operation, timeout):
        with self._read_lock:
            if not self._ensure_read_open():
                return _EOF
            count, error = self._io('reader', select.POLLIN, operation, self._can_read, timeout, _io_failure)
            with self._state_lock:
                if count <= 0 and not self._input_open:
                    return _EOF
            if error is not None:
                raise error
            return _normalize(count)

    def _blocking_read(self, target, timeout):
        with self._read_lock:
            if not self._blocking:
                raise IllegalBlockingModeException()
            return self._read_buffer(target, timeout)

    def write(self, source, *arguments):
        if source is None:
            raise _npe()
        if isinstance(source, java_nio.ByteBuffer):
            def operation():
                return _util_write(source, self._handle.send)
            return self._write_with(operation, source.hasRemaining)
        buffers = _buffer_range(source, arguments)

        def gather():
            return _gather(buffers, self._handle.sendmsg)
        return self._write_with(gather, lambda: _has_remaining(buffers))

    def _write_with(self, operation, repeat):
        with self._write_lock:
            self._ensure_write_open()
            count, error = self._io('writer', select.POLLOUT, operation, self._can_write, 0, _io_failure, repeat)
            with self._state_lock:
                if count <= 0 and not self._output_open:
                    raise AsynchronousCloseException()
            if error is not None:
                raise error
            return _normalize(count)

    def _blocking_write(self, source):
        with self._write_lock:
            if not self._blocking:
                raise IllegalBlockingModeException()
            while source.hasRemaining():
                if self.write(source) <= 0:
                    raise java_lang.RuntimeException('no bytes written')

    def _send_urgent(self, value):
        data = bytes((int(value) & 0xff,))
        with self._write_lock:
            self._ensure_write_open()

            def operation():
                return self._handle.send(data, socket.MSG_OOB)
            count, error = self._io('writer', select.POLLOUT, operation, self._can_write, 0, _io_failure)
            with self._state_lock:
                if count <= 0 and not self._output_open:
                    raise AsynchronousCloseException()
            if error is not None:
                raise error
            return _normalize(count)

    def _check_open_socket(self):
        with self._state_lock:
            if not self._open:
                raise java_net.SocketException('Socket is closed')

    def _available(self):
        with self._read_lock:
            with self._state_lock:
                if not self._open:
                    raise ClosedChannelException()
                if not self._input_open:
                    return 0
                try:
                    return struct.unpack('i', fcntl.ioctl(self._fd, termios.FIONREAD, b'\x00\x00\x00\x00'))[0]
                except OSError as error:
                    raise _io_failure(error)

    def _ensure_open_and_unconnected(self):
        with self._state_lock:
            if not self._open:
                raise ClosedChannelException()
            if self._state == _CONNECTED:
                raise AlreadyConnectedException()
            if self._state == _PENDING:
                raise ConnectionPendingException()

    def connect(self, remote):
        return self._connect(remote, 0)

    def _connect(self, remote, timeout):
        with self._io_locks():
            self._ensure_open_and_unconnected()
            address = _check_address(remote)
            target = address.getAddress()
            if target.isAnyLocalAddress():
                target = java_net.InetAddress.getLocalHost()
            started = []

            def operation():
                if started:
                    return self._check_connect()
                started.append(self._handle)
                code = self._handle.connect_ex(_sockaddr(self._handle, target, address.getPort()))
                if code == 0:
                    return 1
                if code not in _CONNECT_PENDING:
                    raise _socket_failure(code)
                raise BlockingIOError(code, os.strerror(code))
            try:
                count, error = self._io('reader', _POLL_CONNECT, operation, self._open_guard, timeout, _socket_failure, strict=True)
                if error is not None:
                    raise error
            except java_io.IOException:
                self.close()
                raise
            with self._state_lock:
                self._remote = address
                if count > 0:
                    self._state = _CONNECTED
                    if self._open:
                        self._local = self._local_address()
                    return True
                if not self._blocking:
                    self._state = _PENDING
            return False

    def _blocking_connect(self, remote, timeout):
        with self._io_locks():
            if not self._blocking:
                raise IllegalBlockingModeException()
            self._connect(remote, timeout)

    def _check_connect(self):
        poller = select.poll()
        poller.register(self._fd, _POLL_CONNECT)
        ready = poller.poll(0)
        if not ready:
            raise BlockingIOError(errno.EINPROGRESS, os.strerror(errno.EINPROGRESS))
        code = self._handle.getsockopt(socket.SOL_SOCKET, socket.SO_ERROR)
        if code:
            raise _socket_failure(code)
        if ready[0][1] & select.POLLHUP:
            raise _socket_failure(errno.ENOTCONN)
        return 1

    def finishConnect(self):
        with self._io_locks():
            with self._state_lock:
                if not self._open:
                    raise ClosedChannelException()
                if self._state == _CONNECTED:
                    return True
                if self._state != _PENDING:
                    raise NoConnectionPendingException()
            try:
                count, error = self._io('reader', _POLL_CONNECT, self._check_connect, self._open_guard, 0, _socket_failure, strict=True)
                if error is not None:
                    raise error
            except java_io.IOException:
                self.close()
                raise
            if count > 0:
                with self._state_lock:
                    self._state = _CONNECTED
                    if self._open:
                        self._local = self._local_address()
                return True
            return False

    def _ready_bits(self, ops, interest):
        ready = 0
        connected = self._state == _CONNECTED
        if ops & select.POLLIN and interest & SelectionKey.OP_READ and connected:
            ready |= SelectionKey.OP_READ
        if ops & _POLL_CONNECT and interest & SelectionKey.OP_CONNECT and self._state in (_UNCONNECTED, _PENDING):
            ready |= SelectionKey.OP_CONNECT
        if ops & select.POLLOUT and interest & SelectionKey.OP_WRITE and connected:
            ready |= SelectionKey.OP_WRITE
        return ready

    def _translate_interest_ops(self, ops):
        events = 0
        if ops & SelectionKey.OP_READ:
            events |= select.POLLIN
        if ops & SelectionKey.OP_WRITE:
            events |= select.POLLOUT
        if ops & SelectionKey.OP_CONNECT:
            events |= _POLL_CONNECT
        return events

    def implCloseSelectableChannel(self):
        with self._state_lock:
            self._input_open = False
            self._output_open = False
            self._close_native()

    def toString(self):
        text = SocketChannel.__javaclass__.getName() + '['
        if not self.isOpen():
            return text + 'closed]'
        with self._state_lock:
            if self._state == _UNCONNECTED:
                text += 'unconnected'
            elif self._state == _PENDING:
                text += 'connection-pending'
            else:
                text += 'connected'
                if not self._input_open:
                    text += ' ishut'
                if not self._output_open:
                    text += ' oshut'
            if self._local is not None:
                text += ' local=' + self._local.toString()
            if self._remote is not None:
                text += ' remote=' + self._remote.toString()
        return text + ']'


@java_class('java.nio.channels.ServerSocketChannel')
class ServerSocketChannel(AbstractSelectableChannel, NetworkChannel):
    def __init__(self, provider):
        AbstractSelectableChannel.__init__(self, provider)

    @staticmethod
    def open():
        return SelectorProvider.provider().openServerSocketChannel()

    def validOps(self):
        return SelectionKey.OP_ACCEPT


@java_class('sun.nio.ch.ServerSocketChannelImpl')
class _ServerSocketChannelImpl(_NetChImpl, ServerSocketChannel):
    def __init__(self, provider):
        ServerSocketChannel.__init__(self, provider)
        handle = _open_socket(socket.SOCK_STREAM)
        try:
            handle.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        except OSError as error:
            handle.close()
            raise _socket_failure(error)
        self._setup_socket(handle)
        self._accept_lock = threading.RLock()
        self._local = None
        self._adaptor = None

    def _io_locks(self):
        return _IoLocks(self._accept_lock)

    def socket(self):
        with self._state_lock:
            if self._adaptor is None:
                self._adaptor = _ServerSocketAdaptor(self)
            return self._adaptor

    def bind(self, local, backlog=0):
        backlog = int(backlog)
        with self._accept_lock:
            with self._state_lock:
                if not self._open:
                    raise ClosedChannelException()
                if self._local is not None:
                    raise AlreadyBoundException()
            address = java_net.InetSocketAddress(0) if local is None else _check_address(local)
            try:
                self._handle.bind(_sockaddr(self._handle, address.getAddress(), address.getPort()))
                self._handle.listen(50 if backlog < 1 else backlog)
            except OSError as error:
                raise _socket_failure(error)
            with self._state_lock:
                self._local = self._local_address()
        return self

    def isBound(self):
        with self._state_lock:
            return self._local is not None

    def getLocalAddress(self):
        with self._state_lock:
            if not self._open:
                raise ClosedChannelException()
            return self._local

    def setOption(self, option, value):
        return self._set_socket_option(option, value, _option_set('server'))

    def getOption(self, option):
        return self._get_socket_option(option, _option_set('server'))

    def supportedOptions(self):
        return jcollections.UnmodifiableSet(jcollections.HashSet(_option_set('server')))

    def accept(self):
        return self._accept(0)

    def _accept(self, timeout):
        with self._accept_lock:
            with self._state_lock:
                if not self._open:
                    raise ClosedChannelException()
                if self._local is None:
                    raise NotYetBoundException()
            accepted = []

            def operation():
                while True:
                    try:
                        accepted.append(self._handle.accept())
                        return 1
                    except ConnectionAbortedError:
                        continue
            count, error = self._io('acceptor', select.POLLIN, operation, self._open_guard, timeout, _io_failure, unavailable_completes=False)
            if error is not None:
                raise error
            if count < 1:
                return None
            connection, remote = accepted[0]
            try:
                connection.setblocking(False)
            except OSError as failure:
                connection.close()
                raise _io_failure(failure)
            return _SocketChannelImpl(self.provider(), connection, _socket_address(connection, remote))

    def _blocking_accept(self, timeout):
        with self._accept_lock:
            if not self._blocking:
                raise IllegalBlockingModeException()
            return self._accept(timeout)

    def _ready_bits(self, ops, interest):
        if ops & select.POLLIN and interest & SelectionKey.OP_ACCEPT:
            return SelectionKey.OP_ACCEPT
        return 0

    def _translate_interest_ops(self, ops):
        return select.POLLIN if ops & SelectionKey.OP_ACCEPT else 0

    def implCloseSelectableChannel(self):
        self._close_native()

    def toString(self):
        text = type(self).__javaclass__.getName() + '['
        if not self.isOpen():
            text += 'closed'
        else:
            with self._state_lock:
                text += 'unbound' if self._local is None else self._local.toString()
        return text + ']'


@java_class('java.nio.channels.DatagramChannel')
class DatagramChannel(AbstractSelectableChannel, ByteChannel, ScatteringByteChannel, GatheringByteChannel, NetworkChannel):
    def __init__(self, provider):
        AbstractSelectableChannel.__init__(self, provider)

    @staticmethod
    def open(*arguments):
        return SelectorProvider.provider().openDatagramChannel(*arguments)

    def validOps(self):
        return SelectionKey.OP_READ | SelectionKey.OP_WRITE


@java_class('sun.nio.ch.DatagramChannelImpl')
class _DatagramChannelImpl(_NetChImpl, DatagramChannel):
    def __init__(self, provider, *family):
        DatagramChannel.__init__(self, provider)
        if not family:
            native = java_net.default_family()
            self._family = StandardProtocolFamily.INET6 if native == socket.AF_INET6 else StandardProtocolFamily.INET
        else:
            self._family = family[0]
            if self._family is None:
                raise java_lang.NullPointerException("'family' is null")
            if self._family is not StandardProtocolFamily.INET and self._family is not StandardProtocolFamily.INET6:
                raise java_lang.UnsupportedOperationException('Protocol family not supported')
            if self._family is StandardProtocolFamily.INET6 and not java_net.ipv6_supported():
                raise java_lang.UnsupportedOperationException('IPv6 not available')
            native = socket.AF_INET6 if self._family is StandardProtocolFamily.INET6 else socket.AF_INET
        self._setup_socket(_open_socket(socket.SOCK_DGRAM, native))
        self._read_lock = threading.RLock()
        self._write_lock = threading.RLock()
        self._state = _UNCONNECTED
        self._local = None
        self._remote = None
        self._adaptor = None

    def _io_locks(self):
        return _IoLocks(self._read_lock, self._write_lock)

    def socket(self):
        with self._state_lock:
            if self._adaptor is None:
                self._adaptor = _DatagramSocketAdaptor(self)
            return self._adaptor

    def _ensure_open(self):
        if not self._open:
            raise ClosedChannelException()

    def _check_family(self, address):
        if self._family is StandardProtocolFamily.INET and len(address.getAddress()._address) != 4:
            raise UnsupportedAddressTypeException()
        return address

    def bind(self, local):
        with self._io_locks():
            with self._state_lock:
                self._ensure_open()
                if self._local is not None:
                    raise AlreadyBoundException()
                if local is None:
                    any_local = java_net.Inet4Address.ANY if self._family is StandardProtocolFamily.INET else java_net.Inet6Address.ANY
                    address = java_net.InetSocketAddress(any_local, 0)
                else:
                    address = self._check_family(_check_address(local))
                try:
                    self._handle.bind(_sockaddr(self._handle, address.getAddress(), address.getPort()))
                except OSError as error:
                    raise _socket_failure(error)
                self._local = self._local_address()
        return self

    def isConnected(self):
        with self._state_lock:
            return self._state == _CONNECTED

    def getLocalAddress(self):
        with self._state_lock:
            self._ensure_open()
            return self._local

    def getRemoteAddress(self):
        with self._state_lock:
            self._ensure_open()
            return self._remote

    def setOption(self, option, value):
        return self._set_socket_option(option, value, _option_set('datagram'))

    def getOption(self, option):
        return self._get_socket_option(option, _option_set('datagram'))

    def supportedOptions(self):
        return jcollections.UnmodifiableSet(jcollections.HashSet(_option_set('datagram')))

    def connect(self, remote):
        with self._io_locks():
            with self._state_lock:
                self._ensure_open()
                if self._state != _UNCONNECTED:
                    raise java_lang.IllegalStateException('Connect already invoked')
                address = self._check_family(_check_address(remote))
                try:
                    self._handle.connect(_sockaddr(self._handle, address.getAddress(), address.getPort()))
                except OSError as error:
                    raise _socket_failure(error)
                self._state = _CONNECTED
                self._remote = address
                self._local = self._local_address()
                while True:
                    try:
                        self._handle.recv(1)
                    except (BlockingIOError, InterruptedError):
                        break
                    except OSError as error:
                        raise _datagram_failure(error)
        return self

    def disconnect(self):
        with self._io_locks():
            with self._state_lock:
                if self._state != _CONNECTED or not self._open:
                    return self
                previous = self._local
                java_net._dissolve(self._handle)
                self._remote = None
                self._state = _UNCONNECTED
                self._local = self._local_address()
                if not self._local.equals(previous):
                    try:
                        self._handle.bind(_sockaddr(self._handle, previous.getAddress(), previous.getPort()))
                    except OSError as error:
                        raise _socket_failure(error)
                    self._local = self._local_address()
        return self

    def receive(self, target):
        return self._receive(target, 0)

    def _receive(self, target, timeout):
        if target is None:
            raise _npe()
        _check_writable(target)
        with self._read_lock:
            self._ensure_open()
            if self._local is None:
                self.bind(None)
            senders = []

            def receive(view):
                count, name = self._handle.recvfrom_into(view)
                senders.append(name)
                return count

            def operation():
                while True:
                    try:
                        return _receive_into(target, receive)
                    except ConnectionRefusedError:
                        if self._state == _CONNECTED:
                            raise java_net.PortUnreachableException()
            count, error = self._io('reader', select.POLLIN, operation, self._open_guard, timeout, _datagram_failure)
            if error is not None:
                raise error
            if count == _UNAVAILABLE or not senders:
                return None
            return _socket_address(self._handle, senders[-1])

    def _blocking_receive(self, target, timeout):
        with self._read_lock:
            if not self._blocking:
                raise IllegalBlockingModeException()
            return self._receive(target, timeout)

    def send(self, source, target):
        if source is None:
            raise _npe()
        with self._write_lock:
            self._ensure_open()
            address = _check_address(target)
            with self._state_lock:
                connected = self._state == _CONNECTED
                if connected and not address.equals(self._remote):
                    raise java_lang.IllegalArgumentException('Connected address not equal to target address')
            if connected:
                return self.write(source)
            endpoint = _sockaddr(self._handle, address.getAddress(), address.getPort())

            def operation():
                return _send_from(source, lambda data: self._handle.sendto(data, endpoint))
            count, error = self._io('writer', select.POLLOUT, operation, self._open_guard, 0, _datagram_failure)
            if error is not None:
                raise error
            with self._state_lock:
                if self._open and self._local is None:
                    self._local = self._local_address()
            return _normalize(count)

    def read(self, target, *arguments):
        if target is None:
            raise _npe()
        if isinstance(target, java_nio.ByteBuffer):
            def operation():
                return _util_read(target, self._handle.recv_into)
        else:
            buffers = _buffer_range(target, arguments)

            def operation():
                return _scatter(buffers, lambda views: self._handle.recvmsg_into(views)[0], False)
        with self._read_lock:
            with self._state_lock:
                self._ensure_open()
                if self._state != _CONNECTED:
                    raise NotYetConnectedException()
            count, error = self._io('reader', select.POLLIN, operation, self._open_guard, 0, _datagram_io_failure)
            if error is not None:
                raise error
            return _normalize(count)

    def write(self, source, *arguments):
        if source is None:
            raise _npe()
        if isinstance(source, java_nio.ByteBuffer):
            def operation():
                return _util_write(source, self._handle.send)
        else:
            buffers = _buffer_range(source, arguments)

            def operation():
                return _gather(buffers, self._handle.sendmsg)
        with self._write_lock:
            with self._state_lock:
                self._ensure_open()
                if self._state != _CONNECTED:
                    raise NotYetConnectedException()
            count, error = self._io('writer', select.POLLOUT, operation, self._open_guard, 0, _datagram_io_failure)
            if error is not None:
                raise error
            return _normalize(count)

    def _ready_bits(self, ops, interest):
        ready = 0
        if ops & select.POLLIN and interest & SelectionKey.OP_READ:
            ready |= SelectionKey.OP_READ
        if ops & select.POLLOUT and interest & SelectionKey.OP_WRITE:
            ready |= SelectionKey.OP_WRITE
        return ready

    def _translate_interest_ops(self, ops):
        events = 0
        if ops & SelectionKey.OP_READ:
            events |= select.POLLIN
        if ops & SelectionKey.OP_WRITE:
            events |= select.POLLOUT
        return events

    def implCloseSelectableChannel(self):
        self._close_native()


@java_class('java.nio.channels.Pipe')
class Pipe(JavaObject):
    @staticmethod
    def open():
        return SelectorProvider.provider().openPipe()


@java_class('java.nio.channels.Pipe$SinkChannel')
class SinkChannel(AbstractSelectableChannel, GatheringByteChannel, WritableByteChannel):
    def __init__(self, provider):
        AbstractSelectableChannel.__init__(self, provider)

    def validOps(self):
        return SelectionKey.OP_WRITE


@java_class('java.nio.channels.Pipe$SourceChannel')
class SourceChannel(AbstractSelectableChannel, ScatteringByteChannel, ReadableByteChannel):
    def __init__(self, provider):
        AbstractSelectableChannel.__init__(self, provider)

    def validOps(self):
        return SelectionKey.OP_READ


Pipe.SinkChannel = SinkChannel
Pipe.SourceChannel = SourceChannel


class _PipeChImpl(_SelChImpl):
    def _setup_pipe(self, descriptor):
        self._setup_native(descriptor)
        self._lock = threading.RLock()

    def _io_locks(self):
        return _IoLocks(self._lock)

    def _release(self):
        _close_descriptors(self._fd)

    def _ensure_open(self):
        if not self._open:
            raise ClosedChannelException()

    def implCloseSelectableChannel(self):
        self._close_native()


@java_class('sun.nio.ch.SourceChannelImpl')
class _SourceChannelImpl(_PipeChImpl, SourceChannel):
    def __init__(self, provider, descriptor):
        SourceChannel.__init__(self, provider)
        self._setup_pipe(descriptor)

    def read(self, target, *arguments):
        if target is None:
            raise _npe()
        if isinstance(target, java_nio.ByteBuffer):
            def operation():
                return _stream_read(target, lambda view: os.readv(self._fd, (view,)))
        else:
            buffers = _buffer_range(target, arguments)

            def operation():
                return _scatter(buffers, lambda views: os.readv(self._fd, views), True)
        with self._lock:
            self._ensure_open()
            count, error = self._io('reader', select.POLLIN, operation, self._open_guard, 0, _io_failure)
            if error is not None:
                raise error
            return _normalize(count)

    def _ready_bits(self, ops, interest):
        return SelectionKey.OP_READ if ops & select.POLLIN and interest & SelectionKey.OP_READ else 0

    def _translate_interest_ops(self, ops):
        return select.POLLIN if ops & SelectionKey.OP_READ else 0


@java_class('sun.nio.ch.SinkChannelImpl')
class _SinkChannelImpl(_PipeChImpl, SinkChannel):
    def __init__(self, provider, descriptor):
        SinkChannel.__init__(self, provider)
        self._setup_pipe(descriptor)

    def write(self, source, *arguments):
        if source is None:
            raise _npe()
        if isinstance(source, java_nio.ByteBuffer):
            def operation():
                return _util_write(source, lambda data: os.write(self._fd, data))
            repeat = source.hasRemaining
        else:
            buffers = _buffer_range(source, arguments)

            def operation():
                return _gather(buffers, lambda views: os.writev(self._fd, views))

            def repeat():
                return _has_remaining(buffers)
        with self._lock:
            self._ensure_open()
            count, error = self._io('writer', select.POLLOUT, operation, self._open_guard, 0, _io_failure, repeat)
            if error is not None:
                raise error
            return _normalize(count)

    def _ready_bits(self, ops, interest):
        return SelectionKey.OP_WRITE if ops & select.POLLOUT and interest & SelectionKey.OP_WRITE else 0

    def _translate_interest_ops(self, ops):
        return select.POLLOUT if ops & SelectionKey.OP_WRITE else 0


@java_class('sun.nio.ch.PipeImpl')
class _PipeImpl(Pipe):
    def __init__(self, provider):
        try:
            source, sink = os.pipe()
        except OSError as error:
            raise _io_failure(error)
        os.set_blocking(source, False)
        os.set_blocking(sink, False)
        self._source = _SourceChannelImpl(provider, source)
        self._sink = _SinkChannelImpl(provider, sink)

    def source(self):
        return self._source

    def sink(self):
        return self._sink


_provider_lock = threading.Lock()
_provider_holder = []


@java_class('java.nio.channels.spi.SelectorProvider')
class SelectorProvider(JavaObject):
    @staticmethod
    def provider():
        with _provider_lock:
            if not _provider_holder:
                _provider_holder.append(_PollSelectorProvider())
            return _provider_holder[0]

    def inheritedChannel(self):
        return None


@java_class('sun.nio.ch.PollSelectorProvider')
class _PollSelectorProvider(SelectorProvider):
    def openSelector(self):
        return _PollSelectorImpl(self)

    def openSocketChannel(self):
        return _SocketChannelImpl(self)

    def openServerSocketChannel(self):
        return _ServerSocketChannelImpl(self)

    def openDatagramChannel(self, *family):
        return _DatagramChannelImpl(self, *family)

    def openPipe(self):
        return _PipeImpl(self)


class _AdaptorInputStream(java_io.InputStream):
    def __init__(self, adaptor):
        self._adaptor = adaptor

    def read(self, *arguments):
        if not arguments:
            buffer = java_nio.ByteBuffer.allocate(1)
            if self._adaptor._read(buffer) == 1:
                return buffer.get(0) & 0xff
            return -1
        buffer, offset, length = java_io._arguments_buffer(arguments)
        offset, length = java_io._check_range(buffer, offset, length)
        if length == 0:
            return 0
        target = java_nio.ByteBuffer.allocate(length)
        count = self._adaptor._read(target)
        if count > 0:
            java_io.store_bytes(buffer, offset, target._store.read(0, count))
        return count

    def _read_chunk(self, size):
        target = java_nio.ByteBuffer.allocate(size)
        count = self._adaptor._read(target)
        return target._store.read(0, count) if count > 0 else b''

    def available(self):
        return self._adaptor._channel._available()

    def close(self):
        self._adaptor._channel.close()


class _AdaptorOutputStream(java_io.OutputStream):
    def __init__(self, adaptor):
        self._adaptor = adaptor

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            self.write_python(bytes((arguments[0] & 0xff,)))
            return
        buffer, offset, length = java_io._arguments_buffer(arguments)
        offset, length = java_io._check_range(buffer, offset, length)
        if length:
            self.write_python(java_io.read_bytes(buffer, offset, length))

    def write_python(self, data):
        self._adaptor._channel._blocking_write(java_nio.ByteBuffer.wrap(bytearray(data)))

    def close(self):
        self._adaptor._channel.close()


@java_class('sun.nio.ch.SocketAdaptor')
class _SocketAdaptor(java_net.Socket):
    def __init__(self, channel):
        self._channel = channel
        self._timeout = 0
        self._input = None

    def getChannel(self):
        return self._channel

    def _read(self, buffer):
        return self._channel._blocking_read(buffer, self._timeout)

    def _receive(self, size):
        buffer = java_nio.ByteBuffer.allocate(size)
        count = self._read(buffer)
        return buffer._store.read(0, count) if count > 0 else b''

    def _send(self, data):
        self._channel._blocking_write(java_nio.ByteBuffer.wrap(bytearray(data)))

    def connect(self, remote, timeout=0):
        if remote is None:
            raise java_lang.IllegalArgumentException("connect: The address can't be null")
        timeout = int(timeout)
        if timeout < 0:
            raise java_lang.IllegalArgumentException("connect: timeout can't be negative")
        if not self._channel.isBlocking():
            raise IllegalBlockingModeException()
        try:
            self._channel._blocking_connect(remote, timeout)
        except java_lang.Exception as error:
            raise _translate_exception(error, True)

    def bind(self, local):
        try:
            self._channel.bind(local)
        except java_lang.Exception as error:
            raise _translate_exception(error)

    def getInetAddress(self):
        remote = self._channel._remote
        return None if remote is None else remote.getAddress()

    def getLocalAddress(self):
        if self._channel.isOpen():
            local = self._channel._local
            if local is not None:
                return local.getAddress()
        return java_net.InetSocketAddress(0).getAddress()

    def getPort(self):
        remote = self._channel._remote
        return 0 if remote is None else remote.getPort()

    def getLocalPort(self):
        local = self._channel._local
        return -1 if local is None else local.getPort()

    def getRemoteSocketAddress(self):
        if not self.isConnected():
            return None
        return java_net.InetSocketAddress(self.getInetAddress(), self.getPort())

    def getLocalSocketAddress(self):
        if not self.isBound():
            return None
        return java_net.InetSocketAddress(self.getLocalAddress(), self.getLocalPort())

    def getInputStream(self):
        channel = self._channel
        if not channel.isOpen():
            raise java_net.SocketException('Socket is closed')
        if not channel.isConnected():
            raise java_net.SocketException('Socket is not connected')
        if not channel._is_input_open():
            raise java_net.SocketException('Socket input is shutdown')
        if self._input is None:
            self._input = _AdaptorInputStream(self)
        return self._input

    def getOutputStream(self):
        channel = self._channel
        if not channel.isOpen():
            raise java_net.SocketException('Socket is closed')
        if not channel.isConnected():
            raise java_net.SocketException('Socket is not connected')
        if not channel._is_output_open():
            raise java_net.SocketException('Socket output is shutdown')
        return _AdaptorOutputStream(self)

    def _set(self, option, value):
        try:
            self._channel.setOption(option, value)
        except java_io.IOException as error:
            raise _translate_to_socket_exception(error)

    def _get(self, option):
        try:
            return self._channel.getOption(option)
        except java_io.IOException as error:
            raise _translate_to_socket_exception(error)

    def setTcpNoDelay(self, value):
        self._set(java_net.StandardSocketOptions.TCP_NODELAY, bool(value))

    def getTcpNoDelay(self):
        return self._get(java_net.StandardSocketOptions.TCP_NODELAY)

    def setSoLinger(self, enabled, linger):
        self._set(java_net.StandardSocketOptions.SO_LINGER, int(linger) if enabled else -1)

    def getSoLinger(self):
        return self._get(java_net.StandardSocketOptions.SO_LINGER)

    def sendUrgentData(self, value):
        if self._channel._send_urgent(value) == 0:
            raise java_io.IOException('Socket buffer full')

    def setOOBInline(self, value):
        self._channel._check_open_socket()
        try:
            self._channel._handle.setsockopt(socket.SOL_SOCKET, socket.SO_OOBINLINE, 1 if value else 0)
        except OSError as error:
            raise _socket_failure(error)

    def getOOBInline(self):
        self._channel._check_open_socket()
        try:
            return bool(self._channel._handle.getsockopt(socket.SOL_SOCKET, socket.SO_OOBINLINE))
        except OSError as error:
            raise _socket_failure(error)

    def setSoTimeout(self, timeout):
        timeout = int(timeout)
        if timeout < 0:
            raise java_lang.IllegalArgumentException("timeout can't be negative")
        self._timeout = timeout

    def getSoTimeout(self):
        return self._timeout

    def setSendBufferSize(self, size):
        if int(size) <= 0:
            raise java_lang.IllegalArgumentException('Invalid send size')
        self._set(java_net.StandardSocketOptions.SO_SNDBUF, int(size))

    def getSendBufferSize(self):
        return self._get(java_net.StandardSocketOptions.SO_SNDBUF)

    def setReceiveBufferSize(self, size):
        if int(size) <= 0:
            raise java_lang.IllegalArgumentException('Invalid receive size')
        self._set(java_net.StandardSocketOptions.SO_RCVBUF, int(size))

    def getReceiveBufferSize(self):
        return self._get(java_net.StandardSocketOptions.SO_RCVBUF)

    def setKeepAlive(self, value):
        self._set(java_net.StandardSocketOptions.SO_KEEPALIVE, bool(value))

    def getKeepAlive(self):
        return self._get(java_net.StandardSocketOptions.SO_KEEPALIVE)

    def setTrafficClass(self, value):
        self._set(java_net.StandardSocketOptions.IP_TOS, int(value))

    def getTrafficClass(self):
        return self._get(java_net.StandardSocketOptions.IP_TOS)

    def setReuseAddress(self, value):
        self._set(java_net.StandardSocketOptions.SO_REUSEADDR, bool(value))

    def getReuseAddress(self):
        return self._get(java_net.StandardSocketOptions.SO_REUSEADDR)

    def setOption(self, option, value):
        self._channel.setOption(option, value)
        return self

    def getOption(self, option):
        return self._channel.getOption(option)

    def supportedOptions(self):
        return self._channel.supportedOptions()

    def close(self):
        self._channel.close()

    def shutdownInput(self):
        try:
            self._channel.shutdownInput()
        except java_lang.Exception as error:
            raise _translate_exception(error)

    def shutdownOutput(self):
        try:
            self._channel.shutdownOutput()
        except java_lang.Exception as error:
            raise _translate_exception(error)

    def isConnected(self):
        return self._channel.isConnected()

    def isBound(self):
        return self._channel._local is not None

    def isClosed(self):
        return not self._channel.isOpen()

    def isInputShutdown(self):
        return not self._channel._is_input_open()

    def isOutputShutdown(self):
        return not self._channel._is_output_open()

    def _available(self):
        return self._channel._available()

    def toString(self):
        if self._channel.isConnected():
            return 'Socket[addr=%s,port=%d,localport=%d]' % (jcollections.jstr(self.getInetAddress()), self.getPort(), self.getLocalPort())
        return 'Socket[unconnected]'


@java_class('sun.nio.ch.ServerSocketAdaptor')
class _ServerSocketAdaptor(java_net.ServerSocket):
    def __init__(self, channel):
        self._channel = channel
        self._timeout = 0

    def getChannel(self):
        return self._channel

    def bind(self, local, backlog=50):
        if local is None:
            local = java_net.InetSocketAddress(0)
        try:
            self._channel.bind(local, backlog)
        except java_lang.Exception as error:
            raise _translate_exception(error)

    def getInetAddress(self):
        local = self._channel._local
        return None if local is None else local.getAddress()

    def getLocalPort(self):
        local = self._channel._local
        return -1 if local is None else local.getPort()

    def getLocalSocketAddress(self):
        if not self.isBound():
            return None
        return java_net.InetSocketAddress(self.getInetAddress(), self.getLocalPort())

    def accept(self):
        try:
            if not self._channel.isBound():
                raise NotYetBoundException()
            if self._timeout == 0:
                accepted = self._channel.accept()
                if accepted is None and not self._channel.isBlocking():
                    raise IllegalBlockingModeException()
                return accepted.socket()
            return self._channel._blocking_accept(self._timeout).socket()
        except java_lang.Exception as error:
            raise _translate_exception(error)

    def close(self):
        self._channel.close()

    def isBound(self):
        return self._channel.isBound()

    def isClosed(self):
        return not self._channel.isOpen()

    def setSoTimeout(self, timeout):
        self._timeout = int(timeout)

    def getSoTimeout(self):
        return self._timeout

    def setReuseAddress(self, value):
        try:
            self._channel.setOption(java_net.StandardSocketOptions.SO_REUSEADDR, bool(value))
        except java_io.IOException as error:
            raise _translate_to_socket_exception(error)

    def getReuseAddress(self):
        try:
            return self._channel.getOption(java_net.StandardSocketOptions.SO_REUSEADDR)
        except java_io.IOException as error:
            raise _translate_to_socket_exception(error)

    def setReceiveBufferSize(self, size):
        if int(size) <= 0:
            raise java_lang.IllegalArgumentException('size cannot be 0 or negative')
        try:
            self._channel.setOption(java_net.StandardSocketOptions.SO_RCVBUF, int(size))
        except java_io.IOException as error:
            raise _translate_to_socket_exception(error)

    def getReceiveBufferSize(self):
        try:
            return self._channel.getOption(java_net.StandardSocketOptions.SO_RCVBUF)
        except java_io.IOException as error:
            raise _translate_to_socket_exception(error)

    def setOption(self, option, value):
        self._channel.setOption(option, value)
        return self

    def getOption(self, option):
        return self._channel.getOption(option)

    def toString(self):
        if not self.isBound():
            return 'ServerSocket[unbound]'
        return 'ServerSocket[addr=%s,localport=%d]' % (jcollections.jstr(self.getInetAddress()), self.getLocalPort())


@java_class('sun.nio.ch.DatagramSocketAdaptor')
class _DatagramSocketAdaptor(java_net.DatagramSocket):
    def __init__(self, channel):
        self._channel = channel
        self._timeout = 0

    def getChannel(self):
        return self._channel

    def bind(self, local):
        try:
            self._channel.bind(java_net.InetSocketAddress(0) if local is None else local)
        except java_lang.Exception as error:
            raise _translate_to_socket_exception(error)

    def _connect_internal(self, remote):
        if remote is None:
            raise java_lang.IllegalArgumentException('connect: null address')
        if self.isClosed():
            return
        try:
            self._channel.connect(remote)
        except java_lang.Exception as error:
            raise _translate_to_socket_exception(error)

    def connect(self, *arguments):
        if len(arguments) == 2:
            try:
                self._connect_internal(java_net.InetSocketAddress(arguments[0], int(arguments[1])))
            except java_net.SocketException:
                pass
            return
        if arguments[0] is None:
            raise java_lang.IllegalArgumentException("Address can't be null")
        self._connect_internal(arguments[0])

    def disconnect(self):
        try:
            self._channel.disconnect()
        except java_io.IOException as error:
            raise java_lang.Error(error)

    def isBound(self):
        return self._channel._local is not None

    def isConnected(self):
        return self._channel._remote is not None

    def getInetAddress(self):
        remote = self._channel._remote
        return None if remote is None else remote.getAddress()

    def getPort(self):
        remote = self._channel._remote
        return -1 if remote is None else remote.getPort()

    def getRemoteSocketAddress(self):
        if not self.isConnected():
            return None
        return java_net.InetSocketAddress(self.getInetAddress(), self.getPort())

    def getLocalAddress(self):
        if self.isClosed():
            return None
        local = self._channel._local
        return (java_net.InetSocketAddress(0) if local is None else local).getAddress()

    def getLocalPort(self):
        if self.isClosed():
            return -1
        local = self._channel._local
        return 0 if local is None else local.getPort()

    def getLocalSocketAddress(self):
        if self.isClosed() or not self.isBound():
            return None
        return java_net.InetSocketAddress(self.getLocalAddress(), self.getLocalPort())

    def send(self, packet):
        channel = self._channel
        with channel._write_lock:
            if not channel.isBlocking():
                raise IllegalBlockingModeException()
            try:
                with jthreads.monitor(packet):
                    buffer = java_nio.ByteBuffer.wrap(packet.getData(), packet.getOffset(), packet.getLength())
                    if channel.isConnected() and packet.getAddress() is None:
                        remote = channel._remote
                        packet.setPort(remote.getPort())
                        packet.setAddress(remote.getAddress())
                        channel.write(buffer)
                    else:
                        channel.send(buffer, packet.getSocketAddress())
            except java_io.IOException as error:
                raise _translate_exception(error)

    def receive(self, packet):
        channel = self._channel
        with channel._read_lock:
            if not channel.isBlocking():
                raise IllegalBlockingModeException()
            try:
                with jthreads.monitor(packet):
                    data = packet.getData()
                    offset = packet.getOffset()
                    buffer = java_nio.ByteBuffer.wrap(data, offset, len(data) - offset)
                    sender = channel._blocking_receive(buffer, self._timeout)
                    packet.setSocketAddress(sender)
                    packet.setLength(buffer.position() - offset)
            except java_io.IOException as error:
                raise _translate_exception(error)

    def close(self):
        try:
            self._channel.close()
        except java_io.IOException as error:
            raise java_lang.Error(error)

    def isClosed(self):
        return not self._channel.isOpen()

    def setSoTimeout(self, timeout):
        self._timeout = int(timeout)

    def getSoTimeout(self):
        return self._timeout

    def _set(self, option, value):
        try:
            self._channel.setOption(option, value)
        except java_io.IOException as error:
            raise _translate_to_socket_exception(error)

    def _get(self, option):
        try:
            return self._channel.getOption(option)
        except java_io.IOException as error:
            raise _translate_to_socket_exception(error)

    def setSendBufferSize(self, size):
        if int(size) <= 0:
            raise java_lang.IllegalArgumentException('Invalid send size')
        self._set(java_net.StandardSocketOptions.SO_SNDBUF, int(size))

    def getSendBufferSize(self):
        return self._get(java_net.StandardSocketOptions.SO_SNDBUF)

    def setReceiveBufferSize(self, size):
        if int(size) <= 0:
            raise java_lang.IllegalArgumentException('Invalid receive size')
        self._set(java_net.StandardSocketOptions.SO_RCVBUF, int(size))

    def getReceiveBufferSize(self):
        return self._get(java_net.StandardSocketOptions.SO_RCVBUF)

    def setReuseAddress(self, value):
        self._set(java_net.StandardSocketOptions.SO_REUSEADDR, bool(value))

    def getReuseAddress(self):
        return self._get(java_net.StandardSocketOptions.SO_REUSEADDR)

    def setBroadcast(self, value):
        self._set(java_net.StandardSocketOptions.SO_BROADCAST, bool(value))

    def getBroadcast(self):
        return self._get(java_net.StandardSocketOptions.SO_BROADCAST)

    def setTrafficClass(self, value):
        self._set(java_net.StandardSocketOptions.IP_TOS, int(value))

    def getTrafficClass(self):
        return self._get(java_net.StandardSocketOptions.IP_TOS)

    def setOption(self, option, value):
        self._channel.setOption(option, value)
        return self

    def getOption(self, option):
        return self._channel.getOption(option)
