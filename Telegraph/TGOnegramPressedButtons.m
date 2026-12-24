#import "TGOnegramPressedButtons.h"

#import "TGTelegraph.h"
#import "TGOnegramSettings.h"

NSString *const TGOnegramPressedButtonsDidChangeNotification = @"TGOnegramPressedButtonsDidChangeNotification";

static const NSUInteger TGOnegramPressedButtonsLimit = 2000;

@implementation TGOnegramPressedButtons

+ (NSString *)storageKey
{
    return [[NSString alloc] initWithFormat:@"Onegram.PressedButtons@%lld", (long long)TGTelegraphInstance.clientUserId];
}

+ (NSString *)entryForIndex:(NSInteger)index text:(NSString *)text messageId:(int32_t)messageId peerId:(int64_t)peerId
{
    return [[NSString alloc] initWithFormat:@"%lld:%d:%ld:%@", (long long)peerId, (int)messageId, (long)index, text ?: @""];
}

+ (NSMutableArray *)entries
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });
    NSString *key = [self storageKey];
    NSMutableArray *entries = cache[key];
    if (entries == nil)
    {
        NSArray *stored = [[NSUserDefaults standardUserDefaults] arrayForKey:key];
        entries = [[NSMutableArray alloc] initWithArray:[stored isKindOfClass:[NSArray class]] ? stored : @[]];
        cache[key] = entries;
    }
    return entries;
}

+ (bool)isButtonPressedAtIndex:(NSInteger)index text:(NSString *)text messageId:(int32_t)messageId peerId:(int64_t)peerId
{
    if (peerId == 0 || messageId == 0 || ![TGOnegramSettings boolForKey:TGOnegramSettingMessagesRememberPressedButtons])
        return false;
    NSString *entry = [self entryForIndex:index text:text messageId:messageId peerId:peerId];
    @synchronized (self)
    {
        return [[self entries] containsObject:entry];
    }
}

+ (void)markButtonPressedAtIndex:(NSInteger)index text:(NSString *)text messageId:(int32_t)messageId peerId:(int64_t)peerId
{
    if (peerId == 0 || messageId == 0 || ![TGOnegramSettings boolForKey:TGOnegramSettingMessagesRememberPressedButtons])
        return;
    NSString *entry = [self entryForIndex:index text:text messageId:messageId peerId:peerId];
    @synchronized (self)
    {
        NSMutableArray *entries = [self entries];
        [entries removeObject:entry];
        [entries addObject:entry];
        while (entries.count > TGOnegramPressedButtonsLimit)
            [entries removeObjectAtIndex:0];
        [[NSUserDefaults standardUserDefaults] setObject:[entries copy] forKey:[self storageKey]];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramPressedButtonsDidChangeNotification object:nil userInfo:@{@"peerId": @(peerId), @"mid": @(messageId)}];
}

+ (void)clearAll
{
    @synchronized (self)
    {
        [[self entries] removeAllObjects];
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:[self storageKey]];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramPressedButtonsDidChangeNotification object:nil userInfo:nil];
}

@end
