#pragma once

#include "device/permissions_policy.h"

namespace mh::device {

enum class PermissionState : u8 { Prompt, Granted, Denied };

class PermissionStore {
public:
    PermissionState state(StringView origin, Feature feature) const;
    void set(StringView origin, FeatureMask features, PermissionState state);
    void clear();

    void open(const char* path);

private:
    struct Entry {
        Vector<char> origin;
        PermissionState states[kFeatureCount] {};
    };

    static constexpr usize kMaximumFileSize = 1u << 20;
    static constexpr usize kMaximumEntries = 4096;

    Entry* find(StringView origin);
    void save() const;

    Vector<Entry> m_entries;
    Vector<char> m_path;
};

}
