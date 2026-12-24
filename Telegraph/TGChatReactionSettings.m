#import "TGChatReactionSettings.h"

#import "../submodules/LegacyComponents/LegacyComponents/PSKeyValueCoder.h"

#import "TLChatReactions.h"
#import "TLReaction.h"

static NSArray *TGChatReactionSettingsDecodeEmojis(NSString *string) {
    NSMutableArray *emojis = [[NSMutableArray alloc] init];
    for (NSString *emoji in [string componentsSeparatedByString:@"\n"]) {
        if (emoji.length != 0)
            [emojis addObject:emoji];
    }
    return emojis;
}

static NSData *TGChatReactionSettingsEncodeIds(NSArray *ids) {
    NSMutableData *data = [[NSMutableData alloc] init];
    for (NSNumber *value in ids) {
        int64_t raw = [value longLongValue];
        [data appendBytes:&raw length:8];
    }
    return data;
}

static NSArray *TGChatReactionSettingsDecodeIds(NSData *data) {
    NSMutableArray *ids = [[NSMutableArray alloc] init];
    const uint8_t *bytes = data.bytes;
    for (NSUInteger offset = 0; offset + 8 <= data.length; offset += 8) {
        int64_t raw = 0;
        memcpy(&raw, bytes + offset, 8);
        [ids addObject:@(raw)];
    }
    return ids;
}

@implementation TGChatReactionSettings

- (instancetype)initWithMode:(TGChatReactionMode)mode allowCustom:(bool)allowCustom emojis:(NSArray *)emojis customEmojiIds:(NSArray *)customEmojiIds limit:(int32_t)limit paidEnabled:(bool)paidEnabled {
    self = [super init];
    if (self != nil) {
        _mode = mode;
        _allowCustom = allowCustom;
        _emojis = emojis == nil ? @[] : emojis;
        _customEmojiIds = customEmojiIds == nil ? @[] : customEmojiIds;
        _limit = limit;
        _paidEnabled = paidEnabled;
    }
    return self;
}

- (instancetype)initWithTL:(TLChatReactions *)reactions limit:(int32_t)limit paidEnabled:(bool)paidEnabled {
    TGChatReactionMode mode = TGChatReactionModeNone;
    bool allowCustom = false;
    NSMutableArray *emojis = [[NSMutableArray alloc] init];
    NSMutableArray *customEmojiIds = [[NSMutableArray alloc] init];
    if ([reactions isKindOfClass:[TLChatReactions$chatReactionsAll class]]) {
        mode = TGChatReactionModeAll;
        allowCustom = (((TLChatReactions$chatReactionsAll *)reactions).flags & (1 << 0)) != 0;
    } else if ([reactions isKindOfClass:[TLChatReactions$chatReactionsSome class]]) {
        mode = TGChatReactionModeSome;
        for (TLReaction *reaction in ((TLChatReactions$chatReactionsSome *)reactions).reactions) {
            if ([reaction isKindOfClass:[TLReaction$reactionEmoji class]]) {
                NSString *emoji = ((TLReaction$reactionEmoji *)reaction).emoticon;
                if (emoji.length != 0 && ![emojis containsObject:emoji])
                    [emojis addObject:emoji];
            } else if ([reaction isKindOfClass:[TLReaction$reactionCustomEmoji class]]) {
                [customEmojiIds addObject:@(((TLReaction$reactionCustomEmoji *)reaction).document_id)];
            }
        }
    }
    return [self initWithMode:mode allowCustom:allowCustom emojis:emojis customEmojiIds:customEmojiIds limit:limit paidEnabled:paidEnabled];
}

- (TLChatReactions *)tlReactions {
    switch (_mode) {
        case TGChatReactionModeAll: {
            TLChatReactions$chatReactionsAll *all = [[TLChatReactions$chatReactionsAll alloc] init];
            all.flags = _allowCustom ? (1 << 0) : 0;
            return all;
        }
        case TGChatReactionModeSome: {
            NSMutableArray *reactions = [[NSMutableArray alloc] init];
            for (NSString *emoji in _emojis) {
                TLReaction$reactionEmoji *reaction = [[TLReaction$reactionEmoji alloc] init];
                reaction.emoticon = emoji;
                [reactions addObject:reaction];
            }
            for (NSNumber *documentId in _customEmojiIds) {
                TLReaction$reactionCustomEmoji *reaction = [[TLReaction$reactionCustomEmoji alloc] init];
                reaction.document_id = [documentId longLongValue];
                [reactions addObject:reaction];
            }
            TLChatReactions$chatReactionsSome *some = [[TLChatReactions$chatReactionsSome alloc] init];
            some.reactions = reactions;
            return some;
        }
        default:
            return [[TLChatReactions$chatReactionsNone alloc] init];
    }
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    return [self initWithMode:(TGChatReactionMode)[coder decodeInt32ForCKey:"m"] allowCustom:[coder decodeInt32ForCKey:"c"] != 0 emojis:TGChatReactionSettingsDecodeEmojis([coder decodeStringForCKey:"e"]) customEmojiIds:TGChatReactionSettingsDecodeIds([coder decodeDataCorCKey:"ce"]) limit:[coder decodeInt32ForCKey:"l"] paidEnabled:[coder decodeInt32ForCKey:"p"] != 0];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt32:_mode forCKey:"m"];
    [coder encodeInt32:_allowCustom ? 1 : 0 forCKey:"c"];
    [coder encodeString:[_emojis componentsJoinedByString:@"\n"] forCKey:"e"];
    [coder encodeData:TGChatReactionSettingsEncodeIds(_customEmojiIds) forCKey:"ce"];
    [coder encodeInt32:_limit forCKey:"l"];
    [coder encodeInt32:_paidEnabled ? 1 : 0 forCKey:"p"];
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:[TGChatReactionSettings class]])
        return false;
    TGChatReactionSettings *other = object;
    return _mode == other.mode && _allowCustom == other.allowCustom && [_emojis isEqualToArray:other.emojis] && [_customEmojiIds isEqualToArray:other.customEmojiIds] && _limit == other.limit && _paidEnabled == other.paidEnabled;
}

- (NSUInteger)hash {
    return (NSUInteger)_mode ^ _emojis.count;
}

@end
