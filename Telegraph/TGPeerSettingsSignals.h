#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGChatReactionSettings;
@class TGChannelBannedRights;
@class TGConversation;
@class TGConversationExtendedSettings;
@class TGStickerPackIdReference;
@class TLUpdates;

@interface TGPeerSettingsSignals : NSObject

+ (void)applyChats:(NSArray *)chats;
+ (void)applyUpdates:(TLUpdates *)updates;
+ (void)updateSettingsForPeerId:(int64_t)peerId block:(TGConversationExtendedSettings *(^)(TGConversationExtendedSettings *))block;

+ (SSignal *)updateSlowmodeSeconds:(int32_t)seconds peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)updateReactions:(TGChatReactionSettings *)reactions peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)availableReactionEmojis;
+ (SSignal *)groupsForDiscussion;
+ (SSignal *)setDiscussionGroupPeerId:(int64_t)groupPeerId groupAccessHash:(int64_t)groupAccessHash forChannelPeerId:(int64_t)channelPeerId channelAccessHash:(int64_t)channelAccessHash previousGroupPeerId:(int64_t)previousGroupPeerId;
+ (SSignal *)updateHistoryTtl:(int32_t)period peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)toggleNoForwards:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)toggleJoinToSend:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)toggleJoinRequest:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)toggleParticipantsHidden:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)toggleAntispam:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)toggleForum:(bool)enabled tabs:(bool)tabs peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)toggleViewForumAsMessages:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)toggleSignatures:(bool)signatures profiles:(bool)profiles peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)toggleAutotranslation:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)toggleRestrictSponsored:(bool)restricted peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)updateBoostsToUnblockRestrictions:(int32_t)boosts peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)convertToGigagroupPeerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)deleteParticipantHistoryUserId:(int64_t)userId peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)reportAntispamFalsePositiveMessageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)transferOwnershipPeerId:(int64_t)peerId accessHash:(int64_t)accessHash userId:(int64_t)userId password:(NSString *)password;
+ (SSignal *)updateColorId:(int32_t)colorId backgroundEmojiId:(int64_t)backgroundEmojiId forProfile:(bool)forProfile peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)updateEmojiStatusDocumentId:(int64_t)documentId until:(int32_t)until peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)setEmojiPack:(TGStickerPackIdReference *)emojiPack peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)toggleUsername:(NSString *)username active:(bool)active peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)updateDefaultBannedRights:(TGChannelBannedRights *)rights peerId:(int64_t)peerId accessHash:(int64_t)accessHash;

@end
