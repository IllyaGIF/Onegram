#import "TGPeerSettingsSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TL/TLMetaScheme.h"
#import "TLRPCmessages_sendMessage_manual.h"

#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGConversation+Telegraph.h"
#import "TGUserDataRequestBuilder.h"
#import "TLUpdates+TG.h"
#import "TGChannelBannedRights+Telegraph.h"
#import "TGChatReactionSettings.h"
#import "TGConversationExtendedSettings.h"
#import "TGTwoStepConfigSignal.h"
#import "TGTwoStepUtils.h"

@implementation TGPeerSettingsSignals

+ (TLInputChannel *)inputChannel:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLInputPeer *peer = [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
    TLInputChannel$inputChannel *inputChannel = [[TLInputChannel$inputChannel alloc] init];
    if ([peer isKindOfClass:[TLInputPeer$inputPeerChannel class]]) {
        inputChannel.channel_id = ((TLInputPeer$inputPeerChannel *)peer).channel_id;
        inputChannel.access_hash = ((TLInputPeer$inputPeerChannel *)peer).access_hash;
    } else {
        inputChannel.channel_id = TGChannelIdFromPeerId(peerId);
        inputChannel.access_hash = accessHash;
    }
    return inputChannel;
}

+ (TLInputPeer *)inputPeer:(int64_t)peerId accessHash:(int64_t)accessHash {
    return [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
}

+ (void)applyChats:(NSArray *)chats {
    NSMutableArray *channels = [[NSMutableArray alloc] init];
    NSMutableDictionary *groups = [[NSMutableDictionary alloc] init];
    for (TLChat *chat in chats) {
        TGConversation *conversation = [[TGConversation alloc] initWithTelegraphChatDesc:chat];
        if (conversation.conversationId == 0)
            continue;
        if (TGPeerIdIsChannel(conversation.conversationId))
            [channels addObject:conversation];
        else if (TGPeerIdIsGroup(conversation.conversationId))
            groups[@(conversation.conversationId)] = conversation;
    }
    if (channels.count != 0)
        [TGDatabaseInstance() updateChannels:channels];
    if (groups.count != 0)
        [TGDatabaseInstance() transactionAddMessages:nil updateConversationDatas:groups notifyAdded:true];
}

+ (void)applyUpdates:(TLUpdates *)updates {
    if (updates == nil)
        return;
    [TGUserDataRequestBuilder executeUserDataUpdate:updates.users];
    [self applyChats:updates.chats];
    [[TGTelegramNetworking instance] addUpdates:updates];
}

+ (void)updateSettingsForPeerId:(int64_t)peerId block:(TGConversationExtendedSettings *(^)(TGConversationExtendedSettings *))block {
    [TGDatabaseInstance() updateChannelCachedData:peerId block:^TGCachedConversationData *(TGCachedConversationData *currentData) {
        if (currentData.extendedSettings == nil)
            return currentData;
        return [currentData updateExtendedSettings:block(currentData.extendedSettings)];
    }];
}

+ (SSignal *)updatesSignal:(TLMetaRpc *)request applied:(void (^)(void))applied {
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLUpdates *updates) {
        [self applyUpdates:updates];
        if (applied != nil)
            applied();
        return [SSignal complete];
    }];
}

+ (SSignal *)updateSlowmodeSeconds:(int32_t)seconds peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_toggleSlowMode$channels_toggleSlowMode *request = [[TLRPCchannels_toggleSlowMode$channels_toggleSlowMode alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.seconds = seconds;
    return [self updatesSignal:request applied:^{
        [self updateSettingsForPeerId:peerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
            return [settings withSlowmodeSeconds:seconds];
        }];
    }];
}

+ (SSignal *)updateReactions:(TGChatReactionSettings *)reactions peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCmessages_setChatAvailableReactions$messages_setChatAvailableReactions *request = [[TLRPCmessages_setChatAvailableReactions$messages_setChatAvailableReactions alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    request.available_reactions = [reactions tlReactions];
    int32_t flags = 0;
    if (reactions.limit > 0) {
        flags |= (1 << 0);
        request.reactions_limit = reactions.limit;
    }
    if (TGPeerIdIsChannel(peerId) && ![TGDatabaseInstance() loadConversationWithId:peerId].isChannelGroup) {
        flags |= (1 << 1);
        request.paid_enabled = reactions.paidEnabled;
    }
    request.flags = flags;
    return [self updatesSignal:request applied:^{
        [self updateSettingsForPeerId:peerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
            return [settings withReactions:reactions];
        }];
    }];
}

