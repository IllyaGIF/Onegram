#import "OGExtensionAccount.h"
#import "OGExtensionPeer.h"

#import "../OnegramRuntime/OGApplicationGroup.h"
#import "../OnegramRuntime/OGKeychainTransfer.h"
#import "../OnegramRuntime/OGPeerSnapshot.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTApiEnvironment.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTDatacenterAuthInfo.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTEncryption.h"

static const NSUInteger OGExtensionInitializationVectorLength = 32;
static const NSUInteger OGExtensionKeyLength = 32;

static NSDictionary *OGExtensionUnarchivedDictionary(NSData *data)
{
    if (data.length == 0)
        return nil;
    @try
    {
        id value = [NSKeyedUnarchiver unarchiveObjectWithData:data];
        return [value isKindOfClass:[NSDictionary class]] ? value : nil;
    }
    @catch (NSException *exception)
    {
        NSLog(@"Onegram extension authorization is unreadable: %@", exception.name);
        return nil;
    }
}

static MTApiEnvironment *OGExtensionApiEnvironment(NSDictionary *description, NSDictionary *transport)
{
    if (![description[@"apiId"] isKindOfClass:[NSNumber class]] || ![description[@"layer"] isKindOfClass:[NSNumber class]] || ![description[@"appVersion"] isKindOfClass:[NSString class]] || ![description[@"langPack"] isKindOfClass:[NSString class]] || ![description[@"systemLangCode"] isKindOfClass:[NSString class]])
        return nil;
    MTApiEnvironment *environment = [[MTApiEnvironment alloc] init];
    environment.apiId = [description[@"apiId"] intValue];
    environment.appVersion = description[@"appVersion"];
    environment.layer = description[@"layer"];
    environment.langPack = description[@"langPack"];
    environment.disableUpdates = true;
    environment = [[environment withUpdatedLangPackCode:description[@"langPackCode"]] withUpdatedSystemLangCode:description[@"systemLangCode"]];

    if (transport[OGExtensionTransportWebSocketDomainsKey] != nil)
        return [environment withUpdatedOnegramWebSocketEnabled:true];
    NSDictionary *proxy = transport[OGExtensionTransportProxyKey];
    if (proxy == nil)
        return environment;
    return [environment withUpdatedSocksProxySettings:[[MTSocksProxySettings alloc] initWithIp:proxy[@"ip"] port:(uint16_t)[proxy[@"port"] intValue] username:proxy[@"username"] password:proxy[@"password"] secret:proxy[@"secret"]]];
}

@implementation OGExtensionAccount

- (instancetype)initWithDescription:(NSDictionary *)description
{
    self = [super init];
    if (self != nil)
    {
        NSDictionary *transport = description[@"transport"];
        _userId = [description[@"clientUserId"] longLongValue];
        _datacenterId = [description[@"datacenterId"] integerValue];
        _isTestingEnvironment = [description[@"isTesting"] boolValue];
        _requiresTunnel = [transport[OGExtensionTransportTunnelKey] boolValue];
        _webSocketDomains = transport[OGExtensionTransportWebSocketDomainsKey];
        _authInfo = description[@"authInfo"];
        _addressSets = description[@"addressSets"];
        _apiEnvironment = OGExtensionApiEnvironment(description[@"apiEnvironment"], transport);
        if (_userId == 0 || _datacenterId == 0 || _authInfo.authKey.length == 0 || _apiEnvironment == nil)
            return nil;

        NSDictionary *snapshot = OGPeerSnapshotLoad(_authInfo.authKey);
        bool isCurrent = [snapshot[OGPeerSnapshotUserKey] longLongValue] == _userId;
        _dialogs = isCurrent ? [OGExtensionPeer peersFromSnapshotEntries:snapshot[OGPeerSnapshotDialogsKey]] : @[];
        _contacts = isCurrent ? [OGExtensionPeer peersFromSnapshotEntries:snapshot[OGPeerSnapshotContactsKey]] : @[];
    }
    return self;
}

- (OGExtensionPeer *)userWithId:(int64_t)userId
{
    for (NSArray *peers in @[_contacts, _dialogs])
    {
        for (OGExtensionPeer *peer in peers)
        {
            if (peer.isUser && peer.peerId == userId)
                return peer;
        }
    }
    return nil;
}

@end

@implementation OGExtensionAuthorization
{
    NSDictionary *_record;
}

+ (instancetype)storedAuthorization
{
    NSString *group = OGApplicationGroupIdentifier();
    if (group == nil)
        return nil;
    NSDictionary *record = OGExtensionUnarchivedDictionary(OGKeychainTransferRead(OGKeychainTransferQuery(OGExtensionKeychainService, group)));
    if (![record[@"data"] isKindOfClass:[NSData class]])
        return nil;
    OGExtensionAuthorization *authorization = [[self alloc] init];
    authorization->_record = record;
    return authorization;
}

- (bool)isProtected
{
    return [_record[@"protected"] boolValue];
}

- (bool)usesSimplePasscode
{
    return [_record[@"simple"] boolValue];
}

- (NSData *)contentWithPasscode:(NSString *)passcode
{
    NSData *data = _record[@"data"];
    if (!self.isProtected)
        return data;
    NSData *initializationVector = _record[@"iv"];
    NSData *salt = _record[@"salt"];
    if (passcode.length == 0 || initializationVector.length != OGExtensionInitializationVectorLength || data.length == 0 || data.length % 16 != 0)
        return nil;
    NSData *key = MTPBKDF2HMACSHA256([passcode dataUsingEncoding:NSUTF8StringEncoding], salt, [_record[@"rounds"] intValue], OGExtensionKeyLength);
    NSData *decrypted = key == nil ? nil : MTAesDecrypt(data, key, initializationVector);
    int32_t length = 0;
    if (decrypted.length < sizeof(length))
        return nil;
    [decrypted getBytes:&length length:sizeof(length)];
    if (length <= 0 || (NSUInteger)length > decrypted.length - sizeof(length))
        return nil;
    NSData *content = [decrypted subdataWithRange:NSMakeRange(sizeof(length), (NSUInteger)length)];
    return [MTSha1(content) isEqualToData:_record[@"checksum"]] ? content : nil;
}

- (OGExtensionAccount *)accountWithPasscode:(NSString *)passcode
{
    NSDictionary *description = OGExtensionUnarchivedDictionary([self contentWithPasscode:passcode]);
    return description == nil ? nil : [[OGExtensionAccount alloc] initWithDescription:description];
}

@end
