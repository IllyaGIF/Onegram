#import "OGTorSettings.h"

NSString * const OGTorSettingsDidChangeNotification = @"OGTorSettingsDidChangeNotification";

static NSString * const OGTorBridgeModeKey = @"OGTor.bridgeMode";
static NSString * const OGTorConcealKey = @"OGTor.conceal";
static NSString * const OGTorExitCountryKey = @"OGTor.exitCountry";
static NSString * const OGTorEntryNodesKey = @"OGTor.entryNodes";
static NSString * const OGTorExcludedNodesKey = @"OGTor.excludedNodes";
static NSString * const OGTorStrictNodesKey = @"OGTor.strictNodes";
static NSString * const OGTorIsolationKey = @"OGTor.isolateDestinations";
static NSString * const OGTorAdvancedKey = @"OGTor.advancedOptions";
static NSString * const OGTorClearCacheKey = @"OGTor.clearCache";

static void OGTorStore(id value, NSString *key)
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    id current = [defaults objectForKey:key];
    if (current == value || [current isEqual:value]) return;
    if (value) [defaults setObject:value forKey:key];
    else [defaults removeObjectForKey:key];
    [defaults synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:OGTorSettingsDidChangeNotification object:nil];
}

static NSString *OGTorNodeList(NSString *text)
{
    NSCharacterSet *separators = [NSCharacterSet characterSetWithCharactersInString:@", \t\r\n"];
    NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:
        @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789$~=.:/{}[]*"] invertedSet];
    NSMutableArray *items = [NSMutableArray array];
    for (NSString *item in [text componentsSeparatedByCharactersInSet:separators]) {
        if (!item.length) continue;
        if (item.length > 128 || [item rangeOfCharacterFromSet:invalid].location != NSNotFound) return nil;
        if (![items containsObject:item]) [items addObject:item];
    }
    NSString *list = [items componentsJoinedByString:@","];
    return list.length <= 4096 ? list : nil;
}

static NSSet *OGTorReservedOptions(void)
{
    static NSSet *reserved;
    @synchronized ([OGTorSettings class]) {
        if (!reserved) reserved = [[NSSet alloc] initWithObjects:
            @"disablenetwork", @"socksport", @"controlport", @"controlsocket", @"controlportwritetofile",
            @"datadirectory", @"cachedirectory", @"usebridges", @"bridge", @"clienttransportplugin",
            @"servertransportplugin", @"cookieauthentication", @"hashedcontrolpassword", @"runasdaemon",
            @"user", @"log", @"geoipfile", @"geoipv6file", @"clientonly", @"orport", @"dirport",
            @"exitrelay", @"exitnodes", @"entrynodes", @"excludenodes", @"strictnodes",
            @"clientpreferipv6orport", @"clientuseipv4", @"clientuseipv6", @"avoiddiskwrites",
            @"safelogging", @"disabledebuggerattachment", @"sandbox", @"pidfile", nil];
    }
    return reserved;
}

