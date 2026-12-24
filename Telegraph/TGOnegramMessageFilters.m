#import "TGOnegramMessageFilters.h"

#import <objc/message.h>
#import <regex.h>
#include <ctype.h>
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGOnegramSettings.h"
#import "TGOnegramPeerRules.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGTLDynamic.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

static const NSUInteger TGOnegramFilterCaseInsensitive = 1 << 0;
static const NSUInteger TGOnegramFilterDotMatchesLineSeparators = 1 << 3;

@interface TGOnegramPOSIXRegularExpression : NSObject
{
    regex_t _regex;
    bool _compiled;
}

- (instancetype)initWithPattern:(NSString *)pattern;
- (bool)matchesText:(NSString *)text wholeWord:(bool)wholeWord;

@end

@implementation TGOnegramPOSIXRegularExpression

+ (NSString *)translatedPattern:(NSString *)pattern
{
    NSMutableString *result = [[NSMutableString alloc] init];
    bool inBracket = false;
    for (NSUInteger i = 0; i < pattern.length; i++)
    {
        unichar c = [pattern characterAtIndex:i];
        if (c == '\\' && i + 1 < pattern.length)
        {
            unichar next = [pattern characterAtIndex:i + 1];
            NSString *replacement = nil;
            switch (next)
            {
                case 'd': replacement = inBracket ? @"[:digit:]" : @"[[:digit:]]"; break;
                case 'w': replacement = inBracket ? @"[:alnum:]_" : @"[[:alnum:]_]"; break;
                case 's': replacement = inBracket ? @"[:space:]" : @"[[:space:]]"; break;
                case 'D': replacement = inBracket ? nil : @"[^[:digit:]]"; break;
                case 'W': replacement = inBracket ? nil : @"[^[:alnum:]_]"; break;
                case 'S': replacement = inBracket ? nil : @"[^[:space:]]"; break;
                case 'n': replacement = @"\n"; break;
                case 't': replacement = @"\t"; break;
                default: break;
            }
            if (replacement != nil)
                [result appendString:replacement];
            else
                [result appendFormat:@"%C%C", c, next];
            i++;
            continue;
        }
        if (c == '[' && !inBracket)
            inBracket = true;
        else if (c == ']' && inBracket && !(i > 0 && [pattern characterAtIndex:i - 1] == '['))
            inBracket = false;
        [result appendFormat:@"%C", c];
    }
    return result;
}

- (instancetype)initWithPattern:(NSString *)pattern
{
    self = [super init];
    if (self != nil)
    {
        const char *source = [[[TGOnegramPOSIXRegularExpression translatedPattern:pattern] lowercaseString] UTF8String];
        if (source == NULL || regcomp(&_regex, source, REG_EXTENDED | REG_ICASE) != 0)
            return nil;
        _compiled = true;
    }
    return self;
}

- (void)dealloc
{
    if (_compiled)
        regfree(&_regex);
}

static bool TGOnegramPOSIXIsWordByte(unsigned char c)
{
    return c >= 0x80 || c == '_' || isalnum(c);
}

- (bool)matchesText:(NSString *)text wholeWord:(bool)wholeWord
{
    const char *bytes = [[text lowercaseString] UTF8String];
    if (bytes == NULL)
        return false;
    size_t length = strlen(bytes);
    size_t offset = 0;
    while (offset <= length)
    {
        regmatch_t match;
        if (regexec(&_regex, bytes + offset, 1, &match, offset == 0 ? 0 : REG_NOTBOL) != 0)
            return false;
        size_t start = offset + (size_t)match.rm_so;
        size_t end = offset + (size_t)match.rm_eo;
        if (!wholeWord)
            return true;
        bool leftBoundary = start == 0 || !TGOnegramPOSIXIsWordByte((unsigned char)bytes[start - 1]);
        bool rightBoundary = end >= length || !TGOnegramPOSIXIsWordByte((unsigned char)bytes[end]);
        if (leftBoundary && rightBoundary && end > start)
            return true;
        offset = start + 1;
        while (offset < length && (((unsigned char)bytes[offset]) & 0xC0) == 0x80)
            offset++;
        if (offset >= length)
            return false;
    }
    return false;
}

@end

@implementation TGOnegramMessageFilters

static NSArray *TGOnegramCompiledFilters = nil;
static NSArray *TGOnegramCompiledFilterPatterns = nil;
static bool TGOnegramCompiledFiltersWholeWord = false;
static NSSet *TGOnegramBlockedPeerIds = nil;
static bool TGOnegramBlockedPeersLoading = false;
static int64_t TGOnegramBlockedPeersUserId = 0;

+ (id)lock
{
    static NSObject *lock = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        lock = [[NSObject alloc] init];
    });
    return lock;
}

+ (NSArray *)patterns
{
    return [TGOnegramSettings arrayForKey:TGOnegramSettingFiltersPatterns];
}

