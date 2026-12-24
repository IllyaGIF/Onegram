#import <Foundation/Foundation.h>

@class TGCallVideoView;

typedef NS_ENUM(int32_t, TGGroupCallConnectionMode) {
    TGGroupCallConnectionModeNone = 0,
    TGGroupCallConnectionModeRtc = 1,
    TGGroupCallConnectionModeBroadcast = 2
};

typedef NS_ENUM(int32_t, TGGroupCallBroadcastPartStatus) {
    TGGroupCallBroadcastPartStatusSuccess = 0,
    TGGroupCallBroadcastPartStatusNotReady = 1,
    TGGroupCallBroadcastPartStatusResyncNeeded = 2,
    TGGroupCallBroadcastPartStatusRejoinNeeded = 3
};

typedef NS_ENUM(int32_t, TGGroupCallVideoQuality) {
    TGGroupCallVideoQualityNone = 0,
    TGGroupCallVideoQualityThumbnail = 1,
    TGGroupCallVideoQualityMedium = 2,
    TGGroupCallVideoQualityFull = 3
};

@interface TGGroupCallAudioLevel : NSObject

@property (nonatomic, readonly) uint32_t ssrc;
@property (nonatomic, readonly) float level;
@property (nonatomic, readonly) bool hasVoice;

- (instancetype)initWithSsrc:(uint32_t)ssrc level:(float)level hasVoice:(bool)hasVoice;

@end

@interface TGGroupCallVideoChannelRequest : NSObject

@property (nonatomic, strong, readonly) NSString *endpointId;
@property (nonatomic, strong, readonly) NSArray *sourceGroups;
@property (nonatomic, readonly) TGGroupCallVideoQuality minQuality;
@property (nonatomic, readonly) TGGroupCallVideoQuality maxQuality;

- (instancetype)initWithEndpointId:(NSString *)endpointId sourceGroups:(NSArray *)sourceGroups minQuality:(TGGroupCallVideoQuality)minQuality maxQuality:(TGGroupCallVideoQuality)maxQuality;

@end

@interface TGGroupCallContext : NSObject

@property (nonatomic, copy) void (^networkStateChanged)(bool isConnected, bool isTransitioningFromBroadcastToRtc);
@property (nonatomic, copy) void (^audioLevelsUpdated)(NSArray *levels);
@property (nonatomic, copy) void (^broadcastPartRequested)(int64_t timestampMilliseconds, int64_t durationMilliseconds);
@property (nonatomic, copy) void (^currentTimeRequested)(void);
@property (nonatomic, copy) void (^rejoinNeeded)(void);

+ (bool)supportsVideo;

- (void)emitJoinPayload:(void (^)(NSString *payload, uint32_t ssrc))completion;
- (void)setJoinResponsePayload:(NSString *)payload;
- (void)setConnectionMode:(TGGroupCallConnectionMode)mode keepBroadcastConnectedIfWasEnabled:(bool)keepBroadcastConnectedIfWasEnabled;
- (void)setIsMuted:(bool)isMuted;
- (void)setVolume:(double)volume forSsrc:(uint32_t)ssrc;
- (void)setRequestedVideoChannels:(NSArray *)channels;
- (void)setVideoView:(TGCallVideoView *)videoView forEndpointId:(NSString *)endpointId;
- (void)handleCurrentTime:(int64_t)timestampMilliseconds;
- (void)handleBroadcastPartWithTimestamp:(int64_t)timestampMilliseconds status:(TGGroupCallBroadcastPartStatus)status data:(NSData *)data;
- (void)stop;

@end
