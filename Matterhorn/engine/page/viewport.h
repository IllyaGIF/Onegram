#pragma once

#include "base/string_view.h"
#include "dom/interface_language.h"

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

struct ScreenOrientation {
    enum class Type : u8 { PortraitPrimary, LandscapePrimary, PortraitSecondary, LandscapeSecondary };

    Type type { Type::PortraitPrimary };
    u16 angle { 0 };

    bool operator==(const ScreenOrientation&) const = default;
};

struct Preferences {
    bool loadsImages { true };
    bool runsScripts { true };
    bool blocksPopups { false };
    dom::InterfaceLanguage language { dom::InterfaceLanguage::English };

    bool operator==(const Preferences&) const = default;
};

struct Screen {
    float width { 320 };
    float height { 480 };
    float pixelRatio { 1 };
    bool darkColorScheme { false };
    ScreenOrientation orientation {};
    bool fullscreen { false };
    Preferences preferences {};
    float coveredHeight { 0 };
    float revealedHeight { 0 };

    bool operator==(const Screen&) const = default;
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
