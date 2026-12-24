#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"

@class TGPresentation;

@interface OGMusicBrowserController : TGViewController
+ (void)presentFromController:(UIViewController *)controller;
+ (void)presentFromController:(UIViewController *)controller query:(NSString *)query;
+ (OGMusicBrowserController *)tabController;
+ (bool)musicTabVisibleInNavigationController:(UINavigationController *)navigation;
+ (void)presentTrackVersionsFromView:(UIView *)view rect:(CGRect)rect;
- (void)setPresentation:(TGPresentation *)presentation;
@end
