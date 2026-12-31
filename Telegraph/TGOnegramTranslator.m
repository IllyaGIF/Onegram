#import "TGOnegramTranslator.h"
#import "TGTLDynamic.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityBold.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityItalic.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityCode.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityPre.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityTextUrl.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityUrl.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityMention.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityHashtag.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityEmail.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityPhone.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityBotCommand.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityCashtag.h"
#import "TGTelegramNetworking.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"
#import "../legacy/TelegraphKit/TGCommon.h"

#import "TGOnegramSettings.h"
#import "TGOnegramAI.h"
#import "TGOnegramTranslatorMarkup.h"
#import "TGAppDelegate.h"

static NSString *const TGOnegramTranslatorErrorDomain = @"TGOnegramTranslator";
static const NSTimeInterval TGOnegramTranslatorTimeout = 20.0;
static const NSUInteger TGOnegramTranslatorMaximumLength = 5000;

@implementation TGOnegramTranslation

- (instancetype)initWithText:(NSString *)text sourceLanguage:(NSString *)sourceLanguage targetLanguage:(NSString *)targetLanguage
{
    self = [super init];
    if (self != nil)
    {
        _text = text;
        _sourceLanguage = [sourceLanguage lowercaseString];
        _targetLanguage = targetLanguage;
    }
    return self;
}

- (instancetype)initWithText:(NSString *)text sourceLanguage:(NSString *)sourceLanguage targetLanguage:(NSString *)targetLanguage entities:(NSArray *)entities
{
    self = [self initWithText:text sourceLanguage:sourceLanguage targetLanguage:targetLanguage];
    if (self != nil)
        _entities = entities;
    return self;
}

@end

static NSError *TGOnegramTranslatorError(NSString *description)
{
    return [NSError errorWithDomain:TGOnegramTranslatorErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: description ?: TGLocalized(@"Translator.Error.Generic")}];
}

static NSString *TGOnegramTranslatorQueryEscape(NSString *string)
{
    return (__bridge_transfer NSString *)CFURLCreateStringByAddingPercentEscapes(kCFAllocatorDefault, (__bridge CFStringRef)string, NULL, CFSTR(":/?#[]@!$&'()*+,;=\n\r"), kCFStringEncodingUTF8);
}

static NSString *TGOnegramTranslatorFormBody(NSArray *pairs)
{
    NSMutableArray *components = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index + 1 < pairs.count; index += 2)
        [components addObject:[[NSString alloc] initWithFormat:@"%@=%@", TGOnegramTranslatorQueryEscape(pairs[index]), TGOnegramTranslatorQueryEscape(pairs[index + 1])]];
    return [components componentsJoinedByString:@"&"];
}

@implementation TGOnegramTranslator

+ (NSArray *)providerTitles
{
    return @[@"Google", @"Microsoft (Bing)", @"DeepL", TGLocalized(@"Translator.Provider.LLM"), @"Telegram", TGLocalized(@"Translator.Provider.Yandex")];
}

+ (NSArray *)languageCodes
{
    return @[@"en", @"ru", @"uk", @"be", @"kk", @"uz", @"de", @"fr", @"es", @"it", @"pt", @"pl", @"cs", @"nl", @"sv", @"fi", @"no", @"da", @"tr", @"ar", @"fa", @"he", @"hi", @"zh", @"ja", @"ko", @"id", @"vi", @"th", @"el", @"ro", @"hu", @"bg", @"sr", @"hr", @"ka", @"hy", @"az", @"et", @"lv", @"lt"];
}

+ (NSString *)displayNameForLanguage:(NSString *)code
{
    if (code.length == 0)
        return @"";
    NSLocale *locale = [[NSLocale alloc] initWithLocaleIdentifier:[self appLanguage]];
    NSString *name = [locale displayNameForKey:NSLocaleLanguageCode value:code];
    if (name.length == 0)
        return code;
    return [[[name substringToIndex:1] uppercaseString] stringByAppendingString:[name substringFromIndex:1]];
}

+ (NSString *)appLanguage
{
    NSString *code = effectiveLocalization().languageCode;
    if (code.length == 0)
        code = [[NSLocale preferredLanguages] firstObject] ?: @"en";
    NSRange separator = [code rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]];
    if (separator.location != NSNotFound)
        code = [code substringToIndex:separator.location];
    return [code lowercaseString];
}

+ (NSString *)targetLanguage
{
    NSString *target = [TGOnegramSettings stringForKey:TGOnegramSettingTranslatorTargetLanguage];
    return target.length != 0 ? target : [self appLanguage];
}

+ (NSString *)detectedLanguageForText:(NSString *)text
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    if (text.length == 0 || NSClassFromString(@"NSLinguisticTagger") == nil)
        return nil;
    NSLinguisticTagger *tagger = [[NSLinguisticTagger alloc] initWithTagSchemes:@[NSLinguisticTagSchemeLanguage] options:0];
    tagger.string = text.length > 400 ? [text substringToIndex:400] : text;
    NSString *language = [tagger tagAtIndex:0 scheme:NSLinguisticTagSchemeLanguage tokenRange:NULL sentenceRange:NULL];
    if (language.length == 0 || [language isEqualToString:@"und"])
        return nil;
    NSRange separator = [language rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]];
    return separator.location == NSNotFound ? language : [language substringToIndex:separator.location];
#else
    return nil;
#endif
}

