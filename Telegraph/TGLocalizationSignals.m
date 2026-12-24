#import "TGLocalizationSignals.h"
#import "TGCommon.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TL/TLMetaScheme.h"
#import "TGTelegramNetworking.h"

#import "../submodules/MtProtoKit/MTProtoKit/MTProtoKit.h"

#import "TGAppDelegate.h"

#import "TGDatabase.h"

#import "TGAccountSignals.h"

static NSDictionary *TGLocalizationStringsDictionary(NSArray *strings) {
    NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
    for (TLLangPackString *string in strings) {
        if ([string isKindOfClass:[TLLangPackString$langPackStringPluralized class]]) {
            TLLangPackString$langPackStringPluralized *pluralized = (TLLangPackString$langPackStringPluralized *)string;
            NSString *key = string.key;
            if (pluralized.zero_value != nil) {
                dict[[key stringByAppendingString:@"_0"]] = pluralized.zero_value;
            }
            if (pluralized.one_value != nil) {
                dict[[key stringByAppendingString:@"_1"]] = pluralized.one_value;
            }
            if (pluralized.two_value != nil) {
                dict[[key stringByAppendingString:@"_2"]] = pluralized.two_value;
            }
            if (pluralized.few_value != nil) {
                dict[[key stringByAppendingString:@"_3_10"]] = pluralized.few_value;
            }
            if (pluralized.many_value != nil) {
                dict[[key stringByAppendingString:@"_many"]] = pluralized.many_value;
            }
            if (pluralized.other_value != nil) {
                dict[[key stringByAppendingString:@"_other"]] = pluralized.other_value;
                dict[[key stringByAppendingString:@"_any"]] = pluralized.other_value;
            }
        } else if ([string isKindOfClass:[TLLangPackString$langPackString class]]) {
            dict[string.key] = ((TLLangPackString$langPackString *)string).value;
        }
    }
    return dict;
}

static SSignal *TGLocalizationLangPackSignal(NSString *code) {
    TLRPClangpack_getLangPack$langpack_getLangPack *getLangPack = [[TLRPClangpack_getLangPack$langpack_getLangPack alloc] init];
    getLangPack.lang_pack = @"";
    getLangPack.lang_code = code;
    return [[TGTelegramNetworking instance] requestSignal:getLangPack];
}

@implementation TGAvailableLocalization

