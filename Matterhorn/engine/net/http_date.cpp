#include "net/http_date.h"

namespace mh::net {

namespace {

bool isDelimiter(char c)
{
    u8 b = static_cast<u8>(c);
    return b == 0x09 || (b >= 0x20 && b <= 0x2f) || (b >= 0x3b && b <= 0x40) || (b >= 0x5b && b <= 0x60) || (b >= 0x7b && b <= 0x7e);
}

bool parseDigits(StringView token, usize minimum, usize maximum, u32& value, usize& consumed)
{
    usize count = 0;
    value = 0;
    while (count < token.length() && count < maximum && isAsciiDigit(token[count])) {
        value = value * 10 + static_cast<u32>(token[count] - '0');
        ++count;
    }
    if (count < minimum)
        return false;
    if (count < token.length() && isAsciiDigit(token[count]))
        return false;
    consumed = count;
    return true;
}

bool parseTime(StringView token, u32& hour, u32& minute, u32& second)
{
    u32 parts[3];
    usize offset = 0;
    for (int index = 0; index < 3; ++index) {
        usize consumed;
        if (!parseDigits(token.substring(offset), 1, 2, parts[index], consumed))
            return false;
        offset += consumed;
        if (index < 2) {
            if (offset >= token.length() || token[offset] != ':')
                return false;
            ++offset;
        }
    }
    hour = parts[0];
    minute = parts[1];
    second = parts[2];
    return true;
}

int monthFromToken(StringView token)
{
    static const char kMonths[] = "janfebmaraprmayjunjulaugsepoctnovdec";
    if (token.length() < 3)
        return 0;
    for (int index = 0; index < 12; ++index) {
        if (asciiToLower(token[0]) == kMonths[index * 3] && asciiToLower(token[1]) == kMonths[index * 3 + 1] && asciiToLower(token[2]) == kMonths[index * 3 + 2])
            return index + 1;
    }
    return 0;
}

}

i64 daysFromCivil(i64 year, u32 month, u32 day)
{
    year -= month <= 2;
    i64 era = (year >= 0 ? year : year - 399) / 400;
    u32 yearOfEra = static_cast<u32>(year - era * 400);
    u32 shiftedMonth = month > 2 ? month - 3 : month + 9;
    u32 dayOfYear = (153 * shiftedMonth + 2) / 5 + day - 1;
    u32 dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear;
    return era * 146097 + static_cast<i64>(dayOfEra) - 719468;
}

bool parseHttpDate(StringView text, i64& secondsSinceEpoch)
{
    bool foundTime = false;
    bool foundDay = false;
    bool foundMonth = false;
    bool foundYear = false;
    u32 hour = 0;
    u32 minute = 0;
    u32 second = 0;
    u32 day = 0;
    u32 month = 0;
    u32 year = 0;

    usize position = 0;
    while (position < text.length()) {
        while (position < text.length() && isDelimiter(text[position]))
            ++position;
        usize start = position;
        while (position < text.length() && !isDelimiter(text[position]))
            ++position;
        StringView token = text.substring(start, position - start);
        if (token.isEmpty())
            continue;
        u32 value;
        usize consumed;
        if (!foundTime && parseTime(token, hour, minute, second)) {
            foundTime = true;
        } else if (!foundDay && parseDigits(token, 1, 2, value, consumed)) {
            day = value;
            foundDay = true;
        } else if (!foundMonth && monthFromToken(token)) {
            month = static_cast<u32>(monthFromToken(token));
            foundMonth = true;
        } else if (!foundYear && parseDigits(token, 2, 4, value, consumed)) {
            year = value;
            foundYear = true;
        }
    }
    if (!foundTime || !foundDay || !foundMonth || !foundYear)
        return false;
    if (year >= 70 && year <= 99)
        year += 1900;
    else if (year <= 69)
        year += 2000;
    if (day < 1 || day > 31 || year < 1601 || hour > 23 || minute > 59 || second > 59)
        return false;
    static const u8 kDaysInMonth[] = { 31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
    bool leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
    if (day > kDaysInMonth[month - 1] || (month == 2 && day == 29 && !leap))
        return false;
    secondsSinceEpoch = daysFromCivil(year, month, day) * 86400 + hour * 3600 + minute * 60 + second;
    return true;
}

}
