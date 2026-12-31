#pragma once

#include "base/vector.h"

namespace mh::platform {

enum class NumberFormatStyle : u8 {
    Decimal,
    Percent,
    CurrencySymbol,
    CurrencyCode,
    CurrencyName,
    CurrencyAccounting,
};

enum class NumberGrouping : u8 {
    Auto,
    Always,
    Off,
    Minimum2,
};

enum class NumberRounding : u8 {
    Ceiling,
    Floor,
    Expand,
    Truncate,
    HalfCeiling,
    HalfFloor,
    HalfExpand,
    HalfTruncate,
    HalfEven,
};

struct NumberFormatOptions {
    const char* locale { "" };
    const u16* currency { nullptr };
    NumberFormatStyle style { NumberFormatStyle::Decimal };
    NumberGrouping grouping { NumberGrouping::Auto };
    NumberRounding rounding { NumberRounding::HalfExpand };
    u8 minimumIntegerDigits { 1 };
    u8 minimumFractionDigits { 0 };
    u8 maximumFractionDigits { 3 };
    u8 minimumSignificantDigits { 0 };
    u8 maximumSignificantDigits { 0 };
};

struct FormatField {
    i32 field;
    i32 begin;
    i32 end;
};

class NumberFormatter;
class DateFormatter;

u32 intlVersion();
bool numberFormattingAvailable();
bool numberFormatSupports(const NumberFormatOptions& options);
usize numberLocaleCount();
const char* numberLocale(usize index);
bool defaultNumberingSystem(const char* locale, char (&name)[16]);
int currencyDigits(const u16* currency);
NumberFormatter* openNumberFormatter(const NumberFormatOptions& options);
void closeNumberFormatter(NumberFormatter* formatter);
bool formatNumber(const NumberFormatter* formatter, double value, Vector<u16>& result, Vector<FormatField>* fields);
bool formatDecimal(const NumberFormatter* formatter, const char* digits, usize length, Vector<u16>& result, Vector<FormatField>* fields);

bool dateFormattingAvailable();
usize dateLocaleCount();
const char* dateLocale(usize index);
bool defaultCalendar(const char* locale, char (&name)[32]);
bool bestDatePattern(const char* locale, const u16* skeleton, usize length, Vector<u16>& pattern);
bool styleDatePattern(const char* locale, int dateStyle, int timeStyle, Vector<u16>& pattern);
bool timeZoneIdentifier(const u16* name, usize length, Vector<u16>& identifier);
DateFormatter* openDateFormatter(const char* locale, const u16* pattern, usize patternLength, const u16* timeZone, usize timeZoneLength);
void closeDateFormatter(DateFormatter* formatter);
bool segmentText(const char* locale, bool sentences, const u16* text, usize length, Vector<u32>& segments);
bool formatDate(const DateFormatter* formatter, double time, Vector<u16>& result, const i32* fields, usize fieldCount, Vector<FormatField>* positions);

}
