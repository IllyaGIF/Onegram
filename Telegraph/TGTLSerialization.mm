/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGTLSerialization.h"
#import "OGNotificationProbe.h"

#import "TL/TLMetaScheme.h"
#import "TLMetaClassStore.h"
#import "TLMetaSchemeData.h"

#import "TLMessageContainer.h"
#import "TLFutureSalts.h"
#import "TLRpcResult.h"

#import "NSInputStream+TL.h"
#import "NSOutputStream+TL.h"

#import "../submodules/MtProtoKit/MTProtoKit/MTDatacenterAddress.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTDatacenterSaltInfo.h"

#import "TLMsgsAck$msgs_ack_manual.h"

#import "TLDcOption$modernDcOption.h"
#import "TGIOS6MessageViewsRpc.h"
#import "TGTLDynamic.h"
#import "TGTelegraph.h"
#import "TLPeer.h"
#import "TLInputPeer.h"
#import "TLUpdate.h"

#import "../OnegramRuntime/OGPluginAvailability.h"
#if OG_PLUGINS_AVAILABLE
#import "../OnegramPlugins/OGPluginHooks.h"
#import "../OnegramPlugins/OGPluginDroppedMessage.h"
#endif

@interface TGTLSerialization ()

@end

static void OGCompatLogTLParseError(id error)
{
    if ([error isKindOfClass:[NSError class]])
    {
        NSError *failure = error;
        NSString *domain = failure.domain ?: @"TL";
        long code = (long)failure.code;
        OGNotificationProbe(@"PARSER", @"tl_error domain=%@ code=%ld", domain, code);
        TGLog(@"TL parse error domain=%@ code=%ld description=%@", domain, code, failure.localizedDescription ?: @"");
        return;
    }

    NSString *className = NSStringFromClass([error class]);
    OGNotificationProbe(@"PARSER", @"tl_error class=%@", className);
    TGLog(@"TL parse error class=%@", className);
}

@implementation TGTLSerialization

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^
        {
            CFAbsoluteTime totalStart = CFAbsoluteTimeGetCurrent();
            CFAbsoluteTime phaseStart = totalStart;
            TLMetaClassStore::registerObjectClass([[TLMessageContainer$msg_container alloc] init]);
            TLMetaClassStore::registerObjectClass([[TLFutureSalts$future_salts alloc] init]);

            phaseStart = CFAbsoluteTimeGetCurrent();
            TLMetaClassStore::mergeSchemeTable(TLgetMetaSchemeTable());
        });
    }
    return self;
}

+ (NSData *)serializeMessage:(id)message
{
    NSOutputStream *os = [[NSOutputStream alloc] initToMemory];
    [os open];
    TLMetaClassStore::serializeObject(os, message, true);
    NSData *data = [os currentBytes];
    [os close];
    
    return data;
}

+ (id)parseObject:(NSData *)data
{
    NSInputStream *is = [[NSInputStream alloc] initWithData:data];
    [is open];
    
    bool readError = false;
    int32_t topSignature = [is readInt32:&readError];
    if (readError)
    {
        [is close];
        return nil;
    }
    
    __autoreleasing NSError *error = nil;
    id topObject = TLMetaClassStore::constructObject(is, topSignature, nil, nil, &error);
    if (error != nil)
        OGCompatLogTLParseError(error);
    
    [is close];
    
    return topObject;
}

static id TGPluginTLField(id object, NSString *field)
{
    if ([object isKindOfClass:[TGTLDynamicObject class]])
        return [(TGTLDynamicObject *)object field:field];
    if ([object respondsToSelector:NSSelectorFromString(field)])
        return [object valueForKey:field];
    return nil;
}

static bool TGPluginTLIsLoginPeer(id object, int64_t peerId)
{
    if ([object isKindOfClass:[NSNumber class]])
        return [object longLongValue] == peerId;
    if ([object isKindOfClass:[TLPeer$peerUser class]])
        return [(TLPeer$peerUser *)object user_id] == peerId;
    if ([object isKindOfClass:[TLInputPeer$inputPeerUser class]])
        return [(TLInputPeer$inputPeerUser *)object user_id] == peerId;
    if ([object isKindOfClass:[TGTLDynamicObject class]])
    {
        TGTLDynamicObject *peer = object;
        return ([peer isConstructor:@"peerUser"] || [peer isConstructor:@"inputPeerUser"]) &&
            [peer int64Field:@"user_id"] == peerId;
    }
    return false;
}

