#import "TGCollectionMenuController.h"

@class TGPreparedPollMessage;

@interface TGCreatePollController : TGCollectionMenuController

@property (nonatomic, copy) void (^completion)(TGPreparedPollMessage *pollMessage);

- (instancetype)initWithAllowPublicVoters:(bool)allowPublicVoters quiz:(bool)quiz;
- (instancetype)initWithAllowPublicVoters:(bool)allowPublicVoters quiz:(bool)quiz broadcastChannel:(bool)broadcastChannel;
- (instancetype)initWithAllowPublicVoters:(bool)allowPublicVoters quiz:(bool)quiz broadcastChannel:(bool)broadcastChannel peerId:(int64_t)peerId accessHash:(int64_t)accessHash;

@end
