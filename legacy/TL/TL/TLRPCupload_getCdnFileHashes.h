#ifndef OG_TL_TLRPCUPLOAD_GETCDNFILEHASHES_DECLARED
#define OG_TL_TLRPCUPLOAD_GETCDNFILEHASHES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class NSArray_FileHash;

@interface TLRPCupload_getCdnFileHashes : TLMetaRpc

@property (retain, nonatomic) NSData *file_token;
@property (assign, nonatomic) int32_t offset;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCupload_getCdnFileHashes$upload_getCdnFileHashes : TLRPCupload_getCdnFileHashes


@end

#endif
