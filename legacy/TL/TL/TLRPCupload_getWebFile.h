#ifndef OG_TL_TLRPCUPLOAD_GETWEBFILE_DECLARED
#define OG_TL_TLRPCUPLOAD_GETWEBFILE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputWebFileLocation;
@class TLupload_WebFile;

@interface TLRPCupload_getWebFile : TLMetaRpc
@property (retain, nonatomic) TLInputWebFileLocation *location;
@property (assign, nonatomic) int32_t offset;
@property (assign, nonatomic) int32_t limit;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCupload_getWebFile$upload_getWebFile : TLRPCupload_getWebFile
@end

#endif
