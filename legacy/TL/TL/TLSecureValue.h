#ifndef OG_TL_TLSECUREVALUE_DECLARED
#define OG_TL_TLSECUREVALUE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLSecureData;
@class TLSecureValueType;
@class TLSecurePlainData;
@class TLSecureFile;

@interface TLSecureValue : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLSecureValueType *type;
@property (retain, nonatomic) TLSecureData *data;
@property (retain, nonatomic) TLSecureFile *front_side;
@property (retain, nonatomic) TLSecureFile *reverse_side;
@property (retain, nonatomic) TLSecureFile *selfie;
@property (retain, nonatomic) NSArray *translation;
@property (retain, nonatomic) NSArray *files;
@property (retain, nonatomic) TLSecurePlainData *plain_data;
@property (retain, nonatomic) NSData *n_hash;

@end

@interface TLSecureValue$secureValueMeta : TLSecureValue

@end

#endif
