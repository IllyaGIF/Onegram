#include "platform/system_memory.h"

#include "platform/thread.h"

#include <sys/mman.h>
#include <unistd.h>

#if defined(__APPLE__)
#include <mach/mach.h>
#include <sys/sysctl.h>
#else
#include <stdio.h>
#include <string.h>
#endif

namespace mh::platform {

namespace {

void* g_reserve = nullptr;
usize g_reserveSize = 0;
constexpr usize kProbeSize = 1u << 20;
constexpr u64 kSpareShare = 16;
ShortageHandler g_handler = nullptr;
bool g_awaitsRelease = false;
void* g_handlerContext = nullptr;

Mutex& handlerMutex()
{
    static Mutex mutex;
    return mutex;
}

void* reserveAddresses(usize size)
{
    void* const block = mmap(nullptr, size, PROT_NONE, MAP_PRIVATE | MAP_ANON, -1, 0);
    return block == MAP_FAILED ? nullptr : block;
}

bool releaseAddressReserve()
{
    void* const block = __atomic_exchange_n(&g_reserve, static_cast<void*>(nullptr), __ATOMIC_ACQ_REL);
    return block && munmap(block, g_reserveSize) == 0;
}

}

#if defined(__APPLE__)

bool readSystemMemory(SystemMemory& memory)
{
    memory = {};
    int name[] = { CTL_HW, HW_MEMSIZE };
    size_t size = sizeof(memory.total);
    int level = 0;
    size_t levelSize = sizeof(level);
    vm_statistics_data_t statistics;
    mach_msg_type_number_t count = HOST_VM_INFO_COUNT;
    static const mach_port_t host = mach_host_self();
    if (sysctl(name, 2, &memory.total, &size, nullptr, 0) != 0
        || host_statistics(host, HOST_VM_INFO, reinterpret_cast<host_info_t>(&statistics), &count) != KERN_SUCCESS)
        return false;
    task_basic_info_data_t task;
    count = TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_BASIC_INFO, reinterpret_cast<task_info_t>(&task), &count) != KERN_SUCCESS)
        return false;
    memory.available = static_cast<u64>(statistics.free_count + statistics.active_count + statistics.inactive_count) * vm_page_size;
    if (sysctlbyname("kern.memorystatus_level", &level, &levelSize, nullptr, 0) == 0 && level > 0) {
        const u64 share = memory.total / 100 * static_cast<u64>(level);
        memory.available = share < memory.available ? share : memory.available;
    }
    memory.used = task.resident_size;
    return true;
}

u64 readOwnMemory()
{
    vm_address_t address = 0;
    vm_size_t size = 0;
    natural_t depth = 0;
    u64 pages = 0;
    for (;;) {
        vm_region_submap_info_data_64_t region;
        mach_msg_type_number_t count = VM_REGION_SUBMAP_INFO_COUNT_64;
        if (vm_region_recurse_64(mach_task_self(), &address, &size, &depth, reinterpret_cast<vm_region_recurse_info_t>(&region), &count) != KERN_SUCCESS)
            break;
        if (!region.is_submap && !region.external_pager)
            pages += region.pages_dirtied;
        const vm_address_t next = address + size;
        if (next <= address)
            break;
        address = next;
        depth = 0;
    }
    return pages * vm_page_size;
}

#else

bool readSystemMemory(SystemMemory& memory)
{
    memory = {};
    FILE* file = fopen("/proc/meminfo", "r");
    if (!file)
        return false;
    char line[128];
    while (fgets(line, sizeof(line), file)) {
        unsigned long long kilobytes = 0;
        if (sscanf(line, "MemTotal: %llu", &kilobytes) == 1)
            memory.total = kilobytes << 10;
        else if (sscanf(line, "MemAvailable: %llu", &kilobytes) == 1)
            memory.available = kilobytes << 10;
    }
    fclose(file);
    unsigned long long pages = 0;
    file = fopen("/proc/self/statm", "r");
    const bool counted = file && fscanf(file, "%*u %llu", &pages) == 1;
    if (file)
        fclose(file);
    memory.used = pages * static_cast<u64>(sysconf(_SC_PAGESIZE));
    return memory.total && counted;
}

u64 readOwnMemory()
{
    SystemMemory memory;
    return readSystemMemory(memory) ? memory.used : 0;
}

#endif

bool awaitsRelease() { return __atomic_load_n(&g_awaitsRelease, __ATOMIC_RELAXED); }

void setAwaitsRelease(bool awaits) { __atomic_store_n(&g_awaitsRelease, awaits, __ATOMIC_RELAXED); }

bool hasRoomFor(usize size)
{
    SystemMemory memory;
    return !readSystemMemory(memory) || memory.available >= memory.total / kSpareShare + size;
}

void setShortageHandler(ShortageHandler handler, void* context)
{
    MutexLocker locker(handlerMutex());
    g_handler = handler;
    g_handlerContext = context;
}

bool reportShortage(usize request)
{
    if (request > kProbeSize) {
        if (void* const probe = reserveAddresses(kProbeSize)) {
            munmap(probe, kProbeSize);
            return false;
        }
    }
    const bool released = releaseAddressReserve();
    MutexLocker locker(handlerMutex());
    if (g_handler) {
        setAwaitsRelease(true);
        g_handler(g_handlerContext);
    }
    return released;
}

void holdAddressReserve(usize size)
{
    if (__atomic_load_n(&g_reserve, __ATOMIC_ACQUIRE))
        return;
    g_reserveSize = size;
    __atomic_store_n(&g_reserve, reserveAddresses(size), __ATOMIC_RELEASE);
}

}
