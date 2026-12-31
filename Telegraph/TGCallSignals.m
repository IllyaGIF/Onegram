#import "TGCallSignals.h"

#import "TGDatabase.h"
#import "TGTelegramNetworking.h"
#import "TL/TLMetaScheme.h"
#import "TGTelegraph.h"
#import "TGUserDataRequestBuilder.h"

#import "TGRequestEncryptedChatActor.h"

#import "../submodules/MtProtoKit/MTProtoKit/MTProtoKit.h"

#import "TGAppDelegate.h"
#import "TGUploadFileSignals.h"
#import "TGSendMessageSignals.h"
#import "TLInputMediaUploadedDocument.h"

#import "TGCallContext.h"
#import "TLRPCphone_sendSignalingData.h"

const int32_t TGCallMinLayer = 65;
#define OG_COMPAT_CALL_MAX_LAYER 92

const int32_t TGCallMaxLayer = OG_COMPAT_CALL_MAX_LAYER;
static const int32_t TGCallPeerToPeerAllowedFlag = 1 << 5;
const int32_t TGCallFallbackMaxLayer = OG_COMPAT_CALL_MAX_LAYER;

@interface OngoingCallThreadLocalContextWebrtc : NSObject

+ (NSArray *)versionsWithIncludeReference:(bool)referenceIncluded;

@end

static TLInputPhoneCall$inputPhoneCall *OGCompatInputPhoneCall(int64_t callId, int64_t accessHash)
{
    TLInputPhoneCall$inputPhoneCall *inputCall = [[TLInputPhoneCall$inputPhoneCall alloc] init];
    inputCall.n_id = callId;
    inputCall.access_hash = accessHash;
    return inputCall;
}

static NSString *OGCompatCustomParametersOfCall(id call)
{
    for (NSString *key in @[@"custom_parameters", @"data"])
        call = [call respondsToSelector:NSSelectorFromString(key)] ? [call valueForKey:key] : nil;
    return [call isKindOfClass:[NSString class]] ? call : @"";
}

static const NSUInteger OGCompatPeerTagLength = 16;

static TGCallConnectionDescription *OGCompatReflectorDescription(TLPhoneConnection$phoneConnection *node)
{
    bool reachable = node.port != 0 && node.ip.length + node.ipv6.length != 0;
    if (reachable && node.peer_tag.length >= OGCompatPeerTagLength)
        return [[TGCallConnectionDescription alloc] initWithIdentifier:node.n_id flags:node.flags ipv4:node.ip ipv6:node.ipv6 port:node.port peerTag:node.peer_tag];
    
    TGDiagnosticLog(@"CALL reflector ignored id=%lld ip=%@ ipv6=%@ port=%d tag=%d", node.n_id, node.ip, node.ipv6, node.port, (int)node.peer_tag.length);
    return nil;
}

static TGCallWebrtcEndpointDescription *OGCompatDirectDescription(TLPhoneConnection$phoneConnectionWebrtc *node)
{
    bool reachable = node.port != 0 && node.ip.length + node.ipv6.length != 0;
    if (reachable)
        return [[TGCallWebrtcEndpointDescription alloc] initWithIdentifier:node.n_id flags:node.flags ipv4:node.ip ipv6:node.ipv6 port:node.port username:node.username password:node.password];
    
    TGDiagnosticLog(@"CALL webrtc endpoint ignored id=%lld ip=%@ ipv6=%@ port=%d", node.n_id, node.ip, node.ipv6, node.port);
    return nil;
}

@implementation TGCallSignals

