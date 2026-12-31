#include <CoreFoundation/CoreFoundation.h>
#include <fstream>
#include <mach/mach.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

template class std::basic_filebuf<char>;
template class std::basic_ifstream<char>;
template class std::basic_ofstream<char>;

extern "C" {

kern_return_t mach_vm_map(vm_map_t task, uint64_t* address, uint64_t size, uint64_t mask, int flags,
                          mem_entry_name_port_t object, uint64_t offset, boolean_t copy,
                          vm_prot_t protection, vm_prot_t maximum, vm_inherit_t inheritance) {
  vm_address_t narrow = static_cast<vm_address_t>(*address);
  kern_return_t result = vm_map(task, &narrow, static_cast<vm_size_t>(size), static_cast<vm_address_t>(mask), flags,
                                object, static_cast<vm_offset_t>(offset), copy, protection, maximum, inheritance);
  *address = narrow;
  return result;
}

kern_return_t mach_vm_remap(vm_map_t task, uint64_t* address, uint64_t size, uint64_t mask, int flags,
                            vm_map_t source_task, uint64_t source, boolean_t copy, vm_prot_t* protection,
                            vm_prot_t* maximum, vm_inherit_t inheritance) {
  vm_address_t narrow = static_cast<vm_address_t>(*address);
  kern_return_t result = vm_remap(task, &narrow, static_cast<vm_size_t>(size), static_cast<vm_address_t>(mask), flags,
                                  source_task, static_cast<vm_address_t>(source), copy, protection, maximum, inheritance);
  *address = narrow;
  return result;
}

static uint32_t systemVersion[3];
static pthread_once_t systemVersionOnce = PTHREAD_ONCE_INIT;

static void readSystemVersion() {
  CFURLRef location = CFURLCreateWithFileSystemPath(nullptr, CFSTR("/System/Library/CoreServices/SystemVersion.plist"),
                                                    kCFURLPOSIXPathStyle, false);
  CFReadStreamRef stream = CFReadStreamCreateWithFile(nullptr, location);
  CFRelease(location);
  if (!stream) return;
  CFPropertyListRef properties = nullptr;
  if (CFReadStreamOpen(stream)) {
    properties = CFPropertyListCreateWithStream(nullptr, stream, 0, kCFPropertyListImmutable, nullptr, nullptr);
    CFReadStreamClose(stream);
  }
  CFRelease(stream);
  if (!properties) return;
  if (CFGetTypeID(properties) == CFDictionaryGetTypeID()) {
    CFTypeRef version = CFDictionaryGetValue(static_cast<CFDictionaryRef>(properties), CFSTR("ProductVersion"));
    char text[32];
    if (version && CFGetTypeID(version) == CFStringGetTypeID() &&
        CFStringGetCString(static_cast<CFStringRef>(version), text, sizeof(text), kCFStringEncodingUTF8))
      sscanf(text, "%u.%u.%u", &systemVersion[0], &systemVersion[1], &systemVersion[2]);
  }
  CFRelease(properties);
}

int32_t __isPlatformVersionAtLeast(uint32_t, uint32_t major, uint32_t minor, uint32_t patch) {
  pthread_once(&systemVersionOnce, readSystemVersion);
  const uint32_t wanted[3] = {major, minor, patch};
  for (int index = 0; index < 3; ++index) {
    if (systemVersion[index] != wanted[index]) return systemVersion[index] > wanted[index];
  }
  return 1;
}

struct EmulatedThreadLocal {
  size_t size;
  size_t alignment;
  union {
    uintptr_t index;
    void* unused;
  };
  void* initial;
};

struct ThreadExit {
  void (*function)(void*);
  void* argument;
  ThreadExit* next;
};

struct ThreadValues {
  ThreadExit* exits;
  void* values[64];
};

static pthread_key_t valuesKey;
static pthread_once_t valuesOnce = PTHREAD_ONCE_INIT;
static pthread_mutex_t indexLock = PTHREAD_MUTEX_INITIALIZER;
static uintptr_t lastIndex;

static void releaseValues(void* pointer) {
  ThreadValues* values = static_cast<ThreadValues*>(pointer);
  pthread_setspecific(valuesKey, values);
  while (ThreadExit* exit = values->exits) {
    values->exits = exit->next;
    exit->function(exit->argument);
    free(exit);
  }
  pthread_setspecific(valuesKey, nullptr);
  for (void* value : values->values) free(value);
  free(values);
}

static void createKey() { pthread_key_create(&valuesKey, releaseValues); }

static ThreadValues* threadValues() {
  pthread_once(&valuesOnce, createKey);
  ThreadValues* values = static_cast<ThreadValues*>(pthread_getspecific(valuesKey));
  if (!values) {
    values = static_cast<ThreadValues*>(calloc(1, sizeof(ThreadValues)));
    if (!values) abort();
    pthread_setspecific(valuesKey, values);
  }
  return values;
}

void _tlv_atexit(void (*function)(void*), void* argument) {
  ThreadValues* values = threadValues();
  ThreadExit* exit = static_cast<ThreadExit*>(malloc(sizeof(ThreadExit)));
  if (!exit) abort();
  *exit = {function, argument, values->exits};
  values->exits = exit;
}

void* __emutls_get_address(EmulatedThreadLocal* variable) {
  uintptr_t index = __atomic_load_n(&variable->index, __ATOMIC_ACQUIRE);
  if (!index) {
    pthread_once(&valuesOnce, createKey);
    pthread_mutex_lock(&indexLock);
    index = variable->index;
    if (!index) {
      index = ++lastIndex;
      if (index >= 64) abort();
      __atomic_store_n(&variable->index, index, __ATOMIC_RELEASE);
    }
    pthread_mutex_unlock(&indexLock);
  }
  ThreadValues* values = static_cast<ThreadValues*>(pthread_getspecific(valuesKey));
  if (!values) values = threadValues();
  void*& value = values->values[index];
  if (!value) {
    size_t alignment = variable->alignment < 16 ? 16 : variable->alignment;
    if (posix_memalign(&value, alignment, variable->size)) abort();
    if (variable->initial) memcpy(value, variable->initial, variable->size);
    else memset(value, 0, variable->size);
  }
  return value;
}

}

extern "C" __attribute__((visibility("default"))) int __fpclassifyd(double value) {
  uint64_t bits;
  memcpy(&bits, &value, sizeof bits);
  uint64_t magnitude = bits & 0x7fffffffffffffffull;
  if (magnitude > 0x7ff0000000000000ull) return 1;
  if (magnitude == 0x7ff0000000000000ull) return 2;
  if (!magnitude) return 3;
  return magnitude < 0x0010000000000000ull ? 5 : 4;
}

#include <dlfcn.h>

extern "C" double fmod(double x, double y) {
  static double (*system)(double, double) = reinterpret_cast<double (*)(double, double)>(dlsym(RTLD_NEXT, "fmod"));
  if (__builtin_fabs(x) == __builtin_fabs(y) && y != 0 && __builtin_isfinite(x)) return __builtin_copysign(0.0, x);
  return system(x, y);
}