static bool TGPluginTLContainsProtectedObject(id object, int64_t peerId, NSUInteger depth)
{
    if (object == nil)
        return false;
    if (depth == 0)
        return true;

    if ([object isKindOfClass:[NSArray class]])
    {
        for (id element in (NSArray *)object)
        {
            if (TGPluginTLContainsProtectedObject(element, peerId, depth - 1))
                return true;
        }
        return false;
    }

    bool dynamic = [object isKindOfClass:[TGTLDynamicObject class]];
    NSString *name = dynamic ? [(TGTLDynamicObject *)object constructor] : NSStringFromClass([object class]);
    if ([object isKindOfClass:[TLUpdate$updateServiceNotificationMeta class]] ||
        [name hasPrefix:@"auth."] || [name hasPrefix:@"TLauth_"] || [name hasPrefix:@"TLRPCauth_"] ||
        [name hasPrefix:@"account.password"] || [name hasPrefix:@"TLaccount_Password"] ||
        [name hasSuffix:@"updateServiceNotification"])
        return true;

    for (NSString *field in @[@"user_id", @"from_id", @"to_id", @"peer_id", @"peer", @"senderPeerId", @"saved_peer_id"])
    {
        if (TGPluginTLIsLoginPeer(TGPluginTLField(object, field), peerId))
            return true;
    }

    for (NSString *field in @[@"update", @"updates", @"other_updates", @"new_messages", @"messages", @"message", @"fwd_from", @"reply_to"])
    {
        if (TGPluginTLContainsProtectedObject(TGPluginTLField(object, field), peerId, depth - 1))
            return true;
    }
    return false;
}

+ (bool)isPluginProtectedObject:(id)object
{
    int64_t peerId = TGTelegramServiceUserId;
    return TGPluginTLContainsProtectedObject(object, peerId, 16);
}

+ (bool)isPluginProtectedPayload:(NSData *)data
{
    return data.length != 0 && [self isPluginProtectedObject:[self parseObject:data]];
}

#if OG_PLUGINS_AVAILABLE
bool OGPluginPayloadIsProtected(NSData *data)
{
    return [TGTLSerialization isPluginProtectedPayload:data];
}
#endif

- (id)parseMessage:(NSData *)data
{
#if OG_PLUGINS_AVAILABLE
    if (OGPluginHooksWantsPayload(OGPluginHookKindUpdates, data))
    {
        id original = [TGTLSerialization parseObject:data];
        if (original == nil || [TGTLSerialization isPluginProtectedObject:original])
            return original;

        OGPluginHookOutcome *outcome = OGPluginHooksProcessUpdates(_pluginAccount, data);
        if (outcome.action == OGPluginHookActionCancel)
            return [OGPluginDroppedMessage droppedMessage];
        if (outcome.action == OGPluginHookActionReplace && outcome.data != nil)
        {
            id replacement = [TGTLSerialization parseObject:outcome.data];
            if (replacement != nil && ![TGTLSerialization isPluginProtectedObject:replacement])
                return replacement;
        }
        return original;
    }
#endif
    return [TGTLSerialization parseObject:data];
}

static NSArray *TGIOS6ReadObjectVector(NSInputStream *is, NSError **error)
{
    bool failed = false;
    int32_t vectorSignature = [is readInt32:&failed];
    if (failed || vectorSignature != (int32_t)0x1cb5c415)
    {
        if (error != NULL)
            *error = [NSError errorWithDomain:@"TGIOS6Discussion" code:1 userInfo:@{NSLocalizedDescriptionKey: @"Invalid TL vector"}];
        return nil;
    }

    int32_t count = [is readInt32:&failed];
    if (failed || count < 0 || count > 100000)
    {
        if (error != NULL)
            *error = [NSError errorWithDomain:@"TGIOS6Discussion" code:2 userInfo:@{NSLocalizedDescriptionKey: @"Invalid TL vector count"}];
        return nil;
    }

    NSMutableArray *objects = [[NSMutableArray alloc] initWithCapacity:(NSUInteger)count];
    for (int32_t i = 0; i < count; i++)
    {
        int32_t signature = [is readInt32:&failed];
        if (failed)
            break;

        id object = TLMetaClassStore::constructObject(is, signature, nil, nil, error);
        if (error != NULL && *error != nil)
            return nil;
        if (object != nil)
            [objects addObject:object];
    }

    if (failed)
    {
        if (error != NULL)
            *error = [NSError errorWithDomain:@"TGIOS6Discussion" code:3 userInfo:@{NSLocalizedDescriptionKey: @"Unexpected end of TL vector"}];
        return nil;
    }
    return objects;
}

