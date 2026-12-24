#ifndef OG_TL_TLLANGPACKDIFFERENCE_DECLARED
#define OG_TL_TLLANGPACKDIFFERENCE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLLangPackDifference : NSObject <TLObject>

@property (retain, nonatomic) NSString *lang_code;
@property (assign, nonatomic) int32_t from_version;
@property (assign, nonatomic) int32_t version;
@property (retain, nonatomic) NSArray *strings;

@end

@interface TLLangPackDifference$langPackDifference : TLLangPackDifference
@end

#endif
