#import "TGOnegramLinkCleaner.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityTextUrl.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityPre.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityMentionName.h"

@implementation TGOnegramLinkCleaner

+ (NSSet *)trackingParameters
{
    static NSSet *parameters = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        parameters = [[NSSet alloc] initWithObjects:@"fbclid", @"gclid", @"gclsrc", @"dclid", @"yclid", @"msclkid", @"mc_cid", @"mc_eid", @"igshid", @"igsh", @"ref_src", @"ref_url", @"_hsenc", @"_hsmi", @"mkt_tok", @"oly_anon_id", @"oly_enc_id", @"vero_id", @"wickedid", @"twclid", @"ttclid", @"srsltid", @"si", @"feature", @"pp", @"_openstat", @"spm", @"scm", @"share_source", @"share_medium", @"share_id", @"xmt", @"s_cid", @"trk", @"trkCampaign", nil];
    });
    return parameters;
}

+ (bool)isTrackingParameter:(NSString *)name host:(NSString *)host
{
    NSString *lowercase = [name lowercaseString];
    if ([lowercase hasPrefix:@"utm_"] || [lowercase hasPrefix:@"pk_"] || [lowercase hasPrefix:@"hsa_"])
        return true;
    if ([lowercase isEqualToString:@"si"] || [lowercase isEqualToString:@"feature"] || [lowercase isEqualToString:@"pp"])
    {
        NSString *lowerHost = [host lowercaseString];
        return [lowerHost hasSuffix:@"youtube.com"] || [lowerHost hasSuffix:@"youtu.be"] || [lowerHost hasSuffix:@"spotify.com"];
    }
    return [[self trackingParameters] containsObject:lowercase];
}

+ (NSString *)cleanedURLString:(NSString *)urlString
{
    NSRange queryStart = [urlString rangeOfString:@"?"];
    if (queryStart.location == NSNotFound)
        return urlString;
    NSString *base = [urlString substringToIndex:queryStart.location];
    NSString *rest = [urlString substringFromIndex:queryStart.location + 1];
    NSString *fragment = nil;
    NSRange hash = [rest rangeOfString:@"#"];
    if (hash.location != NSNotFound)
    {
        fragment = [rest substringFromIndex:hash.location];
        rest = [rest substringToIndex:hash.location];
    }
    NSURL *url = [NSURL URLWithString:urlString];
    NSString *host = url.host ?: @"";
    NSMutableArray *kept = [[NSMutableArray alloc] init];
    bool removed = false;
    for (NSString *pair in [rest componentsSeparatedByString:@"&"])
    {
        if (pair.length == 0)
            continue;
        NSRange equals = [pair rangeOfString:@"="];
        NSString *name = equals.location == NSNotFound ? pair : [pair substringToIndex:equals.location];
        if ([self isTrackingParameter:name host:host])
            removed = true;
        else
            [kept addObject:pair];
    }
    if (!removed)
        return urlString;
    NSMutableString *result = [[NSMutableString alloc] initWithString:base];
    if (kept.count != 0)
    {
        [result appendString:@"?"];
        [result appendString:[kept componentsJoinedByString:@"&"]];
    }
    if (fragment != nil)
        [result appendString:fragment];
    return result;
}

+ (NSArray *)linkRangesInText:(NSString *)text
{
    NSMutableArray *ranges = [[NSMutableArray alloc] init];
    NSCharacterSet *terminators = [NSCharacterSet characterSetWithCharactersInString:@" \t\r\n<>\"'"];
    NSUInteger location = 0;
    while (location < text.length)
    {
        NSRange http = [text rangeOfString:@"http" options:NSCaseInsensitiveSearch range:NSMakeRange(location, text.length - location)];
        if (http.location == NSNotFound)
            break;
        NSString *tail = [text substringFromIndex:http.location];
        if (![[tail lowercaseString] hasPrefix:@"http://"] && ![[tail lowercaseString] hasPrefix:@"https://"])
        {
            location = http.location + http.length;
            continue;
        }
        NSRange end = [text rangeOfCharacterFromSet:terminators options:0 range:NSMakeRange(http.location, text.length - http.location)];
        NSUInteger endLocation = end.location == NSNotFound ? text.length : end.location;
        while (endLocation > http.location && [@".,;:!?)]" rangeOfString:[text substringWithRange:NSMakeRange(endLocation - 1, 1)]].location != NSNotFound)
            endLocation--;
        if (endLocation > http.location)
            [ranges addObject:[NSValue valueWithRange:NSMakeRange(http.location, endLocation - http.location)]];
        location = MAX(endLocation, http.location + 1);
    }
    return ranges;
}

