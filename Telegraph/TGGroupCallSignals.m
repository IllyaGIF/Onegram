#import "TGGroupCallSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTelegraph.h"
#import "TGTelegramNetworking.h"
#import "TGDatabase.h"
#import "TGConversation+Telegraph.h"
#import "TGUserDataRequestBuilder.h"

#import "TL/TLMetaScheme.h"

@implementation TGGroupCallParticipantsPage

- (instancetype)initWithParticipants:(NSArray *)participants nextOffset:(NSString *)nextOffset totalCount:(int32_t)totalCount version:(int32_t)version
{
    self = [super init];
    if (self != nil)
    {
        _participants = participants ?: @[];
        _nextOffset = nextOffset ?: @"";
        _totalCount = totalCount;
        _version = version;
    }
    return self;
}

@end

@implementation TGGroupCallFullInfo

- (instancetype)initWithInfo:(TGGroupCallInfo *)info participants:(TGGroupCallParticipantsPage *)participants
{
    self = [super init];
    if (self != nil)
    {
        _info = info;
        _participants = participants;
    }
    return self;
}

@end

@implementation TGGroupCallJoinResult

- (instancetype)initWithInfo:(TGGroupCallInfo *)info params:(NSString *)params connectionMode:(TGGroupCallJoinConnectionMode)connectionMode isExternalStream:(bool)isExternalStream
{
    self = [super init];
    if (self != nil)
    {
        _info = info;
        _params = params;
        _connectionMode = connectionMode;
        _isExternalStream = isExternalStream;
    }
    return self;
}

@end

@implementation TGGroupCallStreamPart

- (instancetype)initWithTimestamp:(int64_t)timestampMilliseconds status:(TGGroupCallBroadcastPartStatus)status data:(NSData *)data
{
    self = [super init];
    if (self != nil)
    {
        _timestampMilliseconds = timestampMilliseconds;
        _status = status;
        _data = data;
    }
    return self;
}

@end

@implementation TGGroupCallSignals

