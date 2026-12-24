#ifndef OG_TL_TLRPCLANGPACK_GETLANGPACK_DECLARED
#define OG_TL_TLRPCLANGPACK_GETLANGPACK_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLLangPackDifference;

@interface TLRPClangpack_getLangPack : TLMetaRpc
@property (retain, nonatomic) NSString *lang_pack;
@property (retain, nonatomic) NSString *lang_code;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPClangpack_getLangPack$langpack_getLangPack : TLRPClangpack_getLangPack
@end

#endif
