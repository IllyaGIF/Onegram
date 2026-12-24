#ifndef OG_TL_TLRPCUPLOAD_SAVEBIGFILEPART_DECLARED
#define OG_TL_TLRPCUPLOAD_SAVEBIGFILEPART_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCupload_saveBigFilePart : TLMetaRpc
@property (assign, nonatomic) int64_t file_id;
@property (assign, nonatomic) int32_t file_part;
@property (assign, nonatomic) int32_t file_total_parts;
@property (retain, nonatomic) NSData *bytes;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCupload_saveBigFilePart$upload_saveBigFilePart : TLRPCupload_saveBigFilePart
@end

#endif
