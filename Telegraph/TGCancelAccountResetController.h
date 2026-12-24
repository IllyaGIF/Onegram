#import "TGCollectionMenuController.h"

@interface TGCancelAccountResetController : TGCollectionMenuController

- (instancetype)initWithPhoneHash:(NSString *)phoneHash timeout:(int32_t)timeout codeLength:(int32_t)codeLength;

@end
