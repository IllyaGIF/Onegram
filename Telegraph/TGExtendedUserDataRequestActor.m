#import "TGExtendedUserDataRequestActor.h"

#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "../submodules/LegacyComponents/LegacyComponents/SGraphObjectNode.h"
#import "TGUpdateStateRequestBuilder.h"
#import "TGUserDataRequestBuilder.h"

#import "TGTelegraph.h"
#import "TGDatabase.h"

#import "TGUser+Telegraph.h"

#import "TGTelegramNetworking.h"

#import "TLUser$modernUser.h"

#import "TGBotSignals.h"

#import "TLUserFull$userFull.h"
#import "TGBusinessInfo.h"
#import "TGBotVerification.h"

#import "TLPeerNotifySettings$peerNotifySettings.h"
#import "../OnegramRuntime/OGRemoteClock.h"

@implementation TGExtendedUserDataRequestActor

+ (NSString *)genericPath
{
    return @"/tg/completeUsers/@";
}

- (void)execute:(NSDictionary *)__unused options
{
    int64_t uid = [[options objectForKey:@"uid"] longLongValue];
    if (uid == 0)
    {
        [ActionStageInstance() nodeRetrieveFailed:self.path];
        return;
    }
    
    bool outdated = false;
    int userLink = [TGDatabaseInstance() loadUserLink:uid outdated:&outdated];
    
    if ([self.path hasSuffix:@"force)"])
    {
        self.cancelToken = [TGTelegraphInstance doRequestExtendedUserData:uid actor:self];
    }
    else
    {
        if (outdated)
        {
            [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/tg/completeUsers/(%lld,force)", uid] options:[[NSDictionary alloc] initWithObjectsAndKeys:[[NSNumber alloc] initWithLongLong:uid], @"uid", nil] watcher:TGTelegraphInstance];
        }
        
        NSMutableDictionary *resultDict = [[NSMutableDictionary alloc] init];
        [resultDict setObject:[[NSNumber alloc] initWithInt:userLink] forKey:@"userLink"];
        [ActionStageInstance() nodeRetrieved:self.path node:[[SGraphObjectNode alloc] initWithObject:resultDict]];
    }
}

- (void)extendedUserDataRequestSuccess:(TLUserFull$userFull *)userDesc
{   
    TLUser *describedUser = userDesc.user != nil ? userDesc.user : userDesc.link.user;
    int64_t describedId = [describedUser isKindOfClass:[TLUser$modernUser class]] ? [(TLUser$modernUser *)describedUser n_id] : 0;
    TGUser *user = [[TGUser alloc] initWithTelegraphUserDesc:describedUser];
    int64_t userId = user.uid != 0 ? user.uid : describedId;
    [TGUserDataRequestBuilder executeUserObjectsUpdate:[NSArray arrayWithObject:user]];
    
    int userLink = extractUserLink(userDesc.link);
    if (userId != 0)
        [TGUserDataRequestBuilder executeUserLinkUpdates:[[NSArray alloc] initWithObjects:[[NSArray alloc] initWithObjects:[[NSNumber alloc] initWithLongLong:userId], [[NSNumber alloc] initWithInt:userLink], nil], nil]];
    
    NSNumber *peerSoundId = nil;
    NSNumber *peerMuteUntil = nil;
    NSNumber *peerPreviewText = nil;
    NSNumber *messagesMuted = nil;
    
    if ([userDesc.notify_settings isKindOfClass:[TLPeerNotifySettings$peerNotifySettings class]])
    {
        TLPeerNotifySettings$peerNotifySettings *concreteSettings = (TLPeerNotifySettings$peerNotifySettings *)userDesc.notify_settings;
        if (concreteSettings.flags & (1 << 0)) {
            peerPreviewText = @(concreteSettings.showPreviews);
        }
        if (concreteSettings.flags & (1 << 1)) {
            messagesMuted = @(concreteSettings.silent);
        }
        if (concreteSettings.flags & (1 << 2)) {
            if (concreteSettings.mute_until > OGRemoteClockTime())
                peerMuteUntil = @(concreteSettings.mute_until);
            else
                peerMuteUntil = @0;
        }
        if (concreteSettings.flags & (1 << 3))
        {
            if (concreteSettings.sound.length == 0)
                peerSoundId = @(0);
            else if ([concreteSettings.sound isEqualToString:@"default"])
                peerSoundId = @(1);
            else
                peerSoundId = @([concreteSettings.sound intValue]);
        }
    }
    
    [TGDatabaseInstance() storePeerNotificationSettings:userId soundId:peerSoundId muteUntil:peerMuteUntil previewText:peerPreviewText messagesMuted:messagesMuted writeToActionQueue:false completion:^(bool changed)
    {
        if (changed)
        {
            NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
            if (peerSoundId != nil)
                dict[@"soundId"] = peerSoundId;
            if (peerMuteUntil != nil)
                dict[@"muteUntil"] = peerMuteUntil;
            if (peerPreviewText != nil)
                dict[@"previewText"] = peerPreviewText;
            if (messagesMuted != nil)
                dict[@"messagesMuted"] = messagesMuted;
            
            [ActionStageInstance() dispatchResource:[NSString stringWithFormat:@"/tg/peerSettings/(%lld)", userId] resource:[[SGraphObjectNode alloc] initWithObject:dict]];
        }
    }];
    
    TGBotInfo *botInfo = [TGBotSignals botInfoForInfo:userDesc.bot_info];
    if (botInfo != nil)
        [TGDatabaseInstance() storeBotInfo:botInfo forUserId:user.uid];
    
    int32_t pinnedMessageId = userDesc.pinned_msg_id;
    NSNumber *pinnedIsHidden = pinnedMessageId != 0 ? @false : nil;
    if (userId != 0)
        [TGDatabaseInstance() updateChannelPinnedMessageId:userId pinnedMessageId:pinnedMessageId hidden:pinnedIsHidden];
    
    TGBusinessInfo *businessInfo = [TGBusinessInfo businessInfoWithWorkHoursDesc:userDesc.business_work_hours locationDesc:userDesc.business_location introDesc:userDesc.business_intro];
    TGBotVerification *botVerification = [TGBotVerification botVerificationWithDesc:userDesc.bot_verification];
    [TGDatabaseInstance() updateCachedUserData:userId block:^TGCachedUserData *(TGCachedUserData *data) {
        if (data == nil) {
            data = [[TGCachedUserData alloc] initWithAbout:nil groupsInCommonCount:0 groupsInCommon:nil supportsCalls:0 callsPrivate:0];
        }
        return [userDesc updateContactFieldsInCachedData:[[[[[data updateGroupsInCommonCount:userDesc.common_chats_count] updateSupportsCalls:userDesc.flags & (1 << 4)] updateCallsPrivate:userDesc.flags & (1 << 5)] updateBusinessInfo:businessInfo] updateBotVerification:botVerification]];
    }];
    
    NSMutableDictionary *resultDict = [[NSMutableDictionary alloc] init];
    [resultDict setObject:[[NSNumber alloc] initWithInt:userLink] forKey:@"userLink"];
    [ActionStageInstance() nodeRetrieved:self.path node:[[SGraphObjectNode alloc] initWithObject:resultDict]];
}

- (void)extendedUserDataRequestFailed
{
    [ActionStageInstance() nodeRetrieveFailed:self.path];
}

@end
