#import "../submodules/LegacyComponents/LegacyComponents/TGViewController.h"

@class TGUser;
@class TGConversation;

@interface TGPeerQRCodeController : TGViewController

- (instancetype)initWithUser:(TGUser *)user;
- (instancetype)initWithConversation:(TGConversation *)conversation;

+ (UIImage *)navigationIconWithColor:(UIColor *)color;

@end
