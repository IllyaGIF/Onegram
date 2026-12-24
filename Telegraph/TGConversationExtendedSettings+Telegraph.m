#import "TGConversationExtendedSettings+Telegraph.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGChatReactionSettings.h"

#import "TL/TLMetaScheme.h"
#import "TLChatFull$channelFull.h"

@implementation TGConversationExtendedSettings (Telegraph)

+ (TGConversationExtendedSettings *)settingsWithChannelFull:(TLChatFull$channelFull *)channelFull {
    int32_t flags = channelFull.flags;
    int32_t flags2 = channelFull.flags2;
    TGChatReactionSettings *reactions = [[TGChatReactionSettings alloc] initWithTL:channelFull.available_reactions limit:channelFull.reactions_limit paidEnabled:(flags2 & (1 << 16)) != 0];
    TGStickerPackIdReference *emojiPack = nil;
    if (channelFull.emojiset != nil)
        emojiPack = [[TGStickerPackIdReference alloc] initWithPackId:channelFull.emojiset.n_id packAccessHash:channelFull.emojiset.access_hash shortName:channelFull.emojiset.short_name];
    return [[TGConversationExtendedSettings alloc] initWithLinkedPeerId:channelFull.linked_chat_id != 0 ? TGPeerIdFromChannelId(channelFull.linked_chat_id) : 0 slowmodeSeconds:channelFull.slowmode_seconds slowmodeNextSendDate:channelFull.slowmode_next_send_date ttlPeriod:channelFull.ttl_period requestsPending:channelFull.requests_pending recentRequesters:channelFull.recent_requesters reactions:reactions antispam:(flags2 & (1 << 1)) != 0 participantsHidden:(flags2 & (1 << 2)) != 0 translationsDisabled:(flags2 & (1 << 3)) != 0 viewForumAsMessages:(flags2 & (1 << 6)) != 0 restrictedSponsored:(flags2 & (1 << 11)) != 0 canViewStats:(flags & (1 << 20)) != 0 canViewParticipants:channelFull.canViewParticipants canDeleteChannel:(flags2 & (1 << 0)) != 0 canSetUsername:channelFull.can_set_username statsDc:channelFull.stats_dc boostsApplied:channelFull.boosts_applied boostsUnrestrict:channelFull.boosts_unrestrict emojiPack:emojiPack];
}

+ (TGConversationExtendedSettings *)settingsWithChatFull:(TLChatFull$chatFull *)chatFull {
    int32_t flags = chatFull.flags;
    TGChatReactionSettings *reactions = [[TGChatReactionSettings alloc] initWithTL:chatFull.available_reactions limit:chatFull.reactions_limit paidEnabled:false];
    return [[TGConversationExtendedSettings alloc] initWithLinkedPeerId:0 slowmodeSeconds:0 slowmodeNextSendDate:0 ttlPeriod:chatFull.ttl_period requestsPending:chatFull.requests_pending recentRequesters:chatFull.recent_requesters reactions:reactions antispam:false participantsHidden:false translationsDisabled:(flags & (1 << 19)) != 0 viewForumAsMessages:false restrictedSponsored:false canViewStats:false canViewParticipants:true canDeleteChannel:false canSetUsername:(flags & (1 << 7)) != 0 statsDc:0 boostsApplied:0 boostsUnrestrict:0 emojiPack:nil];
}

@end
