#include "platform/intl_format.h"

#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(__APPLE__) || defined(__ANDROID__)
#include <dlfcn.h>
#include <stdint.h>

extern "C" {
typedef int32_t UErrorCode;
typedef char16_t UChar;
typedef int8_t UBool;
typedef double UDate;
typedef uint8_t UVersionInfo[4];
typedef void* UNumberFormat;
typedef void* UDateFormat;
typedef void* UCalendar;
typedef void* UDateTimePatternGenerator;
typedef int32_t UNumberFormatStyle;
typedef int32_t UNumberFormatAttribute;
typedef int32_t UNumberFormatTextAttribute;
typedef int32_t UNumberFormatSymbol;
typedef int32_t UDateFormatStyle;
typedef int32_t UCalendarType;
typedef int32_t UDateTimePatternMatchOptions;
struct UParseError;
struct UNumberingSystem;
struct UBreakIterator;
typedef int32_t UBreakIteratorType;
struct UEnumeration;
struct UFieldPosition {
    int32_t field;
    int32_t beginIndex;
    int32_t endIndex;
};

void u_getVersion(UVersionInfo versionArray);
UBreakIterator* ubrk_open(UBreakIteratorType type, const char* locale, const UChar* text, int32_t length, UErrorCode* status);
void ubrk_close(UBreakIterator* iterator);
int32_t ubrk_next(UBreakIterator* iterator);
int32_t ubrk_getRuleStatus(UBreakIterator* iterator);
UNumberFormat* unum_open(UNumberFormatStyle style, const UChar* pattern, int32_t patternLength, const char* locale, UParseError* parseError, UErrorCode* status);
void unum_close(UNumberFormat* format);
void unum_setAttribute(UNumberFormat* format, UNumberFormatAttribute attribute, int32_t value);
void unum_setTextAttribute(UNumberFormat* format, UNumberFormatTextAttribute tag, const UChar* value, int32_t length, UErrorCode* status);
int32_t unum_formatDouble(const UNumberFormat* format, double number, UChar* result, int32_t capacity, UFieldPosition* position, UErrorCode* status);
int32_t unum_formatDecimal(const UNumberFormat* format, const char* number, int32_t length, UChar* result, int32_t capacity, UFieldPosition* position, UErrorCode* status);
void unum_setSymbol(UNumberFormat* format, UNumberFormatSymbol symbol, const UChar* value, int32_t length, UErrorCode* status);
int32_t unum_getSymbol(const UNumberFormat* format, UNumberFormatSymbol symbol, UChar* buffer, int32_t capacity, UErrorCode* status);
int32_t unum_countAvailable();
const char* unum_getAvailable(int32_t index);
int32_t ucurr_getDefaultFractionDigits(const UChar* currency, UErrorCode* status);
UNumberingSystem* unumsys_open(const char* locale, UErrorCode* status);
void unumsys_close(UNumberingSystem* system);
const char* unumsys_getName(const UNumberingSystem* system);
UDateFormat* udat_open(UDateFormatStyle timeStyle, UDateFormatStyle dateStyle, const char* locale, const UChar* zone, int32_t zoneLength, const UChar* pattern, int32_t patternLength, UErrorCode* status);
void udat_close(UDateFormat* format);
int32_t udat_format(const UDateFormat* format, UDate date, UChar* result, int32_t capacity, UFieldPosition* position, UErrorCode* status);
int32_t udat_toPattern(const UDateFormat* format, UBool localized, UChar* result, int32_t capacity, UErrorCode* status);
void udat_setCalendar(UDateFormat* format, const UCalendar* calendar);
int32_t udat_countAvailable();
const char* udat_getAvailable(int32_t index);
UCalendar* ucal_open(const UChar* zone, int32_t length, const char* locale, UCalendarType type, UErrorCode* status);
void ucal_close(UCalendar* calendar);
void ucal_setGregorianChange(UCalendar* calendar, UDate date, UErrorCode* status);
const char* ucal_getType(const UCalendar* calendar, UErrorCode* status);
UEnumeration* ucal_openTimeZones(UErrorCode* status);
const UChar* uenum_unext(UEnumeration* enumeration, int32_t* length, UErrorCode* status);
void uenum_close(UEnumeration* enumeration);
UDateTimePatternGenerator* udatpg_open(const char* locale, UErrorCode* status);
void udatpg_close(UDateTimePatternGenerator* generator);
int32_t udatpg_getBestPatternWithOptions(UDateTimePatternGenerator* generator, const UChar* skeleton, int32_t length, UDateTimePatternMatchOptions options, UChar* pattern, int32_t capacity, UErrorCode* status);
}
#elif defined(__linux__)
#include <unicode/ubrk.h>
#include <unicode/ucal.h>
#include <unicode/ucurr.h>
#include <unicode/udat.h>
#include <unicode/udatpg.h>
#include <unicode/uenum.h>
#include <unicode/unum.h>
#include <unicode/unumsys.h>
#include <unicode/uversion.h>
#endif

