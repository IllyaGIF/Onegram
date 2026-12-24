#ifndef OG_TL_TLRPCMESSAGES_GETALLCHATS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETALLCHATS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_Chats;

@interface TLRPCmessages_getAllChats : TLMetaRpc

@property (retain, nonatomic) NSArray *except_ids;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getAllChats$messages_getAllChats : TLRPCmessages_getAllChats


@end

#endif
