#include "base/memory.h"

#include <stddef.h>

extern "C" void* matterhorn_hb_malloc(size_t size)
{
    return mh::memory::tryAllocateSized(mh::Pool::Font, size);
}

extern "C" void* matterhorn_hb_calloc(size_t count, size_t size)
{
    return mh::memory::tryAllocateSizedZeroed(mh::Pool::Font, count, size);
}

extern "C" void* matterhorn_hb_realloc(void* pointer, size_t size)
{
    return mh::memory::tryReallocateSized(mh::Pool::Font, pointer, size);
}

extern "C" void matterhorn_hb_free(void* pointer)
{
    mh::memory::deallocateSized(mh::Pool::Font, pointer);
}
