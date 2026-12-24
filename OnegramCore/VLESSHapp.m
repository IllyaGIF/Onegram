#import "VLESSHapp.h"
#import "VLESSHappCrypto.h"
#import "VLESSEncoding.h"

static NSString * const VLHappScheme = @"happ://";
static const NSUInteger VLHappNestingLimit = 3;

static NSString *VLHappTrimmed(NSString *text) {
    return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *VLHappDecodedText(NSString *encoded) {
    NSData *source = [encoded dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:NO];
    if (!source.length) return nil;
    NSMutableData *decoded = [NSMutableData dataWithLength:source.length];
    size_t length = 0;
    if (!VLDecodeBase64Bytes(source.bytes, source.length, decoded.mutableBytes, decoded.length, &length) || !length) return nil;
    [decoded setLength:length];
    return [[[NSString alloc] initWithData:decoded encoding:NSUTF8StringEncoding] autorelease];
}

static BOOL VLHappIsAddress(NSString *text) {
    NSString *lowered = [text lowercaseString];
    return ([lowered hasPrefix:@"https://"] || [lowered hasPrefix:@"http://"]) &&
        [text rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location == NSNotFound;
}

@implementation VLESSHapp

+ (BOOL)isLink:(NSString *)text {
    if (![text isKindOfClass:[NSString class]]) return NO;
    NSString *trimmed = VLHappTrimmed(text);
    return trimmed.length > VLHappScheme.length &&
        [trimmed rangeOfString:VLHappScheme options:NSCaseInsensitiveSearch | NSAnchoredSearch].location == 0 &&
        [trimmed rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location == NSNotFound;
}

+ (NSString *)openedPath:(NSString *)path {
    const char *payload = NULL;
    const char *bytes = [path UTF8String];
    int generation = bytes ? VLHappEnvelopeGeneration(bytes, &payload) : 0;
    if (generation) {
        NSString *escaped = [NSString stringWithUTF8String:payload];
        NSString *plain = [escaped stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding] ?: escaped;
        char *opened = VLHappOpenEnvelope(generation, [plain UTF8String]);
        NSString *text = opened ? [NSString stringWithUTF8String:opened] : nil;
        free(opened);
        return text;
    }
    NSString *plain = [path stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding] ?: path;
    if ([plain rangeOfString:@"://"].location != NSNotFound) return plain;
    return VLHappDecodedText(plain);
}

+ (VLHappContent)resolveLink:(NSString *)link text:(NSString **)text {
    NSString *current = [link isKindOfClass:[NSString class]] ? VLHappTrimmed(link) : nil;
    for (NSUInteger depth = 0; depth < VLHappNestingLimit && [self isLink:current]; depth++) {
        NSString *path = [current substringFromIndex:VLHappScheme.length];
        if ([path rangeOfString:@"routing/" options:NSCaseInsensitiveSearch | NSAnchoredSearch].location == 0) {
            if (text) *text = current;
            return VLHappContentRouting;
        }
        if ([path rangeOfString:@"add/" options:NSCaseInsensitiveSearch | NSAnchoredSearch].location == 0) path = [path substringFromIndex:4];
        current = VLHappTrimmed([self openedPath:path]);
    }
    if (!current.length || [self isLink:current]) return VLHappContentNone;
    if (text) *text = current;
    return VLHappIsAddress(current) ? VLHappContentSubscription : VLHappContentConfigurations;
}

+ (NSString *)userAgent {
    return @"Happ/3.7.0";
}

+ (NSDictionary *)profileFieldsInText:(NSString *)text {
    NSMutableDictionary *fields = [NSMutableDictionary dictionary];
    NSArray *names = [NSArray arrayWithObjects:@"profile-title", @"profile-update-interval", @"subscription-userinfo",
                      @"support-url", @"profile-web-page-url", @"announce", nil];
    for (NSString *raw in [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSString *line = VLHappTrimmed(raw);
        if (![line hasPrefix:@"#"]) continue;
        NSRange colon = [line rangeOfString:@":"];
        if (colon.location == NSNotFound || colon.location < 2) continue;
        NSString *name = [VLHappTrimmed([line substringWithRange:NSMakeRange(1, colon.location - 1)]) lowercaseString];
        NSString *value = VLHappTrimmed([line substringFromIndex:colon.location + 1]);
        if (value.length && [names containsObject:name] && ![fields objectForKey:name]) [fields setObject:value forKey:name];
    }
    return fields;
}

@end
