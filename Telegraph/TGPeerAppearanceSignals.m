#import "TGPeerAppearanceSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TL/TLMetaScheme.h"

#import "TGTelegramNetworking.h"

@implementation TGPeerColorOption

- (instancetype)initWithColorId:(int32_t)colorId hidden:(bool)hidden colors:(NSArray *)colors darkColors:(NSArray *)darkColors channelMinLevel:(int32_t)channelMinLevel groupMinLevel:(int32_t)groupMinLevel {
    self = [super init];
    if (self != nil) {
        _colorId = colorId;
        _hidden = hidden;
        _colors = colors;
        _darkColors = darkColors;
        _channelMinLevel = channelMinLevel;
        _groupMinLevel = groupMinLevel;
    }
    return self;
}

- (NSArray *)colorsForDark:(bool)dark {
    return dark && _darkColors.count != 0 ? _darkColors : _colors;
}

- (int32_t)minLevelForBroadcast:(bool)broadcast {
    return broadcast ? _channelMinLevel : _groupMinLevel;
}

@end

@implementation TGPeerAppearanceSignals

+ (NSArray *)colorsFromSet:(TLhelp_PeerColorSet *)set {
    if ([set isKindOfClass:[TLhelp_PeerColorSet$help_peerColorSet class]])
        return ((TLhelp_PeerColorSet$help_peerColorSet *)set).colors;
    if ([set isKindOfClass:[TLhelp_PeerColorSet$help_peerColorProfileSet class]])
        return ((TLhelp_PeerColorSet$help_peerColorProfileSet *)set).palette_colors;
    return nil;
}

+ (NSArray *)optionsFromResult:(TLhelp_PeerColors *)result {
    if (![result isKindOfClass:[TLhelp_PeerColors$help_peerColors class]])
        return nil;
    NSMutableArray *options = [[NSMutableArray alloc] init];
    for (TLhelp_PeerColorOption *option in ((TLhelp_PeerColors$help_peerColors *)result).colors) {
        if (![option isKindOfClass:[TLhelp_PeerColorOption class]])
            continue;
        NSArray *colors = [self colorsFromSet:option.colors];
        if (colors.count == 0)
            continue;
        [options addObject:[[TGPeerColorOption alloc] initWithColorId:option.color_id hidden:(option.flags & (1 << 0)) != 0 colors:colors darkColors:[self colorsFromSet:option.dark_colors] channelMinLevel:(option.flags & (1 << 3)) ? option.channel_min_level : 0 groupMinLevel:(option.flags & (1 << 4)) ? option.group_min_level : 0]];
    }
    return options;
}

+ (SSignal *)cachedSignalWithKey:(NSString *)key request:(TLMetaRpc *)request {
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [[NSMutableDictionary alloc] init];
    });
    NSArray *cached = nil;
    @synchronized (cache) {
        cached = cache[key];
    }
    if (cached != nil)
        return [SSignal single:cached];
    return [[[TGTelegramNetworking instance] requestSignal:request] map:^id(TLhelp_PeerColors *result) {
        NSArray *options = [self optionsFromResult:result] ?: @[];
        @synchronized (cache) {
            cache[key] = options;
        }
        return options;
    }];
}

+ (SSignal *)nameColors {
    return [self cachedSignalWithKey:@"name" request:[[TLRPChelp_getPeerColors$help_getPeerColors alloc] init]];
}

+ (SSignal *)profileColors {
    return [self cachedSignalWithKey:@"profile" request:[[TLRPChelp_getPeerProfileColors$help_getPeerProfileColors alloc] init]];
}

+ (SSignal *)channelDefaultEmojiStatusIds {
    return [[[TGTelegramNetworking instance] requestSignal:[[TLRPCaccount_getChannelDefaultEmojiStatuses$account_getChannelDefaultEmojiStatuses alloc] init]] map:^id(TLaccount_EmojiStatuses *result) {
        NSMutableArray *documentIds = [[NSMutableArray alloc] init];
        if ([result isKindOfClass:[TLaccount_EmojiStatuses$account_emojiStatuses class]]) {
            for (TLEmojiStatus *status in ((TLaccount_EmojiStatuses$account_emojiStatuses *)result).statuses) {
                if ([status isKindOfClass:[TLEmojiStatus$emojiStatus class]])
                    [documentIds addObject:@(((TLEmojiStatus$emojiStatus *)status).document_id)];
            }
        }
        return documentIds;
    }];
}

@end
