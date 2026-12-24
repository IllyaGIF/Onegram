#import "TGMessageSendOptions.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

NSString *const TGMessageSendOptionsPendingDidChangeNotification = @"TGMessageSendOptionsPendingDidChangeNotification";
NSString *const TGMessageSendOptionsContentPropertyKey = @"onegramSendOptions";
const int32_t TGMessageSendOptionsWhenOnlineDate = 0x7ffffffe;

static NSMutableDictionary *TGMessageSendOptionsPending = nil;

@implementation TGMessageSendOptions

- (instancetype)initWithSilent:(bool)silent scheduleDate:(int32_t)scheduleDate
{
    self = [super init];
    if (self != nil)
    {
        _silent = silent;
        _scheduleDate = scheduleDate;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    return [self initWithSilent:[coder decodeInt32ForCKey:"s"] != 0 scheduleDate:[coder decodeInt32ForCKey:"d"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    [coder encodeInt32:_silent ? 1 : 0 forCKey:"s"];
    [coder encodeInt32:_scheduleDate forCKey:"d"];
}

- (bool)isScheduled
{
    return _scheduleDate != 0;
}

- (bool)sendsWhenOnline
{
    return _scheduleDate == TGMessageSendOptionsWhenOnlineDate;
}

+ (TGMessageSendOptions *)optionsForMessage:(TGMessage *)message
{
    id property = message.contentProperties[TGMessageSendOptionsContentPropertyKey];
    return [property isKindOfClass:[TGMessageSendOptions class]] ? property : nil;
}

+ (TGMessageSendOptions *)pendingOptionsForPeerId:(int64_t)peerId
{
    @synchronized (self)
    {
        return TGMessageSendOptionsPending[@(peerId)];
    }
}

+ (void)notifyPendingChangedForPeerId:(int64_t)peerId
{
    TGDispatchOnMainThread(^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGMessageSendOptionsPendingDidChangeNotification object:nil userInfo:@{@"peerId": @(peerId)}];
    });
}

+ (void)setPendingOptions:(TGMessageSendOptions *)options forPeerId:(int64_t)peerId
{
    if (peerId == 0)
        return;
    @synchronized (self)
    {
        if (TGMessageSendOptionsPending[@(peerId)] == options)
            return;
        if (TGMessageSendOptionsPending == nil)
            TGMessageSendOptionsPending = [[NSMutableDictionary alloc] init];
        if (options != nil)
            TGMessageSendOptionsPending[@(peerId)] = options;
        else
            [TGMessageSendOptionsPending removeObjectForKey:@(peerId)];
    }
    [self notifyPendingChangedForPeerId:peerId];
}

+ (TGMessageSendOptions *)takePendingOptionsForPeerId:(int64_t)peerId
{
    TGMessageSendOptions *options = nil;
    @synchronized (self)
    {
        options = TGMessageSendOptionsPending[@(peerId)];
        if (options != nil)
            [TGMessageSendOptionsPending removeObjectForKey:@(peerId)];
    }
    if (options != nil)
        [self notifyPendingChangedForPeerId:peerId];
    return options;
}

+ (void)reloadForAccountSwitch
{
    NSArray *peerIds = nil;
    @synchronized (self)
    {
        peerIds = [TGMessageSendOptionsPending allKeys];
        [TGMessageSendOptionsPending removeAllObjects];
    }
    for (NSNumber *peerId in peerIds)
        [self notifyPendingChangedForPeerId:[peerId longLongValue]];
}

@end
