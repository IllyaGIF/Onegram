#import "OGCoreSupport.h"

typedef NS_ENUM(NSInteger, OGOnegramCoreMode) {
    OGOnegramCoreModeNone,
    OGOnegramCoreModeWebSocket,
    OGOnegramCoreModeWARP,
    OGOnegramCoreModeVLESS,
    OGOnegramCoreModeTor
};

typedef NS_ENUM(NSInteger, OGOnegramCoreState) {
    OGOnegramCoreStateDisabled,
    OGOnegramCoreStateConnecting,
    OGOnegramCoreStateConnected,
    OGOnegramCoreStateFailed
};

typedef struct {
    NSUInteger session;
    NSUInteger attempt;
    NSTimeInterval duration;
    NSTimeInterval sampleTime;
    uint64_t incoming;
    uint64_t outgoing;
    NSUInteger latency;
    BOOL offline;
    BOOL waiting;
    BOOL mobile;
} OGWarpMetrics;

static inline BOOL OGCoreHasMetrics(OGOnegramCoreMode mode)
{
    return mode == OGOnegramCoreModeWARP || mode == OGOnegramCoreModeTor;
}

static inline BOOL OGCoreUsesSOCKS(OGOnegramCoreMode mode)
{
    return OGCoreHasMetrics(mode) || mode == OGOnegramCoreModeVLESS;
}

extern NSString * const OGOnegramCoreDidChangeNotification;

@class AWGTunnel;

@interface OGOnegramCore : NSObject
- (AWGTunnel *)mediaTunnelWithCancellation:(BOOL (^)(void))cancelled error:(NSError **)error;
+ (OGOnegramCore *)sharedCore;
@property (nonatomic, readonly) OGOnegramCoreMode mode;
@property (nonatomic, readonly) OGOnegramCoreMode preferredMode;
@property (nonatomic, readonly) OGOnegramCoreState state;
@property (nonatomic, readonly) uint16_t socksPort;
@property (nonatomic, readonly) uint16_t datagramProxyPort;
@property (nonatomic, readonly) uint16_t streamProxyPort;
@property (nonatomic, readonly) NSError *lastError;
- (void)setMode:(OGOnegramCoreMode)mode;
- (void)setPreferredMode:(OGOnegramCoreMode)mode;
@property (nonatomic, readonly) NSUInteger torProgress;
@property (nonatomic, readonly) NSString *torRoute;
@property (nonatomic, readonly) NSString *torPhase;
- (NSArray *)torCircuits;
- (BOOL)torNewIdentity;
- (OGWarpMetrics)connectionMetrics;
- (OGWarpMetrics)warpMetrics;
+ (NSDictionary *)warpIdentities;
+ (BOOL)restoreWarpIdentities:(NSDictionary *)identities error:(NSError **)error;
- (void)reconnect;
- (void)webSocketConnectionOpened:(id)connection;
- (void)webSocketConnectionClosed:(id)connection;
- (void)webSocketUnavailableWithError:(NSError *)error;
@end
