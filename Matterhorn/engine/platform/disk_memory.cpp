#include "platform/disk_memory.h"

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <unistd.h>

namespace mh::platform {

usize memoryPageSize()
{
    static const long size = sysconf(_SC_PAGESIZE);
    return size > 0 ? static_cast<usize>(size) : 4096;
}

void* allocateDiskMemory(const char* directory, usize size)
{
    if (!directory || !directory[0] || !size)
        return nullptr;
    char path[1024];
    int length = snprintf(path, sizeof(path), "%s/.js-memory-XXXXXX", directory);
    if (length < 0 || static_cast<usize>(length) >= sizeof(path))
        return nullptr;
    int descriptor = mkstemp(path);
    if (descriptor < 0)
        return nullptr;
    if (unlink(path) != 0) {
        close(descriptor);
        return nullptr;
    }
    fcntl(descriptor, F_SETFD, FD_CLOEXEC);
    bool reserved = false;
#if defined(__APPLE__)
    fstore_t storage {};
    storage.fst_flags = F_ALLOCATEALL;
    storage.fst_posmode = F_PEOFPOSMODE;
    storage.fst_length = static_cast<off_t>(size);
    int status;
    do {
        status = fcntl(descriptor, F_PREALLOCATE, &storage);
    } while (status < 0 && errno == EINTR);
    reserved = status == 0 && storage.fst_bytesalloc >= static_cast<off_t>(size);
#else
    int status;
    do {
        status = posix_fallocate(descriptor, 0, static_cast<off_t>(size));
    } while (status == EINTR);
    reserved = status == 0;
#endif
    if (reserved) {
        int status;
        do {
            status = ftruncate(descriptor, static_cast<off_t>(size));
        } while (status < 0 && errno == EINTR);
        reserved = status == 0;
    }
    void* address = reserved ? mmap(nullptr, size, PROT_READ | PROT_WRITE, MAP_SHARED, descriptor, 0) : MAP_FAILED;
    close(descriptor);
    return address == MAP_FAILED ? nullptr : address;
}

void freeDiskMemory(void* address, usize size)
{
    if (address)
        munmap(address, size);
}

bool reclaimDiskMemory(void* address, usize size, ReclaimMode mode)
{
    int status;
    do {
        status = msync(address, size, mode == ReclaimMode::Synchronous ? MS_SYNC : MS_ASYNC);
    } while (status < 0 && errno == EINTR);
    return status == 0 && madvise(address, size, MADV_DONTNEED) == 0;
}

}
