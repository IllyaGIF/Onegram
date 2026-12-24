#import <UIKit/UIKit.h>

@class TGLetteredAvatarView;
@class TGPresentation;

@interface TGMessageReactionAvatarsView : UIView

@property (nonatomic, strong) UIColor *borderColor;
@property (nonatomic, strong) id lifetimeContext;

+ (id)peerWithId:(int64_t)peerId;
+ (NSString *)titleForPeer:(id)peer;
+ (void)loadPeer:(id)peer intoAvatarView:(TGLetteredAvatarView *)avatarView diameter:(CGFloat)diameter presentation:(TGPresentation *)presentation;
+ (CGSize)sizeForPeerCount:(NSUInteger)count;

- (void)setPeers:(NSArray *)peers presentation:(TGPresentation *)presentation;

@end
