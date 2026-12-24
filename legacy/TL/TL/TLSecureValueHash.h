#ifndef OG_TL_TLSECUREVALUEHASH_DECLARED
#define OG_TL_TLSECUREVALUEHASH_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLSecureValueType;

@interface TLSecureValueHash : NSObject <TLObject>

@end

@interface TLSecureValueHash$secureValueHash : TLSecureValueHash

@property (retain, nonatomic) TLSecureValueType *type;
@property (retain, nonatomic) NSData *n_hash;

@end

#endif