+ (SSignal *)encryptionConfig
{
    return [SSignal defer:^SSignal *
            {
                TLmessages_DhConfig$messages_dhConfig *config = [TGRequestEncryptedChatActor cachedEncryptionConfig];
                
                if (config != nil)
                {
                    return [SSignal single:config];
                }
                else
                {
                    TLRPCmessages_getDhConfig$messages_getDhConfig *getDhConfig = [[TLRPCmessages_getDhConfig$messages_getDhConfig alloc] init];
                    getDhConfig.version = 0;
                    getDhConfig.random_length = 256;
                    
                    return [[[TGTelegramNetworking instance] requestSignal:getDhConfig] mapToSignal:^SSignal *(TLmessages_DhConfig *config)
                            {
                                if ([config isKindOfClass:[TLmessages_DhConfig$messages_dhConfig class]])
                                {
                                    TLmessages_DhConfig$messages_dhConfig *concreteConfig = (TLmessages_DhConfig$messages_dhConfig *)config;
                                    
                                    if (!MTCheckIsSafeG(concreteConfig.g))
                                        return [SSignal fail:nil];
                                    
                                    if (!MTCheckMod(concreteConfig.p, concreteConfig.g, [MTFileBasedKeychain keychainWithName:@"legacyPrimes" documentsPath:[TGAppDelegate documentsPath]]))
                                        return [SSignal fail:nil];
                                    
                                    if (!MTCheckIsSafePrime(concreteConfig.p, [MTFileBasedKeychain keychainWithName:@"legacyPrimes" documentsPath:[TGAppDelegate documentsPath]]))
                                        return [SSignal fail:nil];
                                    
                                    [TGRequestEncryptedChatActor setCachedEncryptionConfig:concreteConfig];
                                    
                                    return [SSignal single:concreteConfig];
                                }
                                else
                                {
                                    return [SSignal fail:nil];
                                }
                            }];
                }
            }];
}

+ (TLPhoneCallProtocol$phoneCallProtocol *)protocol
{
    TLPhoneCallProtocol$phoneCallProtocol *phoneCallProtocol = [[TLPhoneCallProtocol$phoneCallProtocol alloc] init];
    
    phoneCallProtocol.flags = (1 << 0) | (1 << 1);
    phoneCallProtocol.min_layer = TGCallMinLayer;
    phoneCallProtocol.max_layer = TGCallMaxLayer;
    
    Class engine = NSClassFromString(@"OngoingCallThreadLocalContextWebrtc");
    NSArray *engineVersions = nil;
    if ([engine respondsToSelector:@selector(versionsWithIncludeReference:)])
        engineVersions = [(id)engine versionsWithIncludeReference:false];
    phoneCallProtocol.library_versions = engineVersions ?: @[];
    TGDiagnosticLog(@"CALL protocol.offer min=%d max=%d versions=%@", phoneCallProtocol.min_layer, phoneCallProtocol.max_layer, phoneCallProtocol.library_versions);
    
    return phoneCallProtocol;
}

+ (TGCallTransportProfile *)transportProfileForCall:(TLPhoneCall$phoneCall *)call
{
    NSMutableArray *nodes = [[NSMutableArray alloc] init];
    if (call.connection != nil)
        [nodes addObject:call.connection];
    [nodes addObjectsFromArray:call.alternative_connections ?: @[]];
    [nodes addObjectsFromArray:call.connections ?: @[]];
    
    NSMutableArray *reflectors = [[NSMutableArray alloc] init];
    NSMutableArray *directEndpoints = [[NSMutableArray alloc] init];
    for (id node in nodes)
    {
        bool isDirect = [node isKindOfClass:[TLPhoneConnection$phoneConnectionWebrtc class]];
        bool isReflector = [node isKindOfClass:[TLPhoneConnection$phoneConnection class]];
        id description = isDirect ? OGCompatDirectDescription(node) : (isReflector ? OGCompatReflectorDescription(node) : nil);
        if (description != nil)
            [(isDirect ? directEndpoints : reflectors) addObject:description];
    }
    
    TGCallConnectionDescription *primaryReflector = reflectors.count == 0 ? nil : reflectors[0];
    if (primaryReflector != nil)
        [reflectors removeObjectAtIndex:0];
    
    TLPhoneCallProtocol *callProtocol = call.protocol;
    TGCallTransportProfile *profile = [[TGCallTransportProfile alloc] initWithDefaultConnection:primaryReflector alternativeConnections:reflectors webrtcConnections:directEndpoints customParameters:OGCompatCustomParametersOfCall(call) minLayer:callProtocol.min_layer maxLayer:callProtocol.max_layer libraryVersions:callProtocol.library_versions];
    profile.allowsPeerToPeer = (call.flags & TGCallPeerToPeerAllowedFlag) != 0;
    return profile;
}