namespace mh::platform {

#if defined(__APPLE__) || defined(__ANDROID__) || defined(__linux__)

namespace {

constexpr int32_t kWordIterator = 1;
constexpr int32_t kSentenceIterator = 3;
constexpr int32_t kWordWithoutLetters = 100;
constexpr int32_t kDecimalStyle = 1;
constexpr int32_t kCurrencyStyle = 2;
constexpr int32_t kPercentStyle = 3;
constexpr int32_t kCurrencyCodeStyle = 10;
constexpr int32_t kCurrencyNameStyle = 11;
constexpr int32_t kCurrencyAccountingStyle = 12;
constexpr int32_t kGroupingUsed = 1;
constexpr int32_t kMinimumIntegerDigits = 4;
constexpr int32_t kMaximumFractionDigits = 6;
constexpr int32_t kMinimumFractionDigits = 7;
constexpr int32_t kRoundingMode = 11;
constexpr int32_t kSignificantDigitsUsed = 16;
constexpr int32_t kMinimumSignificantDigits = 17;
constexpr int32_t kMaximumSignificantDigits = 18;
constexpr int32_t kMinimumGroupingDigits = 22;
constexpr int32_t kCurrencyCode = 5;
constexpr int32_t kNoDateStyle = -1;
constexpr int32_t kPatternStyle = -2;
constexpr int32_t kTraditionalCalendar = 0;
constexpr int32_t kGregorianCalendar = 1;
constexpr int32_t kIntegerField = 0;
constexpr int32_t kGroupingSeparatorField = 6;
constexpr int32_t kGroupingSeparatorSymbol = 1;
constexpr int32_t kZeroDigitSymbol = 4;
constexpr int32_t kMonetaryGroupingSeparatorSymbol = 17;
constexpr int32_t kInfinitySymbol = 14;
constexpr int32_t kNaNSymbol = 15;
constexpr int32_t kAutomaticMinimumGrouping = -2;
constexpr u32 kMinimumNumberVersion = 48;
constexpr u32 kMinimumDateVersion = 49;
constexpr u32 kCompleteNumberVersion = 49;
constexpr u32 kCurrentNotANumberVersion = 50;
constexpr double kExactDecimalLimit = 1e15;
constexpr int32_t kMatchHourFieldLength = 1 << 11;
constexpr int32_t kNumberFields = 11;
constexpr double kEarliestDate = -8.64e15;

struct NotANumberWord {
    const char* locale;
    const UChar* word;
};

constexpr NotANumberWord kCurrentNotANumberWords[] = {
    { "am", u"በቁጥር\u00a0ሊገለጽ\u00a0የማይችል" },
    { "ar", u"ليس\u00a0رقمًا" },
    { "dz", u"ཨང་མད" },
    { "ga", u"Nuimh" },
    { "gu", u"NaN" },
    { "hy", u"ՈչԹ" },
    { "is", u"NaN" },
    { "ja", u"NaN" },
    { "ka", u"არ\u00a0არის\u00a0რიცხვი" },
    { "kk", u"сан\u00a0емес" },
    { "kn", u"NaN" },
    { "ky", u"сан\u00a0эмес" },
    { "lo", u"ບໍ່\u200bແມ່ນ\u200bໂຕ\u200bເລກ" },
    { "lt", u"NaN" },
    { "lv", u"NS" },
    { "mr", u"NaN" },
    { "ru", u"не\u00a0число" },
    { "so", u"MaL" },
    { "sv", u"NaN" },
    { "ta", u"NaN" },
    { "tk", u"san\u00a0däl" },
    { "to", u"TF" },
    { "uk", u"NaN" },
    { "uz_Cyrl", u"ҳақиқий\u00a0сон\u00a0эмас" },
    { "uz", u"son\u00a0emas" },
};

struct Library {
    decltype(&u_getVersion) getVersion { nullptr };
    decltype(&unum_open) numberOpen { nullptr };
    decltype(&unum_close) numberClose { nullptr };
    decltype(&unum_setAttribute) numberSetAttribute { nullptr };
    decltype(&unum_setTextAttribute) numberSetText { nullptr };
    decltype(&unum_formatDouble) numberFormat { nullptr };
    decltype(&unum_formatDecimal) numberFormatDecimal { nullptr };
    decltype(&unum_getSymbol) numberSymbol { nullptr };
    decltype(&unum_setSymbol) numberSetSymbol { nullptr };
    decltype(&unum_countAvailable) numberCount { nullptr };
    decltype(&unum_getAvailable) numberAvailable { nullptr };
    decltype(&ucurr_getDefaultFractionDigits) currencyDigits { nullptr };
    decltype(&unumsys_open) systemOpen { nullptr };
    decltype(&unumsys_close) systemClose { nullptr };
    decltype(&unumsys_getName) systemName { nullptr };
    decltype(&udat_open) dateOpen { nullptr };
    decltype(&udat_close) dateClose { nullptr };
    decltype(&udat_format) dateFormat { nullptr };
    decltype(&udat_toPattern) datePattern { nullptr };
    decltype(&udat_setCalendar) dateSetCalendar { nullptr };
    decltype(&udat_countAvailable) dateCount { nullptr };
    decltype(&udat_getAvailable) dateAvailable { nullptr };
    decltype(&ucal_open) calendarOpen { nullptr };
    decltype(&ucal_close) calendarClose { nullptr };
    decltype(&ucal_setGregorianChange) calendarGregorianChange { nullptr };
    decltype(&ucal_getType) calendarType { nullptr };
    decltype(&ucal_openTimeZones) zonesOpen { nullptr };
    decltype(&uenum_unext) enumerationNext { nullptr };
    decltype(&uenum_close) enumerationClose { nullptr };
    decltype(&udatpg_open) generatorOpen { nullptr };
    decltype(&udatpg_close) generatorClose { nullptr };
    decltype(&udatpg_getBestPatternWithOptions) generatorBestPattern { nullptr };
    decltype(&ubrk_open) breaksOpen { nullptr };
    decltype(&ubrk_close) breaksClose { nullptr };
    decltype(&ubrk_next) breaksNext { nullptr };
    decltype(&ubrk_getRuleStatus) breaksStatus { nullptr };
    u32 version { 0 };
    bool breaks { false };
    bool numberingSystems { false };
    bool numbers { false };
    bool dates { false };
};

Library library;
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
    if (!handle || !resolve(handle, "u_getVersion", library.getVersion))
        return;
    library.breaks = resolve(handle, "ubrk_open", library.breaksOpen) && resolve(handle, "ubrk_close", library.breaksClose)
        && resolve(handle, "ubrk_next", library.breaksNext) && resolve(handle, "ubrk_getRuleStatus", library.breaksStatus);
    library.numbers = resolve(handle, "unum_open", library.numberOpen) && resolve(handle, "unum_close", library.numberClose)
        && resolve(handle, "unum_setAttribute", library.numberSetAttribute) && resolve(handle, "unum_setTextAttribute", library.numberSetText)
        && resolve(handle, "unum_formatDouble", library.numberFormat) && resolve(handle, "unum_formatDecimal", library.numberFormatDecimal)
        && resolve(handle, "unum_getSymbol", library.numberSymbol) && resolve(handle, "unum_setSymbol", library.numberSetSymbol)
        && resolve(handle, "unum_countAvailable", library.numberCount)
        && resolve(handle, "unum_getAvailable", library.numberAvailable) && resolve(handle, "ucurr_getDefaultFractionDigits", library.currencyDigits);
    library.numberingSystems = resolve(handle, "unumsys_open", library.systemOpen) && resolve(handle, "unumsys_close", library.systemClose)
        && resolve(handle, "unumsys_getName", library.systemName);
    library.dates = resolve(handle, "udat_open", library.dateOpen) && resolve(handle, "udat_close", library.dateClose)
        && resolve(handle, "udat_format", library.dateFormat) && resolve(handle, "udat_toPattern", library.datePattern)
        && resolve(handle, "udat_setCalendar", library.dateSetCalendar) && resolve(handle, "udat_countAvailable", library.dateCount)
        && resolve(handle, "udat_getAvailable", library.dateAvailable) && resolve(handle, "ucal_open", library.calendarOpen)
        && resolve(handle, "ucal_close", library.calendarClose) && resolve(handle, "ucal_setGregorianChange", library.calendarGregorianChange)
        && resolve(handle, "ucal_getType", library.calendarType)
        && resolve(handle, "ucal_openTimeZones", library.zonesOpen) && resolve(handle, "uenum_unext", library.enumerationNext)
        && resolve(handle, "uenum_close", library.enumerationClose) && resolve(handle, "udatpg_open", library.generatorOpen)
        && resolve(handle, "udatpg_close", library.generatorClose)
        && resolve(handle, "udatpg_getBestPatternWithOptions", library.generatorBestPattern);
    UVersionInfo version {};
    library.getVersion(version);
    library.version = version[0] < 10 ? version[0] * 10u + version[1] : version[0];
    library.numbers = library.numbers && library.version >= kMinimumNumberVersion;
    library.dates = library.dates && library.version >= kMinimumDateVersion;
}

#else

void load()
{
    library.getVersion = &u_getVersion;
    library.breaksOpen = &ubrk_open;
    library.breaksClose = &ubrk_close;
    library.breaksNext = &ubrk_next;
    library.breaksStatus = &ubrk_getRuleStatus;
    library.breaks = true;
    library.numberOpen = &unum_open;
    library.numberClose = &unum_close;
    library.numberSetAttribute = &unum_setAttribute;
    library.numberSetText = &unum_setTextAttribute;
    library.numberFormat = &unum_formatDouble;
    library.numberFormatDecimal = &unum_formatDecimal;
    library.numberSymbol = &unum_getSymbol;
    library.numberSetSymbol = &unum_setSymbol;
    library.numberCount = &unum_countAvailable;
    library.numberAvailable = &unum_getAvailable;
    library.currencyDigits = &ucurr_getDefaultFractionDigits;
    library.systemOpen = &unumsys_open;
    library.systemClose = &unumsys_close;
    library.systemName = &unumsys_getName;
    library.numberingSystems = true;
    library.dateOpen = &udat_open;
    library.dateClose = &udat_close;
    library.dateFormat = &udat_format;
    library.datePattern = &udat_toPattern;
    library.dateSetCalendar = &udat_setCalendar;
    library.dateCount = &udat_countAvailable;
    library.dateAvailable = &udat_getAvailable;
    library.calendarOpen = &ucal_open;
    library.calendarClose = &ucal_close;
    library.calendarGregorianChange = &ucal_setGregorianChange;
    library.calendarType = &ucal_getType;
    library.zonesOpen = &ucal_openTimeZones;
    library.enumerationNext = &uenum_unext;
    library.enumerationClose = &uenum_close;
    library.generatorOpen = &udatpg_open;
    library.generatorClose = &udatpg_close;
    library.generatorBestPattern = &udatpg_getBestPatternWithOptions;
    UVersionInfo version {};
    u_getVersion(version);
    library.version = version[0];
    library.numbers = library.version >= kMinimumNumberVersion;
    library.dates = library.version >= kMinimumDateVersion;
}

#endif

const Library& icu()
{
    pthread_once(&loading, load);
    return library;
}

bool failed(UErrorCode status)
{
    return status > 0;
}

const UChar* icuText(const u16* text)
{
    return reinterpret_cast<const UChar*>(text);
}

i32 icuLength(usize length)
{
    return length > 0x7FFFFFFFu ? 0x7FFFFFFF : static_cast<i32>(length);
}

template <typename Produce> bool produceText(Vector<u16>& result, Produce produce)
{
    result.clear();
    UErrorCode status {};
    u16 buffer[128];
    const i32 length = produce(reinterpret_cast<UChar*>(buffer), static_cast<i32>(sizeof(buffer) / sizeof(buffer[0])), &status);
    if (length < 0)
        return false;
    if (length <= static_cast<i32>(sizeof(buffer) / sizeof(buffer[0])) && !failed(status)) {
        result.append(buffer, static_cast<usize>(length));
        return true;
    }
    status = {};
    u16* storage = result.appendUninitialized(static_cast<usize>(length) + 1);
    const i32 written = produce(reinterpret_cast<UChar*>(storage), length + 1, &status);
    if (failed(status) || written != length) {
        result.clear();
        return false;
    }
    result.resize(static_cast<usize>(length));
    return true;
}

int roundingMode(NumberRounding rounding)
{
    switch (rounding) {
    case NumberRounding::Ceiling:
        return 0;
    case NumberRounding::Floor:
        return 1;
    case NumberRounding::Truncate:
        return 2;
    case NumberRounding::Expand:
        return 3;
    case NumberRounding::HalfEven:
        return 4;
    case NumberRounding::HalfTruncate:
        return 5;
    case NumberRounding::HalfExpand:
        return 6;
    case NumberRounding::HalfCeiling:
        return 9;
    case NumberRounding::HalfFloor:
        return 10;
    }
    return 6;
}

int numberStyle(NumberFormatStyle style)
{
    switch (style) {
    case NumberFormatStyle::Decimal:
        return kDecimalStyle;
    case NumberFormatStyle::Percent:
        return kPercentStyle;
    case NumberFormatStyle::CurrencySymbol:
        return kCurrencyStyle;
    case NumberFormatStyle::CurrencyCode:
        return kCurrencyCodeStyle;
    case NumberFormatStyle::CurrencyName:
        return kCurrencyNameStyle;
    case NumberFormatStyle::CurrencyAccounting:
        return kCurrencyAccountingStyle;
    }
    return kDecimalStyle;
}

bool findText(const Vector<u16>& text, i32 begin, i32 end, const Vector<u16>& needle, i32& position)
{
    const i32 length = static_cast<i32>(needle.size());
    if (!length)
        return false;
    for (i32 index = begin; index + length <= end; ++index) {
        if (!memcmp(text.data() + index, needle.data(), static_cast<usize>(length) * sizeof(u16))) {
            position = index;
            return true;
        }
    }
    return false;
}

}

