#import "OGPythonAudit.h"

#if OG_PLUGINS_AVAILABLE

#include <fcntl.h>
#include <limits.h>
#include <string.h>
#include <sys/stat.h>

static PyObject *OGPythonAuditGate = NULL;

static NSArray *OGPythonReadOnlyRoots;
static NSArray *OGPythonWriteRoots;

static NSString *OGPythonCanonicalPath(NSString *path)
{
    if (![path isKindOfClass:[NSString class]] || path.length == 0 || !path.isAbsolutePath)
        return nil;

    NSMutableArray *suffix = [[NSMutableArray alloc] init];
    const char *input = path.fileSystemRepresentation;
    char resolved[PATH_MAX];
    while (input != NULL && realpath(input, resolved) == NULL)
    {
        NSString *component = path.lastPathComponent;
        if (component.length == 0 || [component isEqualToString:@"/"] ||
            [component isEqualToString:@"."] || [component isEqualToString:@".."])
            return nil;
        struct stat info;
        if (lstat(input, &info) == 0)
            return nil;
        [suffix addObject:component];
        path = path.stringByDeletingLastPathComponent;
        input = path.fileSystemRepresentation;
    }
    if (input == NULL)
        return nil;
    NSString *result = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:resolved length:strlen(resolved)];
    for (NSString *component in [suffix reverseObjectEnumerator])
        result = [result stringByAppendingPathComponent:component];
    return result;
}

static bool OGPythonPathIsInRoots(NSString *path, NSArray *roots)
{
    for (NSString *root in roots)
    {
        if ([path isEqualToString:root] || [path hasPrefix:[root stringByAppendingString:@"/"]])
            return true;
    }
    return false;
}

NSString *OGPythonAuditReadablePath(NSString *path)
{
    NSString *resolved = OGPythonCanonicalPath(path);
    return OGPythonPathIsInRoots(resolved, OGPythonWriteRoots) || OGPythonPathIsInRoots(resolved, OGPythonReadOnlyRoots) ? resolved : nil;
}

NSString *OGPythonAuditWritablePath(NSString *path)
{
    NSString *resolved = OGPythonCanonicalPath(path);
    return OGPythonPathIsInRoots(resolved, OGPythonWriteRoots) ? resolved : nil;
}

static NSString *OGPythonFileDescriptorPath(int descriptor)
{
    char path[PATH_MAX];
    if (fcntl(descriptor, F_GETPATH, path) == -1)
        return nil;
    return [[NSFileManager defaultManager] stringWithFileSystemRepresentation:path length:strlen(path)];
}

static bool OGPythonFileDescriptorAllowed(long descriptor, bool writing)
{
    if (descriptor < 0 || descriptor > INT_MAX)
        return false;
    struct stat info;
    if (fstat((int)descriptor, &info) == -1)
        return false;
    if (S_ISFIFO(info.st_mode) || S_ISSOCK(info.st_mode))
        return true;
    NSString *path = OGPythonCanonicalPath(OGPythonFileDescriptorPath((int)descriptor));
    return [path isEqualToString:@"/dev/null"] || OGPythonPathIsInRoots(path, OGPythonWriteRoots) ||
        (!writing && OGPythonPathIsInRoots(path, OGPythonReadOnlyRoots));
}

static bool OGPythonFileArgumentAllowed(PyObject *value, int directory, bool writing)
{
    if (PyLong_Check(value))
        return OGPythonFileDescriptorAllowed(PyLong_AsLong(value), writing);

    PyObject *bytes = NULL;
    NSString *path = nil;
    if (value != Py_None)
    {
        if (!PyUnicode_FSConverter(value, &bytes))
            return false;
        path = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:PyBytes_AS_STRING(bytes) length:(NSUInteger)PyBytes_GET_SIZE(bytes)];
        Py_DECREF(bytes);
        if (path.length == 0)
            return false;
    }
    if (!path.isAbsolutePath)
    {
        NSString *base = directory < 0 ? [[NSFileManager defaultManager] currentDirectoryPath] : OGPythonFileDescriptorPath(directory);
        path = path == nil ? base : [base stringByAppendingPathComponent:path];
    }
    NSString *resolved = OGPythonCanonicalPath(path);
    return [resolved isEqualToString:@"/dev/null"] || OGPythonPathIsInRoots(resolved, OGPythonWriteRoots) ||
        (!writing && OGPythonPathIsInRoots(resolved, OGPythonReadOnlyRoots));
}

