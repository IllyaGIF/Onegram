#import "TGNavigationBarMusicPlayerProvider.h"

#import "TGMusicPlayerView.h"

#import "TGTelegraph.h"
#import "TGPresentation.h"

#if ONEGRAM_MATERIAL
#import "TGMaterialMusicPlayerBarView.h"
#endif

@interface TGNavigationBarMusicPlayerProvider ()
{
    TGMusicPlayerStatus *_lastStatus;
}

@end

@implementation TGNavigationBarMusicPlayerProvider

- (CGFloat)musicPlayerHeight
{
#if ONEGRAM_MATERIAL
    TGMusicPlayerStatus *status = nil;
    @synchronized (self)
    {
        status = _lastStatus;
    }
    if ([TGMaterialMusicPlayerBarView handlesStatus:status])
        return [TGMaterialMusicPlayerBarView height];
#endif
    return [TGPresentation brandedIOS6Style] ? 44.0f : 37.0f;
}

- (UIView<TGNavigationBarMusicPlayerView> *)makeMusicPlayerView:(UINavigationController *)navigationController {
    return [[TGMusicPlayerView alloc] initWithNavigationController:navigationController];
}

- (SSignal *)musicPlayerIsActive {
    __weak TGNavigationBarMusicPlayerProvider *weakSelf = self;
    return [[[TGTelegraphInstance musicPlayer] playingStatus] map:^id(TGMusicPlayerStatus *status) {
        __strong TGNavigationBarMusicPlayerProvider *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            @synchronized (strongSelf)
            {
                strongSelf->_lastStatus = status;
            }
        }
        return @(status != nil);
    }];
}

@end
