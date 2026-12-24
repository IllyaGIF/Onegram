#ifndef OG_TL_TLRPCUPLOAD_GETCDNFILE_DECLARED
#define OG_TL_TLRPCUPLOAD_GETCDNFILE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLupload_CdnFile;

@interface TLRPCupload_getCdnFile : TLMetaRpc

@property (retain, nonatomic) NSData *file_token;
@property (assign, nonatomic) int32_t offset;
@property (assign, nonatomic) int32_t limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCupload_getCdnFile$upload_getCdnFile : TLRPCupload_getCdnFile


@end

#endif
