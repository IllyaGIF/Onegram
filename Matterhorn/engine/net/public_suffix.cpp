#include "net/public_suffix.h"

namespace mh::net {

namespace {

constexpr u8 kNormal = 0;
constexpr u8 kWildcard = 1;
constexpr u8 kException = 2;

bool hasRule(StringView name, u8 kind)
{
    if (name.isEmpty())
        return false;
    u32 hash = hashBytes(name.data(), name.length());
    usize low = 0;
    usize high = kPublicSuffixRuleCount;
    while (low < high) {
        usize middle = low + (high - low) / 2;
        if (kPublicSuffixRules[middle].hash < hash)
            low = middle + 1;
        else
            high = middle;
    }
    for (usize index = low; index < kPublicSuffixRuleCount && kPublicSuffixRules[index].hash == hash; ++index) {
        u32 packed = kPublicSuffixRules[index].packed;
        if ((packed & 3) != kind)
            continue;
        StringView rule(kPublicSuffixText + (packed >> 10), (packed >> 2) & 0xff);
        if (rule == name)
            return true;
    }
    return false;
}

}

StringView publicSuffix(StringView host)
{
    if (!host.isEmpty() && host[host.length() - 1] == '.')
        host = host.substring(0, host.length() - 1);
    if (host.isEmpty())
        return StringView();

    usize lastDot = StringView::kNotFound;
    for (usize index = host.length(); index > 0; --index) {
        if (host[index - 1] == '.') {
            lastDot = index - 1;
            break;
        }
    }
    usize best = lastDot == StringView::kNotFound ? 0 : lastDot + 1;

    usize position = host.length();
    while (true) {
        usize start = position;
        while (start > 0 && host[start - 1] != '.')
            --start;
        StringView suffix = host.substring(start);
        if (hasRule(suffix, kException)) {
            usize firstDot = suffix.find('.');
            return firstDot == StringView::kNotFound ? StringView() : suffix.substring(firstDot + 1);
        }
        if (hasRule(suffix, kNormal) && start < best)
            best = start;
        if (start > 0) {
            usize parentStart = start;
            usize labelStart = start - 1;
            while (labelStart > 0 && host[labelStart - 1] != '.')
                --labelStart;
            if (hasRule(host.substring(parentStart), kWildcard) && labelStart < best)
                best = labelStart;
        }
        if (start == 0)
            break;
        position = start - 1;
    }
    return host.substring(best);
}

StringView registrableDomain(StringView host)
{
    if (!host.isEmpty() && host[host.length() - 1] == '.')
        host = host.substring(0, host.length() - 1);
    if (host.isEmpty() || host[0] == '.' || host.find("..") != StringView::kNotFound)
        return StringView();
    StringView suffix = publicSuffix(host);
    if (suffix.isEmpty() || suffix.length() >= host.length())
        return StringView();
    usize suffixStart = host.length() - suffix.length();
    if (suffixStart < 2)
        return StringView();
    usize labelStart = suffixStart - 1;
    while (labelStart > 0 && host[labelStart - 1] != '.')
        --labelStart;
    return host.substring(labelStart);
}

bool isPublicSuffix(StringView host)
{
    if (!host.isEmpty() && host[host.length() - 1] == '.')
        host = host.substring(0, host.length() - 1);
    StringView suffix = publicSuffix(host);
    return !suffix.isEmpty() && suffix.length() == host.length();
}

}