+ (void)setPatterns:(NSArray *)patterns
{
    [TGOnegramSettings setArray:patterns ?: @[] forKey:TGOnegramSettingFiltersPatterns];
}

+ (NSString *)patternOfEntry:(id)entry
{
    if ([entry isKindOfClass:[NSString class]])
        return entry;
    if ([entry isKindOfClass:[NSDictionary class]] && [entry[@"pattern"] isKindOfClass:[NSString class]])
        return entry[@"pattern"];
    return nil;
}

+ (int64_t)peerIdOfEntry:(id)entry
{
    return [entry isKindOfClass:[NSDictionary class]] ? [entry[@"peer"] longLongValue] : 0;
}

+ (bool)isExclusionEntry:(id)entry
{
    return [self kindOfEntry:entry] == TGOnegramFilterKindException;
}

+ (TGOnegramFilterKind)kindOfEntry:(id)entry
{
    if (![entry isKindOfClass:[NSDictionary class]])
        return TGOnegramFilterKindBlock;
    if ([entry[@"exclude"] boolValue])
        return TGOnegramFilterKindException;
    if ([entry[@"only"] boolValue])
        return TGOnegramFilterKindOnly;
    return TGOnegramFilterKindBlock;
}

+ (TGOnegramFilterScope)scopeOfEntry:(id)entry
{
    if (![entry isKindOfClass:[NSDictionary class]])
        return TGOnegramFilterScopeAny;
    NSInteger scope = [entry[@"scope"] integerValue];
    return scope >= TGOnegramFilterScopeAny && scope <= TGOnegramFilterScopeLinks ? (TGOnegramFilterScope)scope : TGOnegramFilterScopeAny;
}

+ (id)entryWithPattern:(NSString *)pattern peerId:(int64_t)peerId exclusion:(bool)exclusion
{
    return [self entryWithPattern:pattern peerId:peerId kind:exclusion ? TGOnegramFilterKindException : TGOnegramFilterKindBlock scope:TGOnegramFilterScopeAny];
}

+ (id)entryWithPattern:(NSString *)pattern peerId:(int64_t)peerId kind:(TGOnegramFilterKind)kind scope:(TGOnegramFilterScope)scope
{
    if (pattern.length == 0)
        return nil;
    if (peerId == 0 && kind == TGOnegramFilterKindBlock && scope == TGOnegramFilterScopeAny)
        return pattern;
    NSMutableDictionary *entry = [[NSMutableDictionary alloc] initWithDictionary:@{@"pattern": pattern, @"peer": @(peerId), @"exclude": @(kind == TGOnegramFilterKindException)}];
    if (kind == TGOnegramFilterKindOnly)
        entry[@"only"] = @true;
    if (scope != TGOnegramFilterScopeAny)
        entry[@"scope"] = @(scope);
    return entry;
}

+ (NSInteger)actionOverrideForPeerId:(int64_t)peerId
{
    return peerId == 0 ? 0 : [TGOnegramPeerRules valueForPeerId:peerId key:TGOnegramSettingFiltersChatActions];
}

+ (void)setActionOverride:(NSInteger)action forPeerId:(int64_t)peerId
{
    if (peerId != 0)
        [TGOnegramPeerRules setValue:MAX(0, MIN(action, 4)) forPeerId:peerId key:TGOnegramSettingFiltersChatActions];
}

+ (NSInteger)actionForPeerId:(int64_t)peerId
{
    NSInteger override = [self actionOverrideForPeerId:peerId];
    if (override > 0)
        return override - 1;
    return [TGOnegramSettings integerForKey:TGOnegramSettingFiltersAction];
}

+ (NSArray *)peerIdsWithRules
{
    NSMutableArray *peerIds = [[NSMutableArray alloc] init];
    for (id entry in [self patterns])
    {
        int64_t peerId = [self peerIdOfEntry:entry];
        if (peerId != 0 && ![peerIds containsObject:@(peerId)])
            [peerIds addObject:@(peerId)];
    }
    for (NSString *key in @[TGOnegramSettingFiltersChatActions, TGOnegramSettingFiltersChatRules])
    {
        for (id peerId in [TGOnegramPeerRules peerIdsForKey:key])
        {
            if (![peerIds containsObject:peerId])
                [peerIds addObject:peerId];
        }
    }
    return peerIds;
}

+ (bool)regularExpressionsAvailable
{
    return NSClassFromString(@"NSRegularExpression") != Nil;
}

