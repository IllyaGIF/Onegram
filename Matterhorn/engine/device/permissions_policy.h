#pragma once

#include "base/string_view.h"
#include "base/vector.h"
#include "net/url.h"

namespace mh::device {

enum class Feature : u8 {
    Geolocation,
    Accelerometer,
    Gyroscope,
    Magnetometer,
    Notifications,
    Fullscreen,
};

inline constexpr u32 kFeatureCount = 5;

using FeatureMask = u8;

constexpr FeatureMask maskOf(Feature feature) { return static_cast<FeatureMask>(1u << static_cast<u32>(feature)); }

inline constexpr FeatureMask kMotionFeatures = maskOf(Feature::Accelerometer) | maskOf(Feature::Gyroscope) | maskOf(Feature::Magnetometer);
inline constexpr FeatureMask kPolicyFeatures = maskOf(Feature::Geolocation) | kMotionFeatures | maskOf(Feature::Fullscreen);

StringView featureName(Feature feature);

struct FrameOrigin {
    const net::Url& url;
    bool opaque;
    bool sharesEmbedder;
    bool local;
    bool allowsFullscreen;
};

class PermissionsPolicy {
public:
    void declare(StringView header);
    void inherit(const PermissionsPolicy& embedder, StringView allow, const net::Url& source, const FrameOrigin& origin);
    bool allows(Feature feature) const { return feature == Feature::Notifications || (m_inherited & m_own & maskOf(feature)); }

private:
    struct Allowlist {
        Feature feature { Feature::Geolocation };
        bool everyone { false };
        bool self { false };
        Vector<net::Url> origins;

        bool matches(const net::Url& origin) const;
    };

    const Allowlist* declared(Feature feature) const;

    FeatureMask m_inherited { kPolicyFeatures };
    FeatureMask m_own { kPolicyFeatures };
    Vector<Allowlist> m_declared;
};

}