+ (SSignal *)requestedOutgoingCallWithPeerId:(int64_t)peerId video:(bool)video
{
    
    return [[TGDatabaseInstance() modifyDebug:__FILE__ line:__LINE__ block:^id
             {
                 return [TGTelegraphInstance createInputUserForUid:peerId];
             }] mapToSignal:^SSignal *(TLInputUser *inputUser)
            {
                if (inputUser == nil)
                {
                    return [SSignal fail:nil];
                }
                
                
                return [[self encryptionConfig] mapToSignal:^SSignal *(TLmessages_DhConfig$messages_dhConfig *config)
                        {
                            TLRPCphone_requestCall$phone_requestCall *requestCall = [[TLRPCphone_requestCall$phone_requestCall alloc] init];
                            
                            requestCall.flags = video ? (1 << 0) : 0;
                            requestCall.user_id = inputUser;
                            requestCall.random_id = (int32_t)arc4random();
                            
                            uint8_t rawABytes[256];
                            __unused int result = SecRandomCopyBytes(kSecRandomDefault, 256, rawABytes);
                            
                            for (int i = 0; i < 256 && i < (int)config.random.length; i++)
                            {
                                uint8_t currentByte = ((uint8_t *)config.random.bytes)[i];
                                rawABytes[i] ^= currentByte;
                            }
                            
                            NSData *aBytes = [[NSData alloc] initWithBytes:rawABytes length:256];
                            
                            int32_t tmpG = config.g;
                            tmpG = NSSwapInt(tmpG);
                            
                            NSData *g = [[NSData alloc] initWithBytes:&tmpG length:4];
                            
                            NSData *gA = MTExp(g, aBytes, config.p);
                            
                            if (!MTCheckIsSafeGAOrB(gA, config.p))
                                return [SSignal fail:nil];
                            
                            NSData *gAHash = MTSha256(gA);
                            
                            requestCall.g_a_hash = gAHash;
                            requestCall.protocol = [self protocol];
                            
                            
                            return [[[TGTelegramNetworking instance] requestSignal:requestCall continueOnServerErrors:false failOnFloodErrors:true] mapToSignal:^SSignal *(TLphone_PhoneCall *result)
                                    {

                if (result.users.count != 0)
                {
                    [TGUserDataRequestBuilder executeUserDataUpdate:result.users];
                }
                                        
                                        TLPhoneCall$phoneCallWaitingMeta *waitingCall = nil;
                                        if ([result.phone_call isKindOfClass:[TLPhoneCall$phoneCallWaitingMeta class]])
                                            waitingCall = (TLPhoneCall$phoneCallWaitingMeta *)result.phone_call;

                                        if (waitingCall != nil || result.phone_call == nil)
                                        {
                                            int64_t participantId = waitingCall == nil ? peerId : waitingCall.participant_id;
                                            TGCallWaitingContext *waitingContext = [[TGCallWaitingContext alloc] initWithCallId:waitingCall.n_id accessHash:waitingCall.access_hash date:waitingCall.date adminId:waitingCall.admin_id participantId:participantId a:aBytes gA:gA dhConfig:config receiveDate:waitingCall.receive_date];
                                            return [SSignal single:waitingContext];
                                        }
                                        else if ([result.phone_call isKindOfClass:[TLPhoneCall$phoneCallDiscardedMeta class]])
                                        {
                                            TLPhoneCall$phoneCallDiscardedMeta *concreteCall = (TLPhoneCall$phoneCallDiscardedMeta *)result.phone_call;
                                            
                                            
                                            bool needsRating = concreteCall.flags & (1 << 2);
                                            bool needsDebug = concreteCall.flags & (1 << 3);
                                            
                                            TGCallDiscardedContext *callContext = [[TGCallDiscardedContext alloc]
                                                                                   initWithCallId:concreteCall.n_id
                                                                                   reason:[TGCallDiscardReasonAdapter reasonForTLObject:concreteCall.reason]
                                                                                   outside:true
                                                                                   needsRating:needsRating
                                                                                   needsDebug:needsDebug
                                                                                   error:nil];
                                            
                                            return [SSignal single:callContext];
                                        }
                                        else
                                        {
                                            TGDiagnosticLog(@"CALL unexpected answer to call request peer=%lld type=%@", peerId, NSStringFromClass([result.phone_call class]));
                                            
                                            return [SSignal fail:nil];
                                        }
                                    }];
                        }];
            }];
}