+ (id)matcherForPattern:(NSString *)pattern wholeWord:(bool)wholeWord
{
    Class expressionClass = NSClassFromString(@"NSRegularExpression");
    if (expressionClass == Nil)
    {
        TGOnegramPOSIXRegularExpression *expression = [[TGOnegramPOSIXRegularExpression alloc] initWithPattern:pattern];
        return expression != nil ? expression : [pattern lowercaseString];
    }
    NSString *source = wholeWord ? [[NSString alloc] initWithFormat:@"(?<![\\p{L}\\p{N}_])(?:%@)(?![\\p{L}\\p{N}_])", pattern] : pattern;
    return [expressionClass regularExpressionWithPattern:source options:TGOnegramFilterCaseInsensitive | TGOnegramFilterDotMatchesLineSeparators error:NULL];
}

+ (bool)isValidPattern:(NSString *)pattern
{
    return pattern.length != 0 && [self matcherForPattern:pattern wholeWord:false] != nil;
}

+ (NSArray *)matchers
{
    NSArray *patterns = [self patterns];
    bool wholeWord = [TGOnegramSettings boolForKey:TGOnegramSettingFiltersWholeWord];
    @synchronized ([self lock])
    {
        if (TGOnegramCompiledFilters == nil || ![TGOnegramCompiledFilterPatterns isEqualToArray:patterns] || TGOnegramCompiledFiltersWholeWord != wholeWord)
        {
            NSMutableArray *matchers = [[NSMutableArray alloc] init];
            for (id entry in patterns)
            {
                NSString *pattern = [self patternOfEntry:entry];
                if (pattern.length == 0)
                    continue;
                id matcher = [self matcherForPattern:pattern wholeWord:wholeWord];
                if (matcher != nil)
                    [matchers addObject:@{@"matcher": matcher, @"peer": @([self peerIdOfEntry:entry]), @"kind": @([self kindOfEntry:entry]), @"scope": @([self scopeOfEntry:entry])}];
            }
            TGOnegramCompiledFilters = matchers;
            TGOnegramCompiledFilterPatterns = [patterns copy];
            TGOnegramCompiledFiltersWholeWord = wholeWord;
        }
        return TGOnegramCompiledFilters;
    }
}

static bool TGOnegramFilterIsWordCharacter(unichar c)
{
    return c == '_' || [[NSCharacterSet alphanumericCharacterSet] characterIsMember:c];
}

+ (bool)plainMatcher:(NSString *)matcher matchesLowercaseText:(NSString *)text wholeWord:(bool)wholeWord
{
    NSRange searchRange = NSMakeRange(0, text.length);
    while (searchRange.length != 0)
    {
        NSRange range = [text rangeOfString:matcher options:0 range:searchRange];
        if (range.location == NSNotFound)
            return false;
        if (!wholeWord)
            return true;
        bool leftBoundary = range.location == 0 || !TGOnegramFilterIsWordCharacter([text characterAtIndex:range.location - 1]);
        NSUInteger endIndex = range.location + range.length;
        bool rightBoundary = endIndex >= text.length || !TGOnegramFilterIsWordCharacter([text characterAtIndex:endIndex]);
        if (leftBoundary && rightBoundary)
            return true;
        NSUInteger next = range.location + 1;
        if (next >= text.length)
            return false;
        searchRange = NSMakeRange(next, text.length - next);
    }
    return false;
}

+ (NSString *)transliteratedText:(NSString *)text
{
    static NSDictionary *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSString *cyrillic = @"абвгдеёжзийклмнопрстуфхцчшщъыьэюяіїєґ";
        NSArray *latin = @[@"a", @"b", @"v", @"g", @"d", @"e", @"e", @"zh", @"z", @"i", @"y", @"k", @"l", @"m", @"n", @"o", @"p", @"r", @"s", @"t", @"u", @"f", @"h", @"ts", @"ch", @"sh", @"sch", @"", @"y", @"", @"e", @"yu", @"ya", @"i", @"yi", @"ye", @"g"];
        NSMutableDictionary *result = [[NSMutableDictionary alloc] init];
        for (NSUInteger i = 0; i < cyrillic.length && i < latin.count; i++)
            result[@([cyrillic characterAtIndex:i])] = latin[i];
        map = result;
    });
    NSString *lowercase = [text lowercaseString];
    NSMutableString *result = [[NSMutableString alloc] initWithCapacity:lowercase.length];
    for (NSUInteger i = 0; i < lowercase.length; i++)
    {
        unichar c = [lowercase characterAtIndex:i];
        NSString *replacement = map[@(c)];
        if (replacement != nil)
            [result appendString:replacement];
        else
            [result appendFormat:@"%C", c];
    }
    return result;
}

+ (NSString *)homoglyphFoldedText:(NSString *)text
{
    NSString *latin = @"aceopxyikmtbh";
    NSString *cyrillic = @"асеорхуікмтвн";
    NSString *lowercase = [text lowercaseString];
    NSMutableString *result = [[NSMutableString alloc] initWithString:lowercase];
    for (NSUInteger i = 0; i < result.length; i++)
    {
        NSUInteger index = [latin rangeOfString:[result substringWithRange:NSMakeRange(i, 1)]].location;
        if (index != NSNotFound)
            [result replaceCharactersInRange:NSMakeRange(i, 1) withString:[cyrillic substringWithRange:NSMakeRange(index, 1)]];
    }
    return result;
}

