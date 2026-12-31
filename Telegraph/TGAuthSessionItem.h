#import "TGCollectionItem.h"

@class TGAuthSession;

@interface TGAuthSessionItem : TGCollectionItem

@property (nonatomic, strong, readonly) TGAuthSession *authSession;
@property (nonatomic, copy) void (^removeRequested)();
@property (nonatomic, copy) void (^pressed)(void);

- (instancetype)initWithAuthSession:(TGAuthSession *)authSession removeRequested:(void (^)())removeRequested;

@end