class NumberFormatter {
public:
    UNumberFormat* handle { nullptr };
    Vector<u16> groupingSeparator;
    Vector<u16> monetaryGroupingSeparator;
    Vector<u16> infinity;
    Vector<u16> notANumber;
};

namespace {

template <typename Format> bool formatFields(const NumberFormatter* formatter, bool finite, Vector<u16>& result, Vector<FormatField>* fields, Format format)
{
    UFieldPosition position { -1, 0, 0 };
    if (!produceText(result, [&](UChar* buffer, i32 capacity, UErrorCode* status) { return format(buffer, capacity, &position, status); }))
        return false;
    if (!fields)
        return true;
    fields->clear();
    Vector<u16> scratch;
    for (i32 field = 0; field < kNumberFields; ++field) {
        if (field == kGroupingSeparatorField)
            continue;
        position = { field, 0, 0 };
        if (!produceText(scratch, [&](UChar* buffer, i32 capacity, UErrorCode* status) { return format(buffer, capacity, &position, status); }))
            return false;
        if (position.endIndex > position.beginIndex)
            fields->push({ field, position.beginIndex, position.endIndex });
    }
    const i32 length = static_cast<i32>(result.size());
    FormatField* integer = nullptr;
    for (FormatField& field : *fields) {
        if (field.field == kIntegerField)
            integer = &field;
    }
    if (!integer && !finite) {
        i32 begin = 0;
        const Vector<u16>* symbols[] = { &formatter->infinity, &formatter->notANumber };
        for (const Vector<u16>* symbol : symbols) {
            if (findText(result, 0, length, *symbol, begin)) {
                fields->push({ kIntegerField, begin, begin + static_cast<i32>(symbol->size()) });
                return true;
            }
        }
        return true;
    }
    if (!integer || !finite)
        return true;
    const i32 integerBegin = integer->begin;
    const i32 integerEnd = integer->end;
    const Vector<u16>* separators[] = { &formatter->groupingSeparator, &formatter->monetaryGroupingSeparator };
    i32 cursor = integerBegin;
    while (cursor < integerEnd) {
        i32 found = integerEnd;
        i32 foundLength = 0;
        for (const Vector<u16>* separator : separators) {
            i32 candidate = 0;
            if (findText(result, cursor, integerEnd, *separator, candidate) && candidate < found) {
                found = candidate;
                foundLength = static_cast<i32>(separator->size());
            }
        }
        if (!foundLength)
            break;
        fields->push({ kGroupingSeparatorField, found, found + foundLength });
        cursor = found + foundLength;
    }
    return true;
}

}

