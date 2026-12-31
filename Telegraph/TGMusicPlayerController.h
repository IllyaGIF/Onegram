#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMusicPlayer.h"

@class TGPresentation;
@class TGMusicPlayerItem;
@class TGMaterialMusicPlayerMiniView;

@class TGPresentation;

@interface TGMusicPlayerController : TGViewController

@property (nonatomic, strong) TGPresentation *presentation;
- (void)presentFromController:(UIViewController *)controller;
+ (void)presentFromNavigationController:(UINavigationController *)navigationController presentation:(TGPresentation *)presentation;
+ (void)presentFromNavigationController:(UINavigationController *)navigationController presentation:(TGPresentation *)presentation transitionSource:(TGMaterialMusicPlayerMiniView *)transitionSource;
- (void)dismissAnimated:(bool)animated;

+ (void)presentQueueActionForItem:(TGMusicPlayerItem *)item queued:(bool)queued inController:(TGViewController *)controller;
+ (NSString *)queueLabelForPosition:(NSUInteger)position;
+ (NSArray *)orderedItemsForPlaylist:(TGMusicPlayerPlaylist *)playlist orderType:(TGMusicPlayerOrderType)orderType;
+ (void)presentActionsInController:(TGViewController *)controller statusDisposable:(SMetaDisposable *)statusDisposable sourceView:(UIView *)sourceView sourceRect:(CGRect (^)(void))sourceRect dismiss:(void (^)(void))dismiss;

@end