- (instancetype)initWithTitle:(NSString *)title localizedTitle:(NSString *)localizedTitle code:(NSString *)code {
    self = [super init];
    if (self != nil) {
        _title = title;
        _localizedTitle = localizedTitle;
        _code = code;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
    return [self initWithTitle:[aDecoder decodeObjectForKey:@"title"] localizedTitle:[aDecoder decodeObjectForKey:@"localizedTitle"] code:[aDecoder decodeObjectForKey:@"code"]];
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
    [aCoder encodeObject:_title forKey:@"title"];
    [aCoder encodeObject:_localizedTitle forKey:@"localizedTitle"];
    [aCoder encodeObject:_code forKey:@"code"];
}

@end

@implementation TGSuggestedLocalization

- (instancetype)initWithInfo:(TGAvailableLocalization *)info continueWithLanguageString:(NSString *)continueWithLanguageString chooseLanguageString:(NSString *)chooseLanguageString chooseLanguageOtherString:(NSString *)chooseLanguageOtherString englishLanguageNameString:(NSString *)englishLanguageNameString {
    self = [super init];
    if (self != nil) {
        _info = info;
        _continueWithLanguageString = continueWithLanguageString;
        _chooseLanguageString = chooseLanguageString;
        _chooseLanguageOtherString = chooseLanguageOtherString;
        _englishLanguageNameString = englishLanguageNameString;
    }
    return self;
}

@end

@implementation TGLocalizationInfo

- (instancetype)initWithCode:(NSString *)code title:(NSString *)title localizedTitle:(NSString *)localizedTitle baseCode:(NSString *)baseCode pluralCode:(NSString *)pluralCode official:(bool)official stringsCount:(int32_t)stringsCount translatedCount:(int32_t)translatedCount {
    self = [super init];
    if (self != nil) {
        _code = code;
        _title = title;
        _localizedTitle = localizedTitle;
        _baseCode = baseCode;
        _pluralCode = pluralCode;
        _official = official;
        _stringsCount = stringsCount;
        _translatedCount = translatedCount;
    }
    return self;
}

@end

@implementation TGLocalizationSignals

+ (SSignal *)suggestedLocalization {
    return [[[TGTelegramNetworking instance] requestSignal:[[TLRPChelp_getConfig$help_getConfig alloc] init]] mapToSignal:^SSignal *(TLConfig *result) {
        if (result.suggested_lang_code.length != 0 && ![result.suggested_lang_code isEqual:currentNativeLocalization().languageCode]) {
            return [self suggestedLocalizationData:result.suggested_lang_code];
        } else {
            return [SSignal single:nil];
        }
    }];
}

+ (SSignal *)suggestedLocalizationData:(NSString *)code {
    TLRPClangpack_getStrings$langpack_getStrings *getStrings = [[TLRPClangpack_getStrings$langpack_getStrings alloc] init];
    getStrings.lang_code = code;
    getStrings.keys = @[@"Login.ContinueWithLocalization", @"Localization.ChooseLanguage", @"Localization.LanguageOther", @"Localization.EnglishLanguageName"];
    return [[SSignal combineSignals:@[[self availableLocalizations], [[TGTelegramNetworking instance] requestSignal:getStrings]]] map:^id(NSArray *values) {
        for (TGAvailableLocalization *info in values[0]) {
            if ([info.code isEqual:code]) {
                NSString *continueWithString = @"Contiune";
                NSString *chooseLanguageString = @"Choose Language";
                NSString *chooseLanguageOtherString = @"Other";
                NSString *englishLanguageNameString = @"English";
                for (TLLangPackString *string in values[1]) {
                    if ([string isKindOfClass:[TLLangPackString$langPackString class]]) {
                        NSString *value = ((TLLangPackString$langPackString *)string).value;
                        if ([string.key isEqualToString:@"Login.ContinueWithLocalization"]) {
                            continueWithString = value;
                        } else if ([string.key isEqualToString:@"Localization.ChooseLanguage"]) {
                            chooseLanguageString = value;
                        } else if ([string.key isEqualToString:@"Localization.LanguageOther"]) {
                            chooseLanguageOtherString = value;
                        } else if ([string.key isEqualToString:@"Localization.EnglishLanguageName"]) {
                            englishLanguageNameString = value;
                        }
                    }
                }
                
                return [[TGSuggestedLocalization alloc] initWithInfo:info continueWithLanguageString:continueWithString chooseLanguageString:chooseLanguageString chooseLanguageOtherString:chooseLanguageOtherString englishLanguageNameString:englishLanguageNameString];
            }
        }
        return nil;
    }];
}

+ (NSString *)filePath {
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:@"localizations.data"];
}

+ (SSignal *)storedLocalizations {
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber) {
        NSData *data = [NSData dataWithContentsOfFile:[self filePath]];
        if (data.length == 0) {
            [subscriber putCompletion];
        } else {
            @try
            {
                NSArray *localizations = [NSKeyedUnarchiver unarchiveObjectWithData:data];
                [subscriber putNext:localizations];
            }
            @catch (NSException *e)
            {
            }
            [subscriber putCompletion];
        }
        return nil;
    }];
}

+ (void)storeLocalizations:(NSArray *)localizations {
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:localizations];
    [data writeToFile:[self filePath] atomically:true];
}

+ (SSignal *)availableLocalizations {
    TLRPClangpack_getLanguages$langpack_getLanguages *getLanguages = [[TLRPClangpack_getLanguages$langpack_getLanguages alloc] init];
    return [[[[TGTelegramNetworking instance] requestSignal:getLanguages] map:^id(NSArray *list) {
        NSMutableArray *result = [[NSMutableArray alloc] init];
        for (TLLangPackLanguage *desc in list) {
            NSString *code = desc.lang_code;
            [result addObject:[[TGAvailableLocalization alloc] initWithTitle:desc.name localizedTitle:desc.native_name code:code]];
        }
        return result;
    }] onNext:^(NSArray *next) {
        [self storeLocalizations:next];
    }];
}

+ (SSignal *)applyLocalization:(NSString *)code {
    return [self applyLocalization:code baseCode:nil languageCode:nil];
}