class DateFormatter {
public:
    UDateFormat* handle;
};

u32 intlVersion()
{
    return icu().version;
}

bool numberFormattingAvailable()
{
    return icu().numbers;
}

bool numberFormatSupports(const NumberFormatOptions& options)
{
    const Library& library = icu();
    if (!library.numbers)
        return false;
    if (library.version < kCompleteNumberVersion
        && (options.maximumSignificantDigits || (options.style != NumberFormatStyle::Decimal && options.style != NumberFormatStyle::Percent)))
        return false;
    if ((options.style == NumberFormatStyle::CurrencyCode || options.style == NumberFormatStyle::CurrencyName) && library.version < 49)
        return false;
    if (options.style == NumberFormatStyle::CurrencyAccounting && library.version < 53)
        return false;
    if (options.style == NumberFormatStyle::CurrencyName && library.version < 62)
        return false;
    if (options.grouping == NumberGrouping::Minimum2 && library.version < 64)
        return false;
    if ((options.rounding == NumberRounding::HalfCeiling || options.rounding == NumberRounding::HalfFloor) && library.version < 69)
        return false;
    return true;
}

usize numberLocaleCount()
{
    if (!icu().numbers)
        return 0;
    const i32 count = library.numberCount();
    return count > 0 ? static_cast<usize>(count) : 0;
}

