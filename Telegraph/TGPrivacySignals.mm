#import "TGPrivacySignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"

#import "TGAppDelegate.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGTLDynamic.h"
#import "TGStoriesSignals.h"
#import "TGUploadFileSignals.h"
#import "TGNotificationPrivacyAccountSetting.h"
#import "TGUpdateStateRequestBuilder.h"

#if !defined(ONEGRAM_ARMV6)
#import <AVFoundation/AVFoundation.h>
#import "../submodules/LegacyComponents/LegacyComponents/TGMediaVideoConverter.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGVideoEditAdjustments.h"
#import "TGVideoConverter.h"
#endif

NSString *const TGPrivacyRulesUpdatedNotification = @"TGPrivacyRulesUpdatedNotification";
NSString *const TGPrivacySettingsInvalidatedNotification = @"TGPrivacySettingsInvalidatedNotification";

static const int TGPrivacyLocalPeerToPeerServerDefault = 0;
static const int TGPrivacyLocalPeerToPeerNever = 1;
static const int TGPrivacyLocalPeerToPeerContacts = 3;

static int64_t TGPrivacyCacheUserId = 0;
static NSMutableDictionary *TGPrivacyCachedRules = nil;
static TGTLDynamicObject *TGPrivacyCachedGlobalSettings = nil;

static void TGPrivacyPrepareCache(void)
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (TGPrivacyCachedRules == nil || TGPrivacyCacheUserId != userId)
    {
        TGPrivacyCacheUserId = userId;
        TGPrivacyCachedRules = [[NSMutableDictionary alloc] init];
        TGPrivacyCachedGlobalSettings = nil;
    }
}

static NSString *TGPrivacyKeyName(TGPrivacyRuleKey key)
{
    switch (key)
    {
        case TGPrivacyRuleKeyPhoneNumber: return @"inputPrivacyKeyPhoneNumber";
        case TGPrivacyRuleKeyAddedByPhone: return @"inputPrivacyKeyAddedByPhone";
        case TGPrivacyRuleKeyLastSeen: return @"inputPrivacyKeyStatusTimestamp";
        case TGPrivacyRuleKeyProfilePhoto: return @"inputPrivacyKeyProfilePhoto";
        case TGPrivacyRuleKeyBio: return @"inputPrivacyKeyAbout";
        case TGPrivacyRuleKeyGifts: return @"inputPrivacyKeyStarGiftsAutoSave";
        case TGPrivacyRuleKeyBirthday: return @"inputPrivacyKeyBirthday";
        case TGPrivacyRuleKeySavedMusic: return @"inputPrivacyKeySavedMusic";
        case TGPrivacyRuleKeyForwards: return @"inputPrivacyKeyForwards";
        case TGPrivacyRuleKeyCalls: return @"inputPrivacyKeyPhoneCall";
        case TGPrivacyRuleKeyCallsP2P: return @"inputPrivacyKeyPhoneP2P";
        case TGPrivacyRuleKeyVoiceMessages: return @"inputPrivacyKeyVoiceMessages";
        case TGPrivacyRuleKeyInvites: return @"inputPrivacyKeyChatInvite";
        case TGPrivacyRuleKeyNoPaidMessages: return @"inputPrivacyKeyNoPaidMessages";
    }
    return nil;
}

static bool TGPrivacyIsObject(id object, NSString *constructor)
{
    return [object isKindOfClass:[TGTLDynamicObject class]] && [(TGTLDynamicObject *)object isConstructor:constructor];
}

@implementation TGPrivacySignals

+ (bool)hasPremium
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    return userId != 0 && [TGDatabaseInstance() loadUser:userId].hasPremium;
}

+ (void)invalidateFromServer
{
    @synchronized ([TGPrivacySignals class])
    {
        TGPrivacyPrepareCache();
        [TGPrivacyCachedRules removeAllObjects];
        TGPrivacyCachedGlobalSettings = nil;
    }
    TGDispatchOnMainThread(^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGPrivacySettingsInvalidatedNotification object:nil];
    });
}

+ (TGPrivacyRule *)cachedRuleForKey:(TGPrivacyRuleKey)key
{
    @synchronized ([TGPrivacySignals class])
    {
        TGPrivacyPrepareCache();
        return TGPrivacyCachedRules[@(key)];
    }
}

