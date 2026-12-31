#import "TGOnegramBrowser.h"

#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppDelegate.h"
#import "TGApplication.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"

@interface NSObject (TGOnegramMatterhornBrowser)

- (void)openAddress:(NSString *)address;
- (void)setToolbarBackgroundColor:(UIColor *)backgroundColor separatorColor:(UIColor *)separatorColor buttonColor:(UIColor *)buttonColor;
- (void)closeMiniApp;

@end

static NSString *const TGOnegramWebPortPackage = @"/var/lib/dpkg/info/me.lululab.wk.list";

@implementation TGOnegramBrowser

+ (NSString *)schemeOfBrowser:(NSInteger)browser
{
    switch (browser)
    {
        case TGOnegramBrowserVenetium:
            return @"venetium";
        case TGOnegramBrowserReynard:
            return @"reynard";
        default:
            return nil;
    }
}

+ (bool)browserInstalled:(NSInteger)browser
{
    if (browser == TGOnegramBrowserSafari)
        return true;
    if (browser == TGOnegramBrowserMatterhorn)
        return NSClassFromString(@"MHBrowserController") != Nil;
    NSString *scheme = [self schemeOfBrowser:browser];
    return scheme != nil && [[UIApplication sharedApplication] canOpenURL:[NSURL URLWithString:[scheme stringByAppendingString:@"://open"]]];
}

+ (NSArray *)availableBrowsers
{
    NSMutableArray *browsers = [[NSMutableArray alloc] init];
    for (NSNumber *browser in @[@(TGOnegramBrowserMatterhorn), @(TGOnegramBrowserSafari), @(TGOnegramBrowserVenetium), @(TGOnegramBrowserReynard)])
    {
        if ([self browserInstalled:[browser integerValue]])
            [browsers addObject:browser];
    }
    return browsers;
}

+ (NSInteger)selectedBrowser
{
    NSInteger browser = [TGOnegramSettings integerForKey:TGOnegramSettingGeneralBrowser];
    if ([[self availableBrowsers] containsObject:@(browser)])
        return browser;
    return [self browserInstalled:TGOnegramBrowserMatterhorn] ? TGOnegramBrowserMatterhorn : TGOnegramBrowserSafari;
}

+ (NSString *)titleOfBrowser:(NSInteger)browser
{
    switch (browser)
    {
        case TGOnegramBrowserMatterhorn:
            return @"Matterhorn";
        case TGOnegramBrowserSafari:
            return [[NSFileManager defaultManager] fileExistsAtPath:TGOnegramWebPortPackage] ? @"Safari · Web Port" : @"Safari";
        case TGOnegramBrowserVenetium:
            return @"Venetium";
        case TGOnegramBrowserReynard:
            return @"Reynard";
        default:
            return nil;
    }
}

+ (bool)presentMatterhornWithURL:(NSURL *)url
{
    Class browserClass = NSClassFromString(@"MHBrowserController");
    UIViewController *parentController = TGAppDelegateInstance.window.rootViewController;
    if (browserClass == Nil || parentController == nil)
        return false;
    while (parentController.presentedViewController != nil)
        parentController = parentController.presentedViewController;
    UIViewController *browser = [[browserClass alloc] init];
    browser.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:browser action:@selector(closeMiniApp)];
    TGNavigationController *navigation = [TGNavigationController navigationControllerWithControllers:@[browser]];
    TGPresentationPallete *pallete = TGPresentation.current.pallete;
    [browser setToolbarBackgroundColor:pallete.barBackgroundColor separatorColor:pallete.barSeparatorColor buttonColor:pallete.accentColor];
    [browser view];
    [browser openAddress:url.absoluteString];
    [parentController presentViewController:navigation animated:true completion:nil];
    return true;
}

+ (bool)openURL:(NSURL *)url
{
    NSInteger browser = [self selectedBrowser];
    if (browser == TGOnegramBrowserMatterhorn)
        return [self presentMatterhornWithURL:url];
    if (browser == TGOnegramBrowserSafari)
        return [(TGApplication *)[UIApplication sharedApplication] nativeOpenURL:url];
    NSString *scheme = [self schemeOfBrowser:browser];
    NSURL *external = [NSURL URLWithString:[NSString stringWithFormat:@"%@://open?url=%@", scheme, [TGStringUtils stringByEscapingForURL:url.absoluteString]]];
    return external != nil && [(TGApplication *)[UIApplication sharedApplication] nativeOpenURL:external];
}

@end
