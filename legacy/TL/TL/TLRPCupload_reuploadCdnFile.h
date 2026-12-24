#ifndef OG_TL_TLRPCUPLOAD_REUPLOADCDNFILE_DECLARED
#define OG_TL_TLRPCUPLOAD_REUPLOADCDNFILE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCupload_reuploadCdnFile : TLMetaRpc
@property (retain, nonatomic) NSData *file_token;
@property (retain, nonatomic) NSData *request_token;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCupload_reuploadCdnFile$upload_reuploadCdnFile : TLRPCupload_reuploadCdnFile
@end

#endif
