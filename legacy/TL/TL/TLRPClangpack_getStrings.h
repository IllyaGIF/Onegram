#ifndef OG_TL_TLRPCLANGPACK_GETSTRINGS_DECLARED
#define OG_TL_TLRPCLANGPACK_GETSTRINGS_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class NSArray_LangPackString;

@interface TLRPClangpack_getStrings : TLMetaRpc

@property (retain, nonatomic) NSString *lang_code;
@property (retain, nonatomic) NSArray *keys;

- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPClangpack_getStrings$langpack_getStrings : TLRPClangpack_getStrings


@end

#endif
