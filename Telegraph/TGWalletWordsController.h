#import "TGCollectionMenuController.h"

@interface TGWalletWordsController : TGCollectionMenuController

@property (nonatomic, copy) void (^verificationCompleted)(TGWalletWordsController *controller, UIViewController *verificationController);
@property (nonatomic, copy) void (^cancelled)(TGWalletWordsController *controller);

- (instancetype)initWithWords:(NSArray *)words;
- (instancetype)initForDisablingBackupWithWords:(NSArray *)words;

@end
