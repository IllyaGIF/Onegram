#ifndef OG_TL_TLRPCUPLOAD_SAVEFILEPART_DECLARED
#define OG_TL_TLRPCUPLOAD_SAVEFILEPART_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCupload_saveFilePart : TLMetaRpc
@property (assign, nonatomic) int64_t file_id;
@property (assign, nonatomic) int32_t file_part;
@property (retain, nonatomic) NSData *bytes;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCupload_saveFilePart$upload_saveFilePart : TLRPCupload_saveFilePart
@end

#endif
