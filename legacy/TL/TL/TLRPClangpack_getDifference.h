#ifndef OG_TL_TLRPCLANGPACK_GETDIFFERENCE_DECLARED
#define OG_TL_TLRPCLANGPACK_GETDIFFERENCE_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLLangPackDifference;

@interface TLRPClangpack_getDifference : TLMetaRpc
@property (retain, nonatomic) NSString *lang_pack;
@property (retain, nonatomic) NSString *lang_code;
@property (assign, nonatomic) int32_t from_version;
- (Class)responseClass;
- (int)impliedResponseSignature;
@end

@interface TLRPClangpack_getDifference$langpack_getDifference : TLRPClangpack_getDifference
@end

#endif
