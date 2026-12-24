#import "TGConversationExtendedSettings.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGChatReactionSettings.h"

static NSData *TGConversationExtendedSettingsEncodeIds(NSArray *ids) {
    NSMutableData *data = [[NSMutableData alloc] init];
    for (NSNumber *value in ids) {
        int64_t raw = [value longLongValue];
        [data appendBytes:&raw length:8];
    }
    return data;
}

static NSArray *TGConversationExtendedSettingsDecodeIds(NSData *data) {
    NSMutableArray *ids = [[NSMutableArray alloc] init];
    const uint8_t *bytes = data.bytes;
    for (NSUInteger offset = 0; offset + 8 <= data.length; offset += 8) {
        int64_t raw = 0;
        memcpy(&raw, bytes + offset, 8);
        [ids addObject:@(raw)];
    }
    return ids;
}

@implementation TGConversationExtendedSettings

- (instancetype)initWithLinkedPeerId:(int64_t)linkedPeerId slowmodeSeconds:(int32_t)slowmodeSeconds slowmodeNextSendDate:(int32_t)slowmodeNextSendDate ttlPeriod:(int32_t)ttlPeriod requestsPending:(int32_t)requestsPending recentRequesters:(NSArray *)recentRequesters reactions:(TGChatReactionSettings *)reactions antispam:(bool)antispam participantsHidden:(bool)participantsHidden translationsDisabled:(bool)translationsDisabled viewForumAsMessages:(bool)viewForumAsMessages restrictedSponsored:(bool)restrictedSponsored canViewStats:(bool)canViewStats canViewParticipants:(bool)canViewParticipants canDeleteChannel:(bool)canDeleteChannel canSetUsername:(bool)canSetUsername statsDc:(int32_t)statsDc boostsApplied:(int32_t)boostsApplied boostsUnrestrict:(int32_t)boostsUnrestrict emojiPack:(TGStickerPackIdReference *)emojiPack {
    self = [super init];
    if (self != nil) {
        _linkedPeerId = linkedPeerId;
        _slowmodeSeconds = slowmodeSeconds;
        _slowmodeNextSendDate = slowmodeNextSendDate;
        _ttlPeriod = ttlPeriod;
        _requestsPending = requestsPending;
        _recentRequesters = recentRequesters;
        _reactions = reactions;
        _antispam = antispam;
        _participantsHidden = participantsHidden;
        _translationsDisabled = translationsDisabled;
        _viewForumAsMessages = viewForumAsMessages;
        _restrictedSponsored = restrictedSponsored;
        _canViewStats = canViewStats;
        _canViewParticipants = canViewParticipants;
        _canDeleteChannel = canDeleteChannel;
        _canSetUsername = canSetUsername;
        _statsDc = statsDc;
        _boostsApplied = boostsApplied;
        _boostsUnrestrict = boostsUnrestrict;
        _emojiPack = emojiPack;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    return [self initWithLinkedPeerId:[coder decodeInt64ForCKey:"lp"] slowmodeSeconds:[coder decodeInt32ForCKey:"sm"] slowmodeNextSendDate:[coder decodeInt32ForCKey:"smn"] ttlPeriod:[coder decodeInt32ForCKey:"ttl"] requestsPending:[coder decodeInt32ForCKey:"rp"] recentRequesters:TGConversationExtendedSettingsDecodeIds([coder decodeDataCorCKey:"rr"]) reactions:[coder decodeObjectForCKey:"re"] antispam:[coder decodeInt32ForCKey:"as"] != 0 participantsHidden:[coder decodeInt32ForCKey:"ph"] != 0 translationsDisabled:[coder decodeInt32ForCKey:"td"] != 0 viewForumAsMessages:[coder decodeInt32ForCKey:"vfm"] != 0 restrictedSponsored:[coder decodeInt32ForCKey:"rsp"] != 0 canViewStats:[coder decodeInt32ForCKey:"cvs"] != 0 canViewParticipants:[coder decodeInt32ForCKey:"cvp"] != 0 canDeleteChannel:[coder decodeInt32ForCKey:"cdc"] != 0 canSetUsername:[coder decodeInt32ForCKey:"csu"] != 0 statsDc:[coder decodeInt32ForCKey:"sdc"] boostsApplied:[coder decodeInt32ForCKey:"ba"] boostsUnrestrict:[coder decodeInt32ForCKey:"bu"] emojiPack:[coder decodeObjectForCKey:"ep"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt64:_linkedPeerId forCKey:"lp"];
    [coder encodeInt32:_slowmodeSeconds forCKey:"sm"];
    [coder encodeInt32:_slowmodeNextSendDate forCKey:"smn"];
    [coder encodeInt32:_ttlPeriod forCKey:"ttl"];
    [coder encodeInt32:_requestsPending forCKey:"rp"];
    [coder encodeData:TGConversationExtendedSettingsEncodeIds(_recentRequesters) forCKey:"rr"];
    [coder encodeObject:_reactions forCKey:"re"];
    [coder encodeInt32:_antispam ? 1 : 0 forCKey:"as"];
    [coder encodeInt32:_participantsHidden ? 1 : 0 forCKey:"ph"];
    [coder encodeInt32:_translationsDisabled ? 1 : 0 forCKey:"td"];
    [coder encodeInt32:_viewForumAsMessages ? 1 : 0 forCKey:"vfm"];
    [coder encodeInt32:_restrictedSponsored ? 1 : 0 forCKey:"rsp"];
    [coder encodeInt32:_canViewStats ? 1 : 0 forCKey:"cvs"];
    [coder encodeInt32:_canViewParticipants ? 1 : 0 forCKey:"cvp"];
    [coder encodeInt32:_canDeleteChannel ? 1 : 0 forCKey:"cdc"];
    [coder encodeInt32:_canSetUsername ? 1 : 0 forCKey:"csu"];
    [coder encodeInt32:_statsDc forCKey:"sdc"];
    [coder encodeInt32:_boostsApplied forCKey:"ba"];
    [coder encodeInt32:_boostsUnrestrict forCKey:"bu"];
    [coder encodeObject:_emojiPack forCKey:"ep"];
}

- (TGConversationExtendedSettings *)duplicate {
    return [[TGConversationExtendedSettings alloc] initWithLinkedPeerId:_linkedPeerId slowmodeSeconds:_slowmodeSeconds slowmodeNextSendDate:_slowmodeNextSendDate ttlPeriod:_ttlPeriod requestsPending:_requestsPending recentRequesters:_recentRequesters reactions:_reactions antispam:_antispam participantsHidden:_participantsHidden translationsDisabled:_translationsDisabled viewForumAsMessages:_viewForumAsMessages restrictedSponsored:_restrictedSponsored canViewStats:_canViewStats canViewParticipants:_canViewParticipants canDeleteChannel:_canDeleteChannel canSetUsername:_canSetUsername statsDc:_statsDc boostsApplied:_boostsApplied boostsUnrestrict:_boostsUnrestrict emojiPack:_emojiPack];
}

- (TGConversationExtendedSettings *)withLinkedPeerId:(int64_t)linkedPeerId {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_linkedPeerId = linkedPeerId;
    return settings;
}

- (TGConversationExtendedSettings *)withSlowmodeSeconds:(int32_t)slowmodeSeconds {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_slowmodeSeconds = slowmodeSeconds;
    return settings;
}

- (TGConversationExtendedSettings *)withTtlPeriod:(int32_t)ttlPeriod {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_ttlPeriod = ttlPeriod;
    return settings;
}

- (TGConversationExtendedSettings *)withReactions:(TGChatReactionSettings *)reactions {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_reactions = reactions;
    return settings;
}

- (TGConversationExtendedSettings *)withAntispam:(bool)antispam {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_antispam = antispam;
    return settings;
}

- (TGConversationExtendedSettings *)withParticipantsHidden:(bool)participantsHidden {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_participantsHidden = participantsHidden;
    return settings;
}

- (TGConversationExtendedSettings *)withTranslationsDisabled:(bool)translationsDisabled {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_translationsDisabled = translationsDisabled;
    return settings;
}

- (TGConversationExtendedSettings *)withViewForumAsMessages:(bool)viewForumAsMessages {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_viewForumAsMessages = viewForumAsMessages;
    return settings;
}

- (TGConversationExtendedSettings *)withRestrictedSponsored:(bool)restrictedSponsored {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_restrictedSponsored = restrictedSponsored;
    return settings;
}

- (TGConversationExtendedSettings *)withBoostsUnrestrict:(int32_t)boostsUnrestrict {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_boostsUnrestrict = boostsUnrestrict;
    return settings;
}

- (TGConversationExtendedSettings *)withStatsDc:(int32_t)statsDc {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_statsDc = statsDc;
    return settings;
}

- (TGConversationExtendedSettings *)withEmojiPack:(TGStickerPackIdReference *)emojiPack {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_emojiPack = emojiPack;
    return settings;
}

- (TGConversationExtendedSettings *)withRequestsPending:(int32_t)requestsPending recentRequesters:(NSArray *)recentRequesters {
    TGConversationExtendedSettings *settings = [self duplicate];
    settings->_requestsPending = requestsPending;
    settings->_recentRequesters = recentRequesters;
    return settings;
}

@end