static NSDictionary *TGIOS6ParseDiscussionMessage(NSInputStream *is, int32_t topSignature, NSError **error)
{
    if (topSignature != (int32_t)0xa6341782)
        return nil;

    bool failed = false;
    int32_t flags = [is readInt32:&failed];
    if (failed)
        return nil;

    NSArray *messages = TGIOS6ReadObjectVector(is, error);
    if (messages == nil)
        return nil;

    int32_t maxId = 0;
    int32_t readInboxMaxId = 0;
    int32_t readOutboxMaxId = 0;
    if (flags & (1 << 0))
        maxId = [is readInt32:&failed];
    if (flags & (1 << 1))
        readInboxMaxId = [is readInt32:&failed];
    if (flags & (1 << 2))
        readOutboxMaxId = [is readInt32:&failed];
    int32_t unreadCount = [is readInt32:&failed];
    if (failed)
        return nil;

    NSArray *chats = TGIOS6ReadObjectVector(is, error);
    if (chats == nil)
        return nil;
    NSArray *users = TGIOS6ReadObjectVector(is, error);
    if (users == nil)
        return nil;


    return @{
        @"messages": messages,
        @"chats": chats,
        @"users": users,
        @"maxId": @(maxId),
        @"readInboxMaxId": @(readInboxMaxId),
        @"readOutboxMaxId": @(readOutboxMaxId),
        @"unreadCount": @(unreadCount)
    };
}

+ (id)parseResponse:(NSData *)data request:(TLMetaRpc *)request
{
    NSInputStream *is = [[NSInputStream alloc] initWithData:data];
    [is open];
    
    bool readError = false;
    int32_t topSignature = [is readInt32:&readError];
    if (readError)
    {
        [is close];
        return nil;
    }

    if ([request isKindOfClass:[TGTLDynamicRpc class]])
    {
        __autoreleasing NSError *dynamicError = nil;
        id result = [TGTLDynamicRpc parseResponseFromStream:is signature:topSignature request:(TGTLDynamicRpc *)request error:&dynamicError];
        if (dynamicError != nil)
        {
            TGLog(@"TLDYNAMIC %@ parse error: %@", ((TGTLDynamicRpc *)request).method, dynamicError.localizedDescription);
            result = nil;
        }
        [is close];
        return result;
    }

    if ([request isKindOfClass:[TGIOS6MessageViewsRpc class]])
    {
        __autoreleasing NSError *viewsError = nil;
        NSDictionary *views = [TGIOS6MessageViewsRpc parseResponseFromStream:is signature:topSignature error:&viewsError];
        if (viewsError != nil)
            OGCompatLogTLParseError(viewsError);
        [is close];
        return views;
    }

    if ([NSStringFromClass([request class]) isEqualToString:@"TGIOS6GetDiscussionMessageRpc"])
    {
        __autoreleasing NSError *discussionError = nil;
        NSDictionary *discussion = TGIOS6ParseDiscussionMessage(is, topSignature, &discussionError);
        if (discussion != nil)
        {
            [is close];
            return discussion;
        }
        if (discussionError != nil)
        {
            OGCompatLogTLParseError(discussionError);
            NSLog(@"COMMENTS discussion.parse.error top=0x%08x description=%@", topSignature, discussionError.localizedDescription ?: @"");
            [is close];
            return nil;
        }
    }
    
    __autoreleasing NSError *error = nil;
    TLSerializationContext *context = [[TLSerializationContext alloc] init];
    context.impliedSignature = request.impliedResponseSignature;
    id topObject = nil;
    {
        topObject = TLMetaClassStore::constructObject(is, topSignature, nil, context, &error);
    }
    if (error != nil)
    {
        OGCompatLogTLParseError(error);
    }
    
    [is close];
    
    return topObject;
}

+ (NSArray *)parseProfileSavedMusicResponse:(NSData *)data
{
    if (data.length < 8)
        return nil;

    NSInputStream *is = [[NSInputStream alloc] initWithData:data];
    [is open];

    bool failed = false;
    int32_t signature = [is readInt32:&failed];
    if (failed)
    {
        [is close];
        return nil;
    }

    if (signature == (int32_t)0xe3878aa4)
    {
        int32_t count = [is readInt32:&failed];
        [is close];
        return failed ? nil : @[];
    }

    if (signature != (int32_t)0x34a2f297)
    {
        [is close];
        TGLog(@"PROFILEMUSIC unexpected response=0x%08x bytes=%lu", signature, (unsigned long)data.length);
        return nil;
    }

    int32_t totalCount = [is readInt32:&failed];
    int32_t vectorSignature = [is readInt32:&failed];
    int32_t vectorCount = [is readInt32:&failed];
    if (failed || vectorSignature != TL_UNIVERSAL_VECTOR_CONSTRUCTOR || vectorCount < 0 || vectorCount > 10000)
    {
        [is close];
        TGLog(@"PROFILEMUSIC invalid vector sig=0x%08x count=%d total=%d", vectorSignature, vectorCount, totalCount);
        return nil;
    }

    NSMutableArray *documents = [[NSMutableArray alloc] initWithCapacity:(NSUInteger)vectorCount];
    for (int32_t i = 0; i < vectorCount; i++)
    {
        int32_t documentSignature = [is readInt32:&failed];
        if (failed)
            break;

        __autoreleasing NSError *error = nil;
        id document = TLMetaClassStore::constructObject(is, documentSignature, nil, nil, &error);
        if (document == nil || error != nil)
        {
            if (error != nil)
                OGCompatLogTLParseError(error);
            TGLog(@"PROFILEMUSIC document parse failed index=%d sig=0x%08x", i, documentSignature);
            failed = true;
            break;
        }

        if ([document isKindOfClass:[TLDocument class]])
            [documents addObject:document];
    }

    [is close];

    if (failed)
        return nil;

    return documents;
}

