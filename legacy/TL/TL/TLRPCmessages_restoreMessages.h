#ifndef OG_TL_TLRPCMESSAGES_RESTOREMESSAGES_DECLARED
#define OG_TL_TLRPCMESSAGES_RESTOREMESSAGES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class NSArray_int;

@interface TLRPCmessages_restoreMessages : TLMetaRpc

@property (retain, nonatomic) NSArray *n_id;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_restoreMessages$messages_restoreMessages : TLRPCmessages_restoreMessages


@end

#endif
