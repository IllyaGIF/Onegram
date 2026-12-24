#import "TGGroupCallContext.h"

#import "TGCallVideoNative.h"
#import "TGGroupCallModels.h"

#import "../OnegramRuntime/OGDeviceTier.h"
#import "../OnegramCore/OGOnegramCore.h"

#include "../thirdparty/TgVoipWebrtcIOS6/include/legacy/polyfill.h"
#include "../thirdparty/TgVoipWebrtcIOS6/src/tgcalls/group/Ios6GroupInstance.h"
#include "../thirdparty/TgVoipWebrtcIOS6/src/tgcalls/media/VideoFrame.h"

#include <memory>
#include <string>
#include <vector>

@implementation TGGroupCallAudioLevel

- (instancetype)initWithSsrc:(uint32_t)ssrc level:(float)level hasVoice:(bool)hasVoice
{
    self = [super init];
    if (self != nil)
    {
        _ssrc = ssrc;
        _level = level;
        _hasVoice = hasVoice;
    }
    return self;
}

@end

@implementation TGGroupCallVideoChannelRequest

- (instancetype)initWithEndpointId:(NSString *)endpointId sourceGroups:(NSArray *)sourceGroups minQuality:(TGGroupCallVideoQuality)minQuality maxQuality:(TGGroupCallVideoQuality)maxQuality
{
    self = [super init];
    if (self != nil)
    {
        _endpointId = endpointId;
        _sourceGroups = sourceGroups;
        _minQuality = minQuality;
        _maxQuality = maxQuality;
    }
    return self;
}

@end

@interface TGGroupCallContextEventRelay : NSObject

@property (nonatomic, weak) TGGroupCallContext *context;

@end

@implementation TGGroupCallContextEventRelay

@end

@interface TGGroupCallContext ()
{
    std::shared_ptr<tgcalls::group::Ios6GroupInstance> _instance;
    TGGroupCallContextEventRelay *_relay;
}

@end

static tgcalls::group::GroupInstanceConfiguration TGGroupCallInstanceConfiguration()
{
    tgcalls::group::GroupInstanceConfiguration configuration;
    switch (OGDeviceTierCurrent())
    {
        case OGDeviceTierLow:
            configuration.audio.frameDurationMs = 60;
            configuration.audio.encoderComplexity = 1;
            configuration.audio.encoderBitrate = 24000;
            configuration.audio.maxDecodedSources = 3;
            break;
        case OGDeviceTierMedium:
            configuration.audio.frameDurationMs = 40;
            configuration.audio.encoderComplexity = 3;
            configuration.audio.encoderBitrate = 32000;
            configuration.audio.maxDecodedSources = 6;
            break;
        case OGDeviceTierHigh:
            configuration.audio.frameDurationMs = 20;
            configuration.audio.encoderComplexity = 5;
            configuration.audio.encoderBitrate = 32000;
            configuration.audio.maxDecodedSources = 12;
            break;
    }
    uint16_t proxyPort = [OGOnegramCore sharedCore].datagramProxyPort;
    if (proxyPort != 0)
    {
        configuration.proxy = std::make_shared<tgcalls::Proxy>();
        configuration.proxy->host = "127.0.0.1";
        configuration.proxy->port = proxyPort;
    }
    return configuration;
}

static void TGGroupCallContextOnMain(dispatch_block_t block)
{
    if ([NSThread isMainThread])
        block();
    else
        dispatch_async(dispatch_get_main_queue(), block);
}

@implementation TGGroupCallContext

+ (bool)supportsVideo
{
#if defined(ONEGRAM_ARMV6)
    return false;
#else
    return true;
#endif
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _relay = [[TGGroupCallContextEventRelay alloc] init];
        _relay.context = self;
        TGGroupCallContextEventRelay *relay = _relay;

        tgcalls::group::GroupInstanceCallbacks callbacks;
        callbacks.networkStateUpdated = [relay](bool isConnected, bool isTransitioningFromBroadcastToRtc)
        {
            TGGroupCallContextOnMain(^
            {
                TGGroupCallContext *context = relay.context;
                if (context.networkStateChanged != nil)
                    context.networkStateChanged(isConnected, isTransitioningFromBroadcastToRtc);
            });
        };
        callbacks.audioLevelsUpdated = [relay](const std::vector<tgcalls::group::GroupAudioLevel> &levels)
        {
            NSMutableArray *mappedLevels = [[NSMutableArray alloc] initWithCapacity:levels.size()];
            for (size_t i = 0; i < levels.size(); i++)
                [mappedLevels addObject:[[TGGroupCallAudioLevel alloc] initWithSsrc:levels[i].ssrc level:levels[i].level hasVoice:levels[i].voice]];
            TGGroupCallContextOnMain(^
            {
                TGGroupCallContext *context = relay.context;
                if (context.audioLevelsUpdated != nil)
                    context.audioLevelsUpdated(mappedLevels);
            });
        };
        callbacks.requestBroadcastPart = [relay](int64_t timestampMilliseconds, int64_t durationMilliseconds)
        {
            TGGroupCallContextOnMain(^
            {
                TGGroupCallContext *context = relay.context;
                if (context.broadcastPartRequested != nil)
                    context.broadcastPartRequested(timestampMilliseconds, durationMilliseconds);
            });
        };
        callbacks.requestCurrentTime = [relay]()
        {
            TGGroupCallContextOnMain(^
            {
                TGGroupCallContext *context = relay.context;
                if (context.currentTimeRequested != nil)
                    context.currentTimeRequested();
            });
        };
        callbacks.rejoinNeeded = [relay]()
        {
            TGGroupCallContextOnMain(^
            {
                TGGroupCallContext *context = relay.context;
                if (context.rejoinNeeded != nil)
                    context.rejoinNeeded();
            });
        };
        _instance = std::make_shared<tgcalls::group::Ios6GroupInstance>(TGGroupCallInstanceConfiguration(), callbacks);
    }
    return self;
}

