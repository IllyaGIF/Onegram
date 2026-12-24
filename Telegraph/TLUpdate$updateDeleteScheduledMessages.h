#import "TLUpdate.h"

@class TLPeer;

@interface TLUpdate$updateDeleteScheduledMessages : TLUpdate

@property (nonatomic) int32_t flags;
@property (nonatomic, strong) TLPeer *peer;
@property (nonatomic, strong) NSArray *messages;
@property (nonatomic, strong) NSArray *sent_messages;

@end
