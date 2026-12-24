#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <Foundation/Foundation.h>
#define PY_SSIZE_T_CLEAN
#include <Python.h>

FOUNDATION_EXPORT PyObject *OGPythonObjCSignature(PyObject *module, PyObject *arguments);
FOUNDATION_EXPORT PyObject *OGPythonObjCInvoke(PyObject *module, PyObject *arguments);
FOUNDATION_EXPORT PyObject *OGPythonObjCSetExceptionType(PyObject *module, PyObject *type);

#endif
