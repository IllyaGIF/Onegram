#ifndef OG_TL_TLSECUREVALUEERROR_DECLARED
#define OG_TL_TLSECUREVALUEERROR_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLSecureValueType;


@interface TLSecureValueError : NSObject <TLObject>

@property (retain, nonatomic) TLSecureValueType *type;
@property (retain, nonatomic) NSString *text;

@end


@interface TLSecureValueError$secureValueErrorData : TLSecureValueError

@property (retain, nonatomic) NSData *data_hash;
@property (retain, nonatomic) NSString *field;

@end

@interface TLSecureValueError$secureValueErrorFrontSide : TLSecureValueError

@property (retain, nonatomic) NSData *file_hash;

@end

@interface TLSecureValueError$secureValueErrorReverseSide : TLSecureValueError

@property (retain, nonatomic) NSData *file_hash;

@end

@interface TLSecureValueError$secureValueErrorSelfie : TLSecureValueError

@property (retain, nonatomic) NSData *file_hash;

@end

@interface TLSecureValueError$secureValueErrorFile : TLSecureValueError

@property (retain, nonatomic) NSData *file_hash;

@end

@interface TLSecureValueError$secureValueErrorFiles : TLSecureValueError

@property (retain, nonatomic) NSArray *file_hash;

@end

@interface TLSecureValueError$secureValueError : TLSecureValueError

@property (retain, nonatomic) NSData *n_hash;

@end

@interface TLSecureValueError$secureValueErrorTranslationFile : TLSecureValueError

@property (retain, nonatomic) NSData *file_hash;

@end

@interface TLSecureValueError$secureValueErrorTranslationFiles : TLSecureValueError

@property (retain, nonatomic) NSArray *file_hash;

@end

#endif
