#import <Foundation/Foundation.h>
#import "OGMASQUE.h"

@class AWGConfig;
@class AWGHandshake;
@class OGMASQUEIdentity;

typedef NS_ENUM(NSInteger, AWGTunnelState) {
    AWGTunnelStateIdle = 0,
    AWGTunnelStateConnecting,
    AWGTunnelStateConnected,
    AWGTunnelStateReconnecting,
    AWGTunnelStateFailed
};

@protocol AWGTunnelDelegate <NSObject>
@optional
- (void)tunnelDidChangeState:(AWGTunnelState)state;
- (void)tunnelDidFailWithError:(NSError *)error;
- (void)tunnel:(id)tunnel didRoamToConfig:(AWGConfig *)config;
@end

@protocol AWGRawPacketDelegate <NSObject>
- (void)awgDidReceiveRawPacket:(const uint8_t *)bytes length:(size_t)length;
@end

int awg_grow_sockbuf(int fd, int opt, int want);

typedef struct { const uint8_t *bytes; size_t length; } AWGRawPacket;

@interface AWGTunnel : NSObject

@property (nonatomic, readonly) AWGTunnelState state;
@property (nonatomic, readonly) uint16_t socksPort;
@property (nonatomic, assign) id<AWGTunnelDelegate> delegate;
@property (nonatomic, assign) id<AWGRawPacketDelegate> rawPacketDelegate;

@property (nonatomic, assign) uint16_t preferredSOCKSPort;
@property (nonatomic, assign) BOOL keepRadioAwake;
@property (nonatomic, assign) BOOL startsSOCKSListener;
- (void)handleSOCKSClient:(int)clientFd;
@property (nonatomic, readonly) NSTimeInterval handshakeAge;

@property (nonatomic, assign) unsigned int connectSeconds;
@property (nonatomic, assign) BOOL mobileNetwork;
@property (nonatomic, readonly) NSUInteger recentRttMilliseconds;
@property (nonatomic, readonly) BOOL waitingForReply;
- (void)getReceivedBytes:(uint64_t *)received sentBytes:(uint64_t *)sent;
@property (nonatomic, readonly) NSTimeInterval lastPayloadAt;
@property (nonatomic, readonly) NSTimeInterval lastDataAt;
@property (nonatomic, readonly) BOOL trafficConfirmed;
@property (nonatomic, readonly) uint64_t bytesSent;
@property (nonatomic, readonly) uint64_t bytesReceived;
@property (nonatomic, readonly) BOOL masqueIdentityRejected;
@property (nonatomic, readonly) AWGConfig *config;
@property (nonatomic, readonly) NSArray *raceOutcomes;
@property (nonatomic, readonly) BOOL pathCut;
@property (nonatomic, readonly) BOOL canRoam;
@property (nonatomic, copy) NSArray *(^roamingCandidates)(AWGConfig *current);

- (instancetype)initWithConfig:(AWGConfig *)config;
- (instancetype)initWithConfigs:(NSArray *)candidates;
- (instancetype)initWithMASQUEIdentity:(OGMASQUEIdentity *)identity transport:(OGMASQUETransport)transport;
- (instancetype)initWithMASQUEIdentity:(OGMASQUEIdentity *)identity transport:(OGMASQUETransport)transport host:(NSString *)host;
- (instancetype)initWithMASQUEIdentity:(OGMASQUEIdentity *)identity transport:(OGMASQUETransport)transport host:(NSString *)host port:(uint16_t)port;
- (instancetype)initWithMASQUEIdentity:(OGMASQUEIdentity *)identity transport:(OGMASQUETransport)transport host:(NSString *)host port:(uint16_t)port serverName:(NSString *)serverName;
- (BOOL)startWithError:(NSError **)error cancelled:(BOOL (^)(void))cancelled;
- (BOOL)startWithError:(NSError **)error;
- (void)stop;
- (void)rotateKeys;
- (BOOL)roam;
- (NSString *)resolveHostThroughTunnel:(NSString *)host;

- (void)adoptTransparentClient:(int)fd host:(NSString *)host port:(uint16_t)port;

- (void)adoptProxiedClient:(int)fd host:(NSString *)host port:(uint16_t)port
                   okReply:(NSData *)okReply failReply:(NSData *)failReply
               initialData:(NSData *)initialData;

- (void)relayProxiedClientInline:(int)fd host:(NSString *)host port:(uint16_t)port
                         okReply:(NSData *)okReply failReply:(NSData *)failReply
                     initialData:(NSData *)initialData;

- (void)relayClient:(int)clientFd host:(NSString *)host port:(uint16_t)port
            okReply:(NSData *)okReply failReply:(NSData *)failReply
        initialData:(NSData *)initialData;

- (NSData *)relayDNSQuery:(NSData *)query;

- (void)sendRawIPPacket:(const uint8_t *)bytes length:(size_t)length;
- (void)sendRawIPPackets:(const AWGRawPacket *)packets count:(size_t)count;

@property (nonatomic, assign) int utunFd;

- (void)bindToInterfaceIndex:(unsigned)index;

- (void)sendTunnelPacket:(NSData *)packet;
- (void)sendTunnelPacketBytes:(const uint8_t *)bytes length:(size_t)length;
- (void)deliverData:(NSData *)data toConnection:(uint32_t)connectionID;
- (void)deliverData:(NSData *)data toFd:(int)clientFd connectionID:(uint32_t)connectionID;

@end
