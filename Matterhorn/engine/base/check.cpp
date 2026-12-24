#include "base/check.h"

#include <stdio.h>
#include <stdlib.h>

namespace mh {

void checkFailed(const char* file, int line, const char* expression)
{
    fprintf(stderr, "Matterhorn: check failed: %s at %s:%d\n", expression, file, line);
    fflush(stderr);
    abort();
}

void outOfMemory(usize requested)
{
    fprintf(stderr, "Matterhorn: out of memory requesting %lu bytes\n", static_cast<unsigned long>(requested));
    fflush(stderr);
    abort();
}

}