const char* numberLocale(usize index)
{
    if (index >= numberLocaleCount())
        return nullptr;
    return library.numberAvailable(static_cast<i32>(index));
}

bool defaultNumberingSystem(const char* locale, char (&name)[16])
{
    if (!icu().numbers)
        return false;
    if (!library.numberingSystems)
        return false;
    UErrorCode status {};
    UNumberingSystem* system = library.systemOpen(locale, &status);
    if (!system || failed(status)) {
        if (system)
            library.systemClose(system);
        return false;
    }
    const char* systemName = library.systemName(system);
    const usize length = systemName ? strlen(systemName) : 0;
    const bool fits = length && length < sizeof(name);
    if (fits)
        memcpy(name, systemName, length + 1);
    library.systemClose(system);
    return fits;
}

int currencyDigits(const u16* currency)
{
    if (!icu().numbers)
        return -1;
    UErrorCode status {};
    const i32 digits = library.currencyDigits(icuText(currency), &status);
    return failed(status) ? -1 : digits;
}

static const UChar* currentNotANumberWord(const char* locale)
{
    for (const NotANumberWord& entry : kCurrentNotANumberWords) {
        const usize length = strlen(entry.locale);
        if (!strncmp(locale, entry.locale, length) && (!locale[length] || locale[length] == '_' || locale[length] == '@'))
            return entry.word;
    }
    return nullptr;
}

