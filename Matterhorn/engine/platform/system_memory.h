#pragma once

#include "base/compiler.h"

namespace mh::platform {

struct SystemMemory {
    u64 total;
    u64 available;
    u64 used;
};

bool readSystemMemory(SystemMemory& memory);
u64 readOwnMemory();
bool hasRoomFor(usize size);

using ShortageHandler = void (*)(void* context);

void setShortageHandler(ShortageHandler handler, void* context);
bool reportShortage(usize request);
bool awaitsRelease();
void setAwaitsRelease(bool awaits);
void holdAddressReserve(usize size);

}
