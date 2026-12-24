#ifndef OG_TL_TLRPCMESSAGES_SEARCHGIFS_DECLARED
#define OG_TL_TLRPCMESSAGES_SEARCHGIFS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLmessages_FoundGifs;

@interface TLRPCmessages_searchGifs : TLMetaRpc

@property (retain, nonatomic) NSString *q;
@property (assign, nonatomic) int32_t offset;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_searchGifs$messages_searchGifs : TLRPCmessages_searchGifs


@end

#endif