+ (SSignal *)discardedCallWithCallId:(int64_t)callId
                          accessHash:(int64_t)accessHash
                              reason:(TGCallDiscardReason)reason
                            duration:(int32_t)duration
{
    TLRPCphone_discardCall$phone_discardCall *discardCall = [[TLRPCphone_discardCall$phone_discardCall alloc] init];
    
    TLInputPhoneCall$inputPhoneCall *inputPhoneCall = OGCompatInputPhoneCall(callId, accessHash);
    
    discardCall.peer = inputPhoneCall;
    discardCall.reason = [TGCallDiscardReasonAdapter TLObjectForReason:reason];
    discardCall.duration = duration;
    
    return [[[TGTelegramNetworking instance] requestSignal:discardCall] mapToSignal:^SSignal *(TLUpdates$updates *updates)
            {
                TLPhoneCall$phoneCallDiscardedMeta *concreteCall = nil;
                NSMutableArray *otherUpdates = [[NSMutableArray alloc] init];
                
                for (TLUpdate *update in updates.updates)
                {
                    if ([update isKindOfClass:[TLUpdate$updatePhoneCall class]])
                    {
                        TLUpdate$updatePhoneCall *callUpdate = (TLUpdate$updatePhoneCall *)update;
                        
                        if ([callUpdate.phone_call isKindOfClass:[TLPhoneCall$phoneCallDiscardedMeta class]])
                            concreteCall = (TLPhoneCall$phoneCallDiscardedMeta *)callUpdate.phone_call;
                    }
                    else
                    {
                        [otherUpdates addObject:update];
                    }
                }
                
                updates.updates = otherUpdates;
                
                [[TGTelegramNetworking instance] addUpdates:updates];
                
                bool needsRating = concreteCall != nil && (concreteCall.flags & (1 << 2));
                bool needsDebug = concreteCall != nil && (concreteCall.flags & (1 << 3));
                
                TGCallDiscardedContext *callContext = [[TGCallDiscardedContext alloc]
                                                       initWithCallId:callId
                                                       reason:reason
                                                       outside:false
                                                       needsRating:needsRating
                                                       needsDebug:needsDebug
                                                       error:nil];
                
                return [SSignal single:callContext];
            }];
}

+ (SSignal *)receivedIncomingCallWithCallId:(int64_t)callId
                                 accessHash:(int64_t)accessHash
                                       date:(int32_t)date
                                    adminId:(int64_t)adminId
                              participantId:(int64_t)participantId
                                     gAHash:(NSData *)gAHash
{
    return [[self encryptionConfig] mapToSignal:^SSignal *(TLmessages_DhConfig$messages_dhConfig *config)
            {
                uint8_t bBytes[256];
                
                __unused int result = SecRandomCopyBytes(kSecRandomDefault, 256, bBytes);
                
                for (int i = 0; i < 256 && i < (int)config.random.length; i++)
                {
                    uint8_t currentByte = ((uint8_t *)config.random.bytes)[i];
                    bBytes[i] ^= currentByte;
                }
                
                NSData *b = [[NSData alloc] initWithBytes:bBytes length:256];
                
                int32_t tmpG = config.g;
                tmpG = NSSwapInt(tmpG);
                
                NSData *g = [[NSData alloc] initWithBytes:&tmpG length:4];
                
                NSData *gB = MTExp(g, b, config.p);
                
                if (!MTCheckIsSafeGAOrB(gB, config.p))
                    return [SSignal fail:nil];
                
                TLRPCphone_receivedCall$phone_receivedCall *receivedCall = [[TLRPCphone_receivedCall$phone_receivedCall alloc] init];
                
                TLInputPhoneCall$inputPhoneCall *inputPhoneCall = OGCompatInputPhoneCall(callId, accessHash);
                
                receivedCall.peer = inputPhoneCall;
                
                return [[[TGTelegramNetworking instance] requestSignal:receivedCall] mapToSignal:^SSignal *(__unused id next)
                        {
                            return [SSignal single:[[TGCallReceivedContext alloc]
                                                    initWithCallId:callId
                                                    accessHash:accessHash
                                                    date:date
                                                    adminId:adminId
                                                    participantId:participantId
                                                    dhConfig:config
                                                    b:b
                                                    gB:gB
                                                    gAHash:gAHash]];
                        }];
            }];
}

