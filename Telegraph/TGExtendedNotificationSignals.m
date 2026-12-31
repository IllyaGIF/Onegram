#import "TGExtendedNotificationSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGRingtoneStore.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"
#import "TGUserDataRequestBuilder.h"

#import "TLInputPeerNotifySettings$inputPeerNotifySettings.h"

static NSString *const TGStoryNotificationCacheKey = @"storyNotificationSettings";

static TGTLDynamicObject *TGNotificationSoundObject(NSNumber *soundId)
{
    if (soundId == nil || soundId.intValue == 1)
        return [TGTLDynamicObject objectWithConstructor:@"notificationSoundDefault" fields:nil];
    if (soundId.intValue == 0)
        return [TGTLDynamicObject objectWithConstructor:@"notificationSoundNone" fields:nil];
    int64_t documentId = [TGRingtoneStore documentIdForSoundId:soundId.intValue];
    if (documentId != 0)
        return [TGTLDynamicObject objectWithConstructor:@"notificationSoundRingtone" fields:@{@"id": @(documentId)}];
    NSString *name = [NSString stringWithFormat:@"%d", soundId.intValue];
    return [TGTLDynamicObject objectWithConstructor:@"notificationSoundLocal" fields:@{@"title": name, @"data": name}];
}

static NSNumber *TGNotificationSoundIdFromObject(TGTLDynamicObject *sound)
{
    if ([sound isConstructor:@"notificationSoundDefault"])
        return @1;
    if ([sound isConstructor:@"notificationSoundNone"])
        return @0;
    if ([sound isConstructor:@"notificationSoundRingtone"])
        return @([TGRingtoneStore soundIdForDocumentId:[sound int64Field:@"id"]]);
    int soundId = [[sound stringField:@"data"] intValue];
    return soundId > 0 ? @(soundId) : nil;
}

@implementation TGStoryNotificationSettings

- (instancetype)initWithObject:(TGTLDynamicObject *)object
{
    self = [super init];
    if (self != nil)
    {
        _muted = [object field:@"stories_muted"];
        _hideSender = [object field:@"stories_hide_sender"];
        TGTLDynamicObject *sound = [object objectField:@"stories_other_sound"];
        if (sound == nil)
            sound = [object objectField:@"stories_ios_sound"];
        _soundId = sound == nil ? nil : TGNotificationSoundIdFromObject(sound);
    }
    return self;
}

- (instancetype)initWithDictionary:(NSDictionary *)dictionary
{
    self = [super init];
    if (self != nil)
    {
        _muted = dictionary[@"muted"];
        _hideSender = dictionary[@"hideSender"];
        _soundId = dictionary[@"soundId"];
    }
    return self;
}

- (NSDictionary *)dictionary
{
    NSMutableDictionary *dictionary = [[NSMutableDictionary alloc] init];
    if (_muted != nil)
        dictionary[@"muted"] = _muted;
    if (_hideSender != nil)
        dictionary[@"hideSender"] = _hideSender;
    if (_soundId != nil)
        dictionary[@"soundId"] = _soundId;
    return dictionary;
}

- (id)copyWithZone:(NSZone *)__unused zone
{
    return [[TGStoryNotificationSettings alloc] initWithDictionary:[self dictionary]];
}

@end

@implementation TGStoryNotificationException

- (instancetype)initWithPeerId:(int64_t)peerId settings:(TGStoryNotificationSettings *)settings
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _settings = settings;
    }
    return self;
}

@end

@implementation TGReactionNotificationSettings

- (id)copyWithZone:(NSZone *)__unused zone
{
    TGReactionNotificationSettings *settings = [[TGReactionNotificationSettings alloc] init];
    settings.messagesSource = _messagesSource;
    settings.storiesSource = _storiesSource;
    settings.showSender = _showSender;
    settings.soundId = _soundId;
    return settings;
}

@end

@implementation TGExtendedNotificationSignals

+ (NSString *)cacheKeyForPeerId:(int64_t)peerId
{
    return [NSString stringWithFormat:@"%lld", peerId];
}

+ (void)cacheStorySettings:(TGStoryNotificationSettings *)settings forPeerId:(int64_t)peerId
{
    @synchronized (self)
    {
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        NSMutableDictionary *cache = [[NSMutableDictionary alloc] initWithDictionary:[defaults dictionaryForKey:TGStoryNotificationCacheKey]];
        NSDictionary *dictionary = [settings dictionary];
        if (dictionary.count != 0)
            cache[[self cacheKeyForPeerId:peerId]] = dictionary;
        else
            [cache removeObjectForKey:[self cacheKeyForPeerId:peerId]];
        [defaults setObject:cache forKey:TGStoryNotificationCacheKey];
    }
}

