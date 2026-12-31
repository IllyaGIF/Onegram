#include "base/check.h"
#include "base/memory.h"

#if defined(__APPLE__)

#define MH_LOCAL_SYMBOL(name) __asm__(name) __attribute__((visibility("hidden"), used))

namespace mh {

extern "C" {

void* createObject(usize size) MH_LOCAL_SYMBOL("__Znwm");
void* createArray(usize size) MH_LOCAL_SYMBOL("__Znam");
void* tryCreateObject(usize size, const void* nothrow) MH_LOCAL_SYMBOL("__ZnwmRKSt9nothrow_t");
void* tryCreateArray(usize size, const void* nothrow) MH_LOCAL_SYMBOL("__ZnamRKSt9nothrow_t");
void destroyObject(void* object) MH_LOCAL_SYMBOL("__ZdlPv");
void destroyArray(void* array) MH_LOCAL_SYMBOL("__ZdaPv");
void destroySizedObject(void* object, usize size) MH_LOCAL_SYMBOL("__ZdlPvm");
void destroySizedArray(void* array, usize size) MH_LOCAL_SYMBOL("__ZdaPvm");
void destroyTriedObject(void* object, const void* nothrow) MH_LOCAL_SYMBOL("__ZdlPvRKSt9nothrow_t");
void destroyTriedArray(void* array, const void* nothrow) MH_LOCAL_SYMBOL("__ZdaPvRKSt9nothrow_t");

void* createObject(usize size)
{
    void* object = memory::createForeignObject(size);
    if (MH_UNLIKELY(!object))
        outOfMemory(size);
    return object;
}

void* createArray(usize size) { return createObject(size); }
void* tryCreateObject(usize size, const void*) { return memory::createForeignObject(size); }
void* tryCreateArray(usize size, const void*) { return memory::createForeignObject(size); }
void destroyObject(void* object) { memory::destroyForeignObject(object); }
void destroyArray(void* array) { memory::destroyForeignObject(array); }
void destroySizedObject(void* object, usize) { memory::destroyForeignObject(object); }
void destroySizedArray(void* array, usize) { memory::destroyForeignObject(array); }
void destroyTriedObject(void* object, const void*) { memory::destroyForeignObject(object); }
void destroyTriedArray(void* array, const void*) { memory::destroyForeignObject(array); }

}

}

#endif
