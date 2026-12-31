#import "TGPresentationPallete.h"

#import "TGWallpaperManager.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGColorWallpaperInfo.h"

static const CGFloat TGPresentationAccentContainerDayShare = 0.2f;
static const CGFloat TGPresentationAccentContainerNightShare = 0.3f;
static const CGFloat TGPresentationSecondaryContainerDayShare = 0.12f;
static const CGFloat TGPresentationSecondaryContainerNightShare = 0.18f;
static const CGFloat TGPresentationNeutralAccentSpread = 0.1f;
static const CGFloat TGPresentationNeutralAccentFactor = 0.4f;
static const CGFloat TGPresentationContainerTextAccentShare = 0.25f;
static const CGFloat TGPresentationRaisedSurfaceTextShare = 0.06f;

static void TGPresentationColorComponents(UIColor *color, CGFloat components[3])
{
    const CGFloat *source = CGColorGetComponents(color.CGColor);
    bool monochrome = CGColorGetNumberOfComponents(color.CGColor) < 4;
    for (int i = 0; i < 3; i++)
        components[i] = source == NULL ? 0.0f : source[monochrome ? 0 : i];
}

static UIColor *TGPresentationMixedColor(UIColor *base, UIColor *overlay, CGFloat share)
{
    CGFloat baseComponents[3];
    CGFloat overlayComponents[3];
    TGPresentationColorComponents(base, baseComponents);
    TGPresentationColorComponents(overlay, overlayComponents);
    CGFloat result[3];
    for (int i = 0; i < 3; i++)
        result[i] = baseComponents[i] + (overlayComponents[i] - baseComponents[i]) * share;
    return [UIColor colorWithRed:result[0] green:result[1] blue:result[2] alpha:1.0f];
}

static CGFloat TGPresentationContainerShare(UIColor *accentColor, CGFloat share)
{
    CGFloat components[3];
    TGPresentationColorComponents(accentColor, components);
    CGFloat spread = MAX(components[0], MAX(components[1], components[2])) - MIN(components[0], MIN(components[1], components[2]));
    return spread < TGPresentationNeutralAccentSpread ? share * TGPresentationNeutralAccentFactor : share;
}

@implementation TGPresentationPallete

+ (bool)hasWallpaper
{
    return ![[[TGWallpaperManager instance] currentWallpaperInfo] isKindOfClass:[TGColorWallpaperInfo class]];
}

- (UIColor *)navigationPanelBackgroundColor
{
    return self.barBackgroundColor;
}

- (UIColor *)accentContainerColor
{
    return TGPresentationMixedColor(self.collectionMenuCellBackgroundColor, self.accentColor, TGPresentationContainerShare(self.accentColor, self.isDark ? TGPresentationAccentContainerNightShare : TGPresentationAccentContainerDayShare));
}

- (UIColor *)accentContainerTextColor
{
    return TGPresentationMixedColor(self.textColor, self.accentColor, TGPresentationContainerTextAccentShare);
}

- (UIColor *)secondaryContainerColor
{
    return TGPresentationMixedColor(self.collectionMenuCellBackgroundColor, self.accentColor, TGPresentationContainerShare(self.accentColor, self.isDark ? TGPresentationSecondaryContainerNightShare : TGPresentationSecondaryContainerDayShare));
}

- (UIColor *)secondaryContainerTextColor
{
    return self.textColor;
}

- (UIColor *)raisedSurfaceColor
{
    return TGPresentationMixedColor(self.collectionMenuCellBackgroundColor, self.textColor, TGPresentationRaisedSurfaceTextShare);
}

@end