+ (void)resetCachedStorySettings
{
    @synchronized (self)
    {
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:TGStoryNotificationCacheKey];
    }
}

+ (void)refreshCachedStorySettings
{
    [[[self storyExceptions] then:[self globalStorySettings]] startWithNext:nil];
}

+ (void)applyCachedStorySettingsForPeerId:(int64_t)peerId toSettings:(TLInputPeerNotifySettings$inputPeerNotifySettings *)settings
{
    NSDictionary *dictionary = nil;
    @synchronized (self)
    {
        dictionary = [[NSUserDefaults standardUserDefaults] dictionaryForKey:TGStoryNotificationCacheKey][[self cacheKeyForPeerId:peerId]];
    }
    TGStoryNotificationSettings *storySettings = [[TGStoryNotificationSettings alloc] initWithDictionary:dictionary];
    if (storySettings.muted != nil)
    {
        settings.flags |= (1 << 6);
        settings.storiesMuted = storySettings.muted.boolValue;
    }
    if (storySettings.hideSender != nil)
    {
        settings.flags |= (1 << 7);
        settings.storiesHideSender = storySettings.hideSender.boolValue;
    }
    if (storySettings.soundId != nil)
    {
        settings.flags |= (1 << 8);
        int soundId = storySettings.soundId.intValue;
        settings.storiesSound = soundId == 0 ? @"" : (soundId == 1 ? @"default" : [NSString stringWithFormat:@"%d", soundId]);
        settings.storiesSoundRingtoneId = [TGRingtoneStore documentIdForSoundId:soundId];
    }
}

+ (TGTLDynamicObject *)notifyPeerForPeerId:(int64_t)peerId
{
    if (peerId == TGPeerIdNotificationDefaultsPrivate)
        return [TGTLDynamicObject objectWithConstructor:@"inputNotifyUsers" fields:nil];
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:peerId];
    return inputPeer == nil ? nil : [TGTLDynamicObject objectWithConstructor:@"inputNotifyPeer" fields:@{@"peer": inputPeer}];
}

+ (SSignal *)notifySettingsForPeerId:(int64_t)peerId
{
    TGTLDynamicObject *notifyPeer = [self notifyPeerForPeerId:peerId];
    if (notifyPeer == nil)
        return [SSignal fail:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.getNotifySettings" parameters:@{@"peer": notifyPeer}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return [SSignal fail:nil];
        [self cacheStorySettings:[[TGStoryNotificationSettings alloc] initWithObject:result] forPeerId:peerId];
        return [SSignal single:result];
    }];
}

+ (SSignal *)globalStorySettings
{
    return [[self notifySettingsForPeerId:TGPeerIdNotificationDefaultsPrivate] map:^id(TGTLDynamicObject *result)
    {
        return [[TGStoryNotificationSettings alloc] initWithObject:result];
    }];
}

+ (SSignal *)updateGlobalStorySettings:(TGStoryNotificationSettings *)settings
{
    return [self updateStorySettings:settings forPeerId:TGPeerIdNotificationDefaultsPrivate];
}

+ (SSignal *)updateStorySettings:(TGStoryNotificationSettings *)settings forPeerId:(int64_t)peerId
{
    return [[self notifySettingsForPeerId:peerId] mapToSignal:^SSignal *(TGTLDynamicObject *current)
    {
        NSMutableDictionary *fields = [[NSMutableDictionary alloc] init];
        for (NSString *name in @[@"show_previews", @"silent", @"mute_until"])
        {
            if ([current field:name] != nil)
                fields[name] = [current field:name];
        }
        TGTLDynamicObject *messageSound = [current objectField:@"other_sound"];
        if (messageSound == nil)
            messageSound = [current objectField:@"ios_sound"];
        if (messageSound != nil)
            fields[@"sound"] = messageSound;
        if (settings.muted != nil)
            fields[@"stories_muted"] = settings.muted;
        if (settings.hideSender != nil)
            fields[@"stories_hide_sender"] = settings.hideSender;
        if (settings.soundId != nil)
            fields[@"stories_sound"] = TGNotificationSoundObject(settings.soundId);
        
        NSDictionary *parameters = @{
            @"peer": [self notifyPeerForPeerId:peerId],
            @"settings": [TGTLDynamicObject objectWithConstructor:@"inputPeerNotifySettings" fields:fields]
        };
        return [[TGTLDynamicRpc requestSignalWithMethod:@"account.updateNotifySettings" parameters:parameters] onNext:^(__unused id next)
        {
            [self cacheStorySettings:settings forPeerId:peerId];
        }];
    }];
}