+ (SSignal *)acceptedIncomingCallWithCallId:(int64_t)callId
                                 accessHash:(int64_t)accessHash
                                   dhConfig:(id)dhConfig
                                     bBytes:(NSData *)bBytes
                                    gBBytes:(NSData *)gBBytes
                                     gAHash:(NSData *)gAHash
{
    TLRPCphone_acceptCall$phone_acceptCall *acceptCall = [[TLRPCphone_acceptCall$phone_acceptCall alloc] init];
    
    TLInputPhoneCall$inputPhoneCall *inputPhoneCall = OGCompatInputPhoneCall(callId, accessHash);
    
    acceptCall.peer = inputPhoneCall;
    acceptCall.g_b = gBBytes;
    acceptCall.protocol = [self protocol];
    
    
    return [[[TGTelegramNetworking instance] requestSignal:acceptCall] mapToSignal:^SSignal *(TLphone_PhoneCall *result)
            {

                if (result.users.count != 0)
                {
                    [TGUserDataRequestBuilder executeUserDataUpdate:result.users];
                }
                
                if ([result.phone_call isKindOfClass:[TLPhoneCall$phoneCallWaitingMeta class]])
                {
                    TLPhoneCall$phoneCallWaitingMeta *concreteCall = (TLPhoneCall$phoneCallWaitingMeta *)result.phone_call;
                    
                    TGCallWaitingConfirmContext *callContext = [[TGCallWaitingConfirmContext alloc]
                                                                initWithCallId:callId
                                                                accessHash:accessHash
                                                                date:concreteCall.date
                                                                adminId:concreteCall.admin_id
                                                                participantId:concreteCall.participant_id
                                                                b:bBytes
                                                                gAHash:gAHash
                                                                dhConfig:dhConfig
                                                                receiveDate:concreteCall.receive_date];
                    
                    return [SSignal single:callContext];
                }
                else if ([result.phone_call isKindOfClass:[TLPhoneCall$phoneCallDiscardedMeta class]])
                {
                    TLPhoneCall$phoneCallDiscardedMeta *concreteCall = (TLPhoneCall$phoneCallDiscardedMeta *)result.phone_call;
                    
                    bool needsRating = concreteCall.flags & (1 << 2);
                    bool needsDebug = concreteCall.flags & (1 << 3);
                    
                    TGCallDiscardedContext *callContext = [[TGCallDiscardedContext alloc]
                                                           initWithCallId:concreteCall.n_id
                                                           reason:[TGCallDiscardReasonAdapter reasonForTLObject:concreteCall.reason]
                                                           outside:true
                                                           needsRating:needsRating
                                                           needsDebug:needsDebug
                                                           error:nil];
                    
                    return [SSignal single:callContext];
                }
                else
                {
                    return [SSignal fail:nil];
                }
            }];
}

