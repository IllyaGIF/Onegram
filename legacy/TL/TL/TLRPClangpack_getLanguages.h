#ifndef OG_TL_TLRPCLANGPACK_GETLANGUAGES_DECLARED
#define OG_TL_TLRPCLANGPACK_GETLANGUAGES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class NSArray_LangPackLanguage;

@interface TLRPClangpack_getLanguages : TLMetaRpc


- (Class)responseClass;

- (int)impliedResponseSignature;

@end

@interface TLRPClangpack_getLanguages$langpack_getLanguages : TLRPClangpack_getLanguages


@end

#endif
