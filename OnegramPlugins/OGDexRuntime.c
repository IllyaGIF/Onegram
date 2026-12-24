#include "OGDexRuntime.h"

#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

typedef struct
{
    int32_t op;
    int32_t a;
    int32_t b;
    int32_t c;
} OGDexInstruction;

typedef struct
{
    size_t count;
    size_t registers;
    size_t first;
    size_t parameters;
    int instance;
    PyObject *arithmeticException;
    PyObject *budgetCheck;
    OGDexInstruction instructions[];
} OGDexProgram;

static int32_t OGDexSigned(uint32_t value)
{
    int32_t result;
    memcpy(&result, &value, sizeof(result));
    return result;
}

static int32_t OGDexReadInt(const unsigned char *bytes)
{
    uint32_t value = (uint32_t)bytes[0] | (uint32_t)bytes[1] << 8 | (uint32_t)bytes[2] << 16 | (uint32_t)bytes[3] << 24;
    return OGDexSigned(value);
}

static int32_t OGDexArithmetic(int op, int32_t left, int32_t right, int *error)
{
    uint32_t a = (uint32_t)left;
    uint32_t b = (uint32_t)right;
    unsigned int shift = b & 31;
    switch (op)
    {
        case 0: return OGDexSigned(a + b);
        case 1: return OGDexSigned(a - b);
        case 2: return OGDexSigned(a * b);
        case 3:
            if (right == 0) { *error = 1; return 0; }
            return left == INT32_MIN && right == -1 ? INT32_MIN : left / right;
        case 4:
            if (right == 0) { *error = 1; return 0; }
            return left == INT32_MIN && right == -1 ? 0 : left % right;
        case 5: return OGDexSigned(a & b);
        case 6: return OGDexSigned(a | b);
        case 7: return OGDexSigned(a ^ b);
        case 8: return OGDexSigned(a << shift);
        case 9:
            return OGDexSigned(shift == 0 ? a : (a >> shift) | (left < 0 ? UINT32_MAX << (32 - shift) : 0));
        case 10: return OGDexSigned(a >> shift);
    }
    *error = 2;
    return 0;
}

static int OGDexCompare(int op, int32_t left, int32_t right)
{
    switch (op)
    {
        case 0: return left == right;
        case 1: return left != right;
        case 2: return left < right;
        case 3: return left >= right;
        case 4: return left > right;
        case 5: return left <= right;
    }
    return 0;
}

static void OGDexRelease(PyObject *capsule)
{
    OGDexProgram *program = PyCapsule_GetPointer(capsule, "onegram.dex.program");
    if (program != NULL)
    {
        Py_DECREF(program->arithmeticException);
        Py_DECREF(program->budgetCheck);
        free(program);
    }
}

static PyObject *OGDexCall(PyObject *capsule, PyObject *arguments)
{
    OGDexProgram *program = PyCapsule_GetPointer(capsule, "onegram.dex.program");
    if (program == NULL)
        return NULL;
    if ((size_t)PyTuple_GET_SIZE(arguments) != program->parameters + (size_t)program->instance)
    {
        PyErr_SetString(PyExc_TypeError, "Invalid native DEX argument count");
        return NULL;
    }
    int32_t local[64];
    int32_t *registers = program->registers <= 64 ? local : PyMem_Malloc(program->registers * sizeof(int32_t));
    if (registers == NULL)
        return PyErr_NoMemory();
    memset(registers, 0, program->registers * sizeof(int32_t));
    for (size_t i = 0; i < program->parameters; i++)
    {
        long long value = PyLong_AsLongLong(PyTuple_GET_ITEM(arguments, (Py_ssize_t)(i + (size_t)program->instance)));
        if (value == -1 && PyErr_Occurred())
        {
            if (registers != local)
                PyMem_Free(registers);
            return NULL;
        }
        registers[program->first + i] = OGDexSigned((uint32_t)value);
    }
    size_t pc = 0;
    int error = 0;
    int32_t result = 0;
    int finished = 0;
    unsigned int ticks = 0;
    Py_BEGIN_ALLOW_THREADS
    while (!finished && !error)
    {
        if (pc >= program->count)
        {
            error = 2;
            break;
        }
        const OGDexInstruction instruction = program->instructions[pc++];
        int op = instruction.op;
        int32_t a = instruction.a, b = instruction.b, c = instruction.c;
        if (op == 0)
            registers[a] = b;
        else if (op == 1)
            registers[a] = registers[b];
        else if (op == 2)
        {
            result = registers[a];
            finished = 1;
        }
        else if (op == 3)
            pc = (size_t)c;
        else if (op >= 4 && op <= 9)
        {
            if (OGDexCompare(op - 4, registers[a], registers[b]))
                pc = (size_t)c;
        }
        else if (op >= 10 && op <= 15)
        {
            if (OGDexCompare(op - 10, registers[a], 0))
                pc = (size_t)c;
        }
        else if (op >= 16 && op <= 26)
            registers[a] = OGDexArithmetic(op - 16, registers[b], registers[c], &error);
        else if (op >= 27 && op <= 37)
            registers[a] = OGDexArithmetic(op - 27, registers[b], c, &error);
        else if (op == 38)
            registers[a] = OGDexSigned((uint32_t)c - (uint32_t)registers[b]);
        else if (op == 39)
            registers[a] = OGDexSigned(0u - (uint32_t)registers[b]);
        else if (op == 40)
            registers[a] = OGDexSigned(~(uint32_t)registers[b]);
        else if (op == 41)
        {
            uint32_t value = (uint32_t)registers[b] & 255;
            registers[a] = (int32_t)value - (value & 128 ? 256 : 0);
        }
        else if (op == 42)
            registers[a] = (int32_t)((uint32_t)registers[b] & 65535);
        else if (op == 43)
        {
            uint32_t value = (uint32_t)registers[b] & 65535;
            registers[a] = (int32_t)value - (value & 32768 ? 65536 : 0);
        }
        else
            error = 2;
        if (++ticks == 65536)
        {
            ticks = 0;
            Py_BLOCK_THREADS
            if (PyErr_CheckSignals() < 0)
                error = 3;
            else
            {
                PyObject *checked = PyObject_CallNoArgs(program->budgetCheck);
                if (checked == NULL)
                    error = 3;
                else
                    Py_DECREF(checked);
            }
            Py_UNBLOCK_THREADS
        }
    }
    Py_END_ALLOW_THREADS
    if (registers != local)
        PyMem_Free(registers);
    if (error == 1)
        PyErr_SetString(program->arithmeticException, "divide by zero");
    else if (error == 2)
        PyErr_SetString(PyExc_RuntimeError, "Invalid native DEX control flow");
    if (error)
        return NULL;
    return PyLong_FromLong(result);
}

