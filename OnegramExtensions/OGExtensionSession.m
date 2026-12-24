#import "OGExtensionSession.h"
#import "OGExtensionAccount.h"
#import "OGExtensionPeer.h"

#import "../OnegramHelper/OGHelperSerialization.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTApiEnvironment.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTBuffer.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTContext.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTDatacenterAddress.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTDatacenterAddressSet.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTProto.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTRequest.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTRequestErrorContext.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTRequestMessageService.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTRpcError.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTTcpConnection.h"

NSString *const OGExtensionErrorDomain = @"OGExtensionErrorDomain";

static const int32_t OGExtensionBoolTrue = (int32_t)0x997275b5;
static const int32_t OGExtensionMessagesSendMessage = (int32_t)0xfa88427a;
static const int32_t OGExtensionMessagesSendMedia = (int32_t)0xb8d1262b;
static const int32_t OGExtensionUploadSaveFilePart = (int32_t)0xb304a621;
static const int32_t OGExtensionUploadSaveBigFilePart = (int32_t)0xde7b673d;
static const int32_t OGExtensionInputFile = (int32_t)0xf52ff27f;
static const int32_t OGExtensionInputFileBig = (int32_t)0xfa4f0bb5;

static const unsigned long long OGExtensionBigFileLength = 10 * 1024 * 1024;
static const NSUInteger OGExtensionSmallPartLength = 128 * 1024;
static const NSUInteger OGExtensionBigPartLength = 512 * 1024;
static const NSUInteger OGExtensionMaximumPartCount = 4000;
static const NSUInteger OGExtensionParallelParts = 3;
static const NSUInteger OGExtensionMaximumFloodWait = 30;
static const NSUInteger OGExtensionMaximumServerErrors = 3;

static int64_t OGExtensionRandomIdentifier(void)
{
    int64_t identifier = 0;
    arc4random_buf(&identifier, sizeof(identifier));
    return identifier;
}

static NSError *OGExtensionError(OGExtensionErrorCode code, NSString *description)
{
    return [NSError errorWithDomain:OGExtensionErrorDomain code:code userInfo:description == nil ? nil : @{NSLocalizedDescriptionKey: description}];
}

static int32_t OGExtensionResponseSignature(NSData *response)
{
    int32_t signature = 0;
    if (response.length >= sizeof(signature))
        [response getBytes:&signature length:sizeof(signature)];
    return signature;
}

@interface OGExtensionUpload : NSObject

@property (nonatomic, strong) NSFileHandle *fileHandle;
@property (nonatomic, strong) NSString *fileName;
@property (nonatomic) int64_t identifier;
@property (nonatomic) bool isBig;
@property (nonatomic) NSUInteger partLength;
@property (nonatomic) NSUInteger partCount;
@property (nonatomic) NSUInteger nextPart;
@property (nonatomic) NSUInteger completedParts;
@property (nonatomic) bool isFinished;
@property (nonatomic, copy) void (^progress)(float progress);
@property (nonatomic, copy) void (^completion)(NSData *inputFile, NSError *error);

@end

@implementation OGExtensionUpload

- (NSData *)inputFile
{
    MTBuffer *buffer = [[MTBuffer alloc] init];
    [buffer appendInt32:_isBig ? OGExtensionInputFileBig : OGExtensionInputFile];
    [buffer appendInt64:_identifier];
    [buffer appendInt32:(int32_t)_partCount];
    [buffer appendTLString:_fileName];
    if (!_isBig)
        [buffer appendTLString:@""];
    return buffer.data;
}

- (NSData *)payloadForPart:(NSUInteger)part
{
    NSData *bytes = nil;
    @try
    {
        [_fileHandle seekToFileOffset:(unsigned long long)part * _partLength];
        bytes = [_fileHandle readDataOfLength:_partLength];
    }
    @catch (NSException *exception)
    {
        NSLog(@"Onegram extension failed to read a file part: %@", exception.name);
    }
    if (bytes.length == 0)
        return nil;
    MTBuffer *buffer = [[MTBuffer alloc] init];
    [buffer appendInt32:_isBig ? OGExtensionUploadSaveBigFilePart : OGExtensionUploadSaveFilePart];
    [buffer appendInt64:_identifier];
    [buffer appendInt32:(int32_t)part];
    if (_isBig)
        [buffer appendInt32:(int32_t)_partCount];
    [buffer appendTLBytes:bytes];
    return buffer.data;
}

