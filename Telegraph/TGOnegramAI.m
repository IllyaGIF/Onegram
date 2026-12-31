#import "TGOnegramAI.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGOnegramSettings.h"

static NSString *const TGOnegramAIErrorDomain = @"TGOnegramAI";
static const NSTimeInterval TGOnegramAITimeout = 60.0;

static NSError *TGOnegramAIError(NSString *description)
{
    return [NSError errorWithDomain:TGOnegramAIErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: description.length != 0 ? description : TGLocalized(@"Translator.Error.Generic")}];
}

@implementation TGOnegramAI

+ (NSURL *)completionURL
{
    NSString *endpoint = [TGOnegramSettings stringForKey:TGOnegramSettingTranslatorLLMEndpoint];
    while ([endpoint hasSuffix:@"/"])
        endpoint = [endpoint substringToIndex:endpoint.length - 1];
    if (endpoint.length == 0)
        return nil;
    return [NSURL URLWithString:[endpoint stringByAppendingString:@"/chat/completions"]];
}

+ (bool)isAvailable
{
    return [TGOnegramSettings boolForKey:TGOnegramSettingAIEnabled] && [self isConfigured];
}

+ (bool)isConfigured
{
    return [self completionURL] != nil && [TGOnegramSettings stringForKey:TGOnegramSettingTranslatorLLMModel].length != 0;
}

+ (NSString *)completeWithSystemPrompt:(NSString *)systemPrompt messages:(NSArray *)messages temperature:(double)temperature error:(NSError **)error
{
    NSURL *url = [self completionURL];
    NSString *model = [TGOnegramSettings stringForKey:TGOnegramSettingTranslatorLLMModel];
    if (url == nil || model.length == 0)
    {
        if (error != NULL)
            *error = TGOnegramAIError(TGLocalized(@"Translator.Error.NoEndpoint"));
        return nil;
    }
    NSMutableArray *payloadMessages = [[NSMutableArray alloc] init];
    if (systemPrompt.length != 0)
        [payloadMessages addObject:@{@"role": @"system", @"content": systemPrompt}];
    for (NSDictionary *message in messages)
    {
        if ([message isKindOfClass:[NSDictionary class]] && [message[@"role"] isKindOfClass:[NSString class]] && [message[@"content"] isKindOfClass:[NSString class]])
            [payloadMessages addObject:@{@"role": message[@"role"], @"content": message[@"content"]}];
    }
    NSDictionary *body = @{@"model": model, @"temperature": @(temperature), @"messages": payloadMessages};
    NSMutableURLRequest *request = [[NSMutableURLRequest alloc] initWithURL:url];
    request.HTTPMethod = @"POST";
    request.timeoutInterval = TGOnegramAITimeout;
    request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    [request setValue:@"application/json; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
    NSString *key = [TGOnegramSettings secretForKey:TGOnegramSecretTranslatorLLMKey];
    if (key.length != 0)
        [request setValue:[@"Bearer " stringByAppendingString:key] forHTTPHeaderField:@"Authorization"];
    NSError *encodeError = nil;
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:&encodeError];
    if (request.HTTPBody == nil)
    {
        if (error != NULL)
            *error = TGOnegramAIError(encodeError.localizedDescription);
        return nil;
    }
    NSHTTPURLResponse *response = nil;
    NSError *connectionError = nil;
    NSData *data = [NSURLConnection sendSynchronousRequest:request returningResponse:&response error:&connectionError];
    NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? response.statusCode : 0;
    if (data == nil)
    {
        if (error != NULL)
            *error = TGOnegramAIError(connectionError.localizedDescription ?: TGLocalized(@"Translator.Error.Network"));
        return nil;
    }
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    NSArray *choices = [json isKindOfClass:[NSDictionary class]] ? json[@"choices"] : nil;
    NSDictionary *choice = [choices isKindOfClass:[NSArray class]] && choices.count != 0 ? choices[0] : nil;
    NSDictionary *message = [choice isKindOfClass:[NSDictionary class]] ? choice[@"message"] : nil;
    NSString *result = [message isKindOfClass:[NSDictionary class]] ? message[@"content"] : nil;
    if (![result isKindOfClass:[NSString class]] || result.length == 0)
    {
        NSString *description = nil;
        NSDictionary *errorObject = [json isKindOfClass:[NSDictionary class]] ? json[@"error"] : nil;
        if ([errorObject isKindOfClass:[NSDictionary class]] && [errorObject[@"message"] isKindOfClass:[NSString class]])
            description = errorObject[@"message"];
        if (status == 401)
            description = TGLocalized(@"Translator.Error.BadKey");
        if (error != NULL)
            *error = TGOnegramAIError(description);
        return nil;
    }
    return [result stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (SSignal *)completionWithSystemPrompt:(NSString *)systemPrompt messages:(NSArray *)messages
{
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        __block bool cancelled = false;
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
        {
            NSError *error = nil;
            NSString *result = [self completeWithSystemPrompt:systemPrompt messages:messages temperature:0.4 error:&error];
            TGDispatchOnMainThread(^
            {
                if (cancelled)
                    return;
                if (result != nil)
                {
                    [subscriber putNext:result];
                    [subscriber putCompletion];
                }
                else
                    [subscriber putError:error ?: TGOnegramAIError(nil)];
            });
        });
        return [[SBlockDisposable alloc] initWithBlock:^
        {
            TGDispatchOnMainThread(^
            {
                cancelled = true;
            });
        }];
    }];
}