+ (NSArray *)variantsOfText:(NSString *)text
{
    if (![TGOnegramSettings boolForKey:TGOnegramSettingFiltersTranslit])
        return @[text];
    NSMutableArray *variants = [[NSMutableArray alloc] initWithObjects:text, nil];
    NSString *transliterated = [self transliteratedText:text];
    if (![transliterated isEqualToString:[text lowercaseString]])
        [variants addObject:transliterated];
    NSString *folded = [self homoglyphFoldedText:text];
    if (![folded isEqualToString:[text lowercaseString]])
        [variants addObject:folded];
    return variants;
}

+ (bool)matcher:(id)matcher matchesTexts:(NSArray *)texts lowercaseTexts:(NSMutableArray *)lowercaseTexts wholeWord:(bool)wholeWord
{
    for (NSUInteger i = 0; i < texts.count; i++)
    {
        NSString *text = texts[i];
        if (text.length == 0)
            continue;
        if ([matcher isKindOfClass:[NSString class]])
        {
            if ([lowercaseTexts[i] isKindOfClass:[NSNull class]])
                lowercaseTexts[i] = [text lowercaseString];
            if ([self plainMatcher:matcher matchesLowercaseText:lowercaseTexts[i] wholeWord:wholeWord])
                return true;
        }
        else if ([matcher isKindOfClass:[TGOnegramPOSIXRegularExpression class]])
        {
            if ([(TGOnegramPOSIXRegularExpression *)matcher matchesText:text wholeWord:wholeWord])
                return true;
        }
        else if ([matcher rangeOfFirstMatchInString:text options:0 range:NSMakeRange(0, text.length)].location != NSNotFound)
            return true;
    }
    return false;
}

+ (NSArray *)expandedTexts:(NSArray *)sourceTexts
{
    NSMutableArray *texts = [[NSMutableArray alloc] init];
    for (NSString *text in sourceTexts)
    {
        if (text.length != 0)
            [texts addObjectsFromArray:[self variantsOfText:text]];
    }
    return texts;
}

+ (bool)matchesFields:(NSDictionary *)fields peerId:(int64_t)peerId
{
    bool wholeWord = [TGOnegramSettings boolForKey:TGOnegramSettingFiltersWholeWord];
    bool metadata = [TGOnegramSettings boolForKey:TGOnegramSettingFiltersMetadata];
    NSMutableDictionary *expanded = [[NSMutableDictionary alloc] init];
    NSMutableDictionary *lowercase = [[NSMutableDictionary alloc] init];
    bool blocked = false;
    bool hasOnly = false;
    bool onlyMatched = false;
    for (NSDictionary *entry in [self matchers])
    {
        int64_t entryPeerId = [entry[@"peer"] longLongValue];
        if (entryPeerId != 0 && entryPeerId != peerId)
            continue;
        TGOnegramFilterKind kind = (TGOnegramFilterKind)[entry[@"kind"] intValue];
        if (kind == TGOnegramFilterKindOnly)
            hasOnly = true;
        if ((kind == TGOnegramFilterKindBlock && blocked) || (kind == TGOnegramFilterKindOnly && onlyMatched))
            continue;
        NSNumber *scope = entry[@"scope"];
        NSArray *texts = expanded[scope];
        if (texts == nil)
        {
            NSArray *source = nil;
            if ([scope intValue] == TGOnegramFilterScopeAny)
            {
                NSMutableArray *combined = [[NSMutableArray alloc] initWithArray:fields[@(TGOnegramFilterScopeText)] ?: @[]];
                if (metadata)
                {
                    for (NSNumber *other in @[@(TGOnegramFilterScopeSender), @(TGOnegramFilterScopeForward), @(TGOnegramFilterScopeButtons), @(TGOnegramFilterScopeLinks)])
                        [combined addObjectsFromArray:fields[other] ?: @[]];
                }
                source = combined;
            }
            else
                source = fields[scope] ?: @[];
            texts = [self expandedTexts:source];
            expanded[scope] = texts;
            NSMutableArray *lowercaseTexts = [[NSMutableArray alloc] init];
            for (NSUInteger i = 0; i < texts.count; i++)
                [lowercaseTexts addObject:[NSNull null]];
            lowercase[scope] = lowercaseTexts;
        }
        if (texts.count == 0 || ![self matcher:entry[@"matcher"] matchesTexts:texts lowercaseTexts:lowercase[scope] wholeWord:wholeWord])
            continue;
        if (kind == TGOnegramFilterKindException)
            return false;
        if (kind == TGOnegramFilterKindOnly)
            onlyMatched = true;
        else
            blocked = true;
    }
    return blocked || (hasOnly && !onlyMatched);
}

