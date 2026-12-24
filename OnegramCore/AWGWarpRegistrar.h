#import <Foundation/Foundation.h>

@class AWGConfig;
@class OGMASQUEIdentity;

extern NSString * const kAWGWarpErrorDomain;

typedef NS_ENUM(NSInteger, AWGWarpTransport) {
    AWGWarpTransportWireGuard = 0,
    AWGWarpTransportMASQUEHTTP3,
    AWGWarpTransportMASQUEHTTP2
};

@interface AWGWarpRegistrar : NSObject

+ (AWGConfig *)generateConfigWithError:(NSError **)error;
+ (AWGConfig *)generateConfigWithPrivateKey:(NSString *)privateKeyBase64 error:(NSError **)error;
+ (AWGConfig *)generateConfigWithPrivateKey:(NSString *)privateKeyBase64 socksPort:(uint16_t)socksPort error:(NSError **)error;
+ (AWGConfig *)generateConfigThroughSOCKS:(int (^)(NSError **error))openSocket error:(NSError **)error;
+ (OGMASQUEIdentity *)enrollMASQUEWithSocksPort:(uint16_t)socksPort
                                  socketOpener:(int (^)(NSError **error))openSocket
                                         error:(NSError **)error;

+ (NSString *)randomWarpEndpoint;
+ (NSArray *)warpPrefixes;
+ (void)applyWarpObfuscationProfile:(AWGConfig *)config;

@end

@interface AWGWarpEndpointPlan : NSObject

- (instancetype)initWithConfig:(AWGConfig *)config network:(NSString *)network family:(NSString *)family ipv6:(BOOL)ipv6;
- (NSString *)network;
- (AWGWarpTransport)upcomingTransport;
- (void)advanceTransport;
- (void)skipUnavailableTransport;
- (BOOL)transportResting:(AWGWarpTransport)transport;
- (NSArray *)wireGuardCandidates:(AWGConfig *)config count:(NSUInteger)count;
- (NSArray *)roamingCandidates:(AWGConfig *)current count:(NSUInteger)count;
- (void)noteRace:(NSArray *)candidates outcomes:(NSArray *)outcomes;
- (void)noteWorkingConfig:(AWGConfig *)config;
- (void)noteRoamFrom:(NSString *)previous to:(AWGConfig *)config;
- (void)noteCutConfig:(AWGConfig *)config;
- (NSDictionary *)chooseMASQUERoute:(NSArray *)hosts http3:(BOOL)http3;
- (void)noteMASQUERoute:(NSString *)route working:(BOOL)working cut:(BOOL)cut;
- (void)noteMASQUERouteFroze:(NSString *)route;

@end
