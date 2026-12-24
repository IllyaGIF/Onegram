#import <Foundation/Foundation.h>

@class SSignal;

typedef enum {
    TGOnegramTranslatorProviderGoogle = 0,
    TGOnegramTranslatorProviderMicrosoft = 1,
    TGOnegramTranslatorProviderDeepL = 2,
    TGOnegramTranslatorProviderLLM = 3,
    TGOnegramTranslatorProviderTelegram = 4,
    TGOnegramTranslatorProviderYandex = 5
} TGOnegramTranslatorProvider;

@interface TGOnegramTranslation : NSObject

@property (nonatomic, readonly) NSString *text;
@property (nonatomic, readonly) NSString *sourceLanguage;
@property (nonatomic, readonly) NSString *targetLanguage;
@property (nonatomic, strong, readonly) NSArray *entities;

- (instancetype)initWithText:(NSString *)text sourceLanguage:(NSString *)sourceLanguage targetLanguage:(NSString *)targetLanguage entities:(NSArray *)entities;

@end

@interface TGOnegramTranslator : NSObject

+ (NSArray *)providerTitles;
+ (NSArray *)languageCodes;
+ (NSString *)displayNameForLanguage:(NSString *)code;
+ (NSString *)targetLanguage;
+ (NSString *)detectedLanguageForText:(NSString *)text;
+ (bool)shouldOfferTranslationForText:(NSString *)text;

+ (SSignal *)translateText:(NSString *)text;
+ (SSignal *)translateText:(NSString *)text targetLanguage:(NSString *)targetLanguage;
+ (SSignal *)translateText:(NSString *)text entities:(NSArray *)entities targetLanguage:(NSString *)targetLanguage;
+ (bool)providerPreservesFormatting;
+ (void)clearCache;
+ (NSUInteger)cachedTranslationsCount;

@end
