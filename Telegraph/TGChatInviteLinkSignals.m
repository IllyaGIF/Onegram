#import "TGChatInviteLinkSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TL/TLMetaScheme.h"

#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGUserDataRequestBuilder.h"
#import "TGChatInviteLink.h"
#import "TGConversationExtendedSettings.h"

@interface TGChatInviteLinkList ()

- (instancetype)initWithCount:(int32_t)count links:(NSArray *)links;

@end

@implementation TGChatInviteLinkList

- (instancetype)initWithCount:(int32_t)count links:(NSArray *)links {
    self = [super init];
    if (self != nil) {
        _count = count;
        _links = links;
    }
    return self;
}

@end

@interface TGChatInviteImporterList ()

- (instancetype)initWithCount:(int32_t)count importers:(NSArray *)importers;

@end

@implementation TGChatInviteImporterList

- (instancetype)initWithCount:(int32_t)count importers:(NSArray *)importers {
    self = [super init];
    if (self != nil) {
        _count = count;
        _importers = importers;
    }
    return self;
}

@end

@interface TGChatInviteLinkRevocation ()

- (instancetype)initWithRevokedLink:(TGChatInviteLink *)revokedLink replacementLink:(TGChatInviteLink *)replacementLink;

@end

@implementation TGChatInviteLinkRevocation

- (instancetype)initWithRevokedLink:(TGChatInviteLink *)revokedLink replacementLink:(TGChatInviteLink *)replacementLink {
    self = [super init];
    if (self != nil) {
        _revokedLink = revokedLink;
        _replacementLink = replacementLink;
    }
    return self;
}

@end

@implementation TGChatInviteLinkSignals

