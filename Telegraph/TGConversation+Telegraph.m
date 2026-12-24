#import "TGConversation+Telegraph.h"

#import <objc/runtime.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGImageInfo+Telegraph.h"

#import "TGTelegraph.h"
#import "TGDatabase.h"

#import "TLChat$channel.h"
#import "TLChat$chat.h"
#import "TLChat$channelForbidden.h"
#import "TLUsername.h"

#import "TGChannelAdminRights+Telegraph.h"
#import "TGChannelBannedRights+Telegraph.h"

int64_t TGPeerIdFromTelegraphPeer(TLPeer *peer)
{
    int64_t peerId = 0;
    if ([peer isKindOfClass:[TLPeer$peerChannel class]])
    {
        TLPeer$peerChannel *channel = (TLPeer$peerChannel *)peer;
        peerId = TGPeerIdFromChannelId(channel.channel_id);
    }
    else if ([peer isKindOfClass:[TLPeer$peerChat class]])
    {
        TLPeer$peerChat *group = (TLPeer$peerChat *)peer;
        peerId = TGPeerIdFromGroupId(group.chat_id);
    }
    else if ([peer isKindOfClass:[TLPeer$peerUser class]])
    {
        TLPeer$peerUser *user = (TLPeer$peerUser *)peer;
        peerId = TGPeerIdFromUserId(user.user_id);
    }
    return peerId;
}

static void OnegramCacheStrippedConversationAvatar(id photo, NSString *url)
{
    if (photo == nil || url.length == 0)
        return;
    UIImage *image = objc_getAssociatedObject(photo, NSSelectorFromString(@"onegramStrippedAvatar"));
    if (image != nil)
        [TGRemoteImageView cacheStrippedPlaceholderImage:image forUrl:url];
}

static void OGCompatApplyChatPhoto(TGConversation *conversation, TLChatPhoto$chatPhoto *photo, int32_t peerType, int64_t peerId, int64_t accessHash)
{
    conversation.chatPhotoMedium = nil;
    if (photo.photo_id != 0 && photo.dc_id != 0)
    {
        conversation.chatPhotoSmall = TGPeerPhotoUri(photo.dc_id, peerType, peerId, accessHash, photo.photo_id, false);
        conversation.chatPhotoBig = TGPeerPhotoUri(photo.dc_id, peerType, peerId, accessHash, photo.photo_id, true);
        OnegramCacheStrippedConversationAvatar(photo, conversation.chatPhotoSmall);
    }
    else
    {
        conversation.chatPhotoSmall = extractFileUrl(photo.photo_small);
        conversation.chatPhotoBig = extractFileUrl(photo.photo_big);
    }
}

@implementation TGConversationParticipantsData (Telegraph)

- (id)initWithTelegraphParticipantsDesc:(TLChatParticipants *)participantsDesc
{
    self = [super init];
    if (self != nil)
    {
        _serializedData = nil;
        
        if ([participantsDesc isKindOfClass:[TLChatParticipants$chatParticipants class]])
        {
            TLChatParticipants$chatParticipants *concreteParticipants = (TLChatParticipants$chatParticipants *)participantsDesc;
            
            NSMutableArray *participants = [[NSMutableArray alloc] init];
            NSMutableDictionary *invitedBy = [[NSMutableDictionary alloc] init];
            NSMutableDictionary *invitedDates = [[NSMutableDictionary alloc] init];
            NSMutableSet *chatAdminUids = [[NSMutableSet alloc] init];
            
            for (TLChatParticipant *chatParticipant in concreteParticipants.participants)
            {
                int64_t uid = chatParticipant.user_id;
                [participants addObject:[NSNumber numberWithLongLong:uid]];
                
                if ([chatParticipant isKindOfClass:[TLChatParticipant$chatParticipant class]]) {
                    TLChatParticipant$chatParticipant *concreteParticipant = (TLChatParticipant$chatParticipant *)chatParticipant;

                    int64_t inviterUid = concreteParticipant.inviter_id;
                    [invitedBy setObject:[NSNumber numberWithLongLong:inviterUid] forKey:[NSNumber numberWithLongLong:uid]];
                    [invitedDates setObject:[NSNumber numberWithInt:concreteParticipant.date] forKey:[NSNumber numberWithLongLong:uid]];
                } else if ([chatParticipant isKindOfClass:[TLChatParticipant$chatParticipantAdmin class]]) {
                    TLChatParticipant$chatParticipantAdmin *concreteParticipant = (TLChatParticipant$chatParticipantAdmin *)chatParticipant;
                    
                    int64_t inviterUid = concreteParticipant.inviter_id;
                    [invitedBy setObject:[NSNumber numberWithLongLong:inviterUid] forKey:[NSNumber numberWithLongLong:uid]];
                    [invitedDates setObject:[NSNumber numberWithInt:concreteParticipant.date] forKey:[NSNumber numberWithLongLong:uid]];
                    [chatAdminUids addObject:@(uid)];
                } else if ([chatParticipant isKindOfClass:[TLChatParticipant$chatParticipantCreator class]]) {
                    self.chatAdminId = uid;
                }
            }
            
            self.version = concreteParticipants.version;
            
            self.chatParticipantUids = participants;
            self.chatInvitedBy = invitedBy;
            self.chatInvitedDates = invitedDates;
            self.chatAdminUids = chatAdminUids;
        }
    }
    return self;
}