+ (bool)matchesTexts:(NSArray *)sourceTexts peerId:(int64_t)peerId
{
    return [self matchesFields:@{@(TGOnegramFilterScopeText): sourceTexts ?: @[]} peerId:peerId];
}

+ (bool)matchesText:(NSString *)text
{
    return text.length != 0 && [self matchesTexts:@[text] peerId:0];
}

+ (NSString *)titleForPeerId:(int64_t)peerId
{
    if (peerId == 0)
        return nil;
    if (TGPeerIdIsChannel(peerId) || TGPeerIdIsGroup(peerId))
        return [TGDatabaseInstance() loadConversationWithId:peerId].chatTitle;
    TGUser *user = [TGDatabaseInstance() loadUser:peerId];
    return user.displayName;
}

+ (void)addPeerId:(int64_t)peerId toTexts:(NSMutableArray *)texts
{
    if (peerId == 0)
        return;
    NSString *title = [self titleForPeerId:peerId];
    if (title.length != 0)
        [texts addObject:title];
    NSString *username = nil;
    if (TGPeerIdIsChannel(peerId) || TGPeerIdIsGroup(peerId))
        username = [TGDatabaseInstance() loadConversationWithId:peerId].username;
    else
        username = [TGDatabaseInstance() loadUser:peerId].userName;
    if (username.length != 0)
        [texts addObject:[@"@" stringByAppendingString:username]];
}

+ (NSDictionary *)fieldsForMessage:(TGMessage *)message
{
    NSMutableArray *text = [[NSMutableArray alloc] init];
    NSMutableArray *sender = [[NSMutableArray alloc] init];
    NSMutableArray *forward = [[NSMutableArray alloc] init];
    NSMutableArray *buttons = [[NSMutableArray alloc] init];
    NSMutableArray *links = [[NSMutableArray alloc] init];
    NSString *body = message.caption.length != 0 ? message.caption : message.text;
    if (body.length != 0)
        [text addObject:body];
    if (message.fromUid != 0 && message.fromUid != message.cid)
        [self addPeerId:message.fromUid toTexts:sender];
    if (message.authorSignature.length != 0)
        [sender addObject:message.authorSignature];
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGForwardedMessageMediaAttachment class]])
        {
            TGForwardedMessageMediaAttachment *forwardAttachment = attachment;
            [self addPeerId:forwardAttachment.forwardPeerId toTexts:forward];
            if (forwardAttachment.forwardAuthorUserId != 0 && forwardAttachment.forwardAuthorUserId != forwardAttachment.forwardPeerId)
                [self addPeerId:forwardAttachment.forwardAuthorUserId toTexts:forward];
            if (forwardAttachment.forwardSourcePeerId != 0 && forwardAttachment.forwardSourcePeerId != forwardAttachment.forwardPeerId)
                [self addPeerId:forwardAttachment.forwardSourcePeerId toTexts:forward];
            if (forwardAttachment.forwardAuthorSignature.length != 0)
                [forward addObject:forwardAttachment.forwardAuthorSignature];
        }
        else if ([attachment isKindOfClass:[TGViaUserAttachment class]])
        {
            NSString *username = ((TGViaUserAttachment *)attachment).username;
            if (username.length != 0)
                [sender addObject:[@"@" stringByAppendingString:username]];
        }
        else if ([attachment isKindOfClass:[TGWebPageMediaAttachment class]])
        {
            TGWebPageMediaAttachment *webPage = attachment;
            for (NSString *value in @[webPage.url ?: @"", webPage.displayUrl ?: @"", webPage.siteName ?: @"", webPage.title ?: @""])
            {
                if (value.length != 0)
                    [links addObject:value];
            }
        }
    }
    for (TGBotReplyMarkupRow *row in message.replyMarkup.rows)
    {
        for (TGBotReplyMarkupButton *button in row.buttons)
        {
            if (button.text.length != 0)
                [buttons addObject:button.text];
            bool opensWebApp = [button.action isKindOfClass:[TGBotReplyMarkupButtonActionWebApp class]];
            if (opensWebApp || [button.action isKindOfClass:[TGBotReplyMarkupButtonActionUrl class]])
            {
                NSString *url = opensWebApp ? ((TGBotReplyMarkupButtonActionWebApp *)button.action).url : ((TGBotReplyMarkupButtonActionUrl *)button.action).url;
                if (url.length != 0)
                {
                    [buttons addObject:url];
                    [links addObject:url];
                }
            }
        }
    }
    for (id entity in message.entities)
    {
        if ([entity isKindOfClass:[TGMessageEntityTextUrl class]] && [(TGMessageEntityTextUrl *)entity url].length != 0)
            [links addObject:[(TGMessageEntityTextUrl *)entity url]];
        else if ([entity isKindOfClass:[TGMessageEntityUrl class]] && body.length != 0)
        {
            NSRange range = [(TGMessageEntity *)entity range];
            if (range.location != NSNotFound && range.length != 0 && NSMaxRange(range) <= body.length)
                [links addObject:[body substringWithRange:range]];
        }
    }
    return @{@(TGOnegramFilterScopeText): text, @(TGOnegramFilterScopeSender): sender, @(TGOnegramFilterScopeForward): forward, @(TGOnegramFilterScopeButtons): buttons, @(TGOnegramFilterScopeLinks): links};
}

