#import "TGCallConnectionDescription.h"

@implementation TGCallConnectionDescription

- (instancetype)initWithIdentifier:(int64_t)identifier
                              ipv4:(NSString *)ipv4
                              ipv6:(NSString *)ipv6
                              port:(int32_t)port
                           peerTag:(NSData *)peerTag
{
    return [self initWithIdentifier:identifier flags:0 ipv4:ipv4 ipv6:ipv6 port:port peerTag:peerTag];
}

- (instancetype)initWithIdentifier:(int64_t)identifier
                             flags:(int32_t)flags
                              ipv4:(NSString *)ipv4
                              ipv6:(NSString *)ipv6
                              port:(int32_t)port
                           peerTag:(NSData *)peerTag
{
    self = [super init];
    if (self != nil)
    {
        _identifier = identifier;
        _isTcp = (flags & 1) != 0;
        _ipv4 = ipv4 ?: @"";
        _ipv6 = ipv6 ?: @"";
        _port = port;
        _peerTag = peerTag;
    }
    return self;
}

@end


@implementation TGCallWebrtcEndpointDescription

- (instancetype)initWithIdentifier:(int64_t)identifier
                             flags:(int32_t)flags
                              ipv4:(NSString *)ipv4
                              ipv6:(NSString *)ipv6
                              port:(int32_t)port
                          username:(NSString *)username
                          password:(NSString *)password
{
    self = [super init];
    if (self != nil)
    {
        _identifier = identifier;
        _flags = flags;
        _stun = (flags & 2) != 0;
        _turn = (flags & 1) != 0;
        _ipv4 = ipv4 ?: @"";
        _ipv6 = ipv6 ?: @"";
        _port = port;
        _username = username != nil ? username : @"";
        _password = password != nil ? password : @"";
    }
    return self;
}

@end


@implementation TGCallTransportProfile

- (instancetype)initWithDefaultConnection:(TGCallConnectionDescription *)defaultConnection
                   alternativeConnections:(NSArray *)alternativeConnections
{
    return [self initWithDefaultConnection:defaultConnection
                    alternativeConnections:alternativeConnections
                         webrtcConnections:nil
                          customParameters:nil
                                  minLayer:0
                                  maxLayer:0
                           libraryVersions:nil];
}

- (instancetype)initWithDefaultConnection:(TGCallConnectionDescription *)defaultConnection
                   alternativeConnections:(NSArray *)alternativeConnections
                        webrtcConnections:(NSArray *)webrtcConnections
                         customParameters:(NSString *)customParameters
                                 minLayer:(int32_t)minLayer
                                 maxLayer:(int32_t)maxLayer
                          libraryVersions:(NSArray *)libraryVersions
{
    self = [super init];
    if (self != nil)
    {
        _defaultConnection = defaultConnection;
        _alternativeConnections = alternativeConnections != nil ? alternativeConnections : [NSArray array];
        _webrtcConnections = webrtcConnections != nil ? webrtcConnections : [NSArray array];
        _customParameters = customParameters.length != 0 ? [customParameters copy] : @"";
        _minLayer = minLayer;
        _maxLayer = maxLayer;
        _libraryVersions = libraryVersions ?: @[];
    }
    return self;
}

@end


@implementation TGCallConnection

- (instancetype)initWithKey:(NSData *)key
                    keyHash:(NSData *)keyHash
          defaultConnection:(TGCallConnectionDescription *)defaultConnection
     alternativeConnections:(NSArray *)alternativeConnections
{
    TGCallTransportProfile *profile = [[TGCallTransportProfile alloc] initWithDefaultConnection:defaultConnection alternativeConnections:alternativeConnections];
    return [self initWithKey:key keyHash:keyHash transport:profile];
}

- (instancetype)initWithKey:(NSData *)key
                    keyHash:(NSData *)keyHash
                  transport:(TGCallTransportProfile *)transport
{
    self = [super init];
    if (self != nil)
    {
        _key = key;
        _keyHash = keyHash;
        _transport = transport;
    }
    return self;
}

- (TGCallConnectionDescription *)defaultConnection
{
    return _transport.defaultConnection;
}

- (NSArray *)alternativeConnections
{
    return _transport.alternativeConnections;
}

- (NSArray *)webrtcConnections
{
    return _transport.webrtcConnections;
}

- (NSString *)customParameters
{
    return _transport.customParameters;
}

- (int32_t)minLayer
{
    return _transport.minLayer;
}

- (int32_t)maxLayer
{
    return _transport.maxLayer;
}

- (NSArray *)libraryVersions
{
    return _transport.libraryVersions;
}

@end