+ (bool)shouldOfferTranslationForText:(NSString *)text
{
    if (![TGOnegramSettings boolForKey:TGOnegramSettingTranslatorShowButton] || [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0)
        return false;
    NSString *language = [self detectedLanguageForText:text];
    if (language == nil)
        return true;
    if ([language isEqualToString:[self targetLanguage]])
        return false;
    return ![[TGOnegramSettings arrayForKey:TGOnegramSettingTranslatorSkipLanguages] containsObject:language];
}

+ (NSData *)performRequest:(NSMutableURLRequest *)request statusCode:(NSInteger *)statusCode error:(NSError **)error
{
    request.timeoutInterval = TGOnegramTranslatorTimeout;
    request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    [request setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 12_5 like Mac OS X)" forHTTPHeaderField:@"User-Agent"];
    NSHTTPURLResponse *response = nil;
    NSError *connectionError = nil;
    NSData *data = [NSURLConnection sendSynchronousRequest:request returningResponse:&response error:&connectionError];
    if (statusCode != NULL)
        *statusCode = [response isKindOfClass:[NSHTTPURLResponse class]] ? response.statusCode : 0;
    if (data == nil && error != NULL)
        *error = TGOnegramTranslatorError(connectionError.localizedDescription ?: TGLocalized(@"Translator.Error.Network"));
    return data;
}

+ (id)jsonFromData:(NSData *)data
{
    if (data.length == 0)
        return nil;
    return [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
}

+ (TGOnegramTranslation *)googleTranslate:(NSString *)text target:(NSString *)target error:(NSError **)error
{
    NSMutableURLRequest *request = [[NSMutableURLRequest alloc] initWithURL:[NSURL URLWithString:@"https://translate.googleapis.com/translate_a/single"]];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/x-www-form-urlencoded; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [TGOnegramTranslatorFormBody(@[@"client", @"gtx", @"sl", @"auto", @"tl", target, @"dt", @"t", @"ie", @"UTF-8", @"oe", @"UTF-8", @"q", text]) dataUsingEncoding:NSUTF8StringEncoding];
    NSInteger status = 0;
    id json = [self jsonFromData:[self performRequest:request statusCode:&status error:error]];
    NSArray *root = [json isKindOfClass:[NSArray class]] ? json : nil;
    if (root.count == 0 || ![root[0] isKindOfClass:[NSArray class]])
    {
        if (error != NULL && *error == nil)
            *error = TGOnegramTranslatorError(status == 429 ? TGLocalized(@"Translator.Error.RateLimit") : nil);
        return nil;
    }
    NSMutableString *result = [[NSMutableString alloc] init];
    for (id segment in (NSArray *)root[0])
    {
        NSArray *parts = [segment isKindOfClass:[NSArray class]] ? segment : nil;
        if (parts.count != 0 && [parts[0] isKindOfClass:[NSString class]])
            [result appendString:parts[0]];
    }
    NSString *source = root.count > 2 && [root[2] isKindOfClass:[NSString class]] ? root[2] : nil;
    return [[TGOnegramTranslation alloc] initWithText:result sourceLanguage:source targetLanguage:target];
}

+ (NSString *)microsoftToken:(NSError **)error
{
    static NSString *cachedToken = nil;
    static CFAbsoluteTime cachedTime = 0.0;
    @synchronized (self)
    {
        if (cachedToken != nil && CFAbsoluteTimeGetCurrent() - cachedTime < 8.0 * 60.0)
            return cachedToken;
    }
    NSMutableURLRequest *request = [[NSMutableURLRequest alloc] initWithURL:[NSURL URLWithString:@"https://edge.microsoft.com/translate/auth"]];
    NSInteger status = 0;
    NSData *data = [self performRequest:request statusCode:&status error:error];
    NSString *token = data.length != 0 && status == 200 ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
    if (token.length == 0)
    {
        if (error != NULL && *error == nil)
            *error = TGOnegramTranslatorError(nil);
        return nil;
    }
    @synchronized (self)
    {
        cachedToken = token;
        cachedTime = CFAbsoluteTimeGetCurrent();
    }
    return token;
}

+ (TGOnegramTranslation *)microsoftTranslate:(NSString *)text target:(NSString *)target html:(bool)html error:(NSError **)error
{
    NSString *token = [self microsoftToken:error];
    if (token == nil)
        return nil;
    NSString *url = [[NSString alloc] initWithFormat:@"https://api-edge.cognitive.microsofttranslator.com/translate?api-version=3.0&to=%@%@", TGOnegramTranslatorQueryEscape(target), html ? @"&textType=html" : @""];
    NSMutableURLRequest *request = [[NSMutableURLRequest alloc] initWithURL:[NSURL URLWithString:url]];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/json; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
    [request setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:@[@{@"Text": text}] options:0 error:nil];
    NSInteger status = 0;
    id json = [self jsonFromData:[self performRequest:request statusCode:&status error:error]];
    NSArray *entries = [json isKindOfClass:[NSArray class]] ? json : nil;
    NSDictionary *entry = entries.count != 0 && [entries[0] isKindOfClass:[NSDictionary class]] ? entries[0] : nil;
    NSArray *translations = [entry[@"translations"] isKindOfClass:[NSArray class]] ? entry[@"translations"] : nil;
    NSDictionary *translation = translations.count != 0 && [translations[0] isKindOfClass:[NSDictionary class]] ? translations[0] : nil;
    NSString *result = translation[@"text"];
    if (![result isKindOfClass:[NSString class]])
    {
        if (error != NULL && *error == nil)
            *error = TGOnegramTranslatorError(status == 429 ? TGLocalized(@"Translator.Error.RateLimit") : nil);
        return nil;
    }
    NSDictionary *detected = entry[@"detectedLanguage"];
    NSString *source = [detected isKindOfClass:[NSDictionary class]] && [detected[@"language"] isKindOfClass:[NSString class]] ? detected[@"language"] : nil;
    return [[TGOnegramTranslation alloc] initWithText:result sourceLanguage:source targetLanguage:target];
}

+ (TGOnegramTranslation *)deeplTranslate:(NSString *)text target:(NSString *)target html:(bool)html error:(NSError **)error
{
    NSString *key = [TGOnegramSettings secretForKey:TGOnegramSecretTranslatorDeepLKey];
    if (key.length == 0)
    {
        if (error != NULL)
            *error = TGOnegramTranslatorError(TGLocalized(@"Translator.Error.NoKey"));
        return nil;
    }
    NSString *host = [key hasSuffix:@":fx"] ? @"https://api-free.deepl.com/v2/translate" : @"https://api.deepl.com/v2/translate";
    NSMutableURLRequest *request = [[NSMutableURLRequest alloc] initWithURL:[NSURL URLWithString:host]];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/x-www-form-urlencoded; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
    [request setValue:[@"DeepL-Auth-Key " stringByAppendingString:key] forHTTPHeaderField:@"Authorization"];
    NSMutableArray *pairs = [[NSMutableArray alloc] initWithArray:@[@"text", text, @"target_lang", [target uppercaseString]]];
    if (html)
        [pairs addObjectsFromArray:@[@"tag_handling", @"html"]];
    request.HTTPBody = [TGOnegramTranslatorFormBody(pairs) dataUsingEncoding:NSUTF8StringEncoding];
    NSInteger status = 0;
    id json = [self jsonFromData:[self performRequest:request statusCode:&status error:error]];
    NSArray *translations = [json isKindOfClass:[NSDictionary class]] ? json[@"translations"] : nil;
    NSDictionary *translation = [translations isKindOfClass:[NSArray class]] && translations.count != 0 ? translations[0] : nil;
    NSString *result = [translation isKindOfClass:[NSDictionary class]] ? translation[@"text"] : nil;
    if (![result isKindOfClass:[NSString class]])
    {
        if (error != NULL && *error == nil)
            *error = TGOnegramTranslatorError(status == 403 ? TGLocalized(@"Translator.Error.BadKey") : (status == 456 ? TGLocalized(@"Translator.Error.Quota") : nil));
        return nil;
    }
    NSString *source = [translation[@"detected_source_language"] isKindOfClass:[NSString class]] ? translation[@"detected_source_language"] : nil;
    return [[TGOnegramTranslation alloc] initWithText:result sourceLanguage:source targetLanguage:target];
}

+ (NSString *)llmPromptForLanguageName:(NSString *)languageName
{
    NSString *custom = [[TGOnegramSettings stringForKey:TGOnegramSettingTranslatorLLMPrompt] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (custom.length != 0)
    {
        if ([custom rangeOfString:@"{language}"].location != NSNotFound)
            return [custom stringByReplacingOccurrencesOfString:@"{language}" withString:languageName];
        return [[NSString alloc] initWithFormat:@"%@\nTarget language: %@.", custom, languageName];
    }
    return [[NSString alloc] initWithFormat:@"Translate the user's message into %@. Reply with the translation only, keep formatting, emoji, names and links unchanged.", languageName];
}

+ (TGOnegramTranslation *)llmTranslate:(NSString *)text target:(NSString *)target html:(bool)html error:(NSError **)error
{
    NSString *languageName = [[[NSLocale alloc] initWithLocaleIdentifier:@"en"] displayNameForKey:NSLocaleLanguageCode value:target] ?: target;
    NSString *prompt = [self llmPromptForLanguageName:languageName];
    if (html)
        prompt = [prompt stringByAppendingString:@"\nThe message is HTML markup. Keep every tag and attribute exactly as it is, translate only the text between tags and do not add new tags. Copy the text inside elements marked translate=\"no\" without changes."];
    NSString *result = [TGOnegramAI completeWithSystemPrompt:prompt messages:@[@{@"role": @"user", @"content": text}] temperature:0.2 error:error];
    if (result.length == 0)
        return nil;
    return [[TGOnegramTranslation alloc] initWithText:result sourceLanguage:[self detectedLanguageForText:text] targetLanguage:target];
}

+ (NSString *)yandexSessionIdentifier
{
    static NSString *identifier = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        CFUUIDRef uuid = CFUUIDCreate(kCFAllocatorDefault);
        NSString *value = (__bridge_transfer NSString *)CFUUIDCreateString(kCFAllocatorDefault, uuid);
        CFRelease(uuid);
        identifier = [[[value stringByReplacingOccurrencesOfString:@"-" withString:@""] lowercaseString] stringByAppendingString:@"-0-0"];
    });
    return identifier;
}

+ (TGOnegramTranslation *)yandexTranslate:(NSString *)text target:(NSString *)target error:(NSError **)error
{
    NSString *query = TGOnegramTranslatorFormBody(@[@"id", [self yandexSessionIdentifier], @"srv", @"android"]);
    NSMutableURLRequest *request = [[NSMutableURLRequest alloc] initWithURL:[NSURL URLWithString:[@"https://translate.yandex.net/api/v1/tr.json/translate?" stringByAppendingString:query]]];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/x-www-form-urlencoded; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [TGOnegramTranslatorFormBody(@[@"text", text, @"lang", target]) dataUsingEncoding:NSUTF8StringEncoding];
    NSInteger status = 0;
    id json = [self jsonFromData:[self performRequest:request statusCode:&status error:error]];
    NSArray *texts = [json isKindOfClass:[NSDictionary class]] ? json[@"text"] : nil;
    if (![texts isKindOfClass:[NSArray class]] || texts.count == 0)
    {
        if (error != NULL && *error == nil)
            *error = TGOnegramTranslatorError([json isKindOfClass:[NSDictionary class]] && [json[@"message"] isKindOfClass:[NSString class]] ? json[@"message"] : nil);
        return nil;
    }
    NSMutableString *result = [[NSMutableString alloc] init];
    for (id part in texts)
    {
        if ([part isKindOfClass:[NSString class]])
            [result appendString:part];
    }
    NSString *source = nil;
    NSString *lang = [json[@"lang"] isKindOfClass:[NSString class]] ? json[@"lang"] : nil;
    NSRange dash = [lang rangeOfString:@"-"];
    if (dash.location != NSNotFound)
        source = [lang substringToIndex:dash.location];
    return [[TGOnegramTranslation alloc] initWithText:result sourceLanguage:source ?: [self detectedLanguageForText:text] targetLanguage:target];
}

+ (NSArray *)batchTranslateTexts:(NSArray *)texts provider:(TGOnegramTranslatorProvider)provider target:(NSString *)target sourceLanguage:(NSString **)sourceLanguage error:(NSError **)error
{
    NSMutableArray *pairs = [[NSMutableArray alloc] init];
    for (NSString *text in texts)
        [pairs addObjectsFromArray:@[provider == TGOnegramTranslatorProviderYandex ? @"text" : @"q", text]];
    NSMutableURLRequest *request = nil;
    if (provider == TGOnegramTranslatorProviderYandex)
    {
        NSString *query = TGOnegramTranslatorFormBody(@[@"id", [self yandexSessionIdentifier], @"srv", @"android"]);
        request = [[NSMutableURLRequest alloc] initWithURL:[NSURL URLWithString:[@"https://translate.yandex.net/api/v1/tr.json/translate?" stringByAppendingString:query]]];
        [pairs addObjectsFromArray:@[@"lang", target]];
    }
    else
    {
        NSString *query = TGOnegramTranslatorFormBody(@[@"client", @"gtx", @"sl", @"auto", @"tl", target, @"dt", @"t", @"ie", @"UTF-8", @"oe", @"UTF-8"]);
        request = [[NSMutableURLRequest alloc] initWithURL:[NSURL URLWithString:[@"https://translate.googleapis.com/translate_a/t?" stringByAppendingString:query]]];
    }
    request.HTTPMethod = @"POST";
    [request setValue:@"application/x-www-form-urlencoded; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [TGOnegramTranslatorFormBody(pairs) dataUsingEncoding:NSUTF8StringEncoding];
    NSInteger status = 0;
    id json = [self jsonFromData:[self performRequest:request statusCode:&status error:error]];
    NSMutableArray *results = [[NSMutableArray alloc] init];
    NSString *source = nil;
    if (provider == TGOnegramTranslatorProviderYandex)
    {
        NSArray *values = [json isKindOfClass:[NSDictionary class]] ? json[@"text"] : nil;
        if ([values isKindOfClass:[NSArray class]])
        {
            for (id value in values)
            {
                if ([value isKindOfClass:[NSString class]])
                    [results addObject:value];
            }
        }
        NSString *lang = [json isKindOfClass:[NSDictionary class]] && [json[@"lang"] isKindOfClass:[NSString class]] ? json[@"lang"] : nil;
        NSRange dash = [lang rangeOfString:@"-"];
        if (dash.location != NSNotFound)
            source = [lang substringToIndex:dash.location];
    }
    else if ([json isKindOfClass:[NSArray class]])
    {
        for (id item in (NSArray *)json)
        {
            if ([item isKindOfClass:[NSString class]])
                [results addObject:item];
            else if ([item isKindOfClass:[NSArray class]] && [(NSArray *)item count] != 0 && [((NSArray *)item)[0] isKindOfClass:[NSString class]])
            {
                [results addObject:((NSArray *)item)[0]];
                if (source == nil && [(NSArray *)item count] > 1 && [((NSArray *)item)[1] isKindOfClass:[NSString class]])
                    source = ((NSArray *)item)[1];
            }
        }
    }
    if (results.count != texts.count)
    {
        if (error != NULL && *error == nil)
            *error = TGOnegramTranslatorError(status == 429 ? TGLocalized(@"Translator.Error.RateLimit") : nil);
        return nil;
    }
    if (sourceLanguage != NULL)
        *sourceLanguage = source;
    return results;
}

+ (NSArray *)batchedTranslationsOfTexts:(NSArray *)texts provider:(TGOnegramTranslatorProvider)provider target:(NSString *)target sourceLanguage:(NSString **)sourceLanguage error:(NSError **)error
{
    static const NSUInteger maximumItems = 50;
    static const NSUInteger maximumLength = 4000;
    NSMutableArray *results = [[NSMutableArray alloc] init];
    NSMutableArray *batch = [[NSMutableArray alloc] init];
    NSUInteger batchLength = 0;
    NSString *firstSource = nil;
    for (NSUInteger index = 0; index <= texts.count; index++)
    {
        NSString *text = index < texts.count ? texts[index] : nil;
        if (batch.count != 0 && (text == nil || batch.count >= maximumItems || batchLength + text.length > maximumLength))
        {
            NSString *source = nil;
            NSArray *translated = [self batchTranslateTexts:batch provider:provider target:target sourceLanguage:&source error:error];
            if (translated == nil)
                return nil;
            if (firstSource == nil)
                firstSource = source;
            [results addObjectsFromArray:translated];
            [batch removeAllObjects];
            batchLength = 0;
        }
        if (text != nil)
        {
            [batch addObject:text];
            batchLength += text.length;
        }
    }
    if (sourceLanguage != NULL)
        *sourceLanguage = firstSource;
    return results;
}

+ (SSignal *)translateText:(NSString *)text
{
    return [self translateText:text targetLanguage:[self targetLanguage]];
}

+ (TGTLDynamicObject *)dynamicEntityForEntity:(TGMessageEntity *)entity textLength:(NSUInteger)textLength
{
    NSRange range = entity.range;
    if (range.length == 0 || range.location + range.length > textLength)
        return nil;
    NSMutableDictionary *fields = [[NSMutableDictionary alloc] initWithDictionary:@{@"offset": @((int32_t)range.location), @"length": @((int32_t)range.length)}];
    NSString *constructor = nil;
    if ([entity isKindOfClass:[TGMessageEntityBold class]])
        constructor = @"messageEntityBold";
    else if ([entity isKindOfClass:[TGMessageEntityItalic class]])
        constructor = @"messageEntityItalic";
    else if ([entity isKindOfClass:[TGMessageEntityUnderline class]])
        constructor = @"messageEntityUnderline";
    else if ([entity isKindOfClass:[TGMessageEntityStrikethrough class]])
        constructor = @"messageEntityStrike";
    else if ([entity isKindOfClass:[TGMessageEntitySpoiler class]])
        constructor = @"messageEntitySpoiler";
    else if ([entity isKindOfClass:[TGMessageEntityCode class]])
        constructor = @"messageEntityCode";
    else if ([entity isKindOfClass:[TGMessageEntityPre class]])
    {
        constructor = @"messageEntityPre";
        fields[@"language"] = ((TGMessageEntityPre *)entity).language ?: @"";
    }
    else if ([entity isKindOfClass:[TGMessageEntityTextUrl class]])
    {
        if (((TGMessageEntityTextUrl *)entity).url.length == 0)
            return nil;
        constructor = @"messageEntityTextUrl";
        fields[@"url"] = ((TGMessageEntityTextUrl *)entity).url;
    }
    else if ([entity isKindOfClass:[TGMessageEntityCustomEmoji class]])
    {
        constructor = @"messageEntityCustomEmoji";
        fields[@"document_id"] = @(((TGMessageEntityCustomEmoji *)entity).documentId);
    }
    else if ([entity isKindOfClass:[TGMessageEntityBlockquote class]])
        constructor = @"messageEntityBlockquote";
    else if ([entity isKindOfClass:[TGMessageEntityFormattedDate class]])
    {
        constructor = @"messageEntityFormattedDate";
        fields[@"flags"] = @(((TGMessageEntityFormattedDate *)entity).formatFlags);
        fields[@"date"] = @(((TGMessageEntityFormattedDate *)entity).date);
    }
    if (constructor == nil)
        return nil;
    return [TGTLDynamicObject objectWithConstructor:constructor fields:fields];
}

+ (TGMessageEntity *)entityForDynamicEntity:(TGTLDynamicObject *)object textLength:(NSUInteger)textLength
{
    if (![object isKindOfClass:[TGTLDynamicObject class]])
        return nil;
    int32_t offset = [object int32Field:@"offset"];
    int32_t length = [object int32Field:@"length"];
    if (offset < 0 || length <= 0 || (NSUInteger)offset + (NSUInteger)length > textLength)
        return nil;
    NSRange range = NSMakeRange((NSUInteger)offset, (NSUInteger)length);
    if ([object isConstructor:@"messageEntityBold"])
        return [[TGMessageEntityBold alloc] initWithRange:range];
    if ([object isConstructor:@"messageEntityItalic"])
        return [[TGMessageEntityItalic alloc] initWithRange:range];
    if ([object isConstructor:@"messageEntityUnderline"])
        return [[TGMessageEntityUnderline alloc] initWithRange:range];
    if ([object isConstructor:@"messageEntityStrike"])
        return [[TGMessageEntityStrikethrough alloc] initWithRange:range];
    if ([object isConstructor:@"messageEntitySpoiler"])
        return [[TGMessageEntitySpoiler alloc] initWithRange:range];
    if ([object isConstructor:@"messageEntityCode"])
        return [[TGMessageEntityCode alloc] initWithRange:range];
    if ([object isConstructor:@"messageEntityPre"])
        return [[TGMessageEntityPre alloc] initWithRange:range language:[object stringField:@"language"]];
    if ([object isConstructor:@"messageEntityTextUrl"])
    {
        NSString *url = [object stringField:@"url"];
        return url.length != 0 ? [[TGMessageEntityTextUrl alloc] initWithRange:range url:url] : nil;
    }
    if ([object isConstructor:@"messageEntityBlockquote"])
        return [[TGMessageEntityBlockquote alloc] initWithRange:range];
    if ([object isConstructor:@"messageEntityFormattedDate"])
        return [[TGMessageEntityFormattedDate alloc] initWithRange:range date:[object int32Field:@"date"] formatFlags:[object int32Field:@"flags"]];
    if ([object isConstructor:@"messageEntityUrl"])
        return [[TGMessageEntityUrl alloc] initWithRange:range];
    if ([object isConstructor:@"messageEntityMention"])
        return [[TGMessageEntityMention alloc] initWithRange:range];
    if ([object isConstructor:@"messageEntityHashtag"])
        return [[TGMessageEntityHashtag alloc] initWithRange:range];
    if ([object isConstructor:@"messageEntityEmail"])
        return [[TGMessageEntityEmail alloc] initWithRange:range];
    if ([object isConstructor:@"messageEntityCustomEmoji"])
        return [[TGMessageEntityCustomEmoji alloc] initWithRange:range documentId:[object int64Field:@"document_id"]];
    return nil;
}

+ (bool)providerPreservesFormatting
{
    NSInteger provider = [TGOnegramSettings integerForKey:TGOnegramSettingTranslatorProvider];
    return provider == TGOnegramTranslatorProviderTelegram || provider == TGOnegramTranslatorProviderMicrosoft || provider == TGOnegramTranslatorProviderDeepL || provider == TGOnegramTranslatorProviderLLM || provider == TGOnegramTranslatorProviderGoogle || provider == TGOnegramTranslatorProviderYandex;
}

+ (SSignal *)telegramTranslate:(NSString *)text entities:(NSArray *)entities target:(NSString *)target
{
    NSMutableArray *dynamicEntities = [[NSMutableArray alloc] init];
    for (TGMessageEntity *entity in entities)
    {
        TGTLDynamicObject *dynamicEntity = [entity isKindOfClass:[TGMessageEntity class]] ? [self dynamicEntityForEntity:entity textLength:text.length] : nil;
        if (dynamicEntity != nil)
            [dynamicEntities addObject:dynamicEntity];
    }
    TGTLDynamicObject *textObject = [TGTLDynamicObject objectWithConstructor:@"textWithEntities" fields:@{@"text": text, @"entities": dynamicEntities}];
    return [[[TGTLDynamicRpc requestSignalWithMethod:@"messages.translateText" parameters:@{@"text": @[textObject], @"to_lang": target}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isConstructor:@"messages.translateResult"])
            return [SSignal fail:TGOnegramTranslatorError(nil)];
        NSArray *results = [result arrayField:@"result"];
        TGTLDynamicObject *translated = results.count != 0 ? results[0] : nil;
        NSString *translatedText = [translated isKindOfClass:[TGTLDynamicObject class]] ? [translated stringField:@"text"] : nil;
        if (translatedText.length == 0)
            return [SSignal fail:TGOnegramTranslatorError(nil)];
        NSMutableArray *translatedEntities = [[NSMutableArray alloc] init];
        for (id object in [translated arrayField:@"entities"])
        {
            TGMessageEntity *entity = [self entityForDynamicEntity:object textLength:translatedText.length];
            if (entity != nil)
                [translatedEntities addObject:entity];
        }
        return [SSignal single:[[TGOnegramTranslation alloc] initWithText:translatedText sourceLanguage:[self detectedLanguageForText:text] targetLanguage:target entities:translatedEntities]];
    }] catch:^SSignal *(id error)
    {
        if ([error isKindOfClass:[NSError class]] && [((NSError *)error).domain isEqualToString:TGOnegramTranslatorErrorDomain])
            return [SSignal fail:error];
        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        NSString *description = [errorType hasPrefix:@"TRANSLATE"] || [errorType isEqualToString:@"PREMIUM_ACCOUNT_REQUIRED"] ? TGLocalized(@"Translator.TelegramUnavailable") : nil;
        return [SSignal fail:TGOnegramTranslatorError(description)];
    }];
}

