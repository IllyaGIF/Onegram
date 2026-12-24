#ifndef OG_TL_TLSECUREDATA_DECLARED
#define OG_TL_TLSECUREDATA_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLSecureData : NSObject <TLObject>

@property (retain, nonatomic) NSData *data;
@property (retain, nonatomic) NSData *data_hash;
@property (retain, nonatomic) NSData *secret;

@end

@interface TLSecureData$secureData : TLSecureData
@end

#endif