static NSArray *OGTorParseOptions(NSString *text, NSUInteger *invalidLine)
{
    if (invalidLine) *invalidLine = 0;
    if (!text || text.length > 16384) return nil;
    NSCharacterSet *keyCharacters = [[NSCharacterSet characterSetWithCharactersInString:
        @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"] invertedSet];
    NSMutableArray *pairs = [NSMutableArray array];
    NSMutableSet *keys = [NSMutableSet set];
    NSUInteger number = 0;
    for (NSString *row in [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        ++number;
        NSString *line = [row stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (!line.length || [line hasPrefix:@"#"]) continue;
        if (invalidLine) *invalidLine = number;
        for (NSUInteger i = 0; i < line.length; ++i) {
            unichar c = [line characterAtIndex:i];
            if ((c < 32 && c != 9) || c > 126) return nil;
        }
        NSRange space = [line rangeOfCharacterFromSet:[NSCharacterSet whitespaceCharacterSet]];
        if (space.location == NSNotFound) return nil;
        NSString *key = [line substringToIndex:space.location];
        NSString *value = [[line substringFromIndex:space.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSString *lower = [key lowercaseString];
        if (!value.length || [key rangeOfCharacterFromSet:keyCharacters].location != NSNotFound || [key hasPrefix:@"_"] ||
            [OGTorReservedOptions() containsObject:lower] || [keys containsObject:lower]) return nil;
        [keys addObject:lower];
        [pairs addObject:[NSArray arrayWithObjects:key, value, nil]];
    }
    if (invalidLine) *invalidLine = 0;
    return pairs;
}

@implementation OGTorSettings

+ (OGTorBridgeMode)bridgeMode
{
    NSInteger mode = [[NSUserDefaults standardUserDefaults] integerForKey:OGTorBridgeModeKey];
    return mode == OGTorBridgeModeCustom ? OGTorBridgeModeCustom : OGTorBridgeModeAutomatic;
}

+ (void)setBridgeMode:(OGTorBridgeMode)mode
{
    OGTorStore(mode == OGTorBridgeModeCustom ? [NSNumber numberWithInteger:mode] : nil, OGTorBridgeModeKey);
}

+ (BOOL)concealsTor
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:OGTorConcealKey];
}

+ (void)setConcealsTor:(BOOL)conceals
{
    OGTorStore(conceals ? [NSNumber numberWithBool:YES] : nil, OGTorConcealKey);
}

+ (NSArray *)exitCountries
{
    return [NSArray arrayWithObjects:@"at", @"au", @"be", @"bg", @"ca", @"ch", @"cz", @"de", @"dk", @"ee", @"es", @"fi",
            @"fr", @"gb", @"hk", @"is", @"it", @"jp", @"lt", @"lu", @"lv", @"md", @"nl", @"no", @"pl", @"ro",
            @"se", @"sg", @"ua", @"us", nil];
}

+ (NSString *)exitCountry
{
    NSString *country = [[NSUserDefaults standardUserDefaults] stringForKey:OGTorExitCountryKey];
    return [[self exitCountries] containsObject:country] ? country : nil;
}

+ (void)setExitCountry:(NSString *)country
{
    OGTorStore([[self exitCountries] containsObject:country] ? country : nil, OGTorExitCountryKey);
}

+ (NSString *)entryNodes
{
    return OGTorNodeList([[NSUserDefaults standardUserDefaults] stringForKey:OGTorEntryNodesKey] ?: @"") ?: @"";
}

+ (BOOL)setEntryNodes:(NSString *)nodes
{
    NSString *list = OGTorNodeList(nodes ?: @"");
    if (!list) return NO;
    OGTorStore(list.length ? list : nil, OGTorEntryNodesKey);
    return YES;
}

+ (NSString *)excludedNodes
{
    return OGTorNodeList([[NSUserDefaults standardUserDefaults] stringForKey:OGTorExcludedNodesKey] ?: @"") ?: @"";
}

+ (BOOL)setExcludedNodes:(NSString *)nodes
{
    NSString *list = OGTorNodeList(nodes ?: @"");
    if (!list) return NO;
    OGTorStore(list.length ? list : nil, OGTorExcludedNodesKey);
    return YES;
}

+ (BOOL)strictNodes
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:OGTorStrictNodesKey];
}

+ (void)setStrictNodes:(BOOL)strict
{
    OGTorStore(strict ? [NSNumber numberWithBool:YES] : nil, OGTorStrictNodesKey);
}

+ (BOOL)isolatesDestinations
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:OGTorIsolationKey];
}

+ (void)setIsolatesDestinations:(BOOL)isolates
{
    OGTorStore(isolates ? [NSNumber numberWithBool:YES] : nil, OGTorIsolationKey);
}

+ (NSString *)advancedOptions
{
    return [[NSUserDefaults standardUserDefaults] stringForKey:OGTorAdvancedKey] ?: @"";
}

+ (BOOL)setAdvancedOptions:(NSString *)text invalidLine:(NSUInteger *)line
{
    NSArray *pairs = OGTorParseOptions(text, line);
    if (!pairs) return NO;
    OGTorStore(pairs.count ? text : nil, OGTorAdvancedKey);
    return YES;
}

+ (NSArray *)advancedOptionPairs
{
    return OGTorParseOptions([self advancedOptions], NULL) ?: [NSArray array];
}

+ (void)scheduleCacheClearing
{
    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:OGTorClearCacheKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

+ (BOOL)takeCacheClearing
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (![defaults boolForKey:OGTorClearCacheKey]) return NO;
    [defaults removeObjectForKey:OGTorClearCacheKey];
    [defaults synchronize];
    return YES;
}

+ (NSString *)quoted:(NSString *)value
{
    NSString *escaped = [[value stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"]
                         stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    return [NSString stringWithFormat:@"\"%@\"", escaped];
}

+ (NSString *)configurationUsingBridges:(BOOL)bridges
{
    NSMutableString *settings = [NSMutableString stringWithFormat:@" SocksPort=\"127.0.0.1:auto%@\"",
                                 [self isolatesDestinations] ? @" IsolateDestAddr" : @""];
    NSString *country = [self exitCountry];
    if (country) [settings appendFormat:@" ExitNodes={%@}", country];
    else [settings appendString:@" ExitNodes"];
    NSString *entry = [self entryNodes];
    if (entry.length && !bridges) [settings appendFormat:@" EntryNodes=%@", [self quoted:entry]];
    else [settings appendString:@" EntryNodes"];
    NSString *excluded = [self excludedNodes];
    if (excluded.length) [settings appendFormat:@" ExcludeNodes=%@", [self quoted:excluded]];
    else [settings appendString:@" ExcludeNodes"];
    [settings appendFormat:@" StrictNodes=%d", [self strictNodes] ? 1 : 0];
    return settings;
}

@end
