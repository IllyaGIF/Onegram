#import "TGOnegramPushFilter.h"
#import "TGAccountSwitcher.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGSchema.h"
#import "TGOnegramSettings.h"
#import "TGOnegramMessageFilters.h"
#import "TGOnegramNotificationRules.h"

@implementation TGOnegramPushFilter

+ (NSDictionary *)flattenedPayload:(NSDictionary *)payload
{
    NSMutableDictionary *data = [[NSMutableDictionary alloc] initWithDictionary:[payload isKindOfClass:[NSDictionary class]] ? payload : @{}];
    NSDictionary *custom = [data[@"custom"] isKindOfClass:[NSDictionary class]] ? data[@"custom"] : nil;
    if (custom != nil)
        [data addEntriesFromDictionary:custom];
    return data;
}

+ (int64_t)peerIdFromData:(NSDictionary *)data
{
    id fromId = data[@"from_id"];
    id chatId = data[@"chat_id"];
    id channelId = data[@"channel_id"];
    if (channelId != nil && [TGSchema canCreateIntFromObject:channelId])
        return TGPeerIdFromChannelId([TGSchema intFromObject:channelId]);
    if (chatId != nil && [TGSchema canCreateIntFromObject:chatId])
        return -[TGSchema intFromObject:chatId];
    if (fromId != nil && [TGSchema canCreateIntFromObject:fromId])
        return [TGSchema intFromObject:fromId];
    return 0;
}

+ (TGMessage *)messageForPeerId:(int64_t)peerId messageId:(int32_t)messageId data:(NSDictionary *)data
{
    TGMessage *message = [TGDatabaseInstance() loadMessageWithMid:messageId peerId:peerId];
    if (message != nil)
        return message;
    NSDictionary *aps = [data[@"aps"] isKindOfClass:[NSDictionary class]] ? data[@"aps"] : nil;
    NSDictionary *alert = [aps[@"alert"] isKindOfClass:[NSDictionary class]] ? aps[@"alert"] : nil;
    NSString *localizationKey = [alert[@"loc-key"] isKindOfClass:[NSString class]] ? alert[@"loc-key"] : nil;
    NSArray *args = [alert[@"loc-args"] isKindOfClass:[NSArray class]] ? alert[@"loc-args"] : nil;
    message = [[TGMessage alloc] init];
    message.mid = messageId;
    message.cid = peerId;
    id fromId = data[@"from_id"];
    if (fromId != nil && [TGSchema canCreateIntFromObject:fromId])
        message.fromUid = [TGSchema intFromObject:fromId];
    else if (TGPeerIdIsChannel(peerId))
        message.fromUid = peerId;
    if ([localizationKey hasSuffix:@"_TEXT"] && [args.lastObject isKindOfClass:[NSString class]])
        message.text = args.lastObject;
    else if ([alert[@"body"] isKindOfClass:[NSString class]] && localizationKey.length == 0)
        message.text = alert[@"body"];
    return message;
}

+ (bool)suppressesPushForPeerId:(int64_t)peerId messageId:(int32_t)messageId payload:(NSDictionary *)payload
{
    if (peerId == 0 || messageId <= 0 || TGTelegraphInstance.clientUserId == 0)
        return false;
    NSDictionary *data = [self flattenedPayload:payload];
    NSDictionary *aps = [data[@"aps"] isKindOfClass:[NSDictionary class]] ? data[@"aps"] : nil;
    NSDictionary *alert = [aps[@"alert"] isKindOfClass:[NSDictionary class]] ? aps[@"alert"] : nil;
    NSString *localizationKey = [alert[@"loc-key"] isKindOfClass:[NSString class]] ? alert[@"loc-key"] : nil;
    if ([localizationKey rangeOfString:@"PINNED_"].location != NSNotFound && [TGOnegramNotificationRules suppressesPinnedInPeerId:peerId])
        return true;
    id mention = data[@"mention"];
    bool mentioned = [mention respondsToSelector:@selector(boolValue)] && [mention boolValue];
    if (mentioned && peerId < 0 && [TGDatabaseInstance() isPeerMuted:peerId] && ![TGOnegramNotificationRules mentionBypassesMuteInPeerId:peerId])
        return true;
    if (![TGOnegramSettings boolForKey:TGOnegramSettingFiltersEnabled] || ![TGOnegramSettings boolForKey:TGOnegramSettingFiltersNotifications])
        return false;
    return [TGOnegramMessageFilters hidesNotificationForMessage:[self messageForPeerId:peerId messageId:messageId data:data]];
}