NumberFormatter* openNumberFormatter(const NumberFormatOptions& options)
{
    if (!numberFormatSupports(options))
        return nullptr;
    UErrorCode status {};
    UNumberFormat* handle = library.numberOpen(static_cast<UNumberFormatStyle>(numberStyle(options.style)), nullptr, 0, options.locale, nullptr, &status);
    if (!handle || failed(status)) {
        if (handle)
            library.numberClose(handle);
        return nullptr;
    }
    if (!library.numberingSystems) {
        UChar zero[4] {};
        library.numberSymbol(handle, static_cast<UNumberFormatSymbol>(kZeroDigitSymbol), zero, 4, &status);
        if (failed(status) || zero[0] != '0') {
            library.numberClose(handle);
            return nullptr;
        }
    }
    if (library.version < kCurrentNotANumberVersion) {
        if (const UChar* word = currentNotANumberWord(options.locale))
            library.numberSetSymbol(handle, static_cast<UNumberFormatSymbol>(kNaNSymbol), word, -1, &status);
    }
    if (options.currency)
        library.numberSetText(handle, static_cast<UNumberFormatTextAttribute>(kCurrencyCode), icuText(options.currency), 3, &status);
    auto set = [&](int attribute, i32 value) { library.numberSetAttribute(handle, static_cast<UNumberFormatAttribute>(attribute), value); };
    set(kMinimumIntegerDigits, options.minimumIntegerDigits);
    if (options.maximumSignificantDigits) {
        set(kSignificantDigitsUsed, 1);
        set(kMinimumSignificantDigits, options.minimumSignificantDigits);
        set(kMaximumSignificantDigits, options.maximumSignificantDigits);
    } else {
        set(kSignificantDigitsUsed, 0);
        set(kMaximumFractionDigits, options.maximumFractionDigits);
        set(kMinimumFractionDigits, options.minimumFractionDigits);
    }
    set(kGroupingUsed, options.grouping == NumberGrouping::Off ? 0 : 1);
    if (options.grouping == NumberGrouping::Auto && library.version >= 68)
        set(kMinimumGroupingDigits, kAutomaticMinimumGrouping);
    else if (options.grouping == NumberGrouping::Always && library.version >= 64)
        set(kMinimumGroupingDigits, 1);
    else if (options.grouping == NumberGrouping::Minimum2)
        set(kMinimumGroupingDigits, 2);
    set(kRoundingMode, roundingMode(options.rounding));
    if (failed(status)) {
        library.numberClose(handle);
        return nullptr;
    }
    auto* formatter = constructAt<NumberFormatter>(memory::allocate(Pool::Base, sizeof(NumberFormatter)));
    formatter->handle = handle;
    auto symbol = [&](int name, Vector<u16>& value) {
        return produceText(value, [&](UChar* buffer, i32 capacity, UErrorCode* result) {
            return library.numberSymbol(handle, static_cast<UNumberFormatSymbol>(name), buffer, capacity, result);
        });
    };
    if (!symbol(kGroupingSeparatorSymbol, formatter->groupingSeparator) || !symbol(kMonetaryGroupingSeparatorSymbol, formatter->monetaryGroupingSeparator)
        || !symbol(kInfinitySymbol, formatter->infinity) || !symbol(kNaNSymbol, formatter->notANumber)) {
        closeNumberFormatter(formatter);
        return nullptr;
    }
    return formatter;
}

void closeNumberFormatter(NumberFormatter* formatter)
{
    if (!formatter)
        return;
    library.numberClose(formatter->handle);
    destroyAt(formatter);
    memory::deallocate(Pool::Base, formatter, sizeof(NumberFormatter));
}

bool formatNumber(const NumberFormatter* formatter, double value, Vector<u16>& result, Vector<FormatField>* fields)
{
    const bool finite = value == value && value - value == 0;
    if (finite && library.version < kCompleteNumberVersion && (value >= kExactDecimalLimit || value <= -kExactDecimalLimit)) {
        char digits[32];
        int length = 0;
        for (int precision = 15; precision <= 17; ++precision) {
            length = snprintf(digits, sizeof(digits), "%.*e", precision - 1, value);
            if (strtod(digits, nullptr) == value)
                break;
        }
        return formatDecimal(formatter, digits, static_cast<usize>(length), result, fields);
    }
    return formatFields(formatter, finite, result, fields, [&](UChar* buffer, i32 capacity, UFieldPosition* position, UErrorCode* status) {
        return library.numberFormat(formatter->handle, value, buffer, capacity, position, status);
    });
}