@end

@implementation TGConversation (Telegraph)

- (id)initWithTelegraphChatDesc:(TLChat *)chatDesc
{
    self = [super init];
    if (self != nil)
    {
        self.nameColorId = -1;
        self.conversationId = TGPeerIdFromGroupId(chatDesc.n_id);
        
        self.isChat = true;
        
        if ([chatDesc isKindOfClass:[TLChat$chat class]])
        {
            TLChat$chat *concreteChat = (TLChat$chat *)chatDesc;
            int64_t apiChatId = concreteChat.n_id;
            
            self.chatTitle = concreteChat.title;
            self.leftChat = concreteChat.flags & (1 << 2);
            self.kickedFromChat = concreteChat.flags & (1 << 1);
            
            TLChatPhoto *photo = concreteChat.photo;
            if ([photo isKindOfClass:[TLChatPhoto$chatPhoto class]])
            {
                TLChatPhoto$chatPhoto *concretePhoto = (TLChatPhoto$chatPhoto *)photo;
                OGCompatApplyChatPhoto(self, concretePhoto, 2, apiChatId, 0);
                
                if ([concretePhoto.photo_small isKindOfClass:[TLFileLocation$fileLocation class]])
                    self.chatPhotoFileReferenceSmall = ((TLFileLocation$fileLocation *)concretePhoto.photo_small).file_reference;
                
                if ([concretePhoto.photo_big isKindOfClass:[TLFileLocation$fileLocation class]])
                    self.chatPhotoFileReferenceBig = ((TLFileLocation$fileLocation *)concretePhoto.photo_big).file_reference;
            }
            
            self.chatParticipantCount = concreteChat.participants_count;
            self.chatVersion = concreteChat.version;
            self.hasAdmins = (concreteChat.default_banned_rights.flags & (TGChatBannedRightsChangeInfoFlag | TGChatBannedRightsInviteUsersFlag | TGChatBannedRightsPinMessagesFlag)) != 0;
            self.isAdmin = concreteChat.admin_rights != nil;
            self.isCreator = concreteChat.flags & (1 << 0);
            self.isDeactivated = concreteChat.deactivated;
            self.noForwards = (concreteChat.flags & (1 << 25)) != 0;
            if (concreteChat.default_banned_rights != nil)
                self.defaultBannedRights = [[TGChannelBannedRights alloc] initWithTL:concreteChat.default_banned_rights];
            if (concreteChat.flags & (1 << 6)) {
                self.isMigrated = true;
                if ([concreteChat.migrated_to isKindOfClass:[TLInputChannel$inputChannel class]]) {
                    TLInputChannel$inputChannel *inputChannel = (TLInputChannel$inputChannel *)concreteChat.migrated_to;
                    self.migratedToChannelId = inputChannel.channel_id;
                    self.migratedToChannelAccessHash = inputChannel.access_hash;
                }
            }
            self.chatCreationDate = concreteChat.date;
        }
        else if ([chatDesc isKindOfClass:[TLChat$channel class]])
        {
            self.conversationId = TGPeerIdFromChannelId(chatDesc.n_id);
            int64_t apiChannelId = chatDesc.n_id;
            
            TLChat$channel *channel = (TLChat$channel *)chatDesc;
            
            self.isChannel = true;
            self.accessHash = channel.access_hash;
            self.chatTitle = channel.title;
            self.nameColorId = channel.name_color_id;
            self.linkedCommunityId = channel.linked_community_id;
            self.linkedMonoforumId = channel.linked_monoforum_id;
            self.sendPaidMessagesStars = channel.send_paid_messages_stars;
            self.boostLevel = channel.level;
            self.profileColorId = channel.profile_color_id;
            self.backgroundEmojiId = channel.background_emoji_id;
            self.profileBackgroundEmojiId = channel.profile_background_emoji_id;
            self.emojiStatusDocumentId = channel.emoji_status_document_id;
            self.emojiStatusUntil = channel.emoji_status_until;
            if (channel.usernames.count != 0)
            {
                NSMutableArray *usernames = [[NSMutableArray alloc] init];
                for (TLUsername *username in channel.usernames)
                {
                    if (username.username.length != 0)
                        [usernames addObject:[[TGPeerUsername alloc] initWithUsername:username.username editable:(username.flags & (1 << 0)) != 0 active:(username.flags & (1 << 1)) != 0]];
                }
                self.usernames = usernames;
            }
            self.isMonoforum = channel.monoforum;
            self.directMessagesEnabled = channel.broadcast_messages_allowed;
            if ([channel.photo isKindOfClass:[TLChatPhoto$chatPhoto class]])
            {
                TLChatPhoto$chatPhoto *concretePhoto = (TLChatPhoto$chatPhoto *)channel.photo;
                OGCompatApplyChatPhoto(self, concretePhoto, 3, apiChannelId, channel.access_hash);
                
                if ([concretePhoto.photo_small isKindOfClass:[TLFileLocation$fileLocation class]])
                    self.chatPhotoFileReferenceSmall = ((TLFileLocation$fileLocation *)concretePhoto.photo_small).file_reference;
                
                if ([concretePhoto.photo_big isKindOfClass:[TLFileLocation$fileLocation class]])
                    self.chatPhotoFileReferenceBig = ((TLFileLocation$fileLocation *)concretePhoto.photo_big).file_reference;
            }
            self.chatCreationDate = channel.date;
            self.chatVersion = channel.version;
            self.importantSortKey = TGConversationSortKeyMake(self.kind, channel.date, 0);
            self.unimportantSortKey = TGConversationSortKeyMake(self.kind, channel.date, 0);
            self.variantSortKey = TGConversationSortKeyMake(self.kind, channel.date, 0);
            self.chatIsAdmin = channel.flags & (1 << 0);
            if (channel.admin_rights != nil) {
                self.channelAdminRights = [[TGChannelAdminRights alloc] initWithTL:channel.admin_rights];
            }
            if (channel.flags & (1 << 0)) {
                self.channelRole = TGChannelRoleCreator;
            } else if (self.channelAdminRights.canPostMessages) {
                self.channelRole = TGChannelRolePublisher;
            } else if (channel.admin_rights != nil) {
                self.channelRole = TGChannelRoleModerator;
            }
            self.username = channel.username;
            self.leftChat = channel.flags & (1 << 2);
            self.channelIsReadOnly = channel.flags & (1 << 5);
            self.kickedFromChat = channel.flags & (1 << 1);
            
            self.isVerified = channel.flags & (1 << 7);
            self.isChannelGroup = (channel.flags & (1 << 8)) || channel.monoforum;
            if (channel.monoforum)
                self.leftChat = false;

            self.flags |= TGConversationFlagForumKnown;
            if (channel.flags & (1 << 30))
                self.flags |= TGConversationFlagIsForum;
            else
                self.flags &= ~TGConversationFlagIsForum;

            self.everybodyCanAddMembers = channel.default_banned_rights != nil && (channel.default_banned_rights.flags & TGChatBannedRightsInviteUsersFlag) == 0;
            if (channel.default_banned_rights != nil)
                self.defaultBannedRights = [[TGChannelBannedRights alloc] initWithTL:channel.default_banned_rights];
            self.signaturesEnabled = channel.flags & (1 << 11);
            self.hasLinkedChat = (channel.flags & (1 << 20)) != 0;
            self.slowmodeEnabled = (channel.flags & (1 << 22)) != 0;
            self.isGigagroup = (channel.flags & (1 << 26)) != 0;
            self.noForwards = (channel.flags & (1 << 27)) != 0;
            self.joinToSend = (channel.flags & (1 << 28)) != 0;
            self.joinRequest = (channel.flags & (1 << 29)) != 0;
            self.signatureProfiles = (channel.flags2 & (1 << 12)) != 0;
            self.autotranslation = (channel.flags2 & (1 << 15)) != 0;
            self.isMin = channel.flags & (1 << 12);
            self.canNotSetUsername = (channel.flags & (1 << 6)) == 0;
            
            self.displayVariant = self.isChannelGroup ? TGChannelDisplayVariantAll : TGChannelDisplayVariantImportant;
            
            self.postAsChannel = self.channelRole == TGChannelRoleCreator || self.channelRole == TGChannelRolePublisher;
            
            self.hasExplicitContent = false;
            self.restrictionReason = nil;
            
            self.kind = (self.isMin || self.leftChat || self.kickedFromChat || self.isMonoforum) ? TGConversationKindTemporaryChannel : TGConversationKindPersistentChannel;
            
            if (channel.banned_rights != nil) {
                self.channelBannedRights = [[TGChannelBannedRights alloc] initWithTL:channel.banned_rights];
            }
        }
        else if ([chatDesc isKindOfClass:[TLChat$channelForbidden class]])
        {
            TLChat$channelForbidden *channelForbidden = (TLChat$channelForbidden *)chatDesc;
            self.conversationId = TGPeerIdFromChannelId(channelForbidden.n_id);
            self.accessHash = channelForbidden.access_hash;
            self.leftChat = false;
            self.kickedFromChat = true;
            self.chatTitle = channelForbidden.title;
            self.channelBannedRights = [[TGChannelBannedRights alloc] initWithBanReadMessages:true banSendMessages:true banSendMedia:true banSendStickers:true banSendGifs:true banSendGames:true banSendInline:true banEmbedLinks:true timeout:channelForbidden.until_date == 0 ? INT32_MAX : channelForbidden.until_date];
            self.kind = TGConversationKindTemporaryChannel;
        }
        else if ([chatDesc isKindOfClass:[TLChat$chatForbidden class]])
        {
            TLChat$chatForbidden *concreteChat = (TLChat$chatForbidden *)chatDesc;
            self.chatTitle = concreteChat.title;
            
            self.kickedFromChat = true;
        }
    }
    return self;
}

