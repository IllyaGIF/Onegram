#ifndef OG_TL_TLSECUREREQUIREDTYPE_DECLARED
#define OG_TL_TLSECUREREQUIREDTYPE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLSecureValueType;

@interface TLSecureRequiredType : NSObject <TLObject>

@end

@interface TLSecureRequiredType$secureRequiredType : TLSecureRequiredType

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLSecureValueType *type;

@end


@interface TLSecureRequiredType$secureRequiredTypeOneOf : TLSecureRequiredType
@property (retain, nonatomic) NSArray *types;
@end

#endif
