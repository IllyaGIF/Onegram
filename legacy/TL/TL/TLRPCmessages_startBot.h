#ifndef OG_TL_TLRPCMESSAGES_STARTBOT_DECLARED
#define OG_TL_TLRPCMESSAGES_STARTBOT_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLInputUser;
@class TLUpdates;

@interface TLRPCmessages_startBot : TLMetaRpc
@property (retain, nonatomic) TLInputUser *bot;
@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int64_t random_id;
@property (retain, nonatomic) NSString *start_param;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_startBot$messages_startBot : TLRPCmessages_startBot
@end

#endif