+ (SSignal *)translateText:(NSString *)text targetLanguage:(NSString *)targetLanguage
{
    return [self translateText:text entities:nil targetLanguage:targetLanguage];
}

+ (NSString *)persistentCachePath
{
    return [[TGAppDelegate cachePath] stringByAppendingPathComponent:@"onegram-translations.plist"];
}

+ (dispatch_queue_t)cacheQueue
{
    static dispatch_queue_t queue = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = dispatch_queue_create("org.onegram.translator.cache", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

+ (NSDictionary *)dictionaryForTranslation:(TGOnegramTranslation *)translation
{
    NSMutableDictionary *dictionary = [[NSMutableDictionary alloc] init];
    dictionary[@"text"] = translation.text ?: @"";
    if (translation.sourceLanguage.length != 0)
        dictionary[@"source"] = translation.sourceLanguage;
    if (translation.targetLanguage.length != 0)
        dictionary[@"target"] = translation.targetLanguage;
    if (translation.entities.count != 0)
    {
        NSData *entities = [NSKeyedArchiver archivedDataWithRootObject:translation.entities];
        if (entities != nil)
            dictionary[@"entities"] = entities;
    }
    return dictionary;
}

+ (TGOnegramTranslation *)translationForDictionary:(NSDictionary *)dictionary
{
    if (![dictionary isKindOfClass:[NSDictionary class]] || ![dictionary[@"text"] isKindOfClass:[NSString class]] || [dictionary[@"text"] length] == 0)
        return nil;
    NSArray *entities = nil;
    if ([dictionary[@"entities"] isKindOfClass:[NSData class]])
    {
        @try
        {
            id value = [NSKeyedUnarchiver unarchiveObjectWithData:dictionary[@"entities"]];
            entities = [value isKindOfClass:[NSArray class]] ? value : nil;
        }
        @catch (__unused NSException *exception)
        {
            entities = nil;
        }
    }
    NSString *source = [dictionary[@"source"] isKindOfClass:[NSString class]] ? dictionary[@"source"] : nil;
    NSString *target = [dictionary[@"target"] isKindOfClass:[NSString class]] ? dictionary[@"target"] : nil;
    return [[TGOnegramTranslation alloc] initWithText:dictionary[@"text"] sourceLanguage:source targetLanguage:target entities:entities];
}

+ (NSMutableDictionary *)cache
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
        NSMutableArray *order = [self cacheOrder];
        NSDictionary *stored = [[NSDictionary alloc] initWithContentsOfFile:[self persistentCachePath]];
        NSArray *storedOrder = [stored[@"order"] isKindOfClass:[NSArray class]] ? stored[@"order"] : nil;
        NSDictionary *storedItems = [stored[@"items"] isKindOfClass:[NSDictionary class]] ? stored[@"items"] : nil;
        for (NSString *key in storedOrder)
        {
            if (![key isKindOfClass:[NSString class]] || cache[key] != nil)
                continue;
            TGOnegramTranslation *translation = [self translationForDictionary:storedItems[key]];
            if (translation != nil)
            {
                cache[key] = translation;
                [order addObject:key];
            }
        }
    });
    return cache;
}

