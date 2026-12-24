#import "TGCollectionItem.h"

@interface TGWalletSettingsCollectionItem : TGCollectionItem

@property (nonatomic) int64_t balance;
@property (nonatomic) bool brandedSettingsStyle;
@property (nonatomic, strong) NSString *brandedSettingsIconName;
@property (nonatomic, copy) void (^pressed)(void);

@end
