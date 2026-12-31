#import "TGMessageRangeDeletion.h"

#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLocalization.h"

#import "TGDatabase.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"
#import "TGTelegramNetworking.h"

@interface TGMessageRangeDeletion ()
{
    int64_t _peerId;
    int32_t _dayCount;
    bool _forEveryone;
    bool _finished;
}

@end

@implementation TGMessageRangeDeletion

- (instancetype)initWithPeerId:(int64_t)peerId minTimestamp:(int32_t)minTimestamp maxTimestamp:(int32_t)maxTimestamp dayCount:(int32_t)dayCount forEveryone:(bool)forEveryone
{
    self = [super init];
    if (self != nil)
    {
        _peerId = peerId;
        _minTimestamp = minTimestamp;
        _maxTimestamp = maxTimestamp;
        _dayCount = dayCount;
        _forEveryone = forEveryone;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(commit) name:UIApplicationWillResignActiveNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSString *)statusText
{
    return [effectiveLocalization() getPluralized:_forEveryone ? @"Chat.MessageRangeDeleted.ForBothSides" : @"Chat.MessageRangeDeleted.ForMe" count:_dayCount];
}

- (void)commitAfterDelay:(NSTimeInterval)delay
{
    TGDispatchAfter(delay, dispatch_get_main_queue(), ^
    {
        [self commit];
    });
}

- (bool)cancel
{
    if (_finished)
        return false;
    _finished = true;
    return true;
}

- (void)commit
{
    if (_finished)
        return;
    _finished = true;
    _hiddenMessages = nil;
    
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:_peerId];
    if (inputPeer == nil)
        return;
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] initWithDictionary:@{
        @"peer": inputPeer,
        @"max_id": @(INT32_MAX - 1),
        @"min_date": @(_minTimestamp),
        @"max_date": @(_maxTimestamp)
    }];
    parameters[_forEveryone ? @"revoke" : @"just_clear"] = @true;
    [[TGMessageRangeDeletion requestWithParameters:parameters] startWithNext:nil];
    
    [self removeLocalMessages];
}

- (void)removeLocalMessages
{
    int64_t peerId = _peerId;
    int32_t minTimestamp = _minTimestamp;
    int32_t maxTimestamp = _maxTimestamp;
    [TGDatabaseInstance() dispatchOnDatabaseThread:^
    {
        NSArray *messageIds = [TGDatabaseInstance() remoteMessageIdsForPeerId:peerId sinceDate:minTimestamp beforeDate:maxTimestamp];
        if (messageIds.count != 0)
            [TGDatabaseInstance() transactionRemoveMessages:@{@(peerId): messageIds} updateConversationDatas:nil];
    } synchronous:false];
}

+ (SSignal *)requestWithParameters:(NSDictionary *)parameters
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.deleteHistory" parameters:parameters] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return [SSignal complete];
        [[TGTelegramNetworking instance] updatePts:[result int32Field:@"pts"] ptsCount:[result int32Field:@"pts_count"] seq:0];
        return [result int32Field:@"offset"] > 0 ? [self requestWithParameters:parameters] : [SSignal complete];
    }];
}

@end