static int OGPythonFileAudit(const char *event, PyObject *arguments)
{
    bool openEvent = strcmp(event, "open") == 0;
    bool openAtEvent = strcmp(event, "onegram.open") == 0;
    Py_ssize_t count = PyTuple_GET_SIZE(arguments);
    Py_ssize_t minimum = 1;
    if (openAtEvent || strcmp(event, "os.rename") == 0)
        minimum = 4;
    else if (openEvent || strcmp(event, "mmap.__new__") == 0)
        minimum = 3;
    else if (strcmp(event, "onegram.fd") == 0 || strcmp(event, "os.remove") == 0 || strcmp(event, "os.rmdir") == 0)
        minimum = 2;
    if (count < minimum)
    {
        PyErr_SetString(PyExc_ValueError, "Invalid file audit arguments");
        return -1;
    }

    PyObject *target = PyTuple_GET_ITEM(arguments, 0);
    bool allowed = false;
    if (openEvent || openAtEvent)
    {
        long flags = PyLong_AsLong(PyTuple_GET_ITEM(arguments, 2));
        PyObject *mode = PyTuple_GET_ITEM(arguments, 1);
        const char *modeText = PyUnicode_Check(mode) ? PyUnicode_AsUTF8(mode) : NULL;
        bool writing = (flags & (O_ACCMODE | O_CREAT | O_TRUNC | O_APPEND)) != 0 ||
            (modeText != NULL && strpbrk(modeText, "wa+x") != NULL);
        int directory = openAtEvent ? (int)PyLong_AsLong(PyTuple_GET_ITEM(arguments, 3)) : -1;
        allowed = OGPythonFileArgumentAllowed(target, directory, writing);
    }
    else if (strcmp(event, "sqlite3.connect") == 0 || strcmp(event, "onegram.sqlite.attach") == 0)
    {
        bool memory = (PyUnicode_Check(target) && PyUnicode_CompareWithASCIIString(target, ":memory:") == 0) ||
            (PyBytes_Check(target) && strcmp(PyBytes_AS_STRING(target), ":memory:") == 0);
        PyObject *bytes = NULL;
        if (memory)
            allowed = true;
        else if ((PyUnicode_Check(target) || PyBytes_Check(target)) && PyUnicode_FSConverter(target, &bytes))
        {
            allowed = strncmp(PyBytes_AS_STRING(bytes), "file:", 5) != 0 &&
                OGPythonFileArgumentAllowed(bytes, -1, true);
            Py_DECREF(bytes);
        }
    }
    else if (strcmp(event, "mmap.__new__") == 0)
    {
        long descriptor = PyLong_AsLong(target);
        allowed = descriptor == -1 || OGPythonFileDescriptorAllowed(descriptor, PyLong_AsLong(PyTuple_GET_ITEM(arguments, 2)) != 1);
    }
    else if (strcmp(event, "onegram.fd") == 0)
        allowed = OGPythonFileDescriptorAllowed(PyLong_AsLong(target), PyObject_IsTrue(PyTuple_GET_ITEM(arguments, 1)) != 0);
    else if (strcmp(event, "os.listdir") == 0 || strcmp(event, "os.scandir") == 0)
        allowed = OGPythonFileArgumentAllowed(target, -1, false);
    else if (strcmp(event, "os.rename") == 0)
        allowed = OGPythonFileArgumentAllowed(target, (int)PyLong_AsLong(PyTuple_GET_ITEM(arguments, 2)), true) &&
            OGPythonFileArgumentAllowed(PyTuple_GET_ITEM(arguments, 1), (int)PyLong_AsLong(PyTuple_GET_ITEM(arguments, 3)), true);
    else if (strcmp(event, "os.link") != 0 && strcmp(event, "os.symlink") != 0 && strcmp(event, "os.chdir") != 0)
    {
        int directory = count > 2 || strcmp(event, "os.remove") == 0 || strcmp(event, "os.rmdir") == 0 ?
            (int)PyLong_AsLong(PyTuple_GET_ITEM(arguments, count - 1)) : -1;
        allowed = OGPythonFileArgumentAllowed(target, directory, true);
    }

    if (allowed && !PyErr_Occurred())
        return 0;
    if (!PyErr_Occurred())
        PyErr_SetString(PyExc_PermissionError, "File access is outside the Onegram plugin directories");
    return -1;
}