- (void)finishWithError:(NSError *)error
{
    if (_isFinished)
        return;
    _isFinished = true;
    [_fileHandle closeFile];
    void (^completion)(NSData *, NSError *) = _completion;
    NSData *inputFile = error == nil ? [self inputFile] : nil;
    _completion = nil;
    _progress = nil;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        completion(inputFile, error);
    });
}

@end

@implementation OGExtensionSession
{
    MTContext *_context;
    MTProto *_mtProto;
    MTRequestMessageService *_requestService;
    dispatch_queue_t _uploadQueue;
}

- (instancetype)initWithAccount:(OGExtensionAccount *)account
{
    self = [super init];
    if (self != nil)
    {
        _uploadQueue = dispatch_queue_create("dev.IllyaGIF.Onegram.ExtensionUpload", DISPATCH_QUEUE_SERIAL);
        if (account.webSocketDomains.count != 0)
            [MTTcpConnection setOnegramWebSocketRelayDomains:account.webSocketDomains];

        OGHelperSerialization *serialization = [[OGHelperSerialization alloc] initWithLayer:[account.apiEnvironment.layer unsignedIntegerValue]];
        MTContext *context = [[MTContext alloc] initWithSerialization:serialization apiEnvironment:account.apiEnvironment isTestingEnvironment:account.isTestingEnvironment useTempAuthKeys:false];
        [context performBatchUpdates:^
        {
            [context updateAuthInfoForDatacenterWithId:account.datacenterId authInfo:account.authInfo];
            for (NSNumber *datacenterId in account.addressSets)
                [context updateAddressSetForDatacenterWithId:[datacenterId integerValue] addressSet:account.addressSets[datacenterId] forceUpdateSchemes:true];
        }];
        _context = context;
        _mtProto = [[MTProto alloc] initWithContext:context datacenterId:account.datacenterId usageCalculationInfo:nil];
        _mtProto.useTempAuthKeys = false;
        _requestService = [[MTRequestMessageService alloc] initWithContext:context];
        [_mtProto addMessageService:_requestService];
        [_mtProto resume];
    }
    return self;
}

- (void)dealloc
{
    [self stop];
}

- (void)stop
{
    if (_mtProto == nil)
        return;
    [_mtProto removeMessageService:_requestService];
    [_mtProto stop];
    [_context cleanup];
    _requestService = nil;
    _mtProto = nil;
    _context = nil;
}

- (void)performRequest:(NSData *)payload name:(NSString *)name expectedSignature:(int32_t)expectedSignature queue:(dispatch_queue_t)queue completion:(void (^)(NSError *error))completion
{
    MTRequest *request = [[MTRequest alloc] init];
    [request setPayload:payload metadata:name responseParser:^id(NSData *response)
    {
        int32_t signature = OGExtensionResponseSignature(response);
        return signature != 0 && (expectedSignature == 0 || signature == expectedSignature) ? @(signature) : nil;
    }];
    request.shouldContinueExecutionWithErrorContext = ^bool(MTRequestErrorContext *errorContext)
    {
        return errorContext.floodWaitSeconds <= OGExtensionMaximumFloodWait && errorContext.internalServerErrorCount < OGExtensionMaximumServerErrors;
    };
    request.completed = ^(id result, __unused NSTimeInterval timestamp, MTRpcError *error)
    {
        dispatch_async(queue, ^
        {
            completion(result != nil ? nil : OGExtensionError(OGExtensionErrorRequestFailed, error.errorDescription));
        });
    };
    [_requestService addRequest:request];
}

