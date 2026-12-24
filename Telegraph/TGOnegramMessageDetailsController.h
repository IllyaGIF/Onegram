#import "TGOnegramSettingsController.h"

@class TGMessage;

@interface TGOnegramMessageDetailsController : TGOnegramSettingsController

- (instancetype)initWithMessage:(TGMessage *)message peerId:(int64_t)peerId;

@end
