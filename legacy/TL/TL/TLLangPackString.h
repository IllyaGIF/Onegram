#ifndef OG_TL_TLLANGPACKSTRING_DECLARED
#define OG_TL_TLLANGPACKSTRING_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLLangPackString : NSObject <TLObject>

@property (retain, nonatomic) NSString *key;

@end

@interface TLLangPackString$langPackString : TLLangPackString
@property (retain, nonatomic) NSString *value;
@end

@interface TLLangPackString$langPackStringPluralized : TLLangPackString

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *zero_value;
@property (retain, nonatomic) NSString *one_value;
@property (retain, nonatomic) NSString *two_value;
@property (retain, nonatomic) NSString *few_value;
@property (retain, nonatomic) NSString *many_value;
@property (retain, nonatomic) NSString *other_value;

@end

@interface TLLangPackString$langPackStringDeleted : TLLangPackString
@end

#endif
