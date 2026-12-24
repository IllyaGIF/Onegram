#import "TGSiriIntegration.h"

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 100000
#import <Intents/Intents.h>

#include <dlfcn.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramRuntime/OGPeerSnapshot.h"
#import "../OnegramRuntime/OGProcessEntitlements.h"
#import "TGDatabase.h"
#import "TGInterfaceManager.h"

static NSString *const TGSiriEntitlement = @"com.apple.developer.siri";
static NSString *const TGSiriUserHandlePrefix = @"TGCA";
static const NSInteger TGSiriVideoCallCapability = 2;

@implementation TGSiriIntegration

+ (Class)intentsClassNamed:(NSString *)name
{
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        dlopen("/System/Library/Frameworks/Intents.framework/Intents", RTLD_LAZY);
    });
    return NSClassFromString(name);
}

+ (bool)isAvailable
{
    if (iosMajorVersion() < 10)
        return false;
    id granted = OGProcessEntitlement(TGSiriEntitlement);
    return [granted isKindOfClass:[NSNumber class]] && [granted boolValue] && [self intentsClassNamed:@"INPreferences"] != Nil;
}

+ (void)requestAuthorizationIfNeeded
{
    if (![self isAvailable])
        return;
    Class preferences = [self intentsClassNamed:@"INPreferences"];
    if ([preferences siriAuthorizationStatus] != INSiriAuthorizationStatusNotDetermined)
        return;
    [preferences requestSiriAuthorization:^(INSiriAuthorizationStatus status)
    {
        TGLog(@"SIRI authorization status=%ld", (long)status);
    }];
}

+ (void)updateContactNamesFromSnapshot:(NSDictionary *)snapshot
{
    if (![self isAvailable] || [[self intentsClassNamed:@"INPreferences"] siriAuthorizationStatus] != INSiriAuthorizationStatusAuthorized)
        return;
    NSMutableOrderedSet *names = [[NSMutableOrderedSet alloc] init];
    for (NSString *section in @[OGPeerSnapshotDialogsKey, OGPeerSnapshotContactsKey])
    {
        for (NSDictionary *peer in snapshot[section])
        {
            NSString *title = peer[OGPeerSnapshotTitleKey];
            if ([peer[OGPeerSnapshotPeerIdKey] longLongValue] > 0 && title.length != 0)
                [names addObject:title];
        }
    }
    [[[self intentsClassNamed:@"INVocabulary"] sharedVocabulary] setVocabularyStrings:names ofType:INVocabularyStringTypeContactName];
}

+ (int64_t)userIdFromHandle:(NSString *)handle
{
    return [handle hasPrefix:TGSiriUserHandlePrefix] ? [[handle substringFromIndex:TGSiriUserHandlePrefix.length] longLongValue] : 0;
}

+ (int64_t)userIdForPerson:(INPerson *)person
{
    NSString *handle = person.personHandle.value;
    int64_t userId = [self userIdFromHandle:handle];
    if (userId == 0)
        userId = [self userIdFromHandle:person.customIdentifier];
    if (userId != 0 || handle.length == 0)
        return userId;
    __block NSArray *users = nil;
    [TGDatabaseInstance() dispatchOnDatabaseThread:^
    {
        users = [TGDatabaseInstance() contactUsersMatchingPhone:handle];
    } synchronous:true];
    return users.count == 0 ? 0 : ((TGUser *)users[0]).uid;
}

+ (bool)continueUserActivity:(NSUserActivity *)userActivity
{
    NSString *type = userActivity.activityType;
    bool isMessage = [type isEqualToString:@"INSendMessageIntent"];
    bool isVideoCall = [type isEqualToString:@"INStartVideoCallIntent"];
    bool isCall = isVideoCall || [type isEqualToString:@"INStartAudioCallIntent"] || [type isEqualToString:@"INStartCallIntent"];
    if (!isMessage && !isCall)
        return false;

    INIntent *intent = [self intentsClassNamed:@"INInteraction"] == Nil ? nil : userActivity.interaction.intent;
    NSString *peopleKey = isMessage ? @"recipients" : @"contacts";
    NSArray *people = [intent respondsToSelector:NSSelectorFromString(peopleKey)] ? [intent valueForKey:peopleKey] : nil;
    int64_t userId = [self userIdFromHandle:userActivity.userInfo[@"handle"]];
    if (userId == 0 && people.count != 0)
        userId = [self userIdForPerson:people[0]];
    if (userId == 0)
        return true;

    if (isMessage)
    {
        NSString *text = [intent respondsToSelector:@selector(content)] ? [intent valueForKey:@"content"] : nil;
        [[TGInterfaceManager instance] navigateToConversationWithId:userId conversation:nil performActions:text.length == 0 ? nil : @{@"text": text} animated:false];
        return true;
    }
    if ([intent respondsToSelector:NSSelectorFromString(@"callCapability")])
        isVideoCall = isVideoCall || [[intent valueForKey:@"callCapability"] integerValue] == TGSiriVideoCallCapability;
    [[TGInterfaceManager instance] requestCallToPeerId:userId video:isVideoCall completion:nil];
    return true;
}

@end

#endif
