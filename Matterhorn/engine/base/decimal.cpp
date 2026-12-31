#include "base/decimal.h"

#include <string.h>

namespace mh {

namespace {

constexpr u32 kMaximumDigits = 19;
constexpr u32 kMaximumPower = 19;
constexpr u64 kExactIntegerLimit = 1ull << 53;
constexpr u32 kQuotientBits = 54;

constexpr u64 kPowersOfTen[kMaximumPower + 1] = {
    1ull, 10ull, 100ull, 1000ull, 10000ull, 100000ull, 1000000ull, 10000000ull, 100000000ull, 1000000000ull,
    10000000000ull, 100000000000ull, 1000000000000ull, 10000000000000ull, 100000000000000ull, 1000000000000000ull,
    10000000000000000ull, 100000000000000000ull, 1000000000000000000ull, 10000000000000000000ull,
};

double powerOfTwo(i32 exponent)
{
    const u64 bits = static_cast<u64>(1023 + exponent) << 52;
    double value;
    memcpy(&value, &bits, sizeof(value));
    return value;
}

double roundedQuotient(u64 dividend, u64 divisor)
{
    const i32 dividendShift = __builtin_clzll(dividend), divisorShift = __builtin_clzll(divisor);
    u64 remainder = dividend << dividendShift;
    divisor <<= divisorShift;
    u64 quotient = 0;
    i32 exponent = divisorShift - dividendShift + 1;
    if (remainder >= divisor) {
        remainder -= divisor;
        quotient = 1;
    }
    while (!(quotient >> (kQuotientBits - 1))) {
        const bool carry = remainder >> 63;
        remainder <<= 1;
        quotient <<= 1;
        --exponent;
        if (carry || remainder >= divisor) {
            remainder -= divisor;
            quotient |= 1;
        }
    }
    const bool half = quotient & 1;
    quotient >>= 1;
    if (half && (remainder || (quotient & 1)))
        ++quotient;
    return static_cast<double>(quotient) * powerOfTwo(exponent);
}

}

bool parseDecimal(const char* text, usize length, double& value)
{
    const char* end = text + length;
    const bool negative = text != end && *text == '-';
    if (text != end && (*text == '-' || *text == '+'))
        ++text;
    u64 digits = 0;
    u32 significant = 0, fraction = 0;
    bool seenDigit = false, seenPoint = false;
    for (; text != end; ++text) {
        if (*text == '.' && !seenPoint) {
            seenPoint = true;
            continue;
        }
        const u32 digit = static_cast<u32>(*text - '0');
        if (digit > 9)
            return false;
        seenDigit = true;
        fraction += seenPoint;
        if (!digit && !significant)
            continue;
        if (++significant > kMaximumDigits)
            return false;
        digits = digits * 10 + digit;
    }
    if (!seenDigit || fraction > kMaximumPower)
        return false;
    double magnitude;
    if (!digits)
        magnitude = 0;
    else if (!fraction && digits <= kExactIntegerLimit)
        magnitude = static_cast<double>(digits);
    else if (digits <= kExactIntegerLimit)
        magnitude = static_cast<double>(digits) / static_cast<double>(kPowersOfTen[fraction]);
    else
        magnitude = roundedQuotient(digits, kPowersOfTen[fraction]);
    value = negative ? -magnitude : magnitude;
    return true;
}

}