+ (NSMutableArray *)cacheOrder
{
    static NSMutableArray *order = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        order = [[NSMutableArray alloc] init];
    });
    return order;
}

+ (NSString *)cacheKeyForText:(NSString *)text entities:(NSArray *)entities target:(NSString *)target provider:(TGOnegramTranslatorProvider)provider
{
    NSString *markup = entities.count != 0 ? [TGOnegramTranslatorMarkup markupForText:text entities:entities] : text;
    NSString *prompt = provider == TGOnegramTranslatorProviderLLM ? ([TGOnegramSettings stringForKey:TGOnegramSettingTranslatorLLMPrompt] ?: @"") : @"";
    return [[NSString alloc] initWithFormat:@"%d|%@|%lu|%@", (int)provider, target, (unsigned long)markup.length, TGStringMD5([[NSString alloc] initWithFormat:@"%@\n%@", prompt, markup ?: @""])];
}

+ (TGOnegramTranslation *)cachedTranslationForKey:(NSString *)key
{
    @synchronized ([self cache])
    {
        TGOnegramTranslation *translation = [self cache][key];
        if (translation != nil)
        {
            NSMutableArray *order = [self cacheOrder];
            [order removeObject:key];
            [order addObject:key];
        }
        return translation;
    }
}

+ (void)schedulePersistentCacheWrite
{
    static bool scheduled = false;
    @synchronized ([self cache])
    {
        if (scheduled)
            return;
        scheduled = true;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), [self cacheQueue], ^
    {
        NSMutableDictionary *items = [[NSMutableDictionary alloc] init];
        NSArray *order = nil;
        @synchronized ([self cache])
        {
            scheduled = false;
            order = [[NSArray alloc] initWithArray:[self cacheOrder]];
            for (NSString *key in order)
            {
                TGOnegramTranslation *translation = [self cache][key];
                if (translation != nil)
                    items[key] = [self dictionaryForTranslation:translation];
            }
        }
        NSData *data = [NSPropertyListSerialization dataFromPropertyList:@{@"order": order, @"items": items} format:NSPropertyListBinaryFormat_v1_0 errorDescription:NULL];
        if (data != nil && ![data writeToFile:[self persistentCachePath] atomically:true])
            TGLog(@"[Onegram] translation cache write failed");
    });
}

