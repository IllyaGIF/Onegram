#pragma once

#include "base/compiler.h"

namespace mh::platform {

enum class ReclaimMode : u8 { Background, Synchronous };

usize memoryPageSize();
void* allocateDiskMemory(const char* directory, usize size);
void freeDiskMemory(void* address, usize size);
bool reclaimDiskMemory(void* address, usize size, ReclaimMode mode = ReclaimMode::Synchronous);

}