bool formatDecimal(const NumberFormatter* formatter, const char* digits, usize length, Vector<u16>& result, Vector<FormatField>* fields)
{
    return formatFields(formatter, true, result, fields, [&](UChar* buffer, i32 capacity, UFieldPosition* position, UErrorCode* status) {
        return library.numberFormatDecimal(formatter->handle, digits, icuLength(length), buffer, capacity, position, status);
    });
}

bool dateFormattingAvailable()
{
    return icu().dates;
}

usize dateLocaleCount()
{
    if (!icu().dates)
        return 0;
    const i32 count = library.dateCount();
    return count > 0 ? static_cast<usize>(count) : 0;
}

const char* dateLocale(usize index)
{
    if (index >= dateLocaleCount())
        return nullptr;
    return library.dateAvailable(static_cast<i32>(index));
}

bool defaultCalendar(const char* locale, char (&name)[32])
{
    if (!icu().dates)
        return false;
    UErrorCode status {};
    UCalendar* calendar = library.calendarOpen(u"UTC", 3, locale, static_cast<UCalendarType>(kTraditionalCalendar), &status);
    if (!calendar || failed(status)) {
        if (calendar)
            library.calendarClose(calendar);
        return false;
    }
    const char* type = library.calendarType(calendar, &status);
    const usize length = type && !failed(status) ? strlen(type) : 0;
    const bool fits = length && length < sizeof(name);
    if (fits)
        memcpy(name, type, length + 1);
    library.calendarClose(calendar);
    return fits;
}

bool bestDatePattern(const char* locale, const u16* skeleton, usize length, Vector<u16>& pattern)
{
    if (!icu().dates)
        return false;
    UErrorCode status {};
    UDateTimePatternGenerator* generator = library.generatorOpen(locale, &status);
    if (!generator || failed(status)) {
        if (generator)
            library.generatorClose(generator);
        return false;
    }
    const bool produced = produceText(pattern, [&](UChar* buffer, i32 capacity, UErrorCode* result) {
        return library.generatorBestPattern(generator, icuText(skeleton), icuLength(length),
            static_cast<UDateTimePatternMatchOptions>(kMatchHourFieldLength), buffer, capacity, result);
    });
    library.generatorClose(generator);
    return produced;
}

bool styleDatePattern(const char* locale, int dateStyle, int timeStyle, Vector<u16>& pattern)
{
    if (!icu().dates)
        return false;
    UErrorCode status {};
    UDateFormat* format = library.dateOpen(static_cast<UDateFormatStyle>(timeStyle < 0 ? kNoDateStyle : timeStyle),
        static_cast<UDateFormatStyle>(dateStyle < 0 ? kNoDateStyle : dateStyle), locale, u"UTC", 3, nullptr, 0, &status);
    if (!format || failed(status)) {
        if (format)
            library.dateClose(format);
        return false;
    }
    const bool produced = produceText(pattern, [&](UChar* buffer, i32 capacity, UErrorCode* result) {
        return library.datePattern(format, 0, buffer, capacity, result);
    });
    library.dateClose(format);
    return produced;
}

bool timeZoneIdentifier(const u16* name, usize length, Vector<u16>& identifier)
{
    if (!icu().dates)
        return false;
    UErrorCode status {};
    UEnumeration* zones = library.zonesOpen(&status);
    if (!zones || failed(status)) {
        if (zones)
            library.enumerationClose(zones);
        return false;
    }
    auto lower = [](u16 character) { return character >= 'A' && character <= 'Z' ? static_cast<u16>(character + 32) : character; };
    bool found = false;
    for (;;) {
        i32 zoneLength = 0;
        const UChar* zone = library.enumerationNext(zones, &zoneLength, &status);
        if (!zone || failed(status))
            break;
        if (static_cast<usize>(zoneLength) != length)
            continue;
        const u16* candidate = reinterpret_cast<const u16*>(zone);
        usize index = 0;
        while (index < length && lower(candidate[index]) == lower(name[index]))
            ++index;
        if (index == length) {
            identifier.clear();
            identifier.append(candidate, length);
            found = true;
            break;
        }
    }
    library.enumerationClose(zones);
    return found;
}