+ (NSArray *)rewriteModeTitles
{
    return @[TGLocalized(@"OnegramAI.Improve"), TGLocalized(@"OnegramAI.Grammar"), TGLocalized(@"OnegramAI.Shorten"), TGLocalized(@"OnegramAI.Formal"), TGLocalized(@"OnegramAI.Friendly")];
}

+ (SSignal *)rewriteText:(NSString *)text mode:(TGOnegramAIRewriteMode)mode
{
    NSString *instruction = nil;
    switch (mode)
    {
        case TGOnegramAIRewriteGrammar:
            instruction = @"Fix spelling, grammar and punctuation in the user's message. Do not change its meaning or style.";
            break;
        case TGOnegramAIRewriteShorten:
            instruction = @"Make the user's message shorter and clearer while keeping every important detail.";
            break;
        case TGOnegramAIRewriteFormal:
            instruction = @"Rewrite the user's message in a polite, formal tone.";
            break;
        case TGOnegramAIRewriteFriendly:
            instruction = @"Rewrite the user's message in a warm, friendly, casual tone.";
            break;
        default:
            instruction = @"Improve the user's message: make it clear, natural and well written without changing its meaning.";
            break;
    }
    NSString *prompt = [instruction stringByAppendingString:@" Keep the language of the original message. Keep emoji, names, links and mentions. Reply with the rewritten message only."];
    return [self completionWithSystemPrompt:prompt messages:@[@{@"role": @"user", @"content": text ?: @""}]];
}

+ (SSignal *)summarizeText:(NSString *)text
{
    NSString *language = [[NSLocale preferredLanguages] count] != 0 ? [[NSLocale preferredLanguages] objectAtIndex:0] : @"en";
    NSString *languageName = [[[NSLocale alloc] initWithLocaleIdentifier:@"en"] displayNameForKey:NSLocaleIdentifier value:language] ?: language;
    NSString *prompt = [[NSString alloc] initWithFormat:@"Summarize the user's text in a few short bullet points in %@. Reply with the summary only.", languageName];
    return [self completionWithSystemPrompt:prompt messages:@[@{@"role": @"user", @"content": text ?: @""}]];
}

+ (SSignal *)summarizeConversation:(NSString *)transcript
{
    NSString *language = [[NSLocale preferredLanguages] count] != 0 ? [[NSLocale preferredLanguages] objectAtIndex:0] : @"en";
    NSString *languageName = [[[NSLocale alloc] initWithLocaleIdentifier:@"en"] displayNameForKey:NSLocaleIdentifier value:language] ?: language;
    NSString *prompt = [[NSString alloc] initWithFormat:@"The user sends a chat transcript where every line starts with the author's name. Summarize what was discussed, decisions and open questions in short bullet points in %@. Mention authors where it matters. Reply with the summary only.", languageName];
    return [self completionWithSystemPrompt:prompt messages:@[@{@"role": @"user", @"content": transcript ?: @""}]];
}

+ (SSignal *)translateText:(NSString *)text context:(NSString *)context targetLanguageName:(NSString *)languageName
{
    NSString *prompt = [[NSString alloc] initWithFormat:@"Translate the message the user marks as MESSAGE into %@. The CONTEXT lines are earlier chat messages: use them only to resolve meaning, slang, pronouns and references, and do not translate them. Keep the original tone, emoji and line breaks. Reply with the translation only.", languageName];
    NSString *content = context.length != 0 ? [[NSString alloc] initWithFormat:@"CONTEXT:\n%@\n\nMESSAGE:\n%@", context, text ?: @""] : [[NSString alloc] initWithFormat:@"MESSAGE:\n%@", text ?: @""];
    return [self completionWithSystemPrompt:prompt messages:@[@{@"role": @"user", @"content": content}]];
}

+ (NSArray *)defaultRoles
{
    return @[
        @{@"title": TGLocalized(@"OnegramAI.RoleAssistant"), @"prompt": @"You are a helpful assistant. Answer concisely."},
        @{@"title": TGLocalized(@"OnegramAI.RoleTranslator"), @"prompt": @"You translate every message the user sends between English and the user's language. Reply with the translation only."},
        @{@"title": TGLocalized(@"OnegramAI.RoleEditor"), @"prompt": @"You are an editor. Improve the texts the user sends and explain the key changes briefly."}
    ];
}

+ (NSArray *)roles
{
    NSMutableArray *roles = [[NSMutableArray alloc] init];
    for (id role in [TGOnegramSettings arrayForKey:TGOnegramSettingAIRoles])
    {
        if ([role isKindOfClass:[NSDictionary class]] && [role[@"title"] isKindOfClass:[NSString class]] && [role[@"prompt"] isKindOfClass:[NSString class]])
            [roles addObject:role];
    }
    return roles.count == 0 ? [self defaultRoles] : roles;
}

+ (void)setRoles:(NSArray *)roles
{
    [TGOnegramSettings setArray:roles ?: @[] forKey:TGOnegramSettingAIRoles];
}

@end
