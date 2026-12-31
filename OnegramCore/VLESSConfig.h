#import "OGCoreSupport.h"
#import "VLESSTransport.h"
#import "OGCoreProxyCodec.h"

typedef NS_ENUM(NSInteger, VLProtocol) {
    VLProtocolVLESS = 0,
    VLProtocolTrojan,
    VLProtocolVMess,
    VLProtocolShadowsocks,
    VLProtocolSOCKS,
    VLProtocolHTTP,
    VLProtocolWireGuard,
    VLProtocolHysteria2,
    VLProtocolTUIC,
    VLProtocolAnyTLS
};

@class AWGConfig;

typedef NS_ENUM(NSInteger, VLSecurity) {
    VLSecurityNone = 0,   
    VLSecurityTLS,        
    VLSecurityReality,
    VLSecurityUnknown
};

typedef NS_ENUM(NSInteger, VLTransport) {
    VLTransportTCP = 0,
    VLTransportWS,        
    VLTransportXHTTP,
    VLTransportGRPC,
    VLTransportHTTPUpgrade,
    VLTransportUnknown
};

@interface VLESSConfig : NSObject

@property (nonatomic, copy)   NSString *name;      
@property (nonatomic, assign) VLProtocol protocol;
@property (nonatomic, copy)   NSString *host;
@property (nonatomic, assign) uint16_t  port;
@property (nonatomic, copy)   NSString *uuid;
@property (nonatomic, assign) VLSecurity security;
@property (nonatomic, assign) VLTransport transport;
@property (nonatomic, copy)   NSString *sni;        
@property (nonatomic, copy)   NSString *encryption;
@property (nonatomic, copy)   NSString *headerType;
@property (nonatomic, copy)   NSString *flow;       
@property (nonatomic, copy)   NSString *packetEncoding;
@property (nonatomic, copy)   NSString *path;       
@property (nonatomic, copy)   NSString *hostHeader; 
@property (nonatomic, copy)   NSString *publicKey;  
@property (nonatomic, copy)   NSString *shortID;    
@property (nonatomic, copy)   NSString *fingerprint;
@property (nonatomic, copy)   NSString *xrayVersion;
@property (nonatomic, copy)   NSArray  *alpn;
@property (nonatomic, assign) BOOL allowInsecure;
@property (nonatomic, copy)   NSString *serviceName;
@property (nonatomic, copy)   NSString *authority;
@property (nonatomic, copy)   NSString *grpcUserAgent;
@property (nonatomic, assign) NSInteger grpcIdleTimeout;
@property (nonatomic, assign) NSInteger grpcHealthCheckTimeout;
@property (nonatomic, assign) NSInteger grpcInitialWindowSize;
@property (nonatomic, assign) BOOL grpcPermitWithoutStream;
@property (nonatomic, copy)   NSString *mode;
@property (nonatomic, copy)   NSDictionary *extra;
@property (nonatomic, assign) BOOL extraInvalid;
@property (nonatomic, copy)   NSString *username;
@property (nonatomic, copy)   NSString *password;
@property (nonatomic, copy)   NSString *method;
@property (nonatomic, copy)   NSString *plugin;
@property (nonatomic, assign) NSInteger alterID;
@property (nonatomic, copy)   NSDictionary *wireGuard;
@property (nonatomic, copy)   NSString *obfsPassword;
@property (nonatomic, assign) NSInteger obfsPacketMinimum;
@property (nonatomic, assign) NSInteger obfsPacketMaximum;
@property (nonatomic, copy)   NSString *udpRelayMode;
@property (nonatomic, assign) BOOL hidesServerName;
@property (nonatomic, copy)   NSString *pinnedCertificate;
@property (nonatomic, copy)   NSString *hopPorts;
@property (nonatomic, assign) NSInteger hopInterval;
@property (nonatomic, assign) uint64_t uploadRate;
@property (nonatomic, assign) uint64_t downloadRate;
@property (nonatomic, assign) NSInteger earlyData;
@property (nonatomic, copy)   NSString *earlyDataHeader;
@property (nonatomic, assign) NSInteger heartbeatPeriod;
@property (nonatomic, copy)   NSString *identityLine;
@property (nonatomic, assign) BOOL udpOverTCP;
@property (nonatomic, assign) NSInteger shadowTLSVersion;
@property (nonatomic, copy)   NSString *shadowTLSHost;
@property (nonatomic, copy)   NSString *shadowTLSPassword;
@property (nonatomic, copy)   NSString *shadowTLSAddress;
@property (nonatomic, assign) uint16_t shadowTLSPort;

+ (instancetype)configFromURI:(NSString *)uri;

+ (NSArray *)linesFromText:(NSString *)text;
+ (NSArray *)linesFromText:(NSString *)text skipped:(NSString **)skipped;
+ (NSString *)line:(NSString *)line named:(NSString *)name;
+ (NSString *)identityOfLine:(NSString *)line;

- (BOOL)isSupported;
- (NSString *)unsupportedReason;

- (NSString *)summary;
- (NSString *)tags;

- (NSString *)connectionIdentity;
- (NSString *)carrierIdentity;
- (BOOL)usesDatagramCarrier;
- (BOOL)usesShadowTLS;
- (BOOL)usesHTTPTransport;
- (VLXHTTPMode)resolvedXHTTPMode;
- (VLESSConfig *)downloadConfig;
- (BOOL)fillTransportOptions:(VLTransportOptions *)options;
- (BOOL)fillCodecOptions:(OGProxyCodecOptions *)options;
- (BOOL)supportsDatagrams;
- (BOOL)usesVision;
- (BOOL)carriesConeDatagramsToPort:(uint16_t)port;
- (AWGConfig *)wireGuardConfig;
- (NSArray *)hopPortRanges;

@end
