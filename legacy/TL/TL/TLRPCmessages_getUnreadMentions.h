#ifndef OG_TL_TLRPCMESSAGES_GETUNREADMENTIONS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETUNREADMENTIONS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLmessages_Messages;

@interface TLRPCmessages_getUnreadMentions : TLMetaRpc

@property (retain, nonatomic) TLInputPeer *peer;
@property (assign, nonatomic) int32_t offset_id;
@property (assign, nonatomic) int32_t add_offset;
@property (assign, nonatomic) int32_t limit;
@property (assign, nonatomic) int32_t max_id;
@property (assign, nonatomic) int32_t min_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getUnreadMentions$messages_getUnreadMentions : TLRPCmessages_getUnreadMentions


@end

#endif
