#ifndef OG_TL_TLRPCUPLOAD_GETFILE_DECLARED
#define OG_TL_TLRPCUPLOAD_GETFILE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputFileLocation;
@class TLupload_File;

@interface TLRPCupload_getFile : TLMetaRpc

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLInputFileLocation *location;
@property (assign, nonatomic) int64_t offset;
@property (assign, nonatomic) int32_t limit;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPCupload_getFile$upload_getFile : TLRPCupload_getFile


@end

#endif