+ (void)storeRule:(TGPrivacyRule *)rule forKey:(TGPrivacyRuleKey)key userId:(int64_t)userId
{
    bool changed = false;
    @synchronized ([TGPrivacySignals class])
    {
        TGPrivacyPrepareCache();
        if (TGPrivacyCacheUserId != userId)
            return;
        changed = ![TGPrivacyCachedRules[@(key)] isEqual:rule];
        TGPrivacyCachedRules[@(key)] = rule;
    }
    if (!changed)
        return;
    TGDispatchOnMainThread(^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGPrivacyRulesUpdatedNotification object:@(key)];
    });
}

+ (SSignal *)ruleForKey:(TGPrivacyRuleKey)key
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    TGTLDynamicObject *inputKey = [TGTLDynamicObject objectWithConstructor:TGPrivacyKeyName(key) fields:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.getPrivacy" parameters:@{@"key": inputKey}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (!TGPrivacyIsObject(result, @"account.privacyRules"))
            return [SSignal fail:nil];
        [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:[result arrayField:@"chats"]];
        TGPrivacyRule *rule = [TGPrivacyRule ruleWithServerRules:[result arrayField:@"rules"]];
        [self storeRule:rule forKey:key userId:userId];
        return [SSignal single:rule];
    }];
}

+ (SSignal *)setRule:(TGPrivacyRule *)rule forKey:(TGPrivacyRuleKey)key
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    TGTLDynamicObject *inputKey = [TGTLDynamicObject objectWithConstructor:TGPrivacyKeyName(key) fields:nil];
    [self storeRule:rule forKey:key userId:userId];
    return [[[TGTLDynamicRpc requestSignalWithMethod:@"account.setPrivacy" parameters:@{@"key": inputKey, @"rules": [rule inputRules]}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (!TGPrivacyIsObject(result, @"account.privacyRules"))
            return [SSignal fail:nil];
        [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:[result arrayField:@"chats"]];
        TGPrivacyRule *savedRule = [TGPrivacyRule ruleWithServerRules:[result arrayField:@"rules"]];
        [self storeRule:savedRule forKey:key userId:userId];
        if (key == TGPrivacyRuleKeyLastSeen)
            [self applyLastSeenRule:savedRule];
        return [SSignal single:savedRule];
    }] onError:^(__unused id error)
    {
        [self invalidateFromServer];
    }];
}

+ (bool)hasLocalPeerToPeerMode
{
    return TGAppDelegateInstance.callsP2PMode != TGPrivacyLocalPeerToPeerServerDefault;
}

+ (TGPrivacyRule *)ruleHonoringLocalPeerToPeerMode:(TGPrivacyRule *)rule
{
    int localMode = TGAppDelegateInstance.callsP2PMode;
    if (localMode == TGPrivacyLocalPeerToPeerNever)
        return [rule ruleWithAudience:TGPrivacyAudienceNobody];
    if (localMode == TGPrivacyLocalPeerToPeerContacts && rule.audience == TGPrivacyAudienceEverybody)
        return [rule ruleWithAudience:TGPrivacyAudienceContacts];
    return rule;
}

+ (void)resetLocalPeerToPeerMode
{
    if (![self hasLocalPeerToPeerMode])
        return;
    TGAppDelegateInstance.callsP2PMode = TGPrivacyLocalPeerToPeerServerDefault;
    [TGAppDelegateInstance saveSettings];
}