+ (NSArray *)textsForMessage:(TGMessage *)message
{
    NSDictionary *fields = [self fieldsForMessage:message];
    NSMutableArray *texts = [[NSMutableArray alloc] initWithArray:fields[@(TGOnegramFilterScopeText)]];
    if ([TGOnegramSettings boolForKey:TGOnegramSettingFiltersMetadata])
    {
        for (NSNumber *scope in @[@(TGOnegramFilterScopeSender), @(TGOnegramFilterScopeForward), @(TGOnegramFilterScopeButtons), @(TGOnegramFilterScopeLinks)])
            [texts addObjectsFromArray:fields[scope]];
    }
    return texts;
}

+ (void)selectBlockedPeersLockedForUserId:(int64_t)userId
{
    if (TGOnegramBlockedPeersUserId == userId)
        return;
    TGOnegramBlockedPeersUserId = userId;
    TGOnegramBlockedPeerIds = nil;
    TGOnegramBlockedPeersLoading = false;
}

+ (bool)isBlockedPeerId:(int64_t)peerId
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    @synchronized ([self lock])
    {
        [self selectBlockedPeersLockedForUserId:userId];
        if (TGOnegramBlockedPeerIds == nil && !TGOnegramBlockedPeersLoading)
        {
            TGOnegramBlockedPeersLoading = true;
            dispatch_async(dispatch_get_main_queue(), ^
            {
                [self reloadBlockedPeers];
            });
        }
        return [TGOnegramBlockedPeerIds containsObject:@(peerId)];
    }
}

+ (void)reloadBlockedPeers
{
    TGDatabase *database = TGDatabaseInstance();
    int64_t userId = TGTelegraphInstance.clientUserId;
    @synchronized ([self lock])
    {
        [self selectBlockedPeersLockedForUserId:userId];
        if (database == nil)
            TGOnegramBlockedPeersLoading = false;
    }
    if (database == nil)
        return;
    [database loadBlockedList:^(NSArray *blockedList)
    {
        NSSet *peerIds = [[NSSet alloc] initWithArray:blockedList ?: @[]];
        @synchronized ([self lock])
        {
            if (TGOnegramBlockedPeersUserId != userId)
                return;
            NSMutableSet *merged = [[NSMutableSet alloc] initWithSet:peerIds];
            for (NSNumber *peerId in TGOnegramBlockedPeerIds)
            {
                if (TGPeerIdIsChannel([peerId longLongValue]))
                    [merged addObject:peerId];
            }
            TGOnegramBlockedPeerIds = merged;
            TGOnegramBlockedPeersLoading = false;
        }
    }];
    [self loadBlockedChannelsForUserId:userId offset:0 collected:[[NSMutableSet alloc] init]];
}

+ (void)loadBlockedChannelsForUserId:(int64_t)userId offset:(int32_t)offset collected:(NSMutableSet *)collected
{
    static const int32_t limit = 100;
    [[TGTLDynamicRpc requestSignalWithMethod:@"contacts.getBlocked" parameters:@{@"offset": @(offset), @"limit": @(limit)}] startWithNext:^(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return;
        NSArray *blocked = [result arrayField:@"blocked"];
        for (TGTLDynamicObject *entry in blocked)
        {
            if (![entry isKindOfClass:[TGTLDynamicObject class]])
                continue;
            TGTLDynamicObject *peer = [entry field:@"peer_id"];
            if ([peer isKindOfClass:[TGTLDynamicObject class]] && [peer isConstructor:@"peerChannel"])
                [collected addObject:@(TGPeerIdFromChannelId([peer int64Field:@"channel_id"]))];
        }
        int32_t total = [result isConstructor:@"contacts.blockedSlice"] ? [result int32Field:@"count"] : (int32_t)blocked.count + offset;
        int32_t nextOffset = offset + (int32_t)blocked.count;
        if (blocked.count != 0 && nextOffset < total && nextOffset < 5000)
        {
            [self loadBlockedChannelsForUserId:userId offset:nextOffset collected:collected];
            return;
        }
        @synchronized ([self lock])
        {
            if (TGOnegramBlockedPeersUserId != userId)
                return;
            NSMutableSet *merged = [[NSMutableSet alloc] init];
            for (NSNumber *peerId in TGOnegramBlockedPeerIds)
            {
                if (!TGPeerIdIsChannel([peerId longLongValue]))
                    [merged addObject:peerId];
            }
            [merged unionSet:collected];
            TGOnegramBlockedPeerIds = merged;
        }
    } error:^(id error)
    {
        TGLog(@"[Onegram] blocked channels request failed: %@", error);
    } completed:nil];
}