+ (SSignal *)storyExceptions
{
    TGTLDynamicObject *users = [TGTLDynamicObject objectWithConstructor:@"inputNotifyUsers" fields:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.getNotifyExceptions" parameters:@{@"compare_stories": @true, @"peer": users}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return [SSignal fail:nil];
        [TGUserDataRequestBuilder executeUserDataUpdate:[result arrayField:@"users"]];
        
        NSMutableArray *exceptions = [[NSMutableArray alloc] init];
        for (TGTLDynamicObject *update in [result arrayField:@"updates"])
        {
            if (![update isKindOfClass:[TGTLDynamicObject class]] || ![update isConstructor:@"updateNotifySettings"])
                continue;
            int64_t peerId = [[[update objectField:@"peer"] objectField:@"peer"] int64Field:@"user_id"];
            TGStoryNotificationSettings *settings = [[TGStoryNotificationSettings alloc] initWithObject:[update objectField:@"notify_settings"]];
            if (peerId == 0 || (settings.muted == nil && settings.hideSender == nil && settings.soundId == nil))
                continue;
            [self cacheStorySettings:settings forPeerId:peerId];
            [exceptions addObject:[[TGStoryNotificationException alloc] initWithPeerId:peerId settings:settings]];
        }
        return [SSignal single:exceptions];
    }];
}

+ (TGReactionNotificationsSource)sourceFromObject:(TGTLDynamicObject *)object
{
    if ([object isConstructor:@"reactionNotificationsFromAll"])
        return TGReactionNotificationsEveryone;
    return object == nil ? TGReactionNotificationsNobody : TGReactionNotificationsContacts;
}

+ (TGTLDynamicObject *)objectFromSource:(TGReactionNotificationsSource)source
{
    if (source == TGReactionNotificationsNobody)
        return nil;
    return [TGTLDynamicObject objectWithConstructor:source == TGReactionNotificationsEveryone ? @"reactionNotificationsFromAll" : @"reactionNotificationsFromContacts" fields:nil];
}

+ (SSignal *)rawReactionSettings
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.getReactionsNotifySettings" parameters:@{}] mapToSignal:^SSignal *(id result)
    {
        return [result isKindOfClass:[TGTLDynamicObject class]] ? [SSignal single:result] : [SSignal fail:nil];
    }];
}

+ (SSignal *)reactionSettings
{
    return [[self rawReactionSettings] map:^id(TGTLDynamicObject *result)
    {
        TGReactionNotificationSettings *settings = [[TGReactionNotificationSettings alloc] init];
        settings.messagesSource = [self sourceFromObject:[result objectField:@"messages_notify_from"]];
        settings.storiesSource = [self sourceFromObject:[result objectField:@"stories_notify_from"]];
        settings.showSender = [result flag:@"show_previews"];
        settings.soundId = TGNotificationSoundIdFromObject([result objectField:@"sound"]);
        return settings;
    }];
}

+ (SSignal *)updateReactionSettings:(TGReactionNotificationSettings *)settings
{
    return [[self rawReactionSettings] mapToSignal:^SSignal *(TGTLDynamicObject *current)
    {
        NSMutableDictionary *fields = [[NSMutableDictionary alloc] init];
        TGTLDynamicObject *messagesSource = [self objectFromSource:settings.messagesSource];
        TGTLDynamicObject *storiesSource = [self objectFromSource:settings.storiesSource];
        if (messagesSource != nil)
            fields[@"messages_notify_from"] = messagesSource;
        if (storiesSource != nil)
            fields[@"stories_notify_from"] = storiesSource;
        if ([current objectField:@"poll_votes_notify_from"] != nil)
            fields[@"poll_votes_notify_from"] = [current objectField:@"poll_votes_notify_from"];
        fields[@"sound"] = TGNotificationSoundObject(settings.soundId);
        fields[@"show_previews"] = @(settings.showSender);
        TGTLDynamicObject *notifySettings = [TGTLDynamicObject objectWithConstructor:@"reactionsNotifySettings" fields:fields];
        return [TGTLDynamicRpc requestSignalWithMethod:@"account.setReactionsNotifySettings" parameters:@{@"settings": notifySettings}];
    }];
}

@end