+ (void)migrateLocalPeerToPeerMode
{
    TGDispatchOnMainThread(^
    {
        if (![self hasLocalPeerToPeerMode])
            return;
        SSignal *migration = [[self ruleForKey:TGPrivacyRuleKeyCallsP2P] mapToSignal:^SSignal *(TGPrivacyRule *rule)
        {
            TGPrivacyRule *migratedRule = [self ruleHonoringLocalPeerToPeerMode:rule];
            return [migratedRule isEqual:rule] ? [SSignal single:rule] : [self setRule:migratedRule forKey:TGPrivacyRuleKeyCallsP2P];
        }];
        [TGTelegraphInstance.disposeOnLogout add:[[migration deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
        {
            [self resetLocalPeerToPeerMode];
        }]];
    });
}

+ (NSArray *)userIdsForPeerIds:(NSArray *)peerIds
{
    NSMutableSet *userIds = [[NSMutableSet alloc] init];
    for (NSNumber *peerId in peerIds)
    {
        if (TGPeerIdIsUser([peerId longLongValue]))
            [userIds addObject:peerId];
        else
            [userIds addObjectsFromArray:[TGDatabaseInstance() loadConversationWithId:[peerId longLongValue]].chatParticipants.chatParticipantUids ?: @[]];
    }
    return [userIds allObjects];
}

+ (void)applyLastSeenRule:(TGPrivacyRule *)rule
{
    TGPrivacySettingsLastSeenPrimarySetting audience = TGPrivacySettingsLastSeenPrimarySettingNobody;
    if (rule.audience == TGPrivacyAudienceEverybody)
        audience = TGPrivacySettingsLastSeenPrimarySettingEverybody;
    else if (rule.audience == TGPrivacyAudienceContacts)
        audience = TGPrivacySettingsLastSeenPrimarySettingContacts;
    TGNotificationPrivacyAccountSetting *setting = [[TGNotificationPrivacyAccountSetting alloc] initWithLastSeenPrimarySetting:audience alwaysShareWithUserIds:[self userIdsForPeerIds:rule.allowedPeerIds] neverShareWithUserIds:[self userIdsForPeerIds:rule.disallowedPeerIds]];
    [TGDatabaseInstance() setLocalUserStatusPrivacyRules:[setting normalize] changedLoadedUsers:^(NSArray *users)
    {
        std::tr1::shared_ptr<std::map<int64_t, TGUserPresence> > presences(new std::map<int64_t, TGUserPresence>());
        for (TGUser *user in users)
            presences->insert(std::pair<int64_t, TGUserPresence>(user.uid, user.presence));
        [TGTelegraphInstance dispatchMultipleUserPresenceChanges:presences];
    }];
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        [ActionStageInstance() requestActor:@"/tg/updateUserStatuses" options:nil flags:0 watcher:TGTelegraphInstance];
        [TGUpdateStateRequestBuilder invalidateStateVersion];
    }];
}

+ (TGTLDynamicObject *)cachedGlobalSettings
{
    @synchronized ([TGPrivacySignals class])
    {
        TGPrivacyPrepareCache();
        return TGPrivacyCachedGlobalSettings;
    }
}

+ (void)storeGlobalSettings:(TGTLDynamicObject *)settings userId:(int64_t)userId
{
    @synchronized ([TGPrivacySignals class])
    {
        TGPrivacyPrepareCache();
        if (TGPrivacyCacheUserId == userId)
            TGPrivacyCachedGlobalSettings = settings;
    }
}

+ (SSignal *)globalSettings
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.getGlobalPrivacySettings" parameters:@{}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (!TGPrivacyIsObject(result, @"globalPrivacySettings"))
            return [SSignal fail:nil];
        [self storeGlobalSettings:result userId:userId];
        return [SSignal single:result];
    }];
}

+ (SSignal *)updateGlobalSettings:(void (^)(NSMutableDictionary *fields))update
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    return [[self globalSettings] mapToSignal:^SSignal *(TGTLDynamicObject *settings)
    {
        NSMutableDictionary *fields = [[NSMutableDictionary alloc] initWithDictionary:settings.fields ?: @{}];
        [fields removeObjectForKey:@"flags"];
        update(fields);
        TGTLDynamicObject *updated = [TGTLDynamicObject objectWithConstructor:@"globalPrivacySettings" fields:fields];
        return [[TGTLDynamicRpc requestSignalWithMethod:@"account.setGlobalPrivacySettings" parameters:@{@"settings": updated}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
        {
            if (!TGPrivacyIsObject(result, @"globalPrivacySettings"))
                return [SSignal fail:nil];
            [self storeGlobalSettings:result userId:userId];
            TGDispatchOnMainThread(^
            {
                [[NSNotificationCenter defaultCenter] postNotificationName:TGPrivacyRulesUpdatedNotification object:nil];
            });
            return [SSignal single:result];
        }];
    }];
}

