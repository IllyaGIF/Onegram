#ifndef OG_TL_TLLANGPACKLANGUAGE_DECLARED
#define OG_TL_TLLANGPACKLANGUAGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLLangPackLanguage : NSObject <TLObject>

@property (retain, nonatomic) NSString *name;
@property (retain, nonatomic) NSString *native_name;
@property (retain, nonatomic) NSString *lang_code;

@end

@interface TLLangPackLanguage$langPackLanguage : TLLangPackLanguage
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSString *base_lang_code;
@property (retain, nonatomic) NSString *plural_code;
@property (assign, nonatomic) int32_t strings_count;
@property (assign, nonatomic) int32_t translated_count;
@property (retain, nonatomic) NSString *translations_url;
@end

#endif
