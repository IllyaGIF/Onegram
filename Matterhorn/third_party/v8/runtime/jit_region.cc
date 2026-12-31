#include <mach/mach.h>
#include <pthread.h>
#include <string.h>
#include <sys/mman.h>
#include <stdint.h>
#include <stddef.h>
#include <sys/sysctl.h>
#include <unistd.h>

namespace {
constexpr size_t kUnit = 256 * 1024;
#if defined(__LP64__)
constexpr size_t kUnits = 1024;
#else
constexpr size_t kUnits = 128;
#endif
constexpr size_t kHeader = 16 * 1024;
pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
uint8_t* region;
bool reserved;
bool permanentAccess;
bool used[kUnits];

constexpr int kFullAccess = PROT_READ | PROT_WRITE | PROT_EXEC;
constexpr int kMapJit = 0x800;

bool isExecutable(void* address) {
  vm_address_t start = reinterpret_cast<vm_address_t>(address);
  vm_size_t size = 0;
#if defined(__LP64__)
  vm_region_basic_info_data_64_t info;
  mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
  mach_port_t object = MACH_PORT_NULL;
  const kern_return_t result = vm_region_64(mach_task_self(), &start, &size, VM_REGION_BASIC_INFO_64, reinterpret_cast<vm_region_info_t>(&info), &count, &object);
#else
  vm_region_basic_info_data_t info;
  mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT;
  mach_port_t object = MACH_PORT_NULL;
  const kern_return_t result = vm_region(mach_task_self(), &start, &size, VM_REGION_BASIC_INFO, reinterpret_cast<vm_region_info_t>(&info), &count, &object);
#endif
  if (result != KERN_SUCCESS) return false;
  return start <= reinterpret_cast<vm_address_t>(address) && (info.protection & kFullAccess) == kFullAccess;
}

void* mapPermanentAccess(size_t size, int flags) {
  void* p = mmap(nullptr, size, kFullAccess, MAP_PRIVATE | MAP_ANON | flags, -1, 0);
  if (p == MAP_FAILED) return p;
  if (isExecutable(p)) {
    permanentAccess = true;
    return p;
  }
  munmap(p, size);
  return MAP_FAILED;
}

void* mapRegion(size_t size) {
#if defined(__LP64__)
  void* p = mapPermanentAccess(size, kMapJit);
#else
  void* p = mmap(nullptr, size, PROT_NONE, MAP_PRIVATE | MAP_ANON | kMapJit, -1, 0);
#endif
  return p != MAP_FAILED ? p : mapPermanentAccess(size, 0);
}

void reserveRegion() {
  if (reserved) return;
  reserved = true;
  void* p = mapRegion((kUnits + 1) * kUnit);
  if (p != MAP_FAILED) region = reinterpret_cast<uint8_t*>((reinterpret_cast<uintptr_t>(p) + kUnit - 1) & ~(kUnit - 1));
}
}

bool FreeJitPages(void* address, size_t size);

bool HasPermanentJitAccess(void* address) {
  uint8_t* p = static_cast<uint8_t*>(address);
  return permanentAccess && p >= region && p < region + kUnits * kUnit;
}

void* AllocateJitPages(size_t size, size_t alignment) {
  if (alignment > kUnit) return nullptr;
  size_t count = (size + kUnit - 1) / kUnit;
  void* result = nullptr;
  pthread_mutex_lock(&lock);
  reserveRegion();
  for (size_t start = 0, run = 0; region && start + run < kUnits;) {
    if (used[start + run]) {
      start += run + 1;
      run = 0;
      continue;
    }
    if (++run < count) continue;
    memset(used + start, true, count);
    result = region + start * kUnit;
    break;
  }
  pthread_mutex_unlock(&lock);
  if (!result) return nullptr;
  size_t header = size < kHeader ? size : kHeader;
  if (!permanentAccess) mprotect(result, header, PROT_READ | PROT_WRITE);
  memset(result, 0, header);
  if (!permanentAccess) mprotect(result, header, PROT_NONE);
  return result;
}

bool FreeJitPages(void* address, size_t size) {
  uint8_t* p = static_cast<uint8_t*>(address);
  if (!region || p < region || p >= region + kUnits * kUnit) return false;
  if (!permanentAccess) mprotect(address, size, PROT_NONE);
  madvise(address, size, MADV_FREE);
  size_t first = (p - region + kUnit - 1) / kUnit;
  size_t last = (p - region + size + kUnit - 1) / kUnit;
  pthread_mutex_lock(&lock);
  memset(used + first, false, last - first);
  pthread_mutex_unlock(&lock);
  return true;
}

static bool WritesExecutablePages() {
#if defined(__arm64__)
  constexpr uint32_t kCyclone = 0x37a09642;
  constexpr uint32_t kTyphoon = 0x2c91a47e;
  constexpr uint32_t kTwister = 0x92fb37c8;
  constexpr uint32_t kHurricane = 0x67ceee93;
  uint32_t family = 0;
  size_t size = sizeof(family);
  if (sysctlbyname("hw.cpufamily", &family, &size, nullptr, 0) != 0) return false;
  return family == kCyclone || family == kTyphoon || family == kTwister || family == kHurricane;
#else
  return true;
#endif
}

bool CanAllocateJitPages() {
  if (!WritesExecutablePages()) return false;
  void* page = AllocateJitPages(kUnit, kUnit);
  if (!page) return false;
  const bool allowed = permanentAccess || mprotect(page, getpagesize(), kFullAccess) == 0;
  FreeJitPages(page, kUnit);
  return allowed;
}