+ (Class)notificationCenterClass
{
    if (iosMajorVersion() < 10)
        return nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if (NSClassFromString(@"UNUserNotificationCenter") == nil)
            dlopen("/System/Library/Frameworks/UserNotifications.framework/UserNotifications", RTLD_LAZY);
    });
    return NSClassFromString(@"UNUserNotificationCenter");
}

+ (void)removeFilteredDeliveredNotifications
{
    Class centerClass = [self notificationCenterClass];
    SEL currentSelector = NSSelectorFromString(@"currentNotificationCenter");
    SEL deliveredSelector = NSSelectorFromString(@"getDeliveredNotificationsWithCompletionHandler:");
    SEL removeSelector = NSSelectorFromString(@"removeDeliveredNotificationsWithIdentifiers:");
    if (centerClass == nil || ![centerClass respondsToSelector:currentSelector] || TGTelegraphInstance.clientUserId == 0)
        return;
    id center = ((id (*)(id, SEL))objc_msgSend)(centerClass, currentSelector);
    if (center == nil || ![center respondsToSelector:deliveredSelector] || ![center respondsToSelector:removeSelector])
        return;
    int64_t clientUserId = TGTelegraphInstance.clientUserId;
    void (^completion)(NSArray *) = ^(NSArray *notifications)
    {
        [TGDatabaseInstance() dispatchOnDatabaseThread:^
        {
            if (TGTelegraphInstance.clientUserId != clientUserId)
                return;
            NSMutableArray *identifiers = [[NSMutableArray alloc] init];
            for (id notification in notifications)
            {
                NSString *identifier = [notification valueForKeyPath:@"request.identifier"];
                NSDictionary *userInfo = [notification valueForKeyPath:@"request.content.userInfo"];
                if (![identifier isKindOfClass:[NSString class]] || ![userInfo isKindOfClass:[NSDictionary class]])
                    continue;
                NSDictionary *data = [self flattenedPayload:userInfo];
                int64_t receiverUserId = [TGAccountSwitcher receiverUserIdFromPayload:userInfo];
                int64_t peerId = [self peerIdFromData:data];
                if (receiverUserId != 0 && receiverUserId != clientUserId)
                {
                    NSDictionary *aps = [data[@"aps"] isKindOfClass:[NSDictionary class]] ? data[@"aps"] : nil;
                    NSDictionary *alert = [aps[@"alert"] isKindOfClass:[NSDictionary class]] ? aps[@"alert"] : nil;
                    NSString *localizationKey = [alert[@"loc-key"] isKindOfClass:[NSString class]] ? alert[@"loc-key"] : nil;
                    if (peerId != 0 && [localizationKey rangeOfString:@"PINNED_"].location != NSNotFound && [TGOnegramNotificationRules suppressesPinnedInPeerId:peerId userId:receiverUserId])
                        [identifiers addObject:identifier];
                    continue;
                }
                int32_t messageId = [data[@"msg_id"] respondsToSelector:@selector(intValue)] ? [data[@"msg_id"] intValue] : 0;
                if (peerId == 0 && [data[@"cid"] respondsToSelector:@selector(longLongValue)])
                {
                    peerId = [data[@"cid"] longLongValue];
                    messageId = [data[@"mid"] intValue];
                }
                if ([self suppressesPushForPeerId:peerId messageId:messageId payload:userInfo])
                    [identifiers addObject:identifier];
            }
            if (identifiers.count != 0)
                ((void (*)(id, SEL, NSArray *))objc_msgSend)(center, removeSelector, identifiers);
        } synchronous:false];
    };
    ((void (*)(id, SEL, id))objc_msgSend)(center, deliveredSelector, completion);
}

@end
