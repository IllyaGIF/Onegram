#import "TGEditableCollectionItemView.h"

@class TGAppSession;
@class TGUser;

@interface TGAppSessionItemView : TGEditableCollectionItemView

@property (nonatomic, copy) void (^removeRequested)();

- (void)setAppSession:(TGAppSession *)appSession;
- (void)setBot:(TGUser *)bot info:(NSString *)info subtitle:(NSString *)subtitle status:(NSString *)status;

@end