+ (SSignal *)confirmedCallWithCallId:(int64_t)callId
                          accessHash:(int64_t)accessHash
                                 key:(NSData *)key
                             gABytes:(NSData *)gABytes
                               keyId:(int64_t)keyId
{
    TLRPCphone_confirmCall$phone_confirmCall *confirmCall = [[TLRPCphone_confirmCall$phone_confirmCall alloc] init];
    
    TLInputPhoneCall$inputPhoneCall *inputPhoneCall = OGCompatInputPhoneCall(callId, accessHash);
    
    confirmCall.peer = inputPhoneCall;
    confirmCall.g_a = gABytes;
    confirmCall.key_fingerprint = keyId;
    confirmCall.protocol = [self protocol];
    
    
    return [[[TGTelegramNetworking instance] requestSignal:confirmCall] mapToSignal:^SSignal *(TLphone_PhoneCall *result)
            {

                if (result.users.count != 0)
                {
                    [TGUserDataRequestBuilder executeUserDataUpdate:result.users];
                }
                
                if ([result.phone_call isKindOfClass:[TLPhoneCall$phoneCall class]])
                {
                    TLPhoneCall$phoneCall *concreteCall = (TLPhoneCall$phoneCall *)result.phone_call;
                    
                    TGCallTransportProfile *transport = [self transportProfileForCall:concreteCall];
                    TGCallOngoingContext *callContext = [[TGCallOngoingContext alloc]
                                                         initWithCallId:callId
                                                         accessHash:accessHash
                                                         date:concreteCall.date
                                                         adminId:concreteCall.admin_id
                                                         participantId:concreteCall.participant_id
                                                         key:key
                                                         keyFingerprint:keyId
                                                         transport:transport];
                    
                    return [SSignal single:callContext];
                }
                else if ([result.phone_call isKindOfClass:[TLPhoneCall$phoneCallDiscardedMeta class]])
                {
                    TLPhoneCall$phoneCallDiscardedMeta *concreteCall = (TLPhoneCall$phoneCallDiscardedMeta *)result.phone_call;
                    
                    bool needsRating = concreteCall.flags & (1 << 2);
                    bool needsDebug = concreteCall.flags & (1 << 3);
                    
                    TGCallDiscardedContext *callContext = [[TGCallDiscardedContext alloc]
                                                           initWithCallId:concreteCall.n_id
                                                           reason:[TGCallDiscardReasonAdapter reasonForTLObject:concreteCall.reason]
                                                           outside:true
                                                           needsRating:needsRating
                                                           needsDebug:needsDebug
                                                           error:nil];
                    
                    return [SSignal single:callContext];
                }
                else
                {
                    return [SSignal fail:nil];
                }
            }];
}

+ (SSignal *)sendSignalingDataForCallId:(int64_t)callId
                             accessHash:(int64_t)accessHash
                                   data:(NSData *)payload
{
    if (payload.length == 0)
        return [SSignal complete];
    
    TLRPCphone_sendSignalingData$phone_sendSignalingData *signalingRequest = [[TLRPCphone_sendSignalingData$phone_sendSignalingData alloc] init];
    signalingRequest.peer = OGCompatInputPhoneCall(callId, accessHash);
    signalingRequest.data = payload;
    
    return [[TGTelegramNetworking instance] requestSignal:signalingRequest];
}

+ (SSignal *)_reportCallRatingWithCallId:(int64_t)callId
                              accessHash:(int64_t)accessHash
                                  rating:(int32_t)rating
                                 comment:(NSString *)comment
{
    TLRPCphone_setCallRating$phone_setCallRating *setCallRating = [[TLRPCphone_setCallRating$phone_setCallRating alloc] init];
    
    TLInputPhoneCall$inputPhoneCall *inputCall = [[TLInputPhoneCall$inputPhoneCall alloc] init];
    inputCall.n_id = callId;
    inputCall.access_hash = accessHash;
    
    setCallRating.peer = inputCall;
    setCallRating.rating = rating;
    setCallRating.comment = comment;
    
    return [[TGTelegramNetworking instance] requestSignal:setCallRating];
}