+ (SSignal *)availableReactionEmojis {
    TLRPCmessages_fetchReactionCatalog_manual *request = [TLRPCmessages_fetchReactionCatalog_manual new];
    [request setHashValue:0];
    return [[[TGTelegramNetworking instance] requestSignal:request] map:^id(TLReactionCatalog_manual *result) {
        if (![result isKindOfClass:[TLReactionCatalog_manual class]])
            return @[];
        return result.activeEmojis == nil ? @[] : result.activeEmojis;
    }];
}

+ (SSignal *)groupsForDiscussion {
    TLRPCchannels_getGroupsForDiscussion$channels_getGroupsForDiscussion *request = [[TLRPCchannels_getGroupsForDiscussion$channels_getGroupsForDiscussion alloc] init];
    return [[[TGTelegramNetworking instance] requestSignal:request] map:^id(TLmessages_Chats *result) {
        NSMutableArray *conversations = [[NSMutableArray alloc] init];
        for (TLChat *chat in result.chats) {
            TGConversation *conversation = [[TGConversation alloc] initWithTelegraphChatDesc:chat];
            if (conversation.conversationId != 0)
                [conversations addObject:conversation];
        }
        [self applyChats:result.chats];
        return conversations;
    }];
}

+ (SSignal *)setDiscussionGroupPeerId:(int64_t)groupPeerId groupAccessHash:(int64_t)groupAccessHash forChannelPeerId:(int64_t)channelPeerId channelAccessHash:(int64_t)channelAccessHash previousGroupPeerId:(int64_t)previousGroupPeerId {
    TLRPCchannels_setDiscussionGroup$channels_setDiscussionGroup *request = [[TLRPCchannels_setDiscussionGroup$channels_setDiscussionGroup alloc] init];
    request.broadcast = [self inputChannel:channelPeerId accessHash:channelAccessHash];
    if (groupPeerId != 0)
        request.group = [self inputChannel:groupPeerId accessHash:groupAccessHash];
    else
        request.group = [[TLInputChannel$inputChannelEmpty alloc] init];
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(NSNumber *result) {
        if (![result boolValue])
            return [SSignal fail:nil];
        if (previousGroupPeerId != 0 && previousGroupPeerId != groupPeerId) {
            [self updateSettingsForPeerId:previousGroupPeerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
                return [settings withLinkedPeerId:0];
            }];
        }
        [self updateSettingsForPeerId:channelPeerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
            return [settings withLinkedPeerId:groupPeerId];
        }];
        if (groupPeerId != 0) {
            [self updateSettingsForPeerId:groupPeerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
                return [settings withLinkedPeerId:channelPeerId];
            }];
        }
        return [SSignal complete];
    }];
}

+ (SSignal *)updateHistoryTtl:(int32_t)period peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCmessages_setHistoryTTL$messages_setHistoryTTL *request = [[TLRPCmessages_setHistoryTTL$messages_setHistoryTTL alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    request.period = period;
    return [self updatesSignal:request applied:^{
        [self updateSettingsForPeerId:peerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
            return [settings withTtlPeriod:period];
        }];
    }];
}

