#ifndef OG_TL_TLRPCPHOTOS_DELETEPHOTOS_DECLARED
#define OG_TL_TLRPCPHOTOS_DELETEPHOTOS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLRPCphotos_deletePhotos : TLMetaRpc
@property (retain, nonatomic) NSArray *n_id;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPCphotos_deletePhotos$photos_deletePhotos : TLRPCphotos_deletePhotos
@end

#endif
