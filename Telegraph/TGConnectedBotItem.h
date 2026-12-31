#import "TGCollectionItem.h"

@class TGConnectedBot;
@class TGUser;

@interface TGConnectedBotItem : TGCollectionItem

@property (nonatomic, strong, readonly) TGConnectedBot *connectedBot;
@property (nonatomic, copy) void (^pressed)(void);

- (instancetype)initWithConnectedBot:(TGConnectedBot *)connectedBot;

- (TGUser *)user;
- (NSString *)subtitle;
- (NSString *)connectionText;

@end
