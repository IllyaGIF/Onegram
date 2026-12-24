#import <UIKit/UIKit.h>

@class TGSavedStarGift;

@interface TGProfileGiftsCoverView : UIView

@property (nonatomic, copy) void (^giftPressed)(TGSavedStarGift *gift);
@property (nonatomic, strong) NSArray *gifts;

- (void)layoutAroundAvatarFrame:(CGRect)avatarFrame;

@end
