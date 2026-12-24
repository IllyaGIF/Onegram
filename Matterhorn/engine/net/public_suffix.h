#pragma once

#include "base/string_view.h"

namespace mh::net {

struct PublicSuffixRule {
    u32 hash;
    u32 packed;
};

extern const char kPublicSuffixText[];
extern const PublicSuffixRule kPublicSuffixRules[];
extern const usize kPublicSuffixRuleCount;

StringView publicSuffix(StringView host);
StringView registrableDomain(StringView host);
bool isPublicSuffix(StringView host);

}
