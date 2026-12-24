#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <Foundation/Foundation.h>
#define PY_SSIZE_T_CLEAN
#include <Python.h>

FOUNDATION_EXPORT bool OGPythonAuditInstall(NSArray *readOnlyRoots, NSArray *writeRoots);
FOUNDATION_EXPORT PyObject *OGPythonAuditSetGate(PyObject *module, PyObject *gate);

#endif
