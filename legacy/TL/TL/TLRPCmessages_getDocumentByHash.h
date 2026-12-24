#ifndef OG_TL_TLRPCMESSAGES_GETDOCUMENTBYHASH_DECLARED
#define OG_TL_TLRPCMESSAGES_GETDOCUMENTBYHASH_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLDocument;

@interface TLRPCmessages_getDocumentByHash : TLMetaRpc

@property (retain, nonatomic) NSData *sha256;
@property (assign, nonatomic) int32_t size;
@property (retain, nonatomic) NSString *mime_type;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCmessages_getDocumentByHash$messages_getDocumentByHash : TLRPCmessages_getDocumentByHash


@end

#endif
