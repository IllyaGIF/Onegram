#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#define PY_SSIZE_T_CLEAN
#include <Python.h>

PyObject *OGGraphicsDrawPixels(PyObject *module, PyObject *arguments);

#endif
