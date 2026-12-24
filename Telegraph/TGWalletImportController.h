#import "TGCollectionMenuController.h"

@class TGWalletState;

typedef enum {
    TGWalletImportModeImport,
    TGWalletImportModeEnableBackup,
    TGWalletImportModeVerify
} TGWalletImportMode;

@interface TGWalletImportController : TGCollectionMenuController

@property (nonatomic, readonly) TGWalletImportMode mode;
@property (nonatomic, copy) void (^completion)(TGWalletImportController *controller, TGWalletState *state);

- (instancetype)initForImport;
- (instancetype)initForEnablingBackupWithExpectedAddress:(NSString *)expectedAddress;
- (instancetype)initForVerifyingWords:(NSArray *)words;

@end