+ (void)storeTranslation:(TGOnegramTranslation *)translation forKey:(NSString *)key
{
    static const NSUInteger limit = 2000;
    if (translation.text.length == 0 || key == nil)
        return;
    @synchronized ([self cache])
    {
        NSMutableDictionary *cache = [self cache];
        NSMutableArray *order = [self cacheOrder];
        if (cache[key] != nil)
            [order removeObject:key];
        [order addObject:key];
        cache[key] = translation;
        while (order.count > limit)
        {
            [cache removeObjectForKey:order[0]];
            [order removeObjectAtIndex:0];
        }
    }
    [self schedulePersistentCacheWrite];
}

+ (void)clearCache
{
    @synchronized ([self cache])
    {
        [[self cache] removeAllObjects];
        [[self cacheOrder] removeAllObjects];
    }
    dispatch_async([self cacheQueue], ^
    {
        [[NSFileManager defaultManager] removeItemAtPath:[self persistentCachePath] error:NULL];
    });
}

+ (NSUInteger)cachedTranslationsCount
{
    @synchronized ([self cache])
    {
        return [self cache].count;
    }
}

+ (NSOperationQueue *)requestQueue
{
    static NSOperationQueue *queue = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = [[NSOperationQueue alloc] init];
        queue.maxConcurrentOperationCount = 2;
    });
    return queue;
}