+ (TGOnegramFilterVerdict)verdictForMessage:(TGMessage *)message
{
    if (message == nil || message.outgoing || message.actionInfo != nil || ![TGOnegramSettings boolForKey:TGOnegramSettingFiltersEnabled])
        return TGOnegramFilterVerdictNone;
    if (message.cid == TGTelegraphInstance.clientUserId || [self isDisabledInPeerId:message.cid])
        return TGOnegramFilterVerdictNone;

    int64_t authorId = message.fromUid;
    if (authorId != 0 && authorId != TGTelegraphInstance.clientUserId && authorId != message.cid)
    {
        if ([self isUserHidden:authorId])
            return TGOnegramFilterVerdictHide;
        if ([TGOnegramSettings boolForKey:TGOnegramSettingFiltersHideBlocked] && [self isBlockedPeerId:authorId])
            return TGOnegramFilterVerdictHide;
    }
    if ([TGOnegramSettings boolForKey:TGOnegramSettingFiltersHideBlocked])
    {
        for (id attachment in message.mediaAttachments)
        {
            if ([attachment isKindOfClass:[TGForwardedMessageMediaAttachment class]])
            {
                int64_t sourcePeerId = ((TGForwardedMessageMediaAttachment *)attachment).forwardPeerId;
                if (sourcePeerId != 0 && sourcePeerId != message.cid && TGPeerIdIsChannel(sourcePeerId) && [self isBlockedPeerId:sourcePeerId])
                    return TGOnegramFilterVerdictHide;
            }
        }
    }

    if (![self matchesFields:[self fieldsForMessage:message] peerId:message.cid])
        return TGOnegramFilterVerdictNone;
    NSInteger action = [self actionForPeerId:message.cid];
    if (action == 1)
        return TGOnegramFilterVerdictDim;
    if (action == 2)
        return TGOnegramFilterVerdictSpoiler;
    if (action == 3)
        return TGOnegramFilterVerdictCollapse;
    return TGOnegramFilterVerdictHide;
}

+ (bool)hidesMessage:(TGMessage *)message
{
    return [self verdictForMessage:message] == TGOnegramFilterVerdictHide;
}

+ (bool)dimsMessage:(TGMessage *)message
{
    TGOnegramFilterVerdict verdict = [self verdictForMessage:message];
    if (verdict == TGOnegramFilterVerdictSpoiler || verdict == TGOnegramFilterVerdictCollapse)
        return message.text.length == 0;
    return verdict == TGOnegramFilterVerdictDim;
}

+ (bool)hidesNotificationForMessage:(TGMessage *)message
{
    return [TGOnegramSettings boolForKey:TGOnegramSettingFiltersNotifications] && [self verdictForMessage:message] != TGOnegramFilterVerdictNone;
}

+ (bool)isUserHidden:(int64_t)userId
{
    return [TGOnegramPeerRules valueForPeerId:userId key:TGOnegramSettingFiltersHiddenUsers] != 0;
}

+ (void)setUserHidden:(int64_t)userId hidden:(bool)hidden
{
    [TGOnegramPeerRules setValue:hidden ? 1 : 0 forPeerId:userId key:TGOnegramSettingFiltersHiddenUsers];
}

+ (NSArray *)hiddenUserIds
{
    return [TGOnegramPeerRules peerIdsForKey:TGOnegramSettingFiltersHiddenUsers];
}

+ (bool)isDisabledInPeerId:(int64_t)peerId
{
    return [TGOnegramPeerRules valueForPeerId:peerId key:TGOnegramSettingFiltersChatRules] == TGOnegramFilterChatRuleDisabled;
}

+ (void)setDisabled:(bool)disabled inPeerId:(int64_t)peerId
{
    [TGOnegramPeerRules setValue:disabled ? TGOnegramFilterChatRuleDisabled : TGOnegramFilterChatRuleDefault forPeerId:peerId key:TGOnegramSettingFiltersChatRules];
}

+ (NSArray *)disabledPeerIds
{
    return [TGOnegramPeerRules peerIdsForKey:TGOnegramSettingFiltersChatRules];
}

+ (NSArray *)scopeTokens
{
    return @[@"", @"text", @"sender", @"forward", @"buttons", @"links"];
}

