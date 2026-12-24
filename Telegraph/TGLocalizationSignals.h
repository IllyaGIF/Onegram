#import <Foundation/Foundation.h>
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TLLangPackDifference;

@interface TGAvailableLocalization : NSObject <NSCoding>
    
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSString *localizedTitle;
@property (nonatomic, strong, readonly) NSString *code;
    
- (instancetype)initWithTitle:(NSString *)title localizedTitle:(NSString *)localizedTitle code:(NSString *)code;
    
@end

@interface TGSuggestedLocalization : NSObject

@property (nonatomic, strong, readonly) TGAvailableLocalization *info;
@property (nonatomic, strong, readonly) NSString *continueWithLanguageString;
@property (nonatomic, strong, readonly) NSString *chooseLanguageString;
@property (nonatomic, strong, readonly) NSString *chooseLanguageOtherString;
@property (nonatomic, strong, readonly) NSString *englishLanguageNameString;

- (instancetype)initWithInfo:(TGAvailableLocalization *)info continueWithLanguageString:(NSString *)continueWithLanguageString chooseLanguageString:(NSString *)chooseLanguageString chooseLanguageOtherString:(NSString *)chooseLanguageOtherString englishLanguageNameString:(NSString *)englishLanguageNameString;

@end

@interface TGLocalizationInfo : NSObject

@property (nonatomic, strong, readonly) NSString *code;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSString *localizedTitle;
@property (nonatomic, strong, readonly) NSString *baseCode;
@property (nonatomic, strong, readonly) NSString *pluralCode;
@property (nonatomic, readonly) bool official;
@property (nonatomic, readonly) int32_t stringsCount;
@property (nonatomic, readonly) int32_t translatedCount;

- (instancetype)initWithCode:(NSString *)code title:(NSString *)title localizedTitle:(NSString *)localizedTitle baseCode:(NSString *)baseCode pluralCode:(NSString *)pluralCode official:(bool)official stringsCount:(int32_t)stringsCount translatedCount:(int32_t)translatedCount;

@end

@interface TGLocalizationSignals : NSObject

+ (SSignal *)storedLocalizations;
+ (SSignal *)suggestedLocalization;
+ (SSignal *)suggestedLocalizationData:(NSString *)code;
+ (SSignal *)availableLocalizations;
+ (SSignal *)applyLocalization:(NSString *)code;
+ (SSignal *)applyLocalization:(NSString *)code baseCode:(NSString *)baseCode languageCode:(NSString *)languageCode;
+ (SSignal *)localizationInfo:(NSString *)code;
+ (SSignal *)pollLocalization;
+ (void)mergeLocalization:(TLLangPackDifference *)next replace:(bool)replace;

@end