+ (void)performRequest:(void (^)(void))request
{
    @autoreleasepool
    {
        request();
    }
}

+ (SMulticastSignalManager *)pendingRequests
{
    static SMulticastSignalManager *manager = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        manager = [[SMulticastSignalManager alloc] init];
    });
    return manager;
}

static bool TGOnegramTranslatorEntityIsVerbatim(TGMessageEntity *entity)
{
    return [entity isKindOfClass:[TGMessageEntityCode class]] || [entity isKindOfClass:[TGMessageEntityPre class]] || [entity isKindOfClass:[TGMessageEntityCustomEmoji class]] || [entity isKindOfClass:[TGMessageEntityUrl class]] || [entity isKindOfClass:[TGMessageEntityMention class]] || [entity isKindOfClass:[TGMessageEntityHashtag class]] || [entity isKindOfClass:[TGMessageEntityEmail class]] || [entity isKindOfClass:[TGMessageEntityCashtag class]] || [entity isKindOfClass:[TGMessageEntityBotCommand class]] || [entity isKindOfClass:[TGMessageEntityPhone class]];
}

+ (TGOnegramTranslation *)segmentedProvider:(TGOnegramTranslatorProvider)provider text:(NSString *)source entities:(NSArray *)entities target:(NSString *)target handled:(bool *)handled error:(NSError **)error
{
    *handled = false;
    NSUInteger length = source.length;
    NSMutableIndexSet *bounds = [[NSMutableIndexSet alloc] init];
    [bounds addIndex:0];
    [bounds addIndex:length];
    NSMutableArray *validEntities = [[NSMutableArray alloc] init];
    for (TGMessageEntity *entity in entities)
    {
        if (![entity isKindOfClass:[TGMessageEntity class]] || entity.range.length == 0 || NSMaxRange(entity.range) > length)
            continue;
        [validEntities addObject:entity];
        [bounds addIndex:entity.range.location];
        [bounds addIndex:NSMaxRange(entity.range)];
    }
    if (validEntities.count == 0)
        return nil;
    *handled = true;
    NSMutableArray *segmentRanges = [[NSMutableArray alloc] init];
    __block NSUInteger previous = NSNotFound;
    [bounds enumerateIndexesUsingBlock:^(NSUInteger index, __unused BOOL *stop)
    {
        if (previous != NSNotFound && index > previous)
            [segmentRanges addObject:[NSValue valueWithRange:NSMakeRange(previous, index - previous)]];
        previous = index;
    }];
    NSCharacterSet *whitespace = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSMutableArray *parts = [[NSMutableArray alloc] init];
    NSMutableArray *cores = [[NSMutableArray alloc] init];
    for (NSValue *value in segmentRanges)
    {
        NSRange range = value.rangeValue;
        NSString *segment = [source substringWithRange:range];
        bool verbatim = false;
        for (TGMessageEntity *entity in validEntities)
        {
            if (TGOnegramTranslatorEntityIsVerbatim(entity) && NSIntersectionRange(entity.range, range).length == range.length)
            {
                verbatim = true;
                break;
            }
        }
        if (verbatim || [segment rangeOfCharacterFromSet:[NSCharacterSet letterCharacterSet]].location == NSNotFound)
        {
            [parts addObject:@[segment]];
            continue;
        }
        NSUInteger start = 0;
        while (start < segment.length && [whitespace characterIsMember:[segment characterAtIndex:start]])
            start++;
        NSUInteger end = segment.length;
        while (end > start && [whitespace characterIsMember:[segment characterAtIndex:end - 1]])
            end--;
        [parts addObject:@[[segment substringToIndex:start], @(cores.count), [segment substringFromIndex:end]]];
        [cores addObject:[segment substringWithRange:NSMakeRange(start, end - start)]];
    }
    NSString *sourceLanguage = nil;
    NSArray *translatedCores = cores.count == 0 ? @[] : [self batchedTranslationsOfTexts:cores provider:provider target:target sourceLanguage:&sourceLanguage error:error];
    if (translatedCores == nil)
        return nil;
    NSMutableString *result = [[NSMutableString alloc] init];
    NSMutableArray *translatedRanges = [[NSMutableArray alloc] init];
    for (NSArray *part in parts)
    {
        NSString *output = part[0];
        if (part.count == 3)
        {
            NSUInteger coreIndex = [part[1] unsignedIntegerValue];
            NSString *translatedCore = [translatedCores[coreIndex] length] != 0 ? translatedCores[coreIndex] : cores[coreIndex];
            output = [[NSString alloc] initWithFormat:@"%@%@%@", part[0], translatedCore, part[2]];
        }
        [translatedRanges addObject:[NSValue valueWithRange:NSMakeRange(result.length, output.length)]];
        [result appendString:output];
    }
    NSMutableArray *translatedEntities = [[NSMutableArray alloc] init];
    for (TGMessageEntity *entity in validEntities)
    {
        NSUInteger first = NSNotFound;
        NSUInteger last = NSNotFound;
        for (NSUInteger index = 0; index < segmentRanges.count; index++)
        {
            NSRange range = [segmentRanges[index] rangeValue];
            if (range.location >= entity.range.location && NSMaxRange(range) <= NSMaxRange(entity.range))
            {
                if (first == NSNotFound)
                    first = index;
                last = index;
            }
        }
        if (first == NSNotFound)
            continue;
        NSRange firstRange = [translatedRanges[first] rangeValue];
        NSRange lastRange = [translatedRanges[last] rangeValue];
        NSRange translatedRange = NSMakeRange(firstRange.location, NSMaxRange(lastRange) - firstRange.location);
        if (translatedRange.length == 0)
            continue;
        TGMessageEntity *translatedEntity = [TGOnegramTranslatorMarkup entity:entity withRange:translatedRange];
        if (translatedEntity != nil)
            [translatedEntities addObject:translatedEntity];
    }
    return [[TGOnegramTranslation alloc] initWithText:result sourceLanguage:sourceLanguage ?: [self detectedLanguageForText:source] targetLanguage:target entities:translatedEntities];
}

