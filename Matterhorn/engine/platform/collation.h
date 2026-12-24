#pragma once

#include "base/compiler.h"

namespace mh::platform {

enum class CollationStrength : u8 {
    Primary,
    Secondary,
    Tertiary,
};

enum class CollationCaseFirst : u8 {
    Off,
    Upper,
    Lower,
};

struct CollationOptions {
    const char* locale { "" };
    CollationStrength strength { CollationStrength::Tertiary };
    bool caseLevel { false };
    bool ignorePunctuation { false };
    bool numeric { false };
    CollationCaseFirst caseFirst { CollationCaseFirst::Off };
};

class Collator;

bool collationAvailable();
usize collationLocaleCount();
const char* collationLocale(usize index);
Collator* openCollator(const CollationOptions& options);
void closeCollator(Collator* collator);
int compareCollated(const Collator* collator, const u16* first, usize firstLength, const u16* second, usize secondLength);

}
