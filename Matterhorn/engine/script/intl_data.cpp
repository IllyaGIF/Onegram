#include "script/intl_data.h"

#include "platform/clock.h"
#include "platform/collation.h"
#include "platform/intl_format.h"
#include "platform/trace.h"
#include "text/segmentation.h"
#include "text/utf16.h"

#include <string.h>

namespace mh::script {

namespace {

struct Bundle {
    const char* name;
    const char* source;
};

constexpr Bundle kBundles[] = {
#include "intl/intl.inc"
};

bool utf16Text(js::Context* context, js::Value value, Vector<u16>& output)
{
    size_t length = 0;
    const uint16_t* data = js::toCStringUtf16(context, &length, value);
    if (!data)
        return false;
    output.append(data, length);
    js::freeCStringUtf16(context, data);
    return true;
}

bool needsDictionary(const u16* text, usize length)
{
    for (usize index = 0; index < length;) {
        const u32 code = text::codePointAt(text, length, index, index);
        if (code < 0x0e00)
            continue;
        const auto line = text::lineBreakClass(code);
        if (line == text::LineBreakClass::SA || (line == text::LineBreakClass::ID && text::wordBreak(code) == text::WordBreak::XX && !text::isExtendedPictographic(code)))
            return true;
    }
    return false;
}

js::Value textSegments(js::Context* context, int count, js::Value* arguments)
{
    Vector<u16> source;
    Vector<char> locale;
    u32 kind = 0;
    if (count < 4)
        return js::throwTypeError(context, "Missing segmentation argument");
    if (!utf16Text(context, arguments[1], source) || js::toUint32(context, &kind, arguments[2]) < 0 || !js::appendText(context, arguments[3], locale))
        return js::kException;
    locale.push('\0');
    Vector<u32> segments;
    const u16* text = source.data();
    const usize length = source.size();
    if (kind == 0) {
        text::GraphemeBreaker breaker;
        for (usize index = 0; index < length;) {
            const usize at = index;
            if (breaker.boundaryBefore(text::codePointAt(text, length, at, index)) && at)
                segments.push(static_cast<u32>(at) << 1);
        }
        if (length)
            segments.push(static_cast<u32>(length) << 1);
    } else if (kind == 2 || needsDictionary(text, length)) {
        if (!platform::segmentText(locale.data(), kind == 2, text, length, segments))
            return js::throwRangeError(context, "Unable to segment text for this locale");
    } else {
        text::WordBreaker breaker(text, length, 0);
        usize start = 0;
        usize end;
        while (breaker.next(end)) {
            bool word = false;
            while (start < end && !word) {
                const auto value = text::wordBreak(text::codePointAt(text, length, start, start));
                word = value == text::WordBreak::LE || value == text::WordBreak::HL || value == text::WordBreak::NU || value == text::WordBreak::KA;
            }
            segments.push(static_cast<u32>(end) << 1 | (word ? 1 : 0));
            start = end;
        }
    }
    return js::newArrayBufferCopy(context, reinterpret_cast<const u8*>(segments.data()), segments.size() * sizeof(u32));
}

js::Value utf16String(js::Context* context, const Vector<u16>& text)
{
    return js::newStringUtf16(context, text.data(), text.size());
}

js::Value formattedText(js::Context* context, const Vector<u16>& text, const Vector<platform::FormatField>* fields)
{
    js::Value string = utf16String(context, text);
    if (!fields || js::isException(string))
        return string;
    js::Value result = js::newArray(context);
    if (js::isException(result))
        return result;
    u32 slot = 0;
    if (js::setElement(context, result, slot++, string) < 0)
        return js::kException;
    for (const platform::FormatField& field : *fields) {
        const i32 values[] = { field.field, field.begin, field.end };
        for (i32 value : values) {
            if (js::setElement(context, result, slot++, js::newInt32(context, value)) < 0)
                return js::kException;
        }
    }
    return result;
}

}

IntlCache::~IntlCache()
{
    for (const Collator& cached : collators)
        platform::closeCollator(cached.collator);
    for (const NumberFormatter& cached : numberFormatters)
        platform::closeNumberFormatter(cached.formatter);
    for (const DateFormatter& cached : dateFormatters)
        platform::closeDateFormatter(cached.formatter);
}

js::Value intlData(js::Context* context, IntlCache& cache, IntlOperation operation, u32 navigation, int count, js::Value* arguments)
{
    js::Value first = count ? arguments[0] : js::kUndefined;
    switch (operation) {
    case IntlOperation::Install: {
        u32 index;
        if (js::toUint32(context, &index, first) < 0)
            return js::kException;
        if (index >= sizeof(kBundles) / sizeof(kBundles[0]))
            return js::throwRangeError(context, "Invalid Intl bundle");
        if (count < 3 || !js::isFunction(context, arguments[1]) || !js::isObject(arguments[2]))
            return js::throwTypeError(context, "Intl registry is required");
        const Bundle& bundle = kBundles[index];
        platform::trace::Scope timing("js.intl.load", navigation, StringView::fromCString(bundle.name));
        const u64 evaluateStart = platform::monotonicMicroseconds();
        js::Value install = js::evaluate(context, bundle.source, strlen(bundle.source), bundle.name, true);
        if (js::isException(install))
            return install;
        const u64 installStart = platform::monotonicMicroseconds();
        if (!js::isFunction(context, install))
            return js::throwTypeError(context, "Invalid Intl bundle");
        js::Value result = js::call(context, install, js::kUndefined, 2, &arguments[1]);
        platform::trace::event("js.intl.phases", navigation, "bundle=%s evaluate_ms=%.1f install_ms=%.1f",
            bundle.name, (installStart - evaluateStart) / 1000.0, (platform::monotonicMicroseconds() - installStart) / 1000.0);
        return result;
    }
    case IntlOperation::PrivateKey: {
        const char* description = js::toCString(context, first);
        if (!description)
            return js::kException;
        js::Value key = js::newPrivateSymbol(context, description);
        js::freeCString(context, description);
        return key;
    }
    case IntlOperation::CollatorLocales: {
        if (!platform::collationAvailable())
            return js::kNull;
        js::Value result = js::newArray(context);
        const usize total = platform::collationLocaleCount();
        u32 stored = 0;
        for (usize index = 0; index < total; ++index) {
            if (const char* locale = platform::collationLocale(index))
                js::setElement(context, result, stored++, js::newString(context, locale));
        }
        return result;
    }
    case IntlOperation::Collator: {
        if (count < 6)
            return js::throwTypeError(context, "Invalid collator options");
        Vector<char> key;
        if (!js::appendText(context, first, key))
            return js::kException;
        u32 settings[5];
        for (u32 index = 0; index < 5; ++index) {
            if (js::toUint32(context, &settings[index], arguments[index + 1]) < 0)
                return js::kException;
        }
        if (settings[0] > 2 || settings[4] > 2)
            return js::throwRangeError(context, "Invalid collator options");
        const usize localeLength = key.size();
        key.push('\0');
        for (u32 setting : settings)
            key.push(static_cast<char>('0' + setting));
        for (usize index = 0; index < cache.collators.size(); ++index) {
            if (cache.collators[index].key.size() == key.size() && !memcmp(cache.collators[index].key.data(), key.data(), key.size()))
                return js::newUint32(context, static_cast<u32>(index));
        }
        platform::CollationOptions options;
        options.locale = key.data();
        options.strength = static_cast<platform::CollationStrength>(settings[0]);
        options.caseLevel = settings[1] != 0;
        options.ignorePunctuation = settings[2] != 0;
        options.numeric = settings[3] != 0;
        options.caseFirst = static_cast<platform::CollationCaseFirst>(settings[4]);
        if (strlen(key.data()) != localeLength)
            return js::throwRangeError(context, "Invalid collator locale");
        platform::Collator* collator = platform::openCollator(options);
        if (!collator)
            return js::kNull;
        cache.collators.push(IntlCache::Collator { move(key), collator });
        return js::newUint32(context, static_cast<u32>(cache.collators.size() - 1));
    }
    case IntlOperation::CollatorCompare: {
        u32 index;
        if (count < 3 || js::toUint32(context, &index, first) < 0)
            return js::kException;
        if (index >= cache.collators.size())
            return js::throwRangeError(context, "Invalid collator");
        size_t firstLength = 0;
        size_t secondLength = 0;
        const uint16_t* firstText = js::toCStringUtf16(context, &firstLength, arguments[1]);
        if (!firstText)
            return js::kException;
        const uint16_t* secondText = js::toCStringUtf16(context, &secondLength, arguments[2]);
        if (!secondText) {
            js::freeCStringUtf16(context, firstText);
            return js::kException;
        }
        const int order = platform::compareCollated(cache.collators[index].collator, firstText, firstLength, secondText, secondLength);
        js::freeCStringUtf16(context, firstText);
        js::freeCStringUtf16(context, secondText);
        return js::newInt32(context, order < 0 ? -1 : order > 0 ? 1 : 0);
    }
    case IntlOperation::Data: {
        u32 command = 0;
        if (js::toUint32(context, &command, first) < 0)
            return js::kException;
        if (command == 0 || command == 1) {
            const bool numbers = command == 0;
            if (numbers ? !platform::numberFormattingAvailable() : !platform::dateFormattingAvailable())
                return js::kNull;
            js::Value result = js::newArray(context);
            if (js::isException(result))
                return result;
            const usize total = numbers ? platform::numberLocaleCount() : platform::dateLocaleCount();
            u32 stored = 0;
            for (usize index = 0; index < total; ++index) {
                const char* locale = numbers ? platform::numberLocale(index) : platform::dateLocale(index);
                if (locale && js::setElement(context, result, stored++, js::newString(context, locale)) < 0)
                    return js::kException;
            }
            return result;
        }
        if (command == 7)
            return js::newUint32(context, platform::intlVersion());
        if (command == 9)
            return textSegments(context, count, arguments);
        if (count < 2)
            return js::throwTypeError(context, "Missing Intl data argument");
        if (command == 3) {
            Vector<u16> currency;
            if (!utf16Text(context, arguments[1], currency))
                return js::kException;
            currency.push(0);
            return js::newInt32(context, currency.size() == 4 ? platform::currencyDigits(currency.data()) : -1);
        }
        if (command == 6) {
            Vector<u16> name;
            Vector<u16> identifier;
            if (!utf16Text(context, arguments[1], name))
                return js::kException;
            return platform::timeZoneIdentifier(name.data(), name.size(), identifier) ? utf16String(context, identifier) : js::kNull;
        }
        Vector<char> locale;
        if (!js::appendText(context, arguments[1], locale))
            return js::kException;
        locale.push('\0');
        if (command == 2) {
            char name[16];
            return platform::defaultNumberingSystem(locale.data(), name) ? js::newString(context, name) : js::kNull;
        }
        if (command == 8) {
            char name[32];
            return platform::defaultCalendar(locale.data(), name) ? js::newString(context, name) : js::kNull;
        }
        Vector<u16> pattern;
        if (command == 4) {
            Vector<u16> skeleton;
            if (count < 3)
                return js::throwTypeError(context, "Missing date skeleton");
            if (!utf16Text(context, arguments[2], skeleton))
                return js::kException;
            return platform::bestDatePattern(locale.data(), skeleton.data(), skeleton.size(), pattern) ? utf16String(context, pattern) : js::kNull;
        }
        if (command == 5) {
            i32 dateStyle = -1;
            i32 timeStyle = -1;
            if (count < 4 || js::toInt32(context, &dateStyle, arguments[2]) < 0 || js::toInt32(context, &timeStyle, arguments[3]) < 0)
                return js::kException;
            if (dateStyle < -1 || dateStyle > 3 || timeStyle < -1 || timeStyle > 3)
                return js::throwRangeError(context, "Invalid date style");
            return platform::styleDatePattern(locale.data(), dateStyle, timeStyle, pattern) ? utf16String(context, pattern) : js::kNull;
        }
        return js::throwRangeError(context, "Invalid Intl data request");
    }
    case IntlOperation::NumberFormat: {
        if (count < 10)
            return js::throwTypeError(context, "Invalid number format options");
        Vector<char> key;
        if (!js::appendText(context, first, key))
            return js::kException;
        const usize localeLength = key.size();
        Vector<u16> currency;
        if (!js::isUndefined(arguments[2]) && !utf16Text(context, arguments[2], currency))
            return js::kException;
        const int settingArguments[] = { 1, 3, 4, 5, 6, 7, 8, 9 };
        const u32 limits[] = { 5, 21, 100, 100, 21, 21, 3, 8 };
        u32 settings[8];
        for (usize index = 0; index < 8; ++index) {
            if (js::toUint32(context, &settings[index], arguments[settingArguments[index]]) < 0)
                return js::kException;
            if (settings[index] > limits[index])
                return js::throwRangeError(context, "Invalid number format options");
        }
        if (!currency.isEmpty() && currency.size() != 3)
            return js::throwRangeError(context, "Invalid currency code");
        key.push('\0');
        if (strlen(key.data()) != localeLength)
            return js::throwRangeError(context, "Invalid number format locale");
        for (u16 character : currency) {
            if (character < 'A' || character > 'Z')
                return js::throwRangeError(context, "Invalid currency code");
            key.push(static_cast<char>(character));
        }
        key.push('\0');
        for (u32 setting : settings)
            key.push(static_cast<char>(setting));
        for (usize index = 0; index < cache.numberFormatters.size(); ++index) {
            if (cache.numberFormatters[index].key.size() == key.size() && !memcmp(cache.numberFormatters[index].key.data(), key.data(), key.size()))
                return js::newUint32(context, static_cast<u32>(index));
        }
        currency.push(0);
        platform::NumberFormatOptions options;
        options.locale = key.data();
        options.currency = currency.size() == 4 ? currency.data() : nullptr;
        options.style = static_cast<platform::NumberFormatStyle>(settings[0]);
        options.minimumIntegerDigits = static_cast<u8>(settings[1]);
        options.minimumFractionDigits = static_cast<u8>(settings[2]);
        options.maximumFractionDigits = static_cast<u8>(settings[3]);
        options.minimumSignificantDigits = static_cast<u8>(settings[4]);
        options.maximumSignificantDigits = static_cast<u8>(settings[5]);
        options.grouping = static_cast<platform::NumberGrouping>(settings[6]);
        options.rounding = static_cast<platform::NumberRounding>(settings[7]);
        platform::NumberFormatter* formatter = platform::openNumberFormatter(options);
        if (!formatter)
            return js::kNull;
        cache.numberFormatters.push(IntlCache::NumberFormatter { move(key), formatter });
        return js::newUint32(context, static_cast<u32>(cache.numberFormatters.size() - 1));
    }
    case IntlOperation::FormatNumber: {
        u32 index;
        if (count < 2)
            return js::throwTypeError(context, "Missing number");
        if (js::toUint32(context, &index, first) < 0)
            return js::kException;
        if (index >= cache.numberFormatters.size())
            return js::throwRangeError(context, "Invalid number formatter");
        const platform::NumberFormatter* formatter = cache.numberFormatters[index].formatter;
        const bool parts = count > 2 && js::toBool(context, arguments[2]) > 0;
        Vector<u16> output;
        Vector<platform::FormatField> fields;
        bool formatted;
        if (js::isString(arguments[1])) {
            Vector<char> digits;
            if (!js::appendText(context, arguments[1], digits))
                return js::kException;
            formatted = platform::formatDecimal(formatter, digits.data(), digits.size(), output, parts ? &fields : nullptr);
        } else {
            double value = 0;
            if (js::toFloat64(context, &value, arguments[1]) < 0)
                return js::kException;
            formatted = platform::formatNumber(formatter, value, output, parts ? &fields : nullptr);
        }
        if (!formatted)
            return js::throwRangeError(context, "Unable to format the number");
        return formattedText(context, output, parts ? &fields : nullptr);
    }
    case IntlOperation::DateFormat: {
        if (count < 3)
            return js::throwTypeError(context, "Invalid date format options");
        Vector<char> key;
        Vector<u16> pattern;
        Vector<u16> zone;
        if (!js::appendText(context, first, key) || !utf16Text(context, arguments[1], pattern) || !utf16Text(context, arguments[2], zone))
            return js::kException;
        const usize localeLength = key.size();
        key.push('\0');
        if (strlen(key.data()) != localeLength)
            return js::throwRangeError(context, "Invalid date format locale");
        const Vector<u16>* parts[] = { &pattern, &zone };
        for (const Vector<u16>* part : parts) {
            const u32 length = static_cast<u32>(part->size());
            key.append(reinterpret_cast<const char*>(&length), sizeof(length));
            key.append(reinterpret_cast<const char*>(part->data()), part->size() * sizeof(u16));
        }
        for (usize index = 0; index < cache.dateFormatters.size(); ++index) {
            if (cache.dateFormatters[index].key.size() == key.size() && !memcmp(cache.dateFormatters[index].key.data(), key.data(), key.size()))
                return js::newUint32(context, static_cast<u32>(index));
        }
        platform::DateFormatter* formatter = platform::openDateFormatter(key.data(), pattern.data(), pattern.size(), zone.data(), zone.size());
        if (!formatter)
            return js::kNull;
        cache.dateFormatters.push(IntlCache::DateFormatter { move(key), formatter });
        return js::newUint32(context, static_cast<u32>(cache.dateFormatters.size() - 1));
    }
    case IntlOperation::FormatDate: {
        u32 index;
        double time = 0;
        if (count < 2)
            return js::throwTypeError(context, "Missing date");
        if (js::toUint32(context, &index, first) < 0 || js::toFloat64(context, &time, arguments[1]) < 0)
            return js::kException;
        if (index >= cache.dateFormatters.size())
            return js::throwRangeError(context, "Invalid date formatter");
        Vector<i32> requested;
        const bool parts = count > 2 && !js::isUndefined(arguments[2]);
        if (parts) {
            int64_t length = 0;
            if (js::length(context, arguments[2], &length) < 0)
                return js::kException;
            for (int64_t position = 0; position < length && position < 64; ++position) {
                js::Value value = js::element(context, arguments[2], static_cast<u32>(position));
                i32 field = 0;
                const int converted = js::toInt32(context, &field, value);
                if (converted < 0)
                    return js::kException;
                requested.push(field);
            }
        }
        Vector<u16> output;
        Vector<platform::FormatField> fields;
        if (!platform::formatDate(cache.dateFormatters[index].formatter, time, output, requested.data(), requested.size(), parts ? &fields : nullptr))
            return js::throwRangeError(context, "Unable to format the date");
        return formattedText(context, output, parts ? &fields : nullptr);
    }
    case IntlOperation::TimeZone: {
        char zone[128];
        return platform::systemTimeZone(zone, sizeof(zone)) ? js::newString(context, zone) : js::kNull;
    }
    }
    return js::kUndefined;
}

}
