#ifndef OG_TL_TLRPCMESSAGES_GETCHATS_DECLARED
#define OG_TL_TLRPCMESSAGES_GETCHATS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_Chats;

@interface TLRPCmessages_getChats : TLMetaRpc

@property (retain, nonatomic) NSArray *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getChats$messages_getChats : TLRPCmessages_getChats


@end

#endif
