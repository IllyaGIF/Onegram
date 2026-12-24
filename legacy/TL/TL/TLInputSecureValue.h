#ifndef OG_TL_TLINPUTSECUREVALUE_DECLARED
#define OG_TL_TLINPUTSECUREVALUE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLSecureValueType;
@class TLSecureData;
@class TLSecurePlainData;
@class TLInputSecureFile;

@interface TLInputSecureValue : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLSecureValueType *type;
@property (retain, nonatomic) TLSecureData *data;
@property (retain, nonatomic) TLInputSecureFile *front_side;
@property (retain, nonatomic) TLInputSecureFile *reverse_side;
@property (retain, nonatomic) TLInputSecureFile *selfie;
@property (retain, nonatomic) NSArray *translation;
@property (retain, nonatomic) NSArray *files;
@property (retain, nonatomic) TLSecurePlainData *plain_data;


@end

@interface TLInputSecureValue$inputSecureValueMeta : TLInputSecureValue

@end

#endif
