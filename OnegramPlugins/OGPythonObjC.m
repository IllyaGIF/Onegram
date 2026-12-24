#import "OGPythonObjC.h"

#if OG_PLUGINS_AVAILABLE

#import <objc/runtime.h>

#include <string.h>

@interface NSInvocation (OGPythonObjCSuper)

- (void)invokeUsingIMP:(IMP)implementation;

@end

static const char *const OGPythonObjCSignatureCapsule = "onegram.objc.signature";
static const NSUInteger OGPythonObjCInlineBuffer = 128;
static PyObject *OGPythonObjCExceptionType = NULL;

typedef NS_ENUM(int, OGPythonObjCConversion)
{
    OGPythonObjCConversionFailed = -1,
    OGPythonObjCConversionUnsupported = 0,
    OGPythonObjCConversionDone = 1
};

static const char *OGPythonObjCBaseType(const char *type)
{
    while (*type != 0 && strchr("rnNoORVA+j", *type) != NULL)
        type++;
    return type;
}

static void OGPythonObjCSignatureRelease(PyObject *capsule)
{
    void *pointer = PyCapsule_GetPointer(capsule, OGPythonObjCSignatureCapsule);
    if (pointer != NULL)
        CFRelease(pointer);
}

static bool OGPythonObjCSupportedType(const char *type, bool result)
{
    switch (*OGPythonObjCBaseType(type))
    {
        case 'c': case 'C': case 's': case 'S': case 'i': case 'I': case 'l': case 'L': case 'q': case 'Q':
        case 'f': case 'd': case 'B': case '*': case '@': case '#': case ':': case '?': case '^': case '{':
            return true;
        case 'v':
            return result;
        default:
            return false;
    }
}

PyObject *OGPythonObjCSignature(PyObject *__unused module, PyObject *arguments)
{
    const char *encoding = NULL;
    if (!PyArg_ParseTuple(arguments, "y", &encoding))
        return NULL;
    NSMethodSignature *signature = nil;
    @try
    {
        signature = [NSMethodSignature signatureWithObjCTypes:encoding];
    }
    @catch (id __unused exception)
    {
        signature = nil;
    }
    if (signature == nil || signature.numberOfArguments < 2 || !OGPythonObjCSupportedType(signature.methodReturnType, true))
        Py_RETURN_NONE;
    for (NSUInteger index = 2; index < signature.numberOfArguments; index++)
    {
        if (!OGPythonObjCSupportedType([signature getArgumentTypeAtIndex:index], false))
            Py_RETURN_NONE;
    }
    PyObject *capsule = PyCapsule_New((void *)CFBridgingRetain(signature), OGPythonObjCSignatureCapsule, OGPythonObjCSignatureRelease);
    if (capsule == NULL)
        CFRelease((__bridge CFTypeRef)signature);
    return capsule;
}

PyObject *OGPythonObjCSetExceptionType(PyObject *__unused module, PyObject *type)
{
    if (!PyExceptionClass_Check(type))
    {
        PyErr_SetString(PyExc_TypeError, "an exception class is required");
        return NULL;
    }
    Py_INCREF(type);
    Py_XSETREF(OGPythonObjCExceptionType, type);
    Py_RETURN_NONE;
}

static OGPythonObjCConversion OGPythonObjCPointer(PyObject *value, void **pointer)
{
    if (value == Py_None)
    {
        *pointer = NULL;
        return OGPythonObjCConversionDone;
    }
    if (PyLong_Check(value))
    {
        *pointer = PyLong_AsVoidPtr(value);
        return PyErr_Occurred() ? OGPythonObjCConversionFailed : OGPythonObjCConversionDone;
    }
    if (PyBytes_Check(value))
    {
        *pointer = PyBytes_AS_STRING(value);
        return OGPythonObjCConversionDone;
    }
    return OGPythonObjCConversionUnsupported;
}

