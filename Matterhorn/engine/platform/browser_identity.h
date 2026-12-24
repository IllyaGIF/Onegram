#pragma once

#include "base/string_view.h"

namespace mh::platform {

inline StringView mobileCompatibilityUserAgent(bool tablet)
{
#if defined(__ANDROID__)
    return tablet
        ? StringView("Mozilla/5.0 (Linux; Android 14; Pixel Tablet) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Matterhorn/0.1")
        : StringView("Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36 Matterhorn/0.1");
#else
    return tablet
        ? StringView("Mozilla/5.0 (iPad; CPU OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1 Matterhorn/0.1")
        : StringView("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1 Matterhorn/0.1");
#endif
}

inline StringView desktopCompatibilityUserAgent()
{
    return StringView("Mozilla/5.0 (X11; Linux aarch64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Matterhorn/0.1");
}

}
