#ifndef OG_TL_TLRPCMESSAGES_GETMESSAGES_DECLARED
#define OG_TL_TLRPCMESSAGES_GETMESSAGES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_Messages;

@interface TLRPCmessages_getMessages : TLMetaRpc

@property (retain, nonatomic) NSArray *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getMessages$messages_getMessages : TLRPCmessages_getMessages


@end

#endif