+ (SSignal *)reportCallRatingWithCallId:(int64_t)callId
                             accessHash:(int64_t)accessHash
                                 rating:(int32_t)rating
                                comment:(NSString *)comment
                            includeLogs:(bool)includeLogs
{
    int64_t voipUid = [TGTelegraphInstance createVoipSupportUserIfNeeded];
    
    SSignal *signal = [self _reportCallRatingWithCallId:callId
                                             accessHash:accessHash
                                                 rating:rating
                                                comment:nil];
    
    if (comment.length > 0)
        signal = [signal then:[TGSendMessageSignals sendTextMessageWithPeerId:voipUid text:comment replyToMid:0]];
    
    if (includeLogs)
    {
        NSString *logsPath = [[TGAppDelegate documentsPath] stringByAppendingPathComponent:@"calls"];
        NSString *logPath = [logsPath stringByAppendingPathComponent:[NSString stringWithFormat:@"%lld-%lld.log", callId, accessHash]];
        
        SSignal *logSignal = [SSignal complete];
        
        if (logPath.length > 0)
        {
            NSData *logData = [NSData dataWithContentsOfFile:logPath];
            
            if (logData != nil)
            {
                SSignal *uploadSignal = [[TGUploadFileSignals uploadedFileWithData:logData mediaTypeTag:TGNetworkMediaTypeTagDocument] map:^id(TLInputFile *file)
                                         {
                                             return @{@"file": file};
                                         }];
                
                TGDocumentMediaAttachment *documentAttachment = [[TGDocumentMediaAttachment alloc] init];
                
                TGDocumentAttributeFilename *filename = [[TGDocumentAttributeFilename alloc]
                                                         initWithFilename:[NSString stringWithFormat:@"call-%lld.log", callId]];
                
                documentAttachment.attributes = @[filename];
                documentAttachment.mimeType = @"text/plain";
                
                uploadSignal = [uploadSignal then:[TGSendMessageSignals
                                                   sendMediaWithPeerId:voipUid
                                                   replyToMid:0
                                                   attachment:documentAttachment
                                                   uploadSignal:uploadSignal
                                                   mediaProducer:^TLInputMedia *(NSDictionary *uploadInfo)
                                                   {
                                                       TLInputMediaUploadedDocument *uploadedDocument = [[TLInputMediaUploadedDocument alloc] init];
                                                       
                                                       uploadedDocument.file = uploadInfo[@"file"];
                                                       uploadedDocument.mime_type = @"text/plain";
                                                       
                                                       TLDocumentAttribute$documentAttributeFilename *filenameAttribute = [[TLDocumentAttribute$documentAttributeFilename alloc] init];
                                                       filenameAttribute.file_name = documentAttachment.fileName;
                                                       
                                                       uploadedDocument.attributes = @[filenameAttribute];
                                                       
                                                       return uploadedDocument;
                                                   }]];
                
                logSignal = uploadSignal;
            }
        }
        
        signal = [signal then:logSignal];
    }
    
    return signal;
}

+ (SSignal *)serverCallsConfig
{
    return [[[TGTelegramNetworking instance] requestSignal:[[TLRPCphone_getCallConfig$phone_getCallConfig alloc] init]] map:^id(TLDataJSON *result)
            {
                return result.data;
            }];
}

+ (SSignal *)saveCallDebug:(int64_t)callId
                accessHash:(int64_t)accessHash
                      data:(NSString *)data
{
    TLRPCphone_saveCallDebug$phone_saveCallDebug *saveCallDebug = [[TLRPCphone_saveCallDebug$phone_saveCallDebug alloc] init];
    
    TLInputPhoneCall$inputPhoneCall *inputPhoneCall = OGCompatInputPhoneCall(callId, accessHash);
    
    saveCallDebug.peer = inputPhoneCall;
    
    TLDataJSON$dataJSON *dataJson = [[TLDataJSON$dataJSON alloc] init];
    dataJson.data = data;
    
    saveCallDebug.debug = dataJson;
    
    return [[TGTelegramNetworking instance] requestSignal:saveCallDebug];
}

@end
