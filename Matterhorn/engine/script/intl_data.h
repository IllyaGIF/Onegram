#pragma once

#include "base/vector.h"
#include "js/js.h"

namespace mh::platform {

class Collator;
class NumberFormatter;
class DateFormatter;

}

namespace mh::script {

struct IntlCache {
    struct Collator {
        Vector<char> key;
        platform::Collator* collator;
    };
    struct NumberFormatter {
        Vector<char> key;
        platform::NumberFormatter* formatter;
    };
    struct DateFormatter {
        Vector<char> key;
        platform::DateFormatter* formatter;
    };

    IntlCache() = default;
    IntlCache(const IntlCache&) = delete;
    IntlCache& operator=(const IntlCache&) = delete;
    ~IntlCache();

    Vector<Collator, Pool::Script> collators;
    Vector<NumberFormatter, Pool::Script> numberFormatters;
    Vector<DateFormatter, Pool::Script> dateFormatters;
};

enum class IntlOperation : int {
    Install,
    PrivateKey,
    CollatorLocales,
    Collator,
    CollatorCompare,
    Data,
    NumberFormat,
    FormatNumber,
    DateFormat,
    FormatDate,
    TimeZone,
};

js::Value intlData(js::Context* context, IntlCache& cache, IntlOperation operation, u32 navigation, int count, js::Value* arguments);

}
