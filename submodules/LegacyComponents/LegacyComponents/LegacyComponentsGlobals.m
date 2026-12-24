#import <Foundation/Foundation.h>

#import "LegacyComponentsInternal.h"
#import "OGPlatformVersion.h"

#import "TGLocalization.h"

static id<LegacyComponentsGlobalsProvider> _provider;

@implementation LegacyComponentsGlobals

+ (void)setProvider:(id<LegacyComponentsGlobalsProvider>)provider {
    _provider = provider;
}

+ (id<LegacyComponentsGlobalsProvider>)provider {
    return _provider;
}

@end

bool TGLegacyCurrentInterfaceActive(void)
{
    id<LegacyComponentsGlobalsProvider> provider = [LegacyComponentsGlobals provider];
    return [provider respondsToSelector:@selector(prefersCurrentInterface)] && [provider prefersCurrentInterface];
}

bool TGLegacyProvidedBarArtworkActive(void)
{
    id<LegacyComponentsGlobalsProvider> provider = [LegacyComponentsGlobals provider];
    return [provider respondsToSelector:@selector(providesBarArtwork)] && [provider providesBarArtwork];
}

UIView<TGCurrentGlassSurface> *TGLegacyMakeCurrentGlassView(bool dark)
{
    id<LegacyComponentsGlobalsProvider> provider = [LegacyComponentsGlobals provider];
    if (![provider respondsToSelector:@selector(makeCurrentGlassView)])
        return nil;
    UIView<TGCurrentGlassSurface> *glassView = [provider makeCurrentGlassView];
    glassView.userInteractionEnabled = false;
    TGLegacyConfigureCurrentGlassView(glassView, dark);
    return glassView;
}

void TGLegacyConfigureCurrentGlassView(UIView<TGCurrentGlassSurface> *glassView, bool dark)
{
    id<LegacyComponentsGlobalsProvider> provider = [LegacyComponentsGlobals provider];
    if (glassView != nil && [provider respondsToSelector:@selector(configureCurrentGlassView:dark:)])
        [provider configureCurrentGlassView:glassView dark:dark];
}

NSInteger TGCurrentInterfaceStyle(void)
{
    NSInteger value = OGPlatformCachedIntegerDefault(@"TGInterfaceStyle", -1);
    if (value == -1)
        return OGPlatformCachedBoolDefault(@"TGClassicIOS6Style") ? 1 : 0;
    return value >= 0 && value <= 2 ? value : 0;
}