DateFormatter* openDateFormatter(const char* locale, const u16* pattern, usize patternLength, const u16* timeZone, usize timeZoneLength)
{
    if (!icu().dates)
        return nullptr;
    UErrorCode status {};
    UDateFormat* handle = library.dateOpen(static_cast<UDateFormatStyle>(kPatternStyle), static_cast<UDateFormatStyle>(kPatternStyle), locale,
        icuText(timeZone), icuLength(timeZoneLength), icuText(pattern), icuLength(patternLength), &status);
    if (!handle || failed(status)) {
        if (handle)
            library.dateClose(handle);
        return nullptr;
    }
    UCalendar* calendar = library.calendarOpen(icuText(timeZone), icuLength(timeZoneLength), locale, static_cast<UCalendarType>(kGregorianCalendar), &status);
    if (calendar) {
        library.calendarGregorianChange(calendar, kEarliestDate, &status);
        if (!failed(status))
            library.dateSetCalendar(handle, calendar);
        library.calendarClose(calendar);
    }
    if (failed(status)) {
        library.dateClose(handle);
        return nullptr;
    }
    auto* formatter = static_cast<DateFormatter*>(memory::allocate(Pool::Base, sizeof(DateFormatter)));
    formatter->handle = handle;
    return formatter;
}

void closeDateFormatter(DateFormatter* formatter)
{
    if (!formatter)
        return;
    library.dateClose(formatter->handle);
    memory::deallocate(Pool::Base, formatter, sizeof(DateFormatter));
}

bool formatDate(const DateFormatter* formatter, double time, Vector<u16>& result, const i32* fields, usize fieldCount, Vector<FormatField>* positions)
{
    UFieldPosition position { -1, 0, 0 };
    auto format = [&](UChar* buffer, i32 capacity, UErrorCode* status) {
        return library.dateFormat(formatter->handle, time, buffer, capacity, &position, status);
    };
    if (!produceText(result, format))
        return false;
    if (!positions)
        return true;
    positions->clear();
    Vector<u16> scratch;
    for (usize index = 0; index < fieldCount; ++index) {
        position = { fields[index], 0, 0 };
        if (!produceText(scratch, format))
            return false;
        if (position.endIndex > position.beginIndex)
            positions->push({ fields[index], position.beginIndex, position.endIndex });
    }
    return true;
}

bool segmentText(const char* locale, bool sentences, const u16* text, usize length, Vector<u32>& segments)
{
    const Library& library = icu();
    if (!library.breaks || length > INT32_MAX / 2)
        return false;
    UErrorCode status {};
    auto* iterator = library.breaksOpen(static_cast<UBreakIteratorType>(sentences ? kSentenceIterator : kWordIterator), locale, icuText(text), static_cast<int32_t>(length), &status);
    if (!iterator || failed(status)) {
        if (iterator)
            library.breaksClose(iterator);
        return false;
    }
    for (int32_t end = library.breaksNext(iterator); end > 0; end = library.breaksNext(iterator))
        segments.push(static_cast<u32>(end) << 1 | (!sentences && library.breaksStatus(iterator) >= kWordWithoutLetters ? 1 : 0));
    library.breaksClose(iterator);
    return true;
}

#else

u32 intlVersion()
{
    return 0;
}

bool numberFormattingAvailable()
{
    return false;
}

bool numberFormatSupports(const NumberFormatOptions&)
{
    return false;
}

usize numberLocaleCount()
{
    return 0;
}

const char* numberLocale(usize)
{
    return nullptr;
}

bool defaultNumberingSystem(const char*, char (&)[16])
{
    return false;
}

int currencyDigits(const u16*)
{
    return -1;
}

NumberFormatter* openNumberFormatter(const NumberFormatOptions&)
{
    return nullptr;
}

void closeNumberFormatter(NumberFormatter*)
{
}

bool formatNumber(const NumberFormatter*, double, Vector<u16>&, Vector<FormatField>*)
{
    return false;
}

bool formatDecimal(const NumberFormatter*, const char*, usize, Vector<u16>&, Vector<FormatField>*)
{
    return false;
}

bool dateFormattingAvailable()
{
    return false;
}

usize dateLocaleCount()
{
    return 0;
}

const char* dateLocale(usize)
{
    return nullptr;
}

bool bestDatePattern(const char*, const u16*, usize, Vector<u16>&)
{
    return false;
}

bool defaultCalendar(const char*, char (&)[32])
{
    return false;
}

bool styleDatePattern(const char*, int, int, Vector<u16>&)
{
    return false;
}

bool timeZoneIdentifier(const u16*, usize, Vector<u16>&)
{
    return false;
}

DateFormatter* openDateFormatter(const char*, const u16*, usize, const u16*, usize)
{
    return nullptr;
}

void closeDateFormatter(DateFormatter*)
{
}

bool formatDate(const DateFormatter*, double, Vector<u16>&, const i32*, usize, Vector<FormatField>*)
{
    return false;
}

bool segmentText(const char*, bool, const u16*, usize, Vector<u32>&)
{
    return false;
}

#endif

}