+ (TLInputPeer *)inputPeerForPeerId:(int64_t)peerId
{
    if (peerId == 0 || peerId == TGTelegraphInstance.clientUserId)
        return [[TLInputPeer$inputPeerSelf alloc] init];
    int64_t accessHash = 0;
    if (TGPeerIdIsChannel(peerId))
        accessHash = [TGDatabaseInstance() loadConversationWithId:peerId].accessHash;
    else if (TGPeerIdIsUser(peerId))
        accessHash = [TGDatabaseInstance() loadUser:peerId].phoneNumberHash;
    return [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
}

+ (void)processUsers:(NSArray *)users chats:(NSArray *)chats
{
    NSMutableArray *nativeUsers = [[NSMutableArray alloc] init];
    for (id user in users)
    {
        if ([user isKindOfClass:[TLUser class]])
            [nativeUsers addObject:user];
    }
    if (nativeUsers.count != 0)
        [TGUserDataRequestBuilder executeUserDataUpdate:nativeUsers];

    NSMutableArray *channels = [[NSMutableArray alloc] init];
    for (id chat in chats)
    {
        if (![chat isKindOfClass:[TLChat class]])
            continue;
        TGConversation *conversation = [[TGConversation alloc] initWithTelegraphChatDesc:chat];
        if (conversation != nil && TGPeerIdIsChannel(conversation.conversationId))
            [channels addObject:conversation];
    }
    if (channels.count != 0)
        [TGDatabaseInstance() updateChannels:channels];
}

+ (NSArray *)updatesFromUpdates:(TLUpdates *)updates
{
    if ([updates isKindOfClass:[TLUpdates$updates class]])
        return ((TLUpdates$updates *)updates).updates ?: @[];
    if ([updates isKindOfClass:[TLUpdates$updatesCombined class]])
        return ((TLUpdates$updatesCombined *)updates).updates ?: @[];
    if ([updates isKindOfClass:[TLUpdates$updateShort class]] && ((TLUpdates$updateShort *)updates).update != nil)
        return @[((TLUpdates$updateShort *)updates).update];
    return @[];
}

+ (SSignal *)updatesRequest:(TLMetaRpc *)request
{
    return [[[TGTelegramNetworking instance] requestSignal:request] onNext:^(id next)
    {
        if ([next isKindOfClass:[TLUpdates class]])
            [[TGTelegramNetworking instance] addUpdates:next];
    }];
}

+ (SSignal *)setMessagesEnabled:(bool)enabled inCall:(TGGroupCallReference *)reference
{
    TLRPCphone_toggleGroupCallSettings$phone_toggleGroupCallSettings *request = [[TLRPCphone_toggleGroupCallSettings$phone_toggleGroupCallSettings alloc] init];
    request.flags = 1 << 2;
    request.call = [reference inputGroupCall];
    request.messages_enabled = enabled;
    return [self updatesRequest:request];
}

+ (SSignal *)sendMessage:(NSString *)text inCall:(TGGroupCallReference *)reference
{
    TLRPCphone_sendGroupCallMessage *request = [[TLRPCphone_sendGroupCallMessage alloc] init];
    request.callId = reference.callId;
    request.accessHash = reference.accessHash;
    request.randomId = (int64_t)(((uint64_t)arc4random() << 32) | arc4random());
    request.text = text;
    return [self updatesRequest:request];
}

+ (TGGroupCallParticipantsPage *)pageWithParticipants:(NSArray *)participants nextOffset:(NSString *)nextOffset totalCount:(int32_t)totalCount version:(int32_t)version
{
    NSMutableArray *mapped = [[NSMutableArray alloc] init];
    for (TLGroupCallParticipant *participant in participants)
    {
        if (![participant isKindOfClass:[TLGroupCallParticipant class]])
            continue;
        TGGroupCallParticipant *mappedParticipant = [TGGroupCallParticipant participantWithGroupCallParticipant:participant];
        if (mappedParticipant != nil)
            [mapped addObject:mappedParticipant];
    }
    return [[TGGroupCallParticipantsPage alloc] initWithParticipants:mapped nextOffset:nextOffset totalCount:totalCount version:version];
}

+ (SSignal *)createGroupCallForPeerId:(int64_t)peerId title:(NSString *)title scheduleDate:(int32_t)scheduleDate
{
    TLRPCphone_createGroupCall$phone_createGroupCall *createGroupCall = [[TLRPCphone_createGroupCall$phone_createGroupCall alloc] init];
    int32_t flags = 0;
    if (title.length != 0)
        flags |= (1 << 0);
    if (scheduleDate != 0)
        flags |= (1 << 1);
    createGroupCall.flags = flags;
    createGroupCall.peer = [self inputPeerForPeerId:peerId];
    createGroupCall.random_id = (int32_t)arc4random();
    createGroupCall.title = title;
    createGroupCall.schedule_date = scheduleDate;
    return [[self updatesRequest:createGroupCall] mapToSignal:^SSignal *(TLUpdates *updates)
    {
        for (TLUpdate *update in [self updatesFromUpdates:updates])
        {
            if ([update isKindOfClass:[TLUpdate$updateGroupCall class]])
            {
                TGGroupCallInfo *info = [TGGroupCallInfo infoWithGroupCall:((TLUpdate$updateGroupCall *)update).call];
                if (info != nil)
                    return [SSignal single:info];
            }
        }
        return [SSignal fail:nil];
    }];
}

+ (SSignal *)groupCallWithReference:(TGGroupCallReference *)reference limit:(int32_t)limit
{
    TLRPCphone_getGroupCall$phone_getGroupCall *getGroupCall = [[TLRPCphone_getGroupCall$phone_getGroupCall alloc] init];
    getGroupCall.call = [reference inputGroupCall];
    getGroupCall.limit = limit;
    return [[[TGTelegramNetworking instance] requestSignal:getGroupCall] mapToSignal:^SSignal *(TLphone_GroupCall *result)
    {
        if (![result isKindOfClass:[TLphone_GroupCall class]])
            return [SSignal fail:nil];
        [self processUsers:result.users chats:result.chats];
        TGGroupCallInfo *info = [TGGroupCallInfo infoWithGroupCall:result.call];
        if (info == nil)
            return [SSignal fail:@"GROUPCALL_DISCARDED"];
        TGGroupCallParticipantsPage *page = [self pageWithParticipants:result.participants nextOffset:result.participants_next_offset totalCount:info.participantsCount version:info.version];
        return [SSignal single:[[TGGroupCallFullInfo alloc] initWithInfo:info participants:page]];
    }];
}

+ (SSignal *)participantsWithReference:(TGGroupCallReference *)reference sources:(NSArray *)sources offset:(NSString *)offset limit:(int32_t)limit
{
    TLRPCphone_getGroupParticipants$phone_getGroupParticipants *getParticipants = [[TLRPCphone_getGroupParticipants$phone_getGroupParticipants alloc] init];
    getParticipants.call = [reference inputGroupCall];
    getParticipants.ids = @[];
    NSMutableArray *signedSources = [[NSMutableArray alloc] init];
    for (NSNumber *source in sources)
        [signedSources addObject:@((int32_t)[source unsignedIntValue])];
    getParticipants.sources = signedSources;
    getParticipants.offset = offset ?: @"";
    getParticipants.limit = limit;
    return [[[TGTelegramNetworking instance] requestSignal:getParticipants] mapToSignal:^SSignal *(TLphone_GroupParticipants *result)
    {
        if (![result isKindOfClass:[TLphone_GroupParticipants class]])
            return [SSignal fail:nil];
        [self processUsers:result.users chats:result.chats];
        return [SSignal single:[self pageWithParticipants:result.participants nextOffset:result.next_offset totalCount:result.count version:result.version]];
    }];
}

+ (SSignal *)joinGroupCallWithReference:(TGGroupCallReference *)reference joinAsPeerId:(int64_t)joinAsPeerId muted:(bool)muted inviteHash:(NSString *)inviteHash payload:(NSString *)payload
{
    TLRPCphone_joinGroupCall$phone_joinGroupCall *joinGroupCall = [[TLRPCphone_joinGroupCall$phone_joinGroupCall alloc] init];
    int32_t flags = (1 << 2);
    if (muted)
        flags |= (1 << 0);
    if (inviteHash.length != 0)
        flags |= (1 << 1);
    joinGroupCall.flags = flags;
    joinGroupCall.call = [reference inputGroupCall];
    joinGroupCall.join_as = [self inputPeerForPeerId:joinAsPeerId];
    joinGroupCall.invite_hash = inviteHash;
    TLDataJSON$dataJSON *params = [[TLDataJSON$dataJSON alloc] init];
    params.data = payload;
    joinGroupCall.params = params;
    return [[self updatesRequest:joinGroupCall] mapToSignal:^SSignal *(TLUpdates *updates)
    {
        TGGroupCallInfo *info = nil;
        NSString *clientParams = nil;
        for (TLUpdate *update in [self updatesFromUpdates:updates])
        {
            if ([update isKindOfClass:[TLUpdate$updateGroupCall class]])
                info = [TGGroupCallInfo infoWithGroupCall:((TLUpdate$updateGroupCall *)update).call];
            else if ([update isKindOfClass:[TLUpdate$updateGroupCallConnection class]])
            {
                TLUpdate$updateGroupCallConnection *connection = (TLUpdate$updateGroupCallConnection *)update;
                if ((connection.flags & (1 << 0)) == 0 && [connection.params isKindOfClass:[TLDataJSON class]])
                    clientParams = connection.params.data;
            }
        }
        if (info == nil || clientParams == nil)
            return [SSignal fail:nil];
        TGGroupCallJoinConnectionMode mode = TGGroupCallJoinConnectionModeBroadcast;
        bool isExternalStream = false;
        NSData *data = [clientParams dataUsingEncoding:NSUTF8StringEncoding];
        id json = data == nil ? nil : [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
        if ([json isKindOfClass:[NSDictionary class]])
        {
            id stream = json[@"stream"];
            if ([stream respondsToSelector:@selector(boolValue)] && [stream boolValue])
            {
                id rtmp = json[@"rtmp"];
                isExternalStream = [rtmp respondsToSelector:@selector(boolValue)] && [rtmp boolValue];
            }
            else
                mode = TGGroupCallJoinConnectionModeRtc;
        }
        return [SSignal single:[[TGGroupCallJoinResult alloc] initWithInfo:info params:clientParams connectionMode:mode isExternalStream:isExternalStream]];
    }];
}

+ (SSignal *)leaveGroupCallWithReference:(TGGroupCallReference *)reference source:(uint32_t)source
{
    TLRPCphone_leaveGroupCall$phone_leaveGroupCall *leaveGroupCall = [[TLRPCphone_leaveGroupCall$phone_leaveGroupCall alloc] init];
    leaveGroupCall.call = [reference inputGroupCall];
    leaveGroupCall.source = (int32_t)source;
    return [self updatesRequest:leaveGroupCall];
}

+ (SSignal *)discardGroupCallWithReference:(TGGroupCallReference *)reference
{
    TLRPCphone_discardGroupCall$phone_discardGroupCall *discardGroupCall = [[TLRPCphone_discardGroupCall$phone_discardGroupCall alloc] init];
    discardGroupCall.call = [reference inputGroupCall];
    return [self updatesRequest:discardGroupCall];
}

+ (SSignal *)editParticipantWithReference:(TGGroupCallReference *)reference peerId:(int64_t)peerId muted:(NSNumber *)muted volume:(NSNumber *)volume raiseHand:(NSNumber *)raiseHand
{
    TLRPCphone_editGroupCallParticipant$phone_editGroupCallParticipant *editParticipant = [[TLRPCphone_editGroupCallParticipant$phone_editGroupCallParticipant alloc] init];
    int32_t flags = 0;
    if (muted != nil)
    {
        flags |= (1 << 0);
        editParticipant.muted = [muted boolValue];
    }
    if (volume != nil)
    {
        flags |= (1 << 1);
        editParticipant.volume = [volume intValue];
    }
    if (raiseHand != nil)
    {
        flags |= (1 << 2);
        editParticipant.raise_hand = [raiseHand boolValue];
    }
    editParticipant.flags = flags;
    editParticipant.call = [reference inputGroupCall];
    editParticipant.participant = [self inputPeerForPeerId:peerId];
    return [self updatesRequest:editParticipant];
}

+ (SSignal *)toggleJoinMutedWithReference:(TGGroupCallReference *)reference joinMuted:(bool)joinMuted
{
    TLRPCphone_toggleGroupCallSettings$phone_toggleGroupCallSettings *toggleSettings = [[TLRPCphone_toggleGroupCallSettings$phone_toggleGroupCallSettings alloc] init];
    toggleSettings.flags = (1 << 0);
    toggleSettings.call = [reference inputGroupCall];
    toggleSettings.join_muted = joinMuted;
    return [self updatesRequest:toggleSettings];
}

+ (SSignal *)editTitleWithReference:(TGGroupCallReference *)reference title:(NSString *)title
{
    TLRPCphone_editGroupCallTitle$phone_editGroupCallTitle *editTitle = [[TLRPCphone_editGroupCallTitle$phone_editGroupCallTitle alloc] init];
    editTitle.call = [reference inputGroupCall];
    editTitle.title = title ?: @"";
    return [self updatesRequest:editTitle];
}

+ (SSignal *)joinAsPeerIdsForPeerId:(int64_t)peerId
{
    TLRPCphone_getGroupCallJoinAs$phone_getGroupCallJoinAs *getJoinAs = [[TLRPCphone_getGroupCallJoinAs$phone_getGroupCallJoinAs alloc] init];
    getJoinAs.peer = [self inputPeerForPeerId:peerId];
    return [[[TGTelegramNetworking instance] requestSignal:getJoinAs] map:^id(TLphone_JoinAsPeers *result)
    {
        NSMutableArray *peerIds = [[NSMutableArray alloc] init];
        if ([result isKindOfClass:[TLphone_JoinAsPeers class]])
        {
            [self processUsers:result.users chats:result.chats];
            for (TLPeer *peer in result.peers)
            {
                int64_t joinAsPeerId = TGGroupCallPeerIdFromTLPeer(peer);
                if (joinAsPeerId != 0)
                    [peerIds addObject:@(joinAsPeerId)];
            }
        }
        return peerIds;
    }];
}

+ (SSignal *)checkGroupCallWithReference:(TGGroupCallReference *)reference sources:(NSArray *)sources
{
    TLRPCphone_checkGroupCall$phone_checkGroupCall *checkGroupCall = [[TLRPCphone_checkGroupCall$phone_checkGroupCall alloc] init];
    checkGroupCall.call = [reference inputGroupCall];
    NSMutableArray *signedSources = [[NSMutableArray alloc] init];
    for (NSNumber *source in sources)
        [signedSources addObject:@((int32_t)[source unsignedIntValue])];
    checkGroupCall.sources = signedSources;
    return [[[TGTelegramNetworking instance] requestSignal:checkGroupCall] map:^id(NSArray *result)
    {
        NSMutableArray *validSources = [[NSMutableArray alloc] init];
        if ([result isKindOfClass:[NSArray class]])
        {
            for (NSNumber *source in result)
                [validSources addObject:@((uint32_t)[source intValue])];
        }
        return validSources;
    }];
}

+ (SSignal *)inviteUserIds:(NSArray *)userIds reference:(TGGroupCallReference *)reference
{
    TLRPCphone_inviteToGroupCall$phone_inviteToGroupCall *inviteToGroupCall = [[TLRPCphone_inviteToGroupCall$phone_inviteToGroupCall alloc] init];
    inviteToGroupCall.call = [reference inputGroupCall];
    NSMutableArray *users = [[NSMutableArray alloc] init];
    for (NSNumber *userId in userIds)
    {
        TGUser *user = [TGDatabaseInstance() loadUser:[userId longLongValue]];
        if (user == nil)
            continue;
        TLInputUser$inputUser *inputUser = [[TLInputUser$inputUser alloc] init];
        inputUser.user_id = TGUserIdFromPeerId(user.uid);
        inputUser.access_hash = user.phoneNumberHash;
        [users addObject:inputUser];
    }
    inviteToGroupCall.users = users;
    return [self updatesRequest:inviteToGroupCall];
}

+ (SSignal *)exportInviteLinkWithReference:(TGGroupCallReference *)reference canSelfUnmute:(bool)canSelfUnmute
{
    TLRPCphone_exportGroupCallInvite$phone_exportGroupCallInvite *exportInvite = [[TLRPCphone_exportGroupCallInvite$phone_exportGroupCallInvite alloc] init];
    exportInvite.flags = canSelfUnmute ? (1 << 0) : 0;
    exportInvite.call = [reference inputGroupCall];
    return [[[TGTelegramNetworking instance] requestSignal:exportInvite] map:^id(TLphone_ExportedGroupCallInvite *result)
    {
        return [result isKindOfClass:[TLphone_ExportedGroupCallInvite class]] ? result.link : nil;
    }];
}

+ (SSignal *)toggleStartSubscriptionWithReference:(TGGroupCallReference *)reference subscribed:(bool)subscribed
{
    TLRPCphone_toggleGroupCallStartSubscription$phone_toggleGroupCallStartSubscription *toggleSubscription = [[TLRPCphone_toggleGroupCallStartSubscription$phone_toggleGroupCallStartSubscription alloc] init];
    toggleSubscription.call = [reference inputGroupCall];
    toggleSubscription.subscribed = subscribed;
    return [self updatesRequest:toggleSubscription];
}

+ (SSignal *)startScheduledGroupCallWithReference:(TGGroupCallReference *)reference
{
    TLRPCphone_startScheduledGroupCall$phone_startScheduledGroupCall *startScheduled = [[TLRPCphone_startScheduledGroupCall$phone_startScheduledGroupCall alloc] init];
    startScheduled.call = [reference inputGroupCall];
    return [self updatesRequest:startScheduled];
}

+ (SSignal *)streamChannelsWithReference:(TGGroupCallReference *)reference
{
    TLRPCphone_getGroupCallStreamChannels$phone_getGroupCallStreamChannels *getChannels = [[TLRPCphone_getGroupCallStreamChannels$phone_getGroupCallStreamChannels alloc] init];
    getChannels.call = [reference inputGroupCall];
    return [[TGTelegramNetworking instance] requestSignal:getChannels];
}

+ (SSignal *)streamPartWithReference:(TGGroupCallReference *)reference datacenterId:(int32_t)datacenterId timestampMilliseconds:(int64_t)timestampMilliseconds durationMilliseconds:(int64_t)durationMilliseconds
{
    int32_t scale = 0;
    if (durationMilliseconds == 500)
        scale = 1;
    else if (durationMilliseconds != 1000)
        return [SSignal single:[[TGGroupCallStreamPart alloc] initWithTimestamp:timestampMilliseconds status:TGGroupCallBroadcastPartStatusNotReady data:nil]];
    TLInputFileLocation$inputGroupCallStream *location = [[TLInputFileLocation$inputGroupCallStream alloc] init];
    location.flags = 0;
    location.call = [reference inputGroupCall];
    location.time_ms = timestampMilliseconds;
    location.scale = scale;
    TLRPCupload_getFile$upload_getFile *getFile = [[TLRPCupload_getFile$upload_getFile alloc] init];
    getFile.flags = 0;
    getFile.location = location;
    getFile.offset = 0;
    getFile.limit = 128 * 1024;
    NSInteger effectiveDatacenterId = datacenterId > 0 ? datacenterId : [[TGTelegramNetworking instance] masterDatacenterId];
    return [[[[[TGTelegramNetworking instance] downloadWorkerForDatacenterId:effectiveDatacenterId type:TGNetworkMediaTypeTagAudio] mapToSignal:^SSignal *(TGNetworkWorkerGuard *worker)
    {
        return [[[[TGTelegramNetworking instance] requestSignal:getFile worker:worker] filter:^bool(id next)
        {
            return [next isKindOfClass:[TLupload_File class]];
        }] take:1];
    }] map:^id(TLupload_File *file)
    {
        if ([file isKindOfClass:[TLupload_File$upload_file class]])
            return [[TGGroupCallStreamPart alloc] initWithTimestamp:timestampMilliseconds status:TGGroupCallBroadcastPartStatusSuccess data:((TLupload_File$upload_file *)file).bytes];
        return [[TGGroupCallStreamPart alloc] initWithTimestamp:timestampMilliseconds status:TGGroupCallBroadcastPartStatusNotReady data:nil];
    }] catch:^SSignal *(id error)
    {
        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        TGGroupCallBroadcastPartStatus status = TGGroupCallBroadcastPartStatusResyncNeeded;
        if ([errorType isEqualToString:@"GROUPCALL_JOIN_MISSING"])
            status = TGGroupCallBroadcastPartStatusRejoinNeeded;
        else if ([errorType hasPrefix:@"FLOOD_WAIT"] || [errorType isEqualToString:@"TIME_TOO_BIG"])
            status = TGGroupCallBroadcastPartStatusNotReady;
        return [SSignal single:[[TGGroupCallStreamPart alloc] initWithTimestamp:timestampMilliseconds status:status data:nil]];
    }];
}

@end
