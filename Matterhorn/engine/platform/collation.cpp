#include "platform/collation.h"

#include <pthread.h>

#if defined(__APPLE__) || defined(__ANDROID__)
#include <dlfcn.h>
#elif defined(__linux__)
#include <unicode/ucol.h>
#endif

namespace mh::platform {

namespace {

enum : int {
    kAlternateHandling = 1,
    kCaseFirst = 2,
    kCaseLevel = 3,
    kNormalizationMode = 4,
    kStrength = 5,
    kNumericCollation = 7,
};

enum : int {
    kPrimary = 0,
    kSecondary = 1,
    kTertiary = 2,
    kOff = 16,
    kOn = 17,
    kShifted = 20,
    kNonIgnorable = 21,
    kLowerFirst = 24,
    kUpperFirst = 25,
};

struct Library {
    void* (*open)(const char* locale, int* status) { nullptr };
    void (*close)(void* collator) { nullptr };
    void (*setAttribute)(void* collator, int attribute, int value, int* status) { nullptr };
    int (*compare)(const void* collator, const u16* first, i32 firstLength, const u16* second, i32 secondLength) { nullptr };
    i32 (*countAvailable)() { nullptr };
    const char* (*available)(i32 index) { nullptr };
};

Library library;
bool loaded = false;
pthread_once_t loading = PTHREAD_ONCE_INIT;

#if defined(__APPLE__) || defined(__ANDROID__)

template <typename Function> bool resolve(void* handle, const char* name, Function& function)
{
    function = reinterpret_cast<Function>(dlsym(handle, name));
    return function != nullptr;
}

void load()
{
#if defined(__APPLE__)
    void* handle = dlopen("/usr/lib/libicucore.A.dylib", RTLD_LAZY | RTLD_LOCAL);
#else
    void* handle = dlopen("libicu.so", RTLD_NOW | RTLD_LOCAL);
#endif
    if (!handle)
        return;
    Library candidate;
    if (resolve(handle, "ucol_open", candidate.open) && resolve(handle, "ucol_close", candidate.close)
        && resolve(handle, "ucol_setAttribute", candidate.setAttribute) && resolve(handle, "ucol_strcoll", candidate.compare)
        && resolve(handle, "ucol_countAvailable", candidate.countAvailable) && resolve(handle, "ucol_getAvailable", candidate.available)) {
        library = candidate;
        loaded = true;
        return;
    }
    dlclose(handle);
}

#elif defined(__linux__)

void* systemOpen(const char* locale, int* status)
{
    UErrorCode code = static_cast<UErrorCode>(*status);
    UCollator* collator = ucol_open(locale, &code);
    *status = code;
    return collator;
}

void systemClose(void* collator)
{
    ucol_close(static_cast<UCollator*>(collator));
}

void systemSetAttribute(void* collator, int attribute, int value, int* status)
{
    UErrorCode code = static_cast<UErrorCode>(*status);
    ucol_setAttribute(static_cast<UCollator*>(collator), static_cast<UColAttribute>(attribute), static_cast<UColAttributeValue>(value), &code);
    *status = code;
}

int systemCompare(const void* collator, const u16* first, i32 firstLength, const u16* second, i32 secondLength)
{
    return ucol_strcoll(static_cast<const UCollator*>(collator), reinterpret_cast<const UChar*>(first), firstLength, reinterpret_cast<const UChar*>(second), secondLength);
}

i32 systemCountAvailable()
{
    return ucol_countAvailable();
}

const char* systemAvailable(i32 index)
{
    return ucol_getAvailable(index);
}

void load()
{
    library.open = systemOpen;
    library.close = systemClose;
    library.setAttribute = systemSetAttribute;
    library.compare = systemCompare;
    library.countAvailable = systemCountAvailable;
    library.available = systemAvailable;
    loaded = true;
}

#else

void load()
{
}

#endif

bool ensureLoaded()
{
    pthread_once(&loading, load);
    return loaded;
}

i32 icuLength(usize length)
{
    return length > 0x7FFFFFFFu ? 0x7FFFFFFF : static_cast<i32>(length);
}

}

bool collationAvailable()
{
    return ensureLoaded();
}

usize collationLocaleCount()
{
    if (!ensureLoaded())
        return 0;
    i32 count = library.countAvailable();
    return count > 0 ? static_cast<usize>(count) : 0;
}

const char* collationLocale(usize index)
{
    if (!ensureLoaded() || index >= collationLocaleCount())
        return nullptr;
    return library.available(static_cast<i32>(index));
}

Collator* openCollator(const CollationOptions& options)
{
    if (!ensureLoaded())
        return nullptr;
    int status = 0;
    void* handle = library.open(options.locale, &status);
    if (!handle || status > 0) {
        if (handle)
            library.close(handle);
        return nullptr;
    }
    const int strength = options.strength == CollationStrength::Primary ? kPrimary : options.strength == CollationStrength::Secondary ? kSecondary : kTertiary;
    const int caseFirst = options.caseFirst == CollationCaseFirst::Upper ? kUpperFirst : options.caseFirst == CollationCaseFirst::Lower ? kLowerFirst : kOff;
    library.setAttribute(handle, kNormalizationMode, kOn, &status);
    library.setAttribute(handle, kStrength, strength, &status);
    library.setAttribute(handle, kCaseLevel, options.caseLevel ? kOn : kOff, &status);
    library.setAttribute(handle, kAlternateHandling, options.ignorePunctuation ? kShifted : kNonIgnorable, &status);
    library.setAttribute(handle, kNumericCollation, options.numeric ? kOn : kOff, &status);
    library.setAttribute(handle, kCaseFirst, caseFirst, &status);
    if (status > 0) {
        library.close(handle);
        return nullptr;
    }
    return static_cast<Collator*>(handle);
}

void closeCollator(Collator* collator)
{
    if (collator)
        library.close(collator);
}

int compareCollated(const Collator* collator, const u16* first, usize firstLength, const u16* second, usize secondLength)
{
    return library.compare(collator, first, icuLength(firstLength), second, icuLength(secondLength));
}

}