static OGPythonObjCConversion OGPythonObjCWriteArgument(PyObject *value, const char *type, void *buffer, NSUInteger size)
{
    switch (*type)
    {
        case 'c': case 'C': case 's': case 'S': case 'i': case 'I': case 'l': case 'L': case 'q': case 'Q': case 'B':
        {
            if (!PyLong_Check(value))
                return OGPythonObjCConversionUnsupported;
            unsigned long long number = PyLong_AsUnsignedLongLongMask(value);
            if (number == (unsigned long long)-1 && PyErr_Occurred())
                return OGPythonObjCConversionFailed;
            if (*type == 'B')
            {
                bool flag = number != 0;
                memcpy(buffer, &flag, sizeof(flag));
            }
            else if (size == 1)
            {
                uint8_t narrowed = (uint8_t)number;
                memcpy(buffer, &narrowed, 1);
            }
            else if (size == 2)
            {
                uint16_t narrowed = (uint16_t)number;
                memcpy(buffer, &narrowed, 2);
            }
            else if (size == 4)
            {
                uint32_t narrowed = (uint32_t)number;
                memcpy(buffer, &narrowed, 4);
            }
            else if (size == 8)
            {
                uint64_t widened = (uint64_t)number;
                memcpy(buffer, &widened, 8);
            }
            else
                return OGPythonObjCConversionUnsupported;
            return OGPythonObjCConversionDone;
        }
        case 'f': case 'd':
        {
            double number = PyFloat_AsDouble(value);
            if (number == -1.0 && PyErr_Occurred())
                return OGPythonObjCConversionFailed;
            if (*type == 'f')
            {
                float narrowed = (float)number;
                memcpy(buffer, &narrowed, sizeof(narrowed));
            }
            else
                memcpy(buffer, &number, sizeof(number));
            return OGPythonObjCConversionDone;
        }
        case '*': case '@': case '#': case ':': case '?': case '^':
        {
            void *pointer = NULL;
            OGPythonObjCConversion conversion = OGPythonObjCPointer(value, &pointer);
            if (conversion == OGPythonObjCConversionDone)
                memcpy(buffer, &pointer, sizeof(pointer));
            return conversion;
        }
        case '{':
        {
            if (!PyObject_CheckBuffer(value))
                return OGPythonObjCConversionUnsupported;
            Py_buffer view;
            if (PyObject_GetBuffer(value, &view, PyBUF_SIMPLE) != 0)
                return OGPythonObjCConversionFailed;
            bool matches = (NSUInteger)view.len == size;
            if (matches)
                memcpy(buffer, view.buf, size);
            PyBuffer_Release(&view);
            return matches ? OGPythonObjCConversionDone : OGPythonObjCConversionUnsupported;
        }
        default:
            return OGPythonObjCConversionUnsupported;
    }
}

static PyObject *OGPythonObjCReadResult(const char *type, const void *buffer, NSUInteger size, PyObject *structure)
{
    switch (*type)
    {
        case 'v':
            Py_RETURN_NONE;
        case 'B':
        {
            bool flag = false;
            memcpy(&flag, buffer, sizeof(flag));
            return PyBool_FromLong(flag);
        }
        case 'c': case 's': case 'i': case 'l': case 'q':
        {
            if (size == 1) { int8_t number; memcpy(&number, buffer, 1); return PyLong_FromLong(number); }
            if (size == 2) { int16_t number; memcpy(&number, buffer, 2); return PyLong_FromLong(number); }
            if (size == 4) { int32_t number; memcpy(&number, buffer, 4); return PyLong_FromLong(number); }
            int64_t number;
            memcpy(&number, buffer, 8);
            return PyLong_FromLongLong(number);
        }
        case 'C': case 'S': case 'I': case 'L': case 'Q':
        {
            if (size == 1) { uint8_t number; memcpy(&number, buffer, 1); return PyLong_FromUnsignedLong(number); }
            if (size == 2) { uint16_t number; memcpy(&number, buffer, 2); return PyLong_FromUnsignedLong(number); }
            if (size == 4) { uint32_t number; memcpy(&number, buffer, 4); return PyLong_FromUnsignedLong(number); }
            uint64_t number;
            memcpy(&number, buffer, 8);
            return PyLong_FromUnsignedLongLong(number);
        }
        case 'f':
        {
            float number;
            memcpy(&number, buffer, sizeof(number));
            return PyFloat_FromDouble(number);
        }
        case 'd':
        {
            double number;
            memcpy(&number, buffer, sizeof(number));
            return PyFloat_FromDouble(number);
        }
        case '*':
        {
            const char *string = NULL;
            memcpy(&string, buffer, sizeof(string));
            if (string == NULL)
                Py_RETURN_NONE;
            return PyBytes_FromString(string);
        }
        case '{':
        {
            Py_buffer view;
            if (structure == Py_None || PyObject_GetBuffer(structure, &view, PyBUF_WRITABLE) != 0)
            {
                if (!PyErr_Occurred())
                    PyErr_SetString(PyExc_TypeError, "a writable structure is required for the result");
                return NULL;
            }
            bool matches = (NSUInteger)view.len == size;
            if (matches)
                memcpy(view.buf, buffer, size);
            PyBuffer_Release(&view);
            if (!matches)
            {
                PyErr_SetString(PyExc_ValueError, "result structure size does not match the method signature");
                return NULL;
            }
            return Py_NewRef(structure);
        }
        default:
        {
            void *pointer = NULL;
            memcpy(&pointer, buffer, sizeof(pointer));
            if (pointer == NULL)
                Py_RETURN_NONE;
            return PyLong_FromVoidPtr(pointer);
        }
    }
}

static void OGPythonObjCRaise(id exception)
{
    NSString *text = nil;
    if ([exception isKindOfClass:[NSException class]])
        text = [NSString stringWithFormat:@"%@: %@", [(NSException *)exception name], [(NSException *)exception reason] ?: @""];
    else
        text = [exception description];
    PyErr_SetString(OGPythonObjCExceptionType != NULL ? OGPythonObjCExceptionType : PyExc_RuntimeError, text.UTF8String ?: "Objective-C exception");
}

