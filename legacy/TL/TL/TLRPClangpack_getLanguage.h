#ifndef OG_TL_TLRPCLANGPACK_GETLANGUAGE_DECLARED
#define OG_TL_TLRPCLANGPACK_GETLANGUAGE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLLangPackLanguage;

@interface TLRPClangpack_getLanguage : TLMetaRpc
@property (retain, nonatomic) NSString *lang_pack;
@property (retain, nonatomic) NSString *lang_code;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPClangpack_getLanguage$langpack_getLanguage : TLRPClangpack_getLanguage
@end

#endif