+ (TLInputPeer *)inputPeer:(int64_t)peerId accessHash:(int64_t)accessHash {
    return [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
}

+ (void)storePrimaryLink:(NSString *)link peerId:(int64_t)peerId {
    if (link.length == 0)
        return;
    if (TGPeerIdIsChannel(peerId)) {
        [TGDatabaseInstance() updateChannelCachedData:peerId block:^TGCachedConversationData *(TGCachedConversationData *currentData) {
            if (currentData == nil)
                currentData = [[TGCachedConversationData alloc] init];
            return [currentData updatePrivateLink:link];
        }];
    } else {
        [ActionStageInstance() dispatchOnStageQueue:^{
            TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
            if (conversation != nil && conversation.chatParticipants != nil) {
                conversation = [conversation copy];
                conversation.chatParticipants = [conversation.chatParticipants copy];
                conversation.chatParticipants.exportedChatInviteString = link;
                [TGDatabaseInstance() storeConversationParticipantData:peerId participantData:conversation.chatParticipants];
                [TGDatabaseInstance() transactionAddMessages:nil updateConversationDatas:@{@(conversation.conversationId): conversation} notifyAdded:true];
            }
        }];
    }
}

+ (void)storeRequestsPending:(int32_t)requestsPending recentRequesters:(NSArray *)recentRequesters peerId:(int64_t)peerId {
    [TGDatabaseInstance() updateChannelCachedData:peerId block:^TGCachedConversationData *(TGCachedConversationData *currentData) {
        if (currentData.extendedSettings == nil)
            return currentData;
        return [currentData updateExtendedSettings:[currentData.extendedSettings withRequestsPending:requestsPending recentRequesters:recentRequesters]];
    }];
}

+ (SSignal *)inviteLinksForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash adminId:(int64_t)adminId revoked:(bool)revoked offset:(TGChatInviteLink *)offset limit:(int32_t)limit {
    TLRPCmessages_getExportedChatInvites$messages_getExportedChatInvites *request = [[TLRPCmessages_getExportedChatInvites$messages_getExportedChatInvites alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    request.admin_id = [TGTelegraphInstance createInputUserForUid:adminId == 0 ? TGTelegraphInstance.clientUserId : adminId];
    int32_t flags = 0;
    if (revoked)
        flags |= (1 << 3);
    if (offset != nil) {
        flags |= (1 << 2);
        request.offset_date = offset.date;
        request.offset_link = offset.link;
    }
    request.flags = flags;
    request.limit = limit;
    return [[[TGTelegramNetworking instance] requestSignal:request] map:^id(TLmessages_ExportedChatInvites *result) {
        [TGUserDataRequestBuilder executeUserDataUpdate:result.users];
        NSMutableArray *links = [[NSMutableArray alloc] init];
        for (TLExportedChatInvite *invite in result.invites) {
            TGChatInviteLink *link = [[TGChatInviteLink alloc] initWithTL:invite];
            if (link != nil)
                [links addObject:link];
        }
        return [[TGChatInviteLinkList alloc] initWithCount:result.count links:links];
    }];
}

+ (TGChatInviteLink *)linkFromResult:(TLmessages_ExportedChatInvite *)result {
    if ([result isKindOfClass:[TLmessages_ExportedChatInvite$messages_exportedChatInvite class]]) {
        TLmessages_ExportedChatInvite$messages_exportedChatInvite *concreteResult = (TLmessages_ExportedChatInvite$messages_exportedChatInvite *)result;
        [TGUserDataRequestBuilder executeUserDataUpdate:concreteResult.users];
        return [[TGChatInviteLink alloc] initWithTL:concreteResult.invite];
    }
    if ([result isKindOfClass:[TLmessages_ExportedChatInvite$messages_exportedChatInviteReplaced class]]) {
        TLmessages_ExportedChatInvite$messages_exportedChatInviteReplaced *concreteResult = (TLmessages_ExportedChatInvite$messages_exportedChatInviteReplaced *)result;
        [TGUserDataRequestBuilder executeUserDataUpdate:concreteResult.users];
        return [[TGChatInviteLink alloc] initWithTL:concreteResult.invite];
    }
    return nil;
}

+ (SSignal *)inviteLinkForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(NSString *)link {
    TLRPCmessages_getExportedChatInvite$messages_getExportedChatInvite *request = [[TLRPCmessages_getExportedChatInvite$messages_getExportedChatInvite alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    request.link = link;
    return [[[TGTelegramNetworking instance] requestSignal:request] map:^id(TLmessages_ExportedChatInvite *result) {
        return [self linkFromResult:result];
    }];
}

+ (SSignal *)createInviteLinkForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash title:(NSString *)title expireDate:(int32_t)expireDate usageLimit:(int32_t)usageLimit requestNeeded:(bool)requestNeeded {
    TLRPCmessages_exportChatInvite$messages_exportChatInvite *request = [[TLRPCmessages_exportChatInvite$messages_exportChatInvite alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    int32_t flags = 0;
    if (expireDate != 0) {
        flags |= (1 << 0);
        request.expire_date = expireDate;
    }
    if (usageLimit != 0 && !requestNeeded) {
        flags |= (1 << 1);
        request.usage_limit = usageLimit;
    }
    if (requestNeeded)
        flags |= (1 << 3);
    if (title.length != 0) {
        flags |= (1 << 4);
        request.title = title;
    }
    request.flags = flags;
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLExportedChatInvite *result) {
        TGChatInviteLink *link = [[TGChatInviteLink alloc] initWithTL:result];
        if (link == nil)
            return [SSignal fail:nil];
        return [SSignal single:link];
    }];
}

+ (SSignal *)editInviteLinkForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(NSString *)link title:(NSString *)title expireDate:(int32_t)expireDate usageLimit:(int32_t)usageLimit requestNeeded:(bool)requestNeeded {
    TLRPCmessages_editExportedChatInvite$messages_editExportedChatInvite *request = [[TLRPCmessages_editExportedChatInvite$messages_editExportedChatInvite alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    request.link = link;
    request.flags = (1 << 0) | (1 << 1) | (1 << 3) | (1 << 4);
    request.expire_date = expireDate;
    request.usage_limit = requestNeeded ? 0 : usageLimit;
    request.request_needed = requestNeeded;
    request.title = title == nil ? @"" : title;
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLmessages_ExportedChatInvite *result) {
        TGChatInviteLink *updatedLink = [self linkFromResult:result];
        if (updatedLink == nil)
            return [SSignal fail:nil];
        return [SSignal single:updatedLink];
    }];
}

+ (SSignal *)revokeInviteLinkForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(NSString *)link {
    TLRPCmessages_editExportedChatInvite$messages_editExportedChatInvite *request = [[TLRPCmessages_editExportedChatInvite$messages_editExportedChatInvite alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    request.link = link;
    request.flags = (1 << 2);
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLmessages_ExportedChatInvite *result) {
        TGChatInviteLink *revokedLink = [self linkFromResult:result];
        TGChatInviteLink *replacementLink = nil;
        if ([result isKindOfClass:[TLmessages_ExportedChatInvite$messages_exportedChatInviteReplaced class]]) {
            replacementLink = [[TGChatInviteLink alloc] initWithTL:((TLmessages_ExportedChatInvite$messages_exportedChatInviteReplaced *)result).n_new_invite];
            if (replacementLink.permanent)
                [self storePrimaryLink:replacementLink.link peerId:peerId];
        }
        if (revokedLink == nil)
            return [SSignal fail:nil];
        return [SSignal single:[[TGChatInviteLinkRevocation alloc] initWithRevokedLink:revokedLink replacementLink:replacementLink]];
    }];
}

+ (SSignal *)deleteInviteLinkForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(NSString *)link {
    TLRPCmessages_deleteExportedChatInvite$messages_deleteExportedChatInvite *request = [[TLRPCmessages_deleteExportedChatInvite$messages_deleteExportedChatInvite alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    request.link = link;
    return [[TGTelegramNetworking instance] requestSignal:request];
}

+ (SSignal *)deleteRevokedInviteLinksForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash adminId:(int64_t)adminId {
    TLRPCmessages_deleteRevokedExportedChatInvites$messages_deleteRevokedExportedChatInvites *request = [[TLRPCmessages_deleteRevokedExportedChatInvites$messages_deleteRevokedExportedChatInvites alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    request.admin_id = [TGTelegraphInstance createInputUserForUid:adminId == 0 ? TGTelegraphInstance.clientUserId : adminId];
    return [[TGTelegramNetworking instance] requestSignal:request];
}

+ (SSignal *)invitingAdminsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash {
    TLRPCmessages_getAdminsWithInvites$messages_getAdminsWithInvites *request = [[TLRPCmessages_getAdminsWithInvites$messages_getAdminsWithInvites alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    return [[[TGTelegramNetworking instance] requestSignal:request] map:^id(TLmessages_ChatAdminsWithInvites *result) {
        [TGUserDataRequestBuilder executeUserDataUpdate:result.users];
        NSMutableArray *admins = [[NSMutableArray alloc] init];
        for (TLChatAdminWithInvites *admin in result.admins) {
            [admins addObject:[[TGChatInviteAdmin alloc] initWithAdminId:admin.admin_id invitesCount:admin.invites_count revokedInvitesCount:admin.revoked_invites_count]];
        }
        return admins;
    }];
}

+ (SSignal *)importersForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(NSString *)link requested:(bool)requested query:(NSString *)query offset:(TGChatInviteImporter *)offset limit:(int32_t)limit {
    TLRPCmessages_getChatInviteImporters$messages_getChatInviteImporters *request = [[TLRPCmessages_getChatInviteImporters$messages_getChatInviteImporters alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    int32_t flags = 0;
    if (requested)
        flags |= (1 << 0);
    if (link.length != 0) {
        flags |= (1 << 1);
        request.link = link;
    }
    if (query.length != 0) {
        flags |= (1 << 2);
        request.q = query;
    }
    request.flags = flags;
    request.offset_date = offset.date;
    request.offset_user = offset == nil ? [[TLInputUser$inputUserEmpty alloc] init] : [TGTelegraphInstance createInputUserForUid:offset.userId];
    request.limit = limit;
    return [[[TGTelegramNetworking instance] requestSignal:request] map:^id(TLmessages_ChatInviteImporters *result) {
        [TGUserDataRequestBuilder executeUserDataUpdate:result.users];
        NSMutableArray *importers = [[NSMutableArray alloc] init];
        for (TLChatInviteImporter *importer in result.importers) {
            [importers addObject:[[TGChatInviteImporter alloc] initWithTL:importer]];
        }
        return [[TGChatInviteImporterList alloc] initWithCount:result.count importers:importers];
    }];
}

+ (SSignal *)processJoinRequestForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash userId:(int64_t)userId approve:(bool)approve {
    TLRPCmessages_hideChatJoinRequest$messages_hideChatJoinRequest *request = [[TLRPCmessages_hideChatJoinRequest$messages_hideChatJoinRequest alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    request.user_id = [TGTelegraphInstance createInputUserForUid:userId];
    request.flags = approve ? (1 << 0) : 0;
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLUpdates *updates) {
        [[TGTelegramNetworking instance] addUpdates:updates];
        return [SSignal complete];
    }];
}

+ (SSignal *)processAllJoinRequestsForPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(NSString *)link approve:(bool)approve {
    TLRPCmessages_hideAllChatJoinRequests$messages_hideAllChatJoinRequests *request = [[TLRPCmessages_hideAllChatJoinRequests$messages_hideAllChatJoinRequests alloc] init];
    request.peer = [self inputPeer:peerId accessHash:accessHash];
    int32_t flags = approve ? (1 << 0) : 0;
    if (link.length != 0) {
        flags |= (1 << 1);
        request.link = link;
    }
    request.flags = flags;
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLUpdates *updates) {
        [[TGTelegramNetworking instance] addUpdates:updates];
        if (link.length == 0)
            [self storeRequestsPending:0 recentRequesters:@[] peerId:peerId];
        return [SSignal complete];
    }];
}

@end