+ (TGOnegramTranslation *)performProvider:(TGOnegramTranslatorProvider)provider text:(NSString *)source entities:(NSArray *)entities target:(NSString *)target error:(NSError **)error
{
    if ((provider == TGOnegramTranslatorProviderGoogle || provider == TGOnegramTranslatorProviderYandex) && entities.count != 0)
    {
        bool handled = false;
        TGOnegramTranslation *segmented = [self segmentedProvider:provider text:source entities:entities target:target handled:&handled error:error];
        if (handled)
            return segmented;
    }
    bool html = (provider == TGOnegramTranslatorProviderMicrosoft || provider == TGOnegramTranslatorProviderDeepL || provider == TGOnegramTranslatorProviderLLM) && [TGOnegramTranslatorMarkup entitiesAreRepresentable:entities];
    NSString *input = html ? [TGOnegramTranslatorMarkup markupForText:source entities:entities] : source;
    TGOnegramTranslation *translation = nil;
    switch (provider)
    {
        case TGOnegramTranslatorProviderMicrosoft:
            translation = [self microsoftTranslate:input target:target html:html error:error];
            break;
        case TGOnegramTranslatorProviderDeepL:
            translation = [self deeplTranslate:input target:target html:html error:error];
            break;
        case TGOnegramTranslatorProviderLLM:
            translation = [self llmTranslate:input target:target html:html error:error];
            break;
        case TGOnegramTranslatorProviderYandex:
            translation = [self yandexTranslate:input target:target error:error];
            break;
        default:
            translation = [self googleTranslate:input target:target error:error];
            break;
    }
    if (!html || translation.text.length == 0)
        return translation;
    NSArray *translatedEntities = nil;
    NSString *text = [TGOnegramTranslatorMarkup textFromMarkup:translation.text entities:&translatedEntities];
    return [[TGOnegramTranslation alloc] initWithText:text sourceLanguage:translation.sourceLanguage targetLanguage:translation.targetLanguage entities:translatedEntities];
}

