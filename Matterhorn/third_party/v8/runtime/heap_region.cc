#include <mach/mach.h>
#include <pthread.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>

#if !defined(__LP64__)

namespace {
constexpr vm_size_t kUnit = 256 * 1024;
constexpr vm_size_t kStartShare = 4;
constexpr int kHeapTag = 255;

pthread_once_t once = PTHREAD_ONCE_INIT;
vm_address_t heapStart;

void chooseHeapStart() {
  vm_address_t spaceStart = 0, spaceEnd = 0, previousEnd = 0, address = 0;
  for (;;) {
    vm_size_t size = 0;
    natural_t depth = 0;
    vm_region_submap_info_data_64_t info;
    mach_msg_type_number_t count = VM_REGION_SUBMAP_INFO_COUNT_64;
    if (vm_region_recurse_64(mach_task_self(), &address, &size, &depth, reinterpret_cast<vm_region_recurse_info_t>(&info), &count) != KERN_SUCCESS) break;
    if (previousEnd && address > previousEnd && address - previousEnd > spaceEnd - spaceStart) {
      spaceStart = previousEnd;
      spaceEnd = address;
    }
    previousEnd = address + size;
    if (previousEnd <= address) break;
    address = previousEnd;
  }
  const uint32_t starts = (spaceEnd - spaceStart) / kStartShare / kUnit;
  if (!starts) return;
  heapStart = ((spaceStart + kUnit - 1) & ~(kUnit - 1)) + arc4random_uniform(starts) * kUnit;
}
}

void* HeapStart() {
  pthread_once(&once, chooseHeapStart);
  return reinterpret_cast<void*>(heapStart);
}

void* AllocateHeapPages(void* hint, size_t size, size_t alignment, int protection) {
  for (vm_address_t start = reinterpret_cast<vm_address_t>(hint);; start = 0) {
    vm_address_t address = start;
    const kern_return_t result = vm_map(mach_task_self(), &address, size, alignment - 1, VM_FLAGS_ANYWHERE | VM_MAKE_TAG(kHeapTag), MEMORY_OBJECT_NULL, 0,
                                        FALSE, protection, VM_PROT_ALL, VM_INHERIT_DEFAULT);
    if (result == KERN_SUCCESS) return reinterpret_cast<void*>(address);
    if (!start) return nullptr;
  }
}

#endif