+ (NSString *)exportedLineForEntry:(id)entry
{
    NSString *pattern = [[[self patternOfEntry:entry] stringByReplacingOccurrencesOfString:@"\r" withString:@" "] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    if (pattern.length == 0)
        return nil;
    if ([pattern hasPrefix:@"!"] || [pattern hasPrefix:@"?"] || [pattern hasPrefix:@"@"] || [pattern hasPrefix:@"#"] || [pattern hasPrefix:@"\\"])
        pattern = [@"\\" stringByAppendingString:pattern];
    TGOnegramFilterScope scope = [self scopeOfEntry:entry];
    if (scope != TGOnegramFilterScopeAny)
        pattern = [[NSString alloc] initWithFormat:@"#%@ %@", [self scopeTokens][scope], pattern];
    int64_t peerId = [self peerIdOfEntry:entry];
    if (peerId != 0)
        pattern = [[NSString alloc] initWithFormat:@"@%lld %@", peerId, pattern];
    TGOnegramFilterKind kind = [self kindOfEntry:entry];
    if (kind == TGOnegramFilterKindException)
        pattern = [@"!" stringByAppendingString:pattern];
    else if (kind == TGOnegramFilterKindOnly)
        pattern = [@"?" stringByAppendingString:pattern];
    return pattern;
}

+ (id)entryForExportedLine:(NSString *)line
{
    NSString *pattern = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    TGOnegramFilterKind kind = TGOnegramFilterKindBlock;
    TGOnegramFilterScope scope = TGOnegramFilterScopeAny;
    int64_t peerId = 0;
    if ([pattern hasPrefix:@"!"])
    {
        kind = TGOnegramFilterKindException;
        pattern = [pattern substringFromIndex:1];
    }
    else if ([pattern hasPrefix:@"?"])
    {
        kind = TGOnegramFilterKindOnly;
        pattern = [pattern substringFromIndex:1];
    }
    if ([pattern hasPrefix:@"@"])
    {
        NSRange space = [pattern rangeOfString:@" "];
        if (space.location == NSNotFound)
            return nil;
        peerId = [[pattern substringWithRange:NSMakeRange(1, space.location - 1)] longLongValue];
        if (peerId == 0)
            return nil;
        pattern = [pattern substringFromIndex:space.location + 1];
    }
    if ([pattern hasPrefix:@"#"])
    {
        NSRange space = [pattern rangeOfString:@" "];
        NSUInteger index = space.location == NSNotFound ? NSNotFound : [[self scopeTokens] indexOfObject:[[pattern substringWithRange:NSMakeRange(1, space.location - 1)] lowercaseString]];
        if (index != NSNotFound && index != 0)
        {
            scope = (TGOnegramFilterScope)index;
            pattern = [pattern substringFromIndex:space.location + 1];
        }
    }
    if ([pattern hasPrefix:@"\\"] && pattern.length > 1)
    {
        unichar next = [pattern characterAtIndex:1];
        if (next == '!' || next == '?' || next == '@' || next == '#' || next == '\\')
            pattern = [pattern substringFromIndex:1];
    }
    if (![self isValidPattern:pattern])
        return nil;
    return [self entryWithPattern:pattern peerId:peerId kind:kind scope:scope];
}

+ (NSString *)exportedPatterns
{
    NSMutableArray *lines = [[NSMutableArray alloc] init];
    for (id entry in [self patterns])
    {
        NSString *line = [self exportedLineForEntry:entry];
        if (line != nil)
            [lines addObject:line];
    }
    return [lines componentsJoinedByString:@"\n"];
}

+ (NSUInteger)importPatternsFromString:(NSString *)string
{
    NSMutableArray *patterns = [[NSMutableArray alloc] initWithArray:[self patterns]];
    NSUInteger added = 0;
    for (NSString *line in [string componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]])
    {
        id entry = [self entryForExportedLine:line];
        if (entry == nil || [patterns containsObject:entry])
            continue;
        [patterns addObject:entry];
        added++;
    }
    if (added != 0)
        [self setPatterns:patterns];
    return added;
}

+ (NSString *)escapedPatternForText:(NSString *)text
{
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0)
        return nil;
    Class expressionClass = NSClassFromString(@"NSRegularExpression");
    if (expressionClass == Nil)
    {
        NSMutableString *escaped = [[NSMutableString alloc] init];
        NSCharacterSet *special = [NSCharacterSet characterSetWithCharactersInString:@"\\^$.|?*+()[]{}"];
        for (NSUInteger i = 0; i < trimmed.length; i++)
        {
            unichar c = [trimmed characterAtIndex:i];
            if ([special characterIsMember:c])
                [escaped appendString:@"\\"];
            [escaped appendFormat:@"%C", c];
        }
        return escaped;
    }
    return ((NSString *(*)(id, SEL, NSString *))objc_msgSend)(expressionClass, NSSelectorFromString(@"escapedPatternForString:"), trimmed);
}

+ (void)addEntry:(id)entry
{
    if (entry == nil)
        return;
    NSMutableArray *patterns = [[NSMutableArray alloc] initWithArray:[self patterns]];
    if ([patterns containsObject:entry])
        return;
    [patterns addObject:entry];
    [self setPatterns:patterns];
}

@end
