#import "../submodules/LegacyComponents/LegacyComponents/TGOverlayController.h"

@class TGUser;
@class TGWalletCard;

@interface TGPeerWalletController : TGOverlayController

+ (TGPeerWalletController *)presentWithUser:(TGUser *)user walletCard:(TGWalletCard *)walletCard isSelf:(bool)isSelf sourceView:(UIView *)sourceView parentController:(UIViewController *)parentController;

- (void)dismissAnimated:(bool)animated completion:(void (^)(void))completion;

@end