+ (SSignal *)translateChunk:(NSString *)source entities:(NSArray *)entities target:(NSString *)target provider:(TGOnegramTranslatorProvider)provider
{
    if (provider == TGOnegramTranslatorProviderTelegram)
        return [self telegramTranslate:source entities:entities target:target];
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        __block bool cancelled = false;
        void (^request)(void) = ^
        {
            if (cancelled)
                return;
            NSError *error = nil;
            TGOnegramTranslation *translation = [self performProvider:provider text:source entities:entities target:target error:&error];
            TGDispatchOnMainThread(^
            {
                if (cancelled)
                    return;
                if (translation.text.length != 0)
                {
                    [subscriber putNext:translation];
                    [subscriber putCompletion];
                }
                else
                {
                    [subscriber putError:error ?: TGOnegramTranslatorError(nil)];
                }
            });
        };
        [[self requestQueue] addOperation:[[NSInvocationOperation alloc] initWithTarget:self selector:@selector(performRequest:) object:[request copy]]];
        return [[SBlockDisposable alloc] initWithBlock:^
        {
            TGDispatchOnMainThread(^
            {
                cancelled = true;
            });
        }];
    }];
}

+ (TGOnegramTranslation *)translationByJoiningTranslations:(NSArray *)translations chunks:(NSArray *)chunks target:(NSString *)target
{
    NSMutableString *text = [[NSMutableString alloc] init];
    NSMutableArray *entities = [[NSMutableArray alloc] init];
    NSString *sourceLanguage = nil;
    for (NSUInteger index = 0; index < translations.count && index < chunks.count; index++)
    {
        TGOnegramTranslation *translation = translations[index];
        if (sourceLanguage == nil)
            sourceLanguage = translation.sourceLanguage;
        NSUInteger offset = text.length;
        [text appendString:translation.text ?: @""];
        for (TGMessageEntity *entity in translation.entities)
        {
            if ([entity isKindOfClass:[TGMessageEntity class]])
                [entities addObject:[TGOnegramTranslatorMarkup entity:entity withRange:NSMakeRange(entity.range.location + offset, entity.range.length)]];
        }
        if (index + 1 < chunks.count)
            [text appendString:((TGOnegramTranslatorChunk *)chunks[index]).separator ?: @""];
    }
    return [[TGOnegramTranslation alloc] initWithText:text sourceLanguage:sourceLanguage targetLanguage:target entities:entities];
}

+ (SSignal *)translateText:(NSString *)text entities:(NSArray *)entities targetLanguage:(NSString *)targetLanguage
{
    NSString *target = targetLanguage.length != 0 ? targetLanguage : [self targetLanguage];
    TGOnegramTranslatorProvider provider = (TGOnegramTranslatorProvider)[TGOnegramSettings integerForKey:TGOnegramSettingTranslatorProvider];
    NSString *cacheKey = [self cacheKeyForText:text entities:entities target:target provider:provider];
    TGOnegramTranslation *cached = [self cachedTranslationForKey:cacheKey];
    if (cached != nil)
        return [[SSignal single:cached] deliverOn:[SQueue mainQueue]];
    return [[[self pendingRequests] multicastedSignalForKey:cacheKey producer:^SSignal *
    {
        return [self uncachedTranslationOfText:text entities:entities target:target provider:provider cacheKey:cacheKey];
    }] deliverOn:[SQueue mainQueue]];
}

+ (SSignal *)uncachedTranslationOfText:(NSString *)text entities:(NSArray *)entities target:(NSString *)target provider:(TGOnegramTranslatorProvider)provider cacheKey:(NSString *)cacheKey
{
    NSArray *chunks = [TGOnegramTranslatorMarkup chunksForText:text entities:entities maximumLength:TGOnegramTranslatorMaximumLength];
    SSignal *signal = [SSignal single:@[]];
    for (TGOnegramTranslatorChunk *chunk in chunks)
    {
        signal = [signal mapToSignal:^SSignal *(NSArray *translations)
        {
            return [[self translateChunk:chunk.text entities:chunk.entities target:target provider:provider] map:^id(TGOnegramTranslation *translation)
            {
                return [translations arrayByAddingObject:translation];
            }];
        }];
    }
    return [signal map:^id(NSArray *translations)
    {
        TGOnegramTranslation *translation = translations.count == 1 ? translations[0] : [self translationByJoiningTranslations:translations chunks:chunks target:target];
        [self storeTranslation:translation forKey:cacheKey];
        return translation;
    }];
}

@end