- (void)dealloc
{
    [self stop];
}

- (void)emitJoinPayload:(void (^)(NSString *, uint32_t))completion
{
    if (!_instance)
        return;
    void (^completionBlock)(NSString *, uint32_t) = [completion copy];
    _instance->emitJoinPayload([completionBlock](uint32_t ssrc, const std::string &payload)
    {
        NSString *payloadString = [[NSString alloc] initWithBytes:payload.data() length:payload.size() encoding:NSUTF8StringEncoding];
        TGGroupCallContextOnMain(^
        {
            if (completionBlock != nil)
                completionBlock(payloadString, ssrc);
        });
    });
}

- (void)setJoinResponsePayload:(NSString *)payload
{
    if (!_instance || payload == nil)
        return;
    _instance->setJoinResponsePayload(std::string(payload.UTF8String));
}

- (void)setConnectionMode:(TGGroupCallConnectionMode)mode keepBroadcastConnectedIfWasEnabled:(bool)keepBroadcastConnectedIfWasEnabled
{
    if (!_instance)
        return;
    tgcalls::group::GroupConnectionMode mappedMode = tgcalls::group::GroupConnectionModeNone;
    if (mode == TGGroupCallConnectionModeRtc)
        mappedMode = tgcalls::group::GroupConnectionModeRtc;
    else if (mode == TGGroupCallConnectionModeBroadcast)
        mappedMode = tgcalls::group::GroupConnectionModeBroadcast;
    _instance->setConnectionMode(mappedMode, keepBroadcastConnectedIfWasEnabled);
}

- (void)setIsMuted:(bool)isMuted
{
    if (_instance)
        _instance->setIsMuted(isMuted);
}

- (void)setVolume:(double)volume forSsrc:(uint32_t)ssrc
{
    if (_instance)
        _instance->setVolume(ssrc, volume);
}

- (void)setRequestedVideoChannels:(NSArray *)channels
{
    if (!_instance)
        return;
    std::vector<tgcalls::group::GroupVideoChannelRequest> requests;
    for (TGGroupCallVideoChannelRequest *channel in channels)
    {
        tgcalls::group::GroupVideoChannelRequest request;
        request.endpointId = std::string(channel.endpointId.UTF8String);
        request.minQuality = (tgcalls::group::GroupVideoQuality)channel.minQuality;
        request.maxQuality = (tgcalls::group::GroupVideoQuality)channel.maxQuality;
        for (TGGroupCallSourceGroup *group in channel.sourceGroups)
        {
            tgcalls::GroupJoinPayloadVideoSourceGroup sourceGroup;
            sourceGroup.semantics = std::string(group.semantics.UTF8String);
            for (NSNumber *source in group.sources)
                sourceGroup.ssrcs.push_back((uint32_t)[source intValue]);
            request.ssrcGroups.push_back(sourceGroup);
        }
        requests.push_back(request);
    }
    _instance->setRequestedVideoChannels(requests);
}

- (void)setVideoView:(TGCallVideoView *)videoView forEndpointId:(NSString *)endpointId
{
    if (!_instance || endpointId == nil)
        return;
    std::shared_ptr<tgcalls::VideoFrameSink> sink;
    if (videoView != nil)
        sink = [videoView frameSink];
    _instance->setVideoSink(std::string(endpointId.UTF8String), sink);
}

- (void)handleCurrentTime:(int64_t)timestampMilliseconds
{
    if (_instance)
        _instance->handleBroadcastCurrentTime(timestampMilliseconds);
}

- (void)handleBroadcastPartWithTimestamp:(int64_t)timestampMilliseconds status:(TGGroupCallBroadcastPartStatus)status data:(NSData *)data
{
    if (!_instance)
        return;
    tgcalls::group::GroupBroadcastPart part;
    part.timestampMilliseconds = timestampMilliseconds;
    switch (status)
    {
        case TGGroupCallBroadcastPartStatusSuccess:
            part.status = tgcalls::group::GroupBroadcastPart::StatusSuccess;
            break;
        case TGGroupCallBroadcastPartStatusNotReady:
            part.status = tgcalls::group::GroupBroadcastPart::StatusNotReady;
            break;
        case TGGroupCallBroadcastPartStatusResyncNeeded:
            part.status = tgcalls::group::GroupBroadcastPart::StatusResyncNeeded;
            break;
        case TGGroupCallBroadcastPartStatusRejoinNeeded:
            part.status = tgcalls::group::GroupBroadcastPart::StatusRejoinNeeded;
            break;
    }
    if (data.length != 0)
    {
        const uint8_t *bytes = (const uint8_t *)data.bytes;
        part.data.assign(bytes, bytes + data.length);
    }
    _instance->handleBroadcastPart(part);
}

- (void)stop
{
    if (_instance)
    {
        _instance->stop();
        _instance.reset();
    }
}

@end