PyObject *OGPythonObjCInvoke(PyObject *__unused module, PyObject *arguments)
{
    PyObject *capsule = NULL;
    PyObject *targetObject = NULL;
    PyObject *selectorObject = NULL;
    PyObject *values = NULL;
    PyObject *structure = Py_None;
    PyObject *superclassObject = Py_None;
    if (!PyArg_ParseTuple(arguments, "OOOO!|OO", &capsule, &targetObject, &selectorObject, &PyTuple_Type, &values, &structure, &superclassObject))
        return NULL;
    if (PySys_Audit("onegram.objc.invoke", NULL) < 0)
        return NULL;
    void *signaturePointer = PyCapsule_GetPointer(capsule, OGPythonObjCSignatureCapsule);
    if (signaturePointer == NULL)
        return NULL;
    void *target = PyLong_AsVoidPtr(targetObject);
    if (target == NULL)
    {
        if (!PyErr_Occurred())
            PyErr_SetString(PyExc_ValueError, "a message cannot be sent to nil through the guarded path");
        return NULL;
    }
    void *selector = PyLong_AsVoidPtr(selectorObject);
    if (selector == NULL)
    {
        if (!PyErr_Occurred())
            PyErr_SetString(PyExc_ValueError, "a selector is required");
        return NULL;
    }
    IMP implementation = NULL;
    if (superclassObject != Py_None)
    {
        void *superclass = PyLong_AsVoidPtr(superclassObject);
        if (superclass == NULL)
        {
            if (!PyErr_Occurred())
                PyErr_SetString(PyExc_ValueError, "a superclass is required for a super message");
            return NULL;
        }
        Method method = class_getInstanceMethod((__bridge Class)superclass, (SEL)selector);
        if (method == NULL || ![NSInvocation instancesRespondToSelector:@selector(invokeUsingIMP:)])
            Py_RETURN_NOTIMPLEMENTED;
        implementation = method_getImplementation(method);
    }
    NSMethodSignature *signature = (__bridge NSMethodSignature *)signaturePointer;
    NSUInteger count = signature.numberOfArguments;
    if ((NSUInteger)PyTuple_GET_SIZE(values) + 2 != count)
    {
        PyErr_SetString(PyExc_TypeError, "argument count does not match the method signature");
        return NULL;
    }
    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
    [invocation setArgument:&target atIndex:0];
    [invocation setArgument:&selector atIndex:1];
    for (NSUInteger index = 2; index < count; index++)
    {
        const char *type = OGPythonObjCBaseType([signature getArgumentTypeAtIndex:index]);
        NSUInteger size = 0;
        NSGetSizeAndAlignment(type, &size, NULL);
        uint8_t inlineBuffer[OGPythonObjCInlineBuffer];
        void *buffer = size <= sizeof(inlineBuffer) ? inlineBuffer : PyMem_Malloc(size);
        if (buffer == NULL)
            return PyErr_NoMemory();
        memset(buffer, 0, size);
        OGPythonObjCConversion conversion = OGPythonObjCWriteArgument(PyTuple_GET_ITEM(values, (Py_ssize_t)index - 2), type, buffer, size);
        if (conversion == OGPythonObjCConversionDone)
            [invocation setArgument:buffer atIndex:(NSInteger)index];
        if (buffer != inlineBuffer)
            PyMem_Free(buffer);
        if (conversion == OGPythonObjCConversionFailed)
            return NULL;
        if (conversion == OGPythonObjCConversionUnsupported)
            Py_RETURN_NOTIMPLEMENTED;
    }
    id caught = nil;
    PyThreadState *state = PyEval_SaveThread();
    @try
    {
        if (implementation != NULL)
            [invocation invokeUsingIMP:implementation];
        else
            [invocation invoke];
    }
    @catch (id exception)
    {
        caught = exception;
    }
    PyEval_RestoreThread(state);
    if (caught != nil)
    {
        OGPythonObjCRaise(caught);
        return NULL;
    }
    const char *resultType = OGPythonObjCBaseType(signature.methodReturnType);
    NSUInteger resultSize = signature.methodReturnLength;
    if (resultSize == 0)
        Py_RETURN_NONE;
    uint8_t inlineResult[OGPythonObjCInlineBuffer];
    void *resultBuffer = resultSize <= sizeof(inlineResult) ? inlineResult : PyMem_Malloc(resultSize);
    if (resultBuffer == NULL)
        return PyErr_NoMemory();
    [invocation getReturnValue:resultBuffer];
    PyObject *result = OGPythonObjCReadResult(resultType, resultBuffer, resultSize, structure);
    if (resultBuffer != inlineResult)
        PyMem_Free(resultBuffer);
    return result;
}

#endif