+ (SSignal *)accountLifetimeDays
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.getAccountTTL" parameters:@{}] map:^id(TGTLDynamicObject *result)
    {
        return @([result isKindOfClass:[TGTLDynamicObject class]] ? [result int32Field:@"days"] : 0);
    }];
}

+ (SSignal *)setAccountLifetimeDays:(int32_t)days
{
    TGTLDynamicObject *lifetime = [TGTLDynamicObject objectWithConstructor:@"accountDaysTTL" fields:@{@"days": @(days)}];
    return [self confirmedRequestWithMethod:@"account.setAccountTTL" parameters:@{@"ttl": lifetime}];
}

+ (SSignal *)confirmedRequestWithMethod:(NSString *)method parameters:(NSDictionary *)parameters
{
    return [[TGTLDynamicRpc requestSignalWithMethod:method parameters:parameters] mapToSignal:^SSignal *(id result)
    {
        if (![result respondsToSelector:@selector(boolValue)] || ![result boolValue])
            return [SSignal fail:nil];
        return [SSignal single:@true];
    }];
}

+ (SSignal *)defaultAutoDeletePeriod
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getDefaultHistoryTTL" parameters:@{}] map:^id(TGTLDynamicObject *result)
    {
        return @([result isKindOfClass:[TGTLDynamicObject class]] ? [result int32Field:@"period"] : 0);
    }];
}

+ (SSignal *)setDefaultAutoDeletePeriod:(int32_t)period
{
    return [self confirmedRequestWithMethod:@"messages.setDefaultHistoryTTL" parameters:@{@"period": @(period)}];
}

+ (SSignal *)passwordState
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.getPassword" parameters:@{}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        return TGPrivacyIsObject(result, @"account.password") ? [SSignal single:result] : [SSignal fail:nil];
    }];
}

+ (SSignal *)sendLoginEmailCode:(NSString *)email
{
    TGTLDynamicObject *purpose = [TGTLDynamicObject objectWithConstructor:@"emailVerifyPurposeLoginChange" fields:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.sendVerifyEmailCode" parameters:@{@"purpose": purpose, @"email": email ?: @""} dynamicTypes:nil failOnFloodErrors:true] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        return TGPrivacyIsObject(result, @"account.sentEmailCode") ? [SSignal single:result] : [SSignal fail:nil];
    }];
}

+ (SSignal *)verifyLoginEmailWithCode:(NSString *)code
{
    TGTLDynamicObject *purpose = [TGTLDynamicObject objectWithConstructor:@"emailVerifyPurposeLoginChange" fields:nil];
    TGTLDynamicObject *verification = [TGTLDynamicObject objectWithConstructor:@"emailVerificationCode" fields:@{@"code": code ?: @""}];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.verifyEmail" parameters:@{@"purpose": purpose, @"verification": verification} dynamicTypes:nil failOnFloodErrors:true] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        return [result isKindOfClass:[TGTLDynamicObject class]] ? [SSignal single:result] : [SSignal fail:nil];
    }];
}

+ (SSignal *)contentSettings
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.getContentSettings" parameters:@{}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        return TGPrivacyIsObject(result, @"account.contentSettings") ? [SSignal single:result] : [SSignal fail:nil];
    }];
}

+ (SSignal *)setSensitiveContentEnabled:(bool)enabled
{
    return [self confirmedRequestWithMethod:@"account.setContentSettings" parameters:enabled ? @{@"sensitive_enabled": @true} : @{}];
}

+ (SSignal *)selfFullUser
{
    TGTLDynamicObject *inputUser = [TGTLDynamicObject objectWithConstructor:@"inputUserSelf" fields:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"users.getFullUser" parameters:@{@"id": inputUser}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        TGTLDynamicObject *fullUser = TGPrivacyIsObject(result, @"users.userFull") ? [result objectField:@"full_user"] : nil;
        return fullUser != nil ? [SSignal single:fullUser] : [SSignal fail:nil];
    }];
}

+ (SSignal *)setPublicPhotoWithImageData:(NSData *)imageData
{
    return [[TGUploadFileSignals uploadedFileWithData:imageData mediaTypeTag:TGNetworkMediaTypeTagImage] mapToSignal:^SSignal *(id file)
    {
        if (file == nil || [file isKindOfClass:[NSNumber class]])
            return [SSignal complete];
        return [TGTLDynamicRpc requestSignalWithMethod:@"photos.uploadProfilePhoto" parameters:@{@"fallback": @true, @"file": file}];
    }];
}