+ (SSignal *)applyLocalization:(NSString *)code baseCode:(NSString *)baseCode languageCode:(NSString *)languageCode {
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber) {
        SMetaDisposable *disposable = [[SMetaDisposable alloc] init];
        
        [[[TGTelegramNetworking instance] context] updateApiEnvironment:^MTApiEnvironment *(MTApiEnvironment *apiEnvironment) {
            return [apiEnvironment withUpdatedLangPackCode:code];
        }];
        
        [TGDatabaseInstance() setCustomProperty:@"checkedLocalization" value:[code dataUsingEncoding:NSUTF8StringEncoding]];
        
        [[[TGTelegramNetworking instance] context] performBatchUpdates:^{
            SSignal *packsSignal = nil;
            if (baseCode.length != 0 && ![baseCode isEqualToString:code]) {
                packsSignal = [SSignal combineSignals:@[TGLocalizationLangPackSignal(baseCode), TGLocalizationLangPackSignal(code)]];
            } else {
                packsSignal = [TGLocalizationLangPackSignal(code) map:^id(TLLangPackDifference *next) {
                    return @[next];
                }];
            }
            [disposable setDisposable:[packsSignal startWithNext:^(NSArray *differences) {
                NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
                for (TLLangPackDifference *difference in differences) {
                    [dict addEntriesFromDictionary:TGLocalizationStringsDictionary(difference.strings)];
                }
                TLLangPackDifference *next = differences.lastObject;
                TGDispatchOnMainThread(^{
                    TGLocalization *currentLocalization = [[TGLocalization alloc] initWithVersion:next.version code:next.lang_code languageCode:languageCode dict:dict isActive:true];
                    setCurrentNativeLocalization(currentLocalization, true);
                    [TGAppDelegateInstance resetLocalization];
                    [TGAppDelegateInstance updatePushRegistration];
                    [subscriber putCompletion];
                });
            } error:^(id error) {
                [subscriber putError:error];
            } completed:nil]];
        }];
        
        return disposable;
    }];
}

+ (SSignal *)localizationInfo:(NSString *)code {
    TLRPClangpack_getLanguage$langpack_getLanguage *getLanguage = [[TLRPClangpack_getLanguage$langpack_getLanguage alloc] init];
    getLanguage.lang_pack = @"";
    getLanguage.lang_code = code;
    return [[[TGTelegramNetworking instance] requestSignal:getLanguage] map:^id(TLLangPackLanguage *language) {
        if (![language isKindOfClass:[TLLangPackLanguage$langPackLanguage class]] || language.lang_code.length == 0) {
            return nil;
        }
        TLLangPackLanguage$langPackLanguage *concreteLanguage = (TLLangPackLanguage$langPackLanguage *)language;
        NSString *baseCode = (concreteLanguage.flags & (1 << 1)) != 0 ? concreteLanguage.base_lang_code : nil;
        return [[TGLocalizationInfo alloc] initWithCode:concreteLanguage.lang_code title:concreteLanguage.name localizedTitle:concreteLanguage.native_name baseCode:baseCode pluralCode:concreteLanguage.plural_code official:(concreteLanguage.flags & (1 << 0)) != 0 stringsCount:concreteLanguage.strings_count translatedCount:concreteLanguage.translated_count];
    }];
}

+ (SSignal *)pollLocalization {
    TGLocalization *current = currentNativeLocalization();
    if (current.code.length == 0)
        return [SSignal complete];
    
    TLRPClangpack_getDifference$langpack_getDifference *getDifference = [[TLRPClangpack_getDifference$langpack_getDifference alloc] init];
    getDifference.lang_pack = @"";
    getDifference.lang_code = current.code;
    getDifference.from_version = current.version;
    return [[[TGTelegramNetworking instance] requestSignal:getDifference] onNext:^(TLLangPackDifference *next) {
        NSDictionary *dict = TGLocalizationStringsDictionary(next.strings);
        if (dict.count == 0 && next.version == current.version)
            return;
        TGLocalization *currentLocalization = dict.count == 0 ? [current withUpdatedVersion:next.version] : [current mergedWith:dict version:next.version];
        TGDispatchOnMainThread(^{
            setCurrentNativeLocalization(currentLocalization, false);
            [TGAppDelegateInstance resetLocalization];
        });
    }];
}

+ (void)mergeLocalization:(TLLangPackDifference *)next replace:(bool)replace {
    NSDictionary *dict = TGLocalizationStringsDictionary(next.strings);
    TGLocalization *current = currentNativeLocalization();
    TGLocalization *localization = nil;
    if (replace)
        localization = [[TGLocalization alloc] initWithVersion:next.version code:next.lang_code languageCode:[next.lang_code isEqualToString:current.code] ? current.languageCode : nil dict:dict isActive:true];
    else if (dict.count == 0)
    {
        if (next.version == current.version)
            return;
        localization = [current withUpdatedVersion:next.version];
    }
    else
        localization = [current mergedWith:dict version:next.version];
    TGDispatchOnMainThread(^{
        setCurrentNativeLocalization(localization, false);
        [TGAppDelegateInstance resetLocalization];
    });
}

@end