+ (bool)range:(NSRange)range isInsideCodeEntities:(NSArray *)entities
{
    for (TGMessageEntity *entity in entities)
    {
        if (([entity isKindOfClass:[TGMessageEntityCode class]] || [entity isKindOfClass:[TGMessageEntityPre class]]) && NSIntersectionRange(entity.range, range).length != 0)
            return true;
    }
    return false;
}

+ (TGMessageEntity *)entity:(TGMessageEntity *)entity withRange:(NSRange)range
{
    if ([entity isKindOfClass:[TGMessageEntityTextUrl class]])
        return [[TGMessageEntityTextUrl alloc] initWithRange:range url:[self cleanedURLString:((TGMessageEntityTextUrl *)entity).url]];
    if ([entity isKindOfClass:[TGMessageEntityPre class]])
        return [[TGMessageEntityPre alloc] initWithRange:range language:((TGMessageEntityPre *)entity).language];
    if ([entity isKindOfClass:[TGMessageEntityMentionName class]])
        return [[TGMessageEntityMentionName alloc] initWithRange:range userId:((TGMessageEntityMentionName *)entity).userId];
    if ([entity isKindOfClass:[TGMessageEntityCustomEmoji class]])
        return [[TGMessageEntityCustomEmoji alloc] initWithRange:range documentId:((TGMessageEntityCustomEmoji *)entity).documentId];
    if ([entity isKindOfClass:[TGMessageEntityFormattedDate class]])
        return [[TGMessageEntityFormattedDate alloc] initWithRange:range date:((TGMessageEntityFormattedDate *)entity).date formatFlags:((TGMessageEntityFormattedDate *)entity).formatFlags];
    return [[[entity class] alloc] initWithRange:range];
}

+ (NSString *)cleanText:(NSString *)text entities:(NSArray *)entities resultEntities:(NSArray **)resultEntities
{
    NSMutableString *result = [[NSMutableString alloc] initWithString:text ?: @""];
    NSMutableArray *ranges = [[NSMutableArray alloc] init];
    for (TGMessageEntity *entity in entities)
        [ranges addObject:[NSValue valueWithRange:entity.range]];
    for (NSValue *value in [[self linkRangesInText:text ?: @""] reverseObjectEnumerator])
    {
        NSRange range = [value rangeValue];
        if ([self range:range isInsideCodeEntities:entities])
            continue;
        NSString *original = [result substringWithRange:range];
        NSString *cleaned = [self cleanedURLString:original];
        if ([cleaned isEqualToString:original])
            continue;
        [result replaceCharactersInRange:range withString:cleaned];
        NSInteger delta = (NSInteger)cleaned.length - (NSInteger)original.length;
        for (NSUInteger index = 0; index < ranges.count; index++)
        {
            NSRange entityRange = [ranges[index] rangeValue];
            if (entityRange.location >= range.location + range.length)
                entityRange.location = (NSUInteger)((NSInteger)entityRange.location + delta);
            else if (entityRange.location <= range.location && entityRange.location + entityRange.length >= range.location + range.length)
                entityRange.length = (NSUInteger)MAX(0, (NSInteger)entityRange.length + delta);
            else if (entityRange.location + entityRange.length > range.location)
                entityRange.length = (NSUInteger)MAX(0, (NSInteger)MIN(entityRange.location + entityRange.length, range.location + cleaned.length) - (NSInteger)entityRange.location);
            ranges[index] = [NSValue valueWithRange:entityRange];
        }
    }
    if (resultEntities != NULL)
    {
        NSMutableArray *updated = [[NSMutableArray alloc] init];
        for (NSUInteger index = 0; index < entities.count; index++)
        {
            NSRange range = [ranges[index] rangeValue];
            if (range.length == 0 || range.location + range.length > result.length)
                continue;
            [updated addObject:[self entity:entities[index] withRange:range]];
        }
        *resultEntities = updated;
    }
    return result;
}

@end