#if !defined(ONEGRAM_ARMV6)
+ (AVAsset *)silentAssetWithAsset:(AVAsset *)asset
{
    AVAssetTrack *sourceTrack = [asset tracksWithMediaType:AVMediaTypeVideo].firstObject;
    if (sourceTrack == nil)
        return nil;
    AVMutableComposition *composition = [AVMutableComposition composition];
    AVMutableCompositionTrack *track = [composition addMutableTrackWithMediaType:AVMediaTypeVideo preferredTrackID:kCMPersistentTrackID_Invalid];
    if (![track insertTimeRange:sourceTrack.timeRange ofTrack:sourceTrack atTime:kCMTimeZero error:NULL])
        return nil;
    track.preferredTransform = sourceTrack.preferredTransform;
    return composition;
}
#endif

+ (SSignal *)convertedVideoPathWithAsset:(AVAsset *)asset adjustments:(TGVideoEditAdjustments *)adjustments
{
#if defined(ONEGRAM_ARMV6)
    return [SSignal fail:nil];
#else
    return [[SSignal defer:^SSignal *
    {
        AVAsset *silentAsset = [self silentAssetWithAsset:asset];
        if (silentAsset == nil)
            return [SSignal fail:nil];
        SSignal *conversion = iosMajorVersion() < 8 ? [TGVideoConverter convertSignalForAVAsset:silentAsset adjustments:adjustments liveUpload:false passthrough:false] : [TGMediaVideoConverter convertAVAsset:silentAsset adjustments:adjustments watcher:nil inhibitAudio:true];
        return [[[conversion filter:^bool(id value)
        {
            return [value isKindOfClass:[TGMediaVideoConversionResult class]] || [value isKindOfClass:[NSDictionary class]];
        }] take:1] mapToSignal:^SSignal *(id value)
        {
            NSURL *fileURL = [value isKindOfClass:[TGMediaVideoConversionResult class]] ? ((TGMediaVideoConversionResult *)value).fileURL : ((NSDictionary *)value)[@"fileUrl"];
            return fileURL.path.length == 0 ? [SSignal fail:nil] : [SSignal single:fileURL.path];
        }];
    }] startOn:[SQueue concurrentDefaultQueue]];
#endif
}

+ (SSignal *)setPublicVideoWithAsset:(AVAsset *)asset adjustments:(TGVideoEditAdjustments *)adjustments
{
    return [[self convertedVideoPathWithAsset:asset adjustments:adjustments] mapToSignal:^SSignal *(NSString *path)
    {
        SSignal *upload = [[TGUploadFileSignals uploadedFileWithPath:path liveData:nil mediaTypeTag:TGNetworkMediaTypeTagVideo] mapToSignal:^SSignal *(id file)
        {
            if (file == nil || [file isKindOfClass:[NSNumber class]])
                return [SSignal complete];
            return [TGTLDynamicRpc requestSignalWithMethod:@"photos.uploadProfilePhoto" parameters:@{@"fallback": @true, @"video": file, @"video_start_ts": @(0.0)}];
        }];
        return [upload onDispose:^
        {
            [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
        }];
    }];
}

+ (SSignal *)removePublicPhoto
{
    TGTLDynamicObject *emptyPhoto = [TGTLDynamicObject objectWithConstructor:@"inputPhotoEmpty" fields:nil];
    return [TGTLDynamicRpc requestSignalWithMethod:@"photos.updateProfilePhoto" parameters:@{@"fallback": @true, @"id": emptyPhoto}];
}

+ (SSignal *)setBirthdayWithDay:(int32_t)day month:(int32_t)month year:(int32_t)year
{
    NSMutableDictionary *fields = [[NSMutableDictionary alloc] initWithDictionary:@{@"day": @(day), @"month": @(month)}];
    if (year != 0)
        fields[@"year"] = @(year);
    TGTLDynamicObject *birthday = [TGTLDynamicObject objectWithConstructor:@"birthday" fields:fields];
    return [self confirmedRequestWithMethod:@"account.updateBirthday" parameters:@{@"birthday": birthday}];
}

@end