- (void)sendText:(NSString *)text toPeer:(OGExtensionPeer *)peer completion:(void (^)(NSError *error))completion
{
    MTBuffer *buffer = [[MTBuffer alloc] init];
    [buffer appendInt32:OGExtensionMessagesSendMessage];
    [buffer appendInt32:0];
    [peer appendInputPeerToBuffer:buffer];
    [buffer appendTLString:text];
    [buffer appendInt64:OGExtensionRandomIdentifier()];
    [self performRequest:buffer.data name:@"messages.sendMessage" expectedSignature:0 queue:dispatch_get_main_queue() completion:completion];
}

- (void)sendMedia:(NSData *)inputMedia toPeer:(OGExtensionPeer *)peer completion:(void (^)(NSError *error))completion
{
    MTBuffer *buffer = [[MTBuffer alloc] init];
    [buffer appendInt32:OGExtensionMessagesSendMedia];
    [buffer appendInt32:0];
    [peer appendInputPeerToBuffer:buffer];
    [buffer appendBytes:inputMedia.bytes length:inputMedia.length];
    [buffer appendTLString:@""];
    [buffer appendInt64:OGExtensionRandomIdentifier()];
    [self performRequest:buffer.data name:@"messages.sendMedia" expectedSignature:0 queue:dispatch_get_main_queue() completion:completion];
}

- (void)uploadFileAtPath:(NSString *)path fileName:(NSString *)fileName progress:(void (^)(float progress))progress completion:(void (^)(NSData *inputFile, NSError *error))completion
{
    OGExtensionUpload *upload = [[OGExtensionUpload alloc] init];
    upload.fileHandle = path == nil ? nil : [NSFileHandle fileHandleForReadingAtPath:path];
    upload.fileName = fileName.length == 0 ? @"file" : fileName;
    upload.identifier = OGExtensionRandomIdentifier();
    upload.progress = progress;
    upload.completion = completion;
    dispatch_async(_uploadQueue, ^
    {
        unsigned long long length = [upload.fileHandle seekToEndOfFile];
        if (length == 0)
        {
            [upload finishWithError:OGExtensionError(OGExtensionErrorFileUnreadable, nil)];
            return;
        }
        upload.isBig = length >= OGExtensionBigFileLength;
        upload.partLength = upload.isBig ? OGExtensionBigPartLength : OGExtensionSmallPartLength;
        unsigned long long partCount = (length + upload.partLength - 1) / upload.partLength;
        if (partCount > OGExtensionMaximumPartCount)
        {
            [upload finishWithError:OGExtensionError(OGExtensionErrorFileTooLarge, nil)];
            return;
        }
        upload.partCount = (NSUInteger)partCount;
        for (NSUInteger index = 0; index < OGExtensionParallelParts; index++)
            [self sendNextPartOfUpload:upload];
    });
}

- (void)sendNextPartOfUpload:(OGExtensionUpload *)upload
{
    if (upload.isFinished || upload.nextPart >= upload.partCount)
        return;
    @autoreleasepool
    {
        NSData *payload = [upload payloadForPart:upload.nextPart];
        upload.nextPart++;
        if (payload == nil)
        {
            [upload finishWithError:OGExtensionError(OGExtensionErrorFileUnreadable, nil)];
            return;
        }
        __weak OGExtensionSession *weakSelf = self;
        [self performRequest:payload name:@"upload.saveFilePart" expectedSignature:OGExtensionBoolTrue queue:_uploadQueue completion:^(NSError *error)
        {
            [weakSelf upload:upload completedPartWithError:error];
        }];
    }
}

- (void)upload:(OGExtensionUpload *)upload completedPartWithError:(NSError *)error
{
    if (upload.isFinished)
        return;
    if (error != nil)
    {
        [upload finishWithError:error];
        return;
    }
    upload.completedParts++;
    if (upload.completedParts == upload.partCount)
    {
        [upload finishWithError:nil];
        return;
    }
    void (^progress)(float) = upload.progress;
    float value = (float)upload.completedParts / (float)upload.partCount;
    if (progress != nil)
        dispatch_async(dispatch_get_main_queue(), ^
        {
            progress(value);
        });
    [self sendNextPartOfUpload:upload];
}

@end