+ (SSignal *)toggleNoForwards:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCmessages_toggleNoForwards$messages_toggleNoForwards *request = [[TLRPCmessages_toggleNoForwards$messages_toggleNoForwards alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    request.enabled = enabled;
    return [self updatesSignal:request applied:nil];
}

+ (SSignal *)toggleJoinToSend:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_toggleJoinToSend$channels_toggleJoinToSend *request = [[TLRPCchannels_toggleJoinToSend$channels_toggleJoinToSend alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.enabled = enabled;
    return [self updatesSignal:request applied:nil];
}

+ (SSignal *)toggleJoinRequest:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_toggleJoinRequest$channels_toggleJoinRequest *request = [[TLRPCchannels_toggleJoinRequest$channels_toggleJoinRequest alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.enabled = enabled;
    return [self updatesSignal:request applied:nil];
}

+ (SSignal *)toggleParticipantsHidden:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_toggleParticipantsHidden$channels_toggleParticipantsHidden *request = [[TLRPCchannels_toggleParticipantsHidden$channels_toggleParticipantsHidden alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.enabled = enabled;
    return [self updatesSignal:request applied:^{
        [self updateSettingsForPeerId:peerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
            return [settings withParticipantsHidden:enabled];
        }];
    }];
}

+ (SSignal *)toggleAntispam:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_toggleAntiSpam$channels_toggleAntiSpam *request = [[TLRPCchannels_toggleAntiSpam$channels_toggleAntiSpam alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.enabled = enabled;
    return [self updatesSignal:request applied:^{
        [self updateSettingsForPeerId:peerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
            return [settings withAntispam:enabled];
        }];
    }];
}

+ (SSignal *)toggleForum:(bool)enabled tabs:(bool)tabs peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_toggleForum$channels_toggleForum *request = [[TLRPCchannels_toggleForum$channels_toggleForum alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.enabled = enabled;
    request.tabs = tabs;
    request.sidebar = false;
    return [self updatesSignal:request applied:nil];
}

+ (SSignal *)toggleViewForumAsMessages:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_toggleViewForumAsMessages$channels_toggleViewForumAsMessages *request = [[TLRPCchannels_toggleViewForumAsMessages$channels_toggleViewForumAsMessages alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.enabled = enabled;
    return [self updatesSignal:request applied:^{
        [self updateSettingsForPeerId:peerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
            return [settings withViewForumAsMessages:enabled];
        }];
    }];
}

+ (SSignal *)toggleSignatures:(bool)signatures profiles:(bool)profiles peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_toggleSignatures$channels_toggleSignatures *request = [[TLRPCchannels_toggleSignatures$channels_toggleSignatures alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    int32_t flags = 0;
    if (signatures)
        flags |= (1 << 0);
    if (profiles)
        flags |= (1 << 1);
    request.flags = flags;
    return [self updatesSignal:request applied:nil];
}

+ (SSignal *)toggleAutotranslation:(bool)enabled peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_toggleAutotranslation$channels_toggleAutotranslation *request = [[TLRPCchannels_toggleAutotranslation$channels_toggleAutotranslation alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.enabled = enabled;
    return [self updatesSignal:request applied:nil];
}

+ (SSignal *)toggleRestrictSponsored:(bool)restricted peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_restrictSponsoredMessages$channels_restrictSponsoredMessages *request = [[TLRPCchannels_restrictSponsoredMessages$channels_restrictSponsoredMessages alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.restricted = restricted;
    return [self updatesSignal:request applied:^{
        [self updateSettingsForPeerId:peerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
            return [settings withRestrictedSponsored:restricted];
        }];
    }];
}

+ (SSignal *)updateBoostsToUnblockRestrictions:(int32_t)boosts peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_setBoostsToUnblockRestrictions$channels_setBoostsToUnblockRestrictions *request = [[TLRPCchannels_setBoostsToUnblockRestrictions$channels_setBoostsToUnblockRestrictions alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.boosts = boosts;
    return [self updatesSignal:request applied:^{
        [self updateSettingsForPeerId:peerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
            return [settings withBoostsUnrestrict:boosts];
        }];
    }];
}

+ (SSignal *)convertToGigagroupPeerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_convertToGigagroup$channels_convertToGigagroup *request = [[TLRPCchannels_convertToGigagroup$channels_convertToGigagroup alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    return [self updatesSignal:request applied:nil];
}

+ (SSignal *)deleteParticipantHistoryUserId:(int64_t)userId peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_deleteParticipantHistory$channels_deleteParticipantHistory *request = [[TLRPCchannels_deleteParticipantHistory$channels_deleteParticipantHistory alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    TGUser *user = [TGDatabaseInstance() loadUser:userId];
    request.participant = [TGTelegraphInstance createInputPeerForConversation:userId accessHash:user.phoneNumberHash];
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLmessages_AffectedHistory *result) {
        if (result.offset > 0)
            return [self deleteParticipantHistoryUserId:userId peerId:peerId accessHash:accessHash];
        return [SSignal complete];
    }];
}

+ (SSignal *)reportAntispamFalsePositiveMessageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_reportAntiSpamFalsePositive$channels_reportAntiSpamFalsePositive *request = [[TLRPCchannels_reportAntiSpamFalsePositive$channels_reportAntiSpamFalsePositive alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.msg_id = messageId;
    return [[TGTelegramNetworking instance] requestSignal:request];
}

+ (SSignal *)transferOwnershipPeerId:(int64_t)peerId accessHash:(int64_t)accessHash userId:(int64_t)userId password:(NSString *)password {
    return [[[TGTwoStepConfigSignal twoStepConfig] take:1] mapToSignal:^SSignal *(TGTwoStepConfig *config) {
        if (!config.hasPassword)
            return [SSignal fail:@"PASSWORD_MISSING"];
        TLRPCmessages_editChatCreator$messages_editChatCreator *request = [[TLRPCmessages_editChatCreator$messages_editChatCreator alloc] init];
        request.peer = [self inputPeer:peerId accessHash:accessHash];
        request.user_id = [TGTelegraphInstance createInputUserForUid:userId];
        request.password = [TGTwoStepUtils srpPasswordWithPassword:password algo:config.currentAlgo srpId:config.srpId srpB:config.srpB];
        return [[[[TGTelegramNetworking instance] requestSignal:request] catch:^SSignal *(id error) {
            return [SSignal fail:[[TGTelegramNetworking instance] extractNetworkErrorType:error]];
        }] mapToSignal:^SSignal *(TLUpdates *updates) {
            [self applyUpdates:updates];
            return [SSignal complete];
        }];
    }];
}

+ (SSignal *)updateDefaultBannedRights:(TGChannelBannedRights *)rights peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCmessages_editChatDefaultBannedRights$messages_editChatDefaultBannedRights *request = [[TLRPCmessages_editChatDefaultBannedRights$messages_editChatDefaultBannedRights alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    request.banned_rights = [[rights withTimeout:0] tlRights];
    return [[[[TGTelegramNetworking instance] requestSignal:request] catch:^SSignal *(id error) {
        NSString *errorText = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        if ([errorText isEqualToString:@"CHAT_NOT_MODIFIED"])
            return [SSignal single:nil];
        return [SSignal fail:error];
    }] mapToSignal:^SSignal *(TLUpdates *updates) {
        [self applyUpdates:updates];
        return [SSignal complete];
    }];
}

+ (SSignal *)updateColorId:(int32_t)colorId backgroundEmojiId:(int64_t)backgroundEmojiId forProfile:(bool)forProfile peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_updateColor$channels_updateColor *request = [[TLRPCchannels_updateColor$channels_updateColor alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    int32_t flags = forProfile ? (1 << 1) : 0;
    if (colorId >= 0) {
        flags |= (1 << 2);
        request.color = colorId;
    }
    if (backgroundEmojiId != 0) {
        flags |= (1 << 0);
        request.background_emoji_id = backgroundEmojiId;
    }
    request.flags = flags;
    return [self updatesSignal:request applied:nil];
}

+ (SSignal *)updateEmojiStatusDocumentId:(int64_t)documentId until:(int32_t)until peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_updateEmojiStatus$channels_updateEmojiStatus *request = [[TLRPCchannels_updateEmojiStatus$channels_updateEmojiStatus alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    if (documentId != 0) {
        TLEmojiStatus$emojiStatus *status = [[TLEmojiStatus$emojiStatus alloc] init];
        status.document_id = documentId;
        if (until > 0) {
            status.flags = (1 << 0);
            status.until = until;
        }
        request.emoji_status = status;
    } else {
        request.emoji_status = [[TLEmojiStatus$emojiStatusEmpty alloc] init];
    }
    return [self updatesSignal:request applied:nil];
}

+ (SSignal *)setEmojiPack:(TGStickerPackIdReference *)emojiPack peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_setEmojiStickers$channels_setEmojiStickers *request = [[TLRPCchannels_setEmojiStickers$channels_setEmojiStickers alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    if (emojiPack != nil) {
        TLInputStickerSet$inputStickerSetID *stickerSet = [[TLInputStickerSet$inputStickerSetID alloc] init];
        stickerSet.n_id = emojiPack.packId;
        stickerSet.access_hash = emojiPack.packAccessHash;
        request.stickerset = stickerSet;
    } else {
        request.stickerset = [[TLInputStickerSet$inputStickerSetEmpty alloc] init];
    }
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(__unused id result) {
        [self updateSettingsForPeerId:peerId block:^TGConversationExtendedSettings *(TGConversationExtendedSettings *settings) {
            return [settings withEmojiPack:emojiPack];
        }];
        return [SSignal complete];
    }];
}

+ (SSignal *)toggleUsername:(NSString *)username active:(bool)active peerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCchannels_toggleUsername$channels_toggleUsername *request = [[TLRPCchannels_toggleUsername$channels_toggleUsername alloc] init];
    request.channel = [self inputChannel:peerId accessHash:accessHash];
    request.username = username;
    request.active = active;
    return [[TGTelegramNetworking instance] requestSignal:request];
}

@end
