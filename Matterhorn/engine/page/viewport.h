#pragma once

#include "base/string_view.h"

namespace mh::page {

struct ViewportDescription {
    float width { 0 };
    float initialScale { 0 };
    float minimumScale { 0 };
    float maximumScale { 0 };
    bool deviceWidth { false };
    bool userScalable { true };
    bool present { false };
};

struct Screen {
    float width { 320 };
    float height { 480 };
    float pixelRatio { 1 };
    bool darkColorScheme { false };
};

struct ViewportGeometry {
    float layoutWidth;
    float layoutHeight;
    float initialScale;
    float minimumScale;
    float maximumScale;
};

inline constexpr float kDesktopLayoutWidth = 980;

void parseViewportContent(StringView content, ViewportDescription& description);
float viewportLayoutWidth(const ViewportDescription& description, const Screen& screen);
ViewportGeometry resolveViewport(const ViewportDescription& description, const Screen& screen, float contentWidth);

}
