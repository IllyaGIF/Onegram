#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMusicPlayer.h"

@class TGPresentation;

@interface TGMusicPlayerView : UIView <TGNavigationBarMusicPlayerView>

- (instancetype)initWithNavigationController:(UINavigationController *)navigationController;
- (instancetype)initPreviewWithPresentation:(TGPresentation *)presentation;

- (void)setStatus:(TGMusicPlayerStatus *)status;

@end
