#import "TGOnegramCardOverlay.h"

@class TGWalletNftItem;
@class TGWalletConfiguration;

@interface TGWalletCollectibleSheetView : TGOnegramCardView

- (instancetype)initWithItem:(TGWalletNftItem *)item configuration:(TGWalletConfiguration *)configuration;

- (void)presentFromController:(UIViewController *)controller;

@end