- (id)initWithTelegraphEncryptedChatDesc:(TLEncryptedChat *)chatDesc
{
    self = [super init];
    if (self != nil)
    {
        self.conversationId = [TGDatabaseInstance() peerIdForEncryptedConversationId:chatDesc.n_id];
        
        self.isChat = true;
        
        int64_t participantUid = 0;
        int64_t adminUid = 0;
        
        int64_t accessHash = 0;
        int64_t keyFingerprint = 0;
        
        if ([chatDesc isKindOfClass:[TLEncryptedChat$encryptedChatWaiting class]])
        {
            TLEncryptedChat$encryptedChatWaiting *concreteChat = (TLEncryptedChat$encryptedChatWaiting *)chatDesc;
            
            adminUid = concreteChat.admin_id;
            participantUid = concreteChat.participant_id;
            accessHash = concreteChat.access_hash;
        }
        else if ([chatDesc isKindOfClass:[TLEncryptedChat$encryptedChatRequested class]])
        {
            TLEncryptedChat$encryptedChatRequested *concreteChat = (TLEncryptedChat$encryptedChatRequested *)chatDesc;
            
            adminUid = concreteChat.admin_id;
            participantUid = concreteChat.participant_id;
            accessHash = concreteChat.access_hash;
        }
        else if ([chatDesc isKindOfClass:[TLEncryptedChat$encryptedChat class]])
        {
            TLEncryptedChat$encryptedChat *concreteChat = (TLEncryptedChat$encryptedChat *)chatDesc;
            
            adminUid = concreteChat.admin_id;
            participantUid = concreteChat.participant_id;
            accessHash = concreteChat.access_hash;
            keyFingerprint = concreteChat.key_fingerprint;
        }
        
        if (participantUid != 0)
        {
            int64_t selfUid = TGTelegraphInstance.clientUserId;
            if (selfUid == participantUid)
                participantUid = adminUid;
            
            TGConversationParticipantsData *participantsData = [[TGConversationParticipantsData alloc] init];
            participantsData.chatParticipantUids = [[NSArray alloc] initWithObjects:[[NSNumber alloc] initWithLongLong:participantUid], nil];
            participantsData.chatAdminId = adminUid;
            participantsData.chatInvitedDates = [[NSDictionary alloc] initWithObjectsAndKeys:[[NSNumber alloc] initWithInt:0], [[NSNumber alloc] initWithLongLong:participantUid], nil];
            participantsData.chatInvitedBy = [[NSDictionary alloc] initWithObjectsAndKeys:[[NSNumber alloc] initWithLongLong:adminUid], [[NSNumber alloc] initWithLongLong:participantUid], nil];
            self.chatParticipants = participantsData;
        }
        
        TGEncryptedConversationData *encryptedData = [[TGEncryptedConversationData alloc] init];
        encryptedData.encryptedConversationId = chatDesc.n_id;
        encryptedData.accessHash = accessHash;
        encryptedData.keyFingerprint = keyFingerprint;
        self.encryptedData = encryptedData;
    }
    return self;
}

@end
