#import "TGOnegramSettingsController.h"

@class TGMessage;

@interface TGOnegramEditHistoryController : TGOnegramSettingsController

- (instancetype)initWithMessage:(TGMessage *)message peerId:(int64_t)peerId;

@end
