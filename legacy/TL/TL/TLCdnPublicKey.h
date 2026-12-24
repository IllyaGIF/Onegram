#ifndef OG_TL_TLCDNPUBLICKEY_DECLARED
#define OG_TL_TLCDNPUBLICKEY_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLCdnPublicKey : NSObject <TLObject>

@property (assign, nonatomic) int32_t dc_id;
@property (retain, nonatomic) NSString *public_key;

@end

@interface TLCdnPublicKey$cdnPublicKey : TLCdnPublicKey
@end

#endif
