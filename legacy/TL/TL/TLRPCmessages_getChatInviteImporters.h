#ifndef OG_TL_TLRPCMESSAGES_GETCHATINVITEIMPORTERS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETCHATINVITEIMPORTERS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;
@class TLInputUser;
@class TLmessages_ChatInviteImporters;

@interface TLRPCmessages_getChatInviteImporters : TLMetaRpc
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputPeer *peer;
@property (retain, nonatomic) NSString *link;
@property (retain, nonatomic) NSString *q;
@property (assign, nonatomic) int32_t offset_date;
@property (retain, nonatomic) TLInputUser *offset_user;
@property (assign, nonatomic) int32_t limit;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCmessages_getChatInviteImporters$messages_getChatInviteImporters : TLRPCmessages_getChatInviteImporters
@end

#endif