static bool OGPythonIsFileEvent(const char *event)
{
    static const char *const events[] = {
        "open", "onegram.open", "sqlite3.connect", "onegram.sqlite.attach", "mmap.__new__", "onegram.fd",
        "os.chdir", "os.chmod", "os.chown", "os.chflags", "os.link", "os.symlink",
        "os.listdir", "os.scandir", "os.mkdir", "os.rename", "os.remove", "os.rmdir", "os.truncate", "os.utime"
    };
    for (size_t index = 0; index < sizeof(events) / sizeof(events[0]); index++)
    {
        if (strcmp(event, events[index]) == 0)
            return true;
    }
    return false;
}

static const char *const OGPythonAuditEvents[] = {
    "socket.connect",
    "socket.bind",
    "socket.sendto",
    "socket.sendmsg",
    "socket.getaddrinfo",
    "socket.gethostbyname",
    "socket.gethostbyaddr",
    "socket.getnameinfo",
    "subprocess.Popen",
    "os.system",
    "os.exec",
    "os.posix_spawn",
    "os.spawn",
    "os.fork",
    "os.forkpty",
    "pty.spawn",
    "ctypes.dlopen",
    "ctypes.dlsym",
    "ctypes.dlsym/handle",
    "ctypes.PyObj_FromPtr",
    "ctypes.call_function",
    "ctypes.cdata",
    "ctypes.cdata/buffer",
    "onegram.objc.invoke",
    "sqlite3.enable_load_extension",
    "sqlite3.load_extension",
    "_thread.start_new_thread"
};

static bool OGPythonAuditIsGated(const char *event)
{
    char first = event[0];
    if (first != 's' && first != 'o' && first != 'p' && first != 'c' && first != '_')
        return false;
    for (size_t index = 0; index < sizeof(OGPythonAuditEvents) / sizeof(OGPythonAuditEvents[0]); index++)
    {
        if (strcmp(event, OGPythonAuditEvents[index]) == 0)
            return true;
    }
    return false;
}

static int OGPythonAuditHook(const char *event, PyObject *arguments, void *__unused context)
{
    if (OGPythonIsFileEvent(event))
    {
        @autoreleasepool
        {
            return OGPythonFileAudit(event, arguments);
        }
    }
    if (OGPythonAuditGate == NULL || !OGPythonAuditIsGated(event))
        return 0;
    PyObject *gate = OGPythonAuditGate;
    Py_INCREF(gate);
    PyObject *result = PyObject_CallFunction(gate, "sO", event, arguments);
    Py_DECREF(gate);
    if (result == NULL)
        return -1;
    Py_DECREF(result);
    return 0;
}

static NSArray *OGPythonCanonicalRoots(NSArray *paths, bool writable)
{
    NSMutableArray *roots = [[NSMutableArray alloc] initWithCapacity:paths.count];
    for (NSString *path in paths)
    {
        NSString *root = OGPythonCanonicalPath(path);
        if (root.length <= 1)
            return nil;
        if (writable)
        {
            NSString *parent = OGPythonCanonicalPath(path.stringByDeletingLastPathComponent);
            if (![root isEqualToString:[parent stringByAppendingPathComponent:path.lastPathComponent]])
                return nil;
        }
        [roots addObject:root];
    }
    return roots;
}

bool OGPythonAuditInstall(NSArray *readOnlyRoots, NSArray *writeRoots)
{
    OGPythonReadOnlyRoots = OGPythonCanonicalRoots(readOnlyRoots, false);
    OGPythonWriteRoots = OGPythonCanonicalRoots(writeRoots, true);
    return OGPythonReadOnlyRoots != nil && OGPythonWriteRoots != nil && PySys_AddAuditHook(OGPythonAuditHook, NULL) == 0;
}

PyObject *OGPythonAuditSetGate(PyObject *__unused module, PyObject *gate)
{
    if (!PyCallable_Check(gate))
    {
        PyErr_SetString(PyExc_TypeError, "The capability gate must be callable");
        return NULL;
    }
    if (OGPythonAuditGate != NULL)
    {
        PyErr_SetString(PyExc_RuntimeError, "The capability gate is already installed");
        return NULL;
    }
    Py_INCREF(gate);
    OGPythonAuditGate = gate;
    Py_RETURN_NONE;
}

#endif
