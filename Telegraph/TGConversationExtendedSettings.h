#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/LegacyComponents/PSCoding.h"

@class TGChatReactionSettings;
@class TGStickerPackIdReference;

@interface TGConversationExtendedSettings : NSObject <PSCoding>

@property (nonatomic, readonly) int64_t linkedPeerId;
@property (nonatomic, readonly) int32_t slowmodeSeconds;
@property (nonatomic, readonly) int32_t slowmodeNextSendDate;
@property (nonatomic, readonly) int32_t ttlPeriod;
@property (nonatomic, readonly) int32_t requestsPending;
@property (nonatomic, strong, readonly) NSArray *recentRequesters;
@property (nonatomic, strong, readonly) TGChatReactionSettings *reactions;
@property (nonatomic, readonly) bool antispam;
@property (nonatomic, readonly) bool participantsHidden;
@property (nonatomic, readonly) bool translationsDisabled;
@property (nonatomic, readonly) bool viewForumAsMessages;
@property (nonatomic, readonly) bool restrictedSponsored;
@property (nonatomic, readonly) bool canViewStats;
@property (nonatomic, readonly) bool canViewParticipants;
@property (nonatomic, readonly) bool canDeleteChannel;
@property (nonatomic, readonly) bool canSetUsername;
@property (nonatomic, readonly) int32_t statsDc;
@property (nonatomic, readonly) int32_t boostsApplied;
@property (nonatomic, readonly) int32_t boostsUnrestrict;
@property (nonatomic, strong, readonly) TGStickerPackIdReference *emojiPack;

- (instancetype)initWithLinkedPeerId:(int64_t)linkedPeerId slowmodeSeconds:(int32_t)slowmodeSeconds slowmodeNextSendDate:(int32_t)slowmodeNextSendDate ttlPeriod:(int32_t)ttlPeriod requestsPending:(int32_t)requestsPending recentRequesters:(NSArray *)recentRequesters reactions:(TGChatReactionSettings *)reactions antispam:(bool)antispam participantsHidden:(bool)participantsHidden translationsDisabled:(bool)translationsDisabled viewForumAsMessages:(bool)viewForumAsMessages restrictedSponsored:(bool)restrictedSponsored canViewStats:(bool)canViewStats canViewParticipants:(bool)canViewParticipants canDeleteChannel:(bool)canDeleteChannel canSetUsername:(bool)canSetUsername statsDc:(int32_t)statsDc boostsApplied:(int32_t)boostsApplied boostsUnrestrict:(int32_t)boostsUnrestrict emojiPack:(TGStickerPackIdReference *)emojiPack;

- (TGConversationExtendedSettings *)withLinkedPeerId:(int64_t)linkedPeerId;
- (TGConversationExtendedSettings *)withSlowmodeSeconds:(int32_t)slowmodeSeconds;
- (TGConversationExtendedSettings *)withTtlPeriod:(int32_t)ttlPeriod;
- (TGConversationExtendedSettings *)withRequestsPending:(int32_t)requestsPending recentRequesters:(NSArray *)recentRequesters;
- (TGConversationExtendedSettings *)withReactions:(TGChatReactionSettings *)reactions;
- (TGConversationExtendedSettings *)withAntispam:(bool)antispam;
- (TGConversationExtendedSettings *)withParticipantsHidden:(bool)participantsHidden;
- (TGConversationExtendedSettings *)withTranslationsDisabled:(bool)translationsDisabled;
- (TGConversationExtendedSettings *)withViewForumAsMessages:(bool)viewForumAsMessages;
- (TGConversationExtendedSettings *)withRestrictedSponsored:(bool)restrictedSponsored;
- (TGConversationExtendedSettings *)withBoostsUnrestrict:(int32_t)boostsUnrestrict;
- (TGConversationExtendedSettings *)withStatsDc:(int32_t)statsDc;
- (TGConversationExtendedSettings *)withEmojiPack:(TGStickerPackIdReference *)emojiPack;

@end