static PyMethodDef OGDexCallDefinition = {"execute", OGDexCall, METH_VARARGS, NULL};

static int OGDexRegister(int32_t value, Py_ssize_t registers)
{
    return value >= 0 && value < registers;
}

static PyObject *OGDexCompile(PyObject *module, PyObject *arguments)
{
    (void)module;
    Py_buffer buffer;
    Py_ssize_t registers = 0, first = 0, parameters = 0;
    int instance = 0;
    PyObject *arithmeticException = NULL;
    if (!PyArg_ParseTuple(arguments, "y*nnnpO", &buffer, &registers, &first, &parameters, &instance, &arithmeticException))
        return NULL;
    if (registers <= 0 || registers > 65535 || first < 0 || first > registers || parameters < 0 || parameters > registers - first || buffer.len <= 0 || buffer.len % 16 || buffer.len / 16 > 65535 || !PyExceptionClass_Check(arithmeticException))
    {
        PyBuffer_Release(&buffer);
        PyErr_SetString(PyExc_ValueError, "Invalid native DEX program metadata");
        return NULL;
    }
    size_t count = (size_t)buffer.len / 16;
    OGDexProgram *program = malloc(sizeof(OGDexProgram) + count * sizeof(OGDexInstruction));
    if (program == NULL)
    {
        PyBuffer_Release(&buffer);
        return PyErr_NoMemory();
    }
    program->count = count;
    program->registers = (size_t)registers;
    program->first = (size_t)first;
    program->parameters = (size_t)parameters;
    program->instance = instance;
    program->arithmeticException = NULL;
    const unsigned char *bytes = buffer.buf;
    int valid = 1;
    for (size_t i = 0; i < count; i++)
    {
        OGDexInstruction *instruction = &program->instructions[i];
        instruction->op = OGDexReadInt(bytes + i * 16);
        instruction->a = OGDexReadInt(bytes + i * 16 + 4);
        instruction->b = OGDexReadInt(bytes + i * 16 + 8);
        instruction->c = OGDexReadInt(bytes + i * 16 + 12);
        int op = instruction->op;
        if (op < 0 || op > 43 || (op != 3 && !OGDexRegister(instruction->a, registers)))
            valid = 0;
        if ((op == 1 || (op >= 4 && op <= 9) || op >= 16) && !OGDexRegister(instruction->b, registers))
            valid = 0;
        if (op >= 16 && op <= 26 && !OGDexRegister(instruction->c, registers))
            valid = 0;
        if (op >= 3 && op <= 15 && (instruction->c < 0 || (size_t)instruction->c >= count))
            valid = 0;
        if (i + 1 == count && op != 2 && op != 3)
            valid = 0;
    }
    PyBuffer_Release(&buffer);
    if (!valid)
    {
        free(program);
        PyErr_SetString(PyExc_ValueError, "Invalid native DEX instruction");
        return NULL;
    }
    PyObject *execution = PyImport_ImportModule("onegram.execution");
    if (execution == NULL)
    {
        free(program);
        return NULL;
    }
    program->budgetCheck = PyObject_GetAttrString(execution, "check_budget");
    Py_DECREF(execution);
    if (program->budgetCheck == NULL)
    {
        free(program);
        return NULL;
    }
    if (!PyCallable_Check(program->budgetCheck))
    {
        Py_DECREF(program->budgetCheck);
        free(program);
        PyErr_SetString(PyExc_TypeError, "DEX execution budget checker is not callable");
        return NULL;
    }
    program->arithmeticException = Py_NewRef(arithmeticException);
    PyObject *capsule = PyCapsule_New(program, "onegram.dex.program", OGDexRelease);
    if (capsule == NULL)
    {
        Py_DECREF(program->arithmeticException);
        Py_DECREF(program->budgetCheck);
        free(program);
        return NULL;
    }
    PyObject *function = PyCFunction_NewEx(&OGDexCallDefinition, capsule, NULL);
    Py_DECREF(capsule);
    return function;
}

static PyMethodDef OGDexMethods[] = {
    {"compile", OGDexCompile, METH_VARARGS, NULL},
    {NULL, NULL, 0, NULL}
};

static struct PyModuleDef OGDexModule = {
    PyModuleDef_HEAD_INIT,
    "_onegram_dex",
    NULL,
    -1,
    OGDexMethods,
    NULL,
    NULL,
    NULL,
    NULL
};

PyObject *OGDexModuleInit(void)
{
    return PyModule_Create(&OGDexModule);
}

PyMODINIT_FUNC PyInit__onegram_dex(void)
{
    return OGDexModuleInit();
}