- (MTExportAuthorizationResponseParser)exportAuthorization:(int32_t)datacenterId data:(__autoreleasing NSData **)data
{
    TLRPCauth_exportAuthorization$auth_exportAuthorization *exportAuthorization = [[TLRPCauth_exportAuthorization$auth_exportAuthorization alloc] init];
    exportAuthorization.dc_id = datacenterId;
    
    if (data)
        *data = [TGTLSerialization serializeMessage:exportAuthorization];
    
    return ^id (NSData *response)
    {
        NSInputStream *is = [[NSInputStream alloc] initWithData:response];
        [is open];
        bool failed = false;
        int32_t signature = [is readInt32:&failed];
        if (!failed && signature == (int32_t)0xb434e2b8)
        {
            int64_t authorizationId = [is readInt64:&failed];
            NSData *authorizationBytes = failed ? nil : [is readBytes:&failed];
            [is close];
            if (!failed && authorizationBytes != nil)
            {
                TGLog(@"AUTH exportedAuthorization modern id=%lld bytes=%d", authorizationId, (int)authorizationBytes.length);
                return [[MTExportedAuthorizationData alloc] initWithAuthorizationBytes:authorizationBytes authorizationId:authorizationId];
            }
            TGLog(@"AUTH exportedAuthorization modern parse failed");
            return nil;
        }
        [is close];
        
        id result = [self parseMessage:response];
        if ([result isKindOfClass:[TLauth_ExportedAuthorization class]])
        {
            return [[MTExportedAuthorizationData alloc] initWithAuthorizationBytes:((TLauth_ExportedAuthorization *)result).bytes authorizationId:((TLauth_ExportedAuthorization *)result).n_id];
        }
        return nil;
    };
}

- (NSData *)importAuthorization:(int64_t)authId bytes:(NSData *)bytes
{
    NSOutputStream *os = [[NSOutputStream alloc] initToMemory];
    [os open];
    [os writeInt32:(int32_t)0xa57a7dad];
    [os writeInt64:authId];
    [os writeBytes:bytes ?: [NSData data]];
    NSData *result = [os currentBytes];
    [os close];
    TGLog(@"AUTH importAuthorization modern id=%lld bytes=%d", authId, (int)bytes.length);
    return result;
}

- (MTRequestDatacenterAddressListParser)requestDatacenterAddressWithData:(__autoreleasing NSData **)data
{
    NSData *getConfigData = [TGTLSerialization serializeMessage:[[TLRPChelp_getConfig$help_getConfig alloc] init]];
    if (data)
        *data = getConfigData;
    
    return ^MTDatacenterAddressListData *(NSData *response)
    {
        id result = [self parseMessage:response];
        if ([result isKindOfClass:[TLConfig class]])
        {
            NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
            
            for (TLDcOption$modernDcOption *dcOption in ((TLConfig *)result).dc_options)
            {
                NSMutableArray *array = dict[@(dcOption.n_id)];
                if (array == nil) {
                    array = [[NSMutableArray alloc] init];
                    dict[@(dcOption.n_id)] = array;
                }
                
                MTDatacenterAddress *address = [[MTDatacenterAddress alloc] initWithIp:dcOption.ip_address port:(uint16_t)dcOption.port preferForMedia:dcOption.flags & (1 << 1) restrictToTcp:dcOption.flags & (1 << 2) cdn:dcOption.flags & (1 << 3)  preferForProxy:dcOption.flags & (1 << 4) secret:dcOption.secret];
                [array addObject:address];
            }
            
            return [[MTDatacenterAddressListData alloc] initWithAddressList:dict];
        }
        return nil;
    };
}

- (MTRequestNoopParser)requestNoop:(__autoreleasing NSData **)data
{
    NSData *testData = [TGTLSerialization serializeMessage:[[TLRPChelp_getNearestDc$help_getNearestDc alloc] init]];
    if (data)
        *data = testData;
    
    return ^id (NSData *response)
    {
        __unused id result = [self parseMessage:response];
        return @(result != nil);
    };
}

- (NSUInteger)currentLayer
{
    return 233;
}

@end
