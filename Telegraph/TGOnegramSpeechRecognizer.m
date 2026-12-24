#import "TGOnegramSpeechRecognizer.h"

#import <dlfcn.h>
#import <objc/message.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "opusfile.h"

@protocol TGOnegramSpeechRecognizerRuntime <NSObject>
- (id)initWithLocale:(NSLocale *)locale;
- (id)recognitionTaskWithRequest:(id)request resultHandler:(void (^)(id result, NSError *error))resultHandler;
@end

@protocol TGOnegramSpeechURLRequestRuntime <NSObject>
- (id)initWithURL:(NSURL *)URL;
- (void)setShouldReportPartialResults:(BOOL)shouldReportPartialResults;
@end

@protocol TGOnegramSpeechResultRuntime <NSObject>
- (id)bestTranscription;
@end

@protocol TGOnegramSpeechTranscriptionRuntime <NSObject>
- (NSString *)formattedString;
@end

static NSMutableSet *TGOnegramSpeechActiveTasks = nil;

@implementation TGOnegramSpeechRecognizer

+ (Class)recognizerClass
{
    static Class recognizerClass = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if (iosMajorVersion() < 10)
            return;
        if (NSClassFromString(@"SFSpeechRecognizer") == nil)
            dlopen("/System/Library/Frameworks/Speech.framework/Speech", RTLD_LAZY);
        recognizerClass = NSClassFromString(@"SFSpeechRecognizer");
    });
    return recognizerClass;
}

+ (bool)deviceRecognitionAvailable
{
    return [self recognizerClass] != nil && NSClassFromString(@"SFSpeechURLRecognitionRequest") != nil;
}

+ (NSArray *)supportedLocaleIdentifiers
{
    Class recognizerClass = [self recognizerClass];
    if (recognizerClass == nil || ![recognizerClass respondsToSelector:@selector(supportedLocales)])
        return @[];
    NSSet *locales = ((id (*)(id, SEL))objc_msgSend)(recognizerClass, @selector(supportedLocales));
    NSMutableArray *identifiers = [[NSMutableArray alloc] init];
    for (NSLocale *locale in locales)
    {
        if ([locale isKindOfClass:[NSLocale class]] && locale.localeIdentifier.length != 0)
            [identifiers addObject:locale.localeIdentifier];
    }
    [identifiers sortUsingSelector:@selector(compare:)];
    return identifiers;
}

+ (bool)onDeviceRecognitionSupportedForLocaleIdentifier:(NSString *)localeIdentifier
{
    Class recognizerClass = [self recognizerClass];
    if (recognizerClass == nil || ![recognizerClass instancesRespondToSelector:@selector(supportsOnDeviceRecognition)])
        return false;
    NSLocale *locale = localeIdentifier.length != 0 ? [[NSLocale alloc] initWithLocaleIdentifier:localeIdentifier] : [NSLocale currentLocale];
    id recognizer = [(id<TGOnegramSpeechRecognizerRuntime>)[recognizerClass alloc] initWithLocale:locale];
    return recognizer != nil && ((BOOL (*)(id, SEL))objc_msgSend)(recognizer, @selector(supportsOnDeviceRecognition));
}

+ (void)writeLittleEndian32:(uint32_t)value toData:(NSMutableData *)data
{
    uint8_t bytes[4] = {(uint8_t)(value & 0xff), (uint8_t)((value >> 8) & 0xff), (uint8_t)((value >> 16) & 0xff), (uint8_t)((value >> 24) & 0xff)};
    [data appendBytes:bytes length:4];
}

+ (void)writeLittleEndian16:(uint16_t)value toData:(NSMutableData *)data
{
    uint8_t bytes[2] = {(uint8_t)(value & 0xff), (uint8_t)((value >> 8) & 0xff)};
    [data appendBytes:bytes length:2];
}

+ (NSData *)waveHeaderWithDataLength:(uint32_t)dataLength
{
    NSMutableData *header = [[NSMutableData alloc] initWithCapacity:44];
    [header appendBytes:"RIFF" length:4];
    [self writeLittleEndian32:36 + dataLength toData:header];
    [header appendBytes:"WAVEfmt " length:8];
    [self writeLittleEndian32:16 toData:header];
    [self writeLittleEndian16:1 toData:header];
    [self writeLittleEndian16:2 toData:header];
    [self writeLittleEndian32:48000 toData:header];
    [self writeLittleEndian32:48000 * 4 toData:header];
    [self writeLittleEndian16:4 toData:header];
    [self writeLittleEndian16:16 toData:header];
    [header appendBytes:"data" length:4];
    [self writeLittleEndian32:dataLength toData:header];
    return header;
}

+ (NSString *)temporaryPathWithExtension:(NSString *)extension
{
    NSString *name = [[NSString alloc] initWithFormat:@"onegram-speech-%08x%08x.%@", arc4random(), arc4random(), extension];
    return [NSTemporaryDirectory() stringByAppendingPathComponent:name];
}

+ (NSString *)decodedWavePathForOpusPath:(NSString *)path
{
    int openError = 0;
    OggOpusFile *opusFile = op_open_file([path fileSystemRepresentation], &openError);
    if (opusFile == NULL)
        return nil;
    NSString *outputPath = [self temporaryPathWithExtension:@"wav"];
    if (![[NSFileManager defaultManager] createFileAtPath:outputPath contents:[self waveHeaderWithDataLength:0] attributes:nil])
    {
        op_free(opusFile);
        return nil;
    }
    NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:outputPath];
    [handle seekToEndOfFile];
    const int bufferSamples = 5760 * 2;
    int16_t *buffer = (int16_t *)malloc(sizeof(int16_t) * bufferSamples);
    uint64_t totalBytes = 0;
    bool failed = false;
    while (true)
    {
        int samples = op_read_stereo(opusFile, buffer, bufferSamples);
        if (samples == OP_HOLE)
            continue;
        if (samples < 0)
        {
            failed = true;
            break;
        }
        if (samples == 0)
            break;
        NSUInteger length = (NSUInteger)samples * 2 * sizeof(int16_t);
        [handle writeData:[[NSData alloc] initWithBytesNoCopy:buffer length:length freeWhenDone:false]];
        totalBytes += length;
        if (totalBytes > 0x7fffffff)
        {
            failed = true;
            break;
        }
    }
    free(buffer);
    op_free(opusFile);
    if (!failed && totalBytes != 0)
    {
        [handle seekToFileOffset:0];
        [handle writeData:[self waveHeaderWithDataLength:(uint32_t)totalBytes]];
    }
    [handle closeFile];
    if (failed || totalBytes == 0)
    {
        [[NSFileManager defaultManager] removeItemAtPath:outputPath error:nil];
        return nil;
    }
    return outputPath;
}

+ (NSString *)preparedPathForPath:(NSString *)path isTemporary:(bool *)isTemporary
{
    *isTemporary = false;
    NSString *wavePath = [self decodedWavePathForOpusPath:path];
    if (wavePath != nil)
    {
        *isTemporary = true;
        return wavePath;
    }
    if ([path pathExtension].length != 0)
        return path;
    NSString *linkedPath = [self temporaryPathWithExtension:@"mp4"];
    if ([[NSFileManager defaultManager] linkItemAtPath:path toPath:linkedPath error:nil] || [[NSFileManager defaultManager] copyItemAtPath:path toPath:linkedPath error:nil])
    {
        *isTemporary = true;
        return linkedPath;
    }
    return nil;
}

+ (void)recognizeFileAtPath:(NSString *)path localeIdentifier:(NSString *)localeIdentifier requireOnDevice:(bool)requireOnDevice completion:(void (^)(NSString *text, NSString *errorType))completion
{
    Class recognizerClass = [self recognizerClass];
    Class requestClass = NSClassFromString(@"SFSpeechURLRecognitionRequest");
    if (recognizerClass == nil || requestClass == nil)
    {
        completion(nil, @"DEVICE_UNAVAILABLE");
        return;
    }
    void (^start)(void) = ^
    {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
        {
            bool isTemporary = false;
            NSString *preparedPath = [self preparedPathForPath:path isTemporary:&isTemporary];
            if (preparedPath == nil)
            {
                completion(nil, @"DEVICE_FAILED");
                return;
            }
            TGDispatchOnMainThread(^
            {
                NSLocale *locale = localeIdentifier.length != 0 ? [[NSLocale alloc] initWithLocaleIdentifier:localeIdentifier] : [NSLocale currentLocale];
                id<TGOnegramSpeechRecognizerRuntime> recognizer = [(id<TGOnegramSpeechRecognizerRuntime>)[recognizerClass alloc] initWithLocale:locale];
                bool available = recognizer != nil && ((BOOL (*)(id, SEL))objc_msgSend)(recognizer, @selector(isAvailable));
                if (!available)
                {
                    if (isTemporary)
                        [[NSFileManager defaultManager] removeItemAtPath:preparedPath error:nil];
                    completion(nil, recognizer == nil ? @"DEVICE_LANGUAGE" : @"DEVICE_UNAVAILABLE");
                    return;
                }
                id<TGOnegramSpeechURLRequestRuntime> request = [(id<TGOnegramSpeechURLRequestRuntime>)[requestClass alloc] initWithURL:[NSURL fileURLWithPath:preparedPath]];
                [request setShouldReportPartialResults:NO];
                bool onDevice = [(id)recognizer respondsToSelector:@selector(supportsOnDeviceRecognition)] && ((BOOL (*)(id, SEL))objc_msgSend)(recognizer, @selector(supportsOnDeviceRecognition)) && [(id)request respondsToSelector:@selector(setRequiresOnDeviceRecognition:)];
                if (!onDevice && requireOnDevice)
                {
                    if (isTemporary)
                        [[NSFileManager defaultManager] removeItemAtPath:preparedPath error:nil];
                    completion(nil, @"DEVICE_OFFLINE");
                    return;
                }
                if (onDevice)
                    ((void (*)(id, SEL, BOOL))objc_msgSend)(request, @selector(setRequiresOnDeviceRecognition:), YES);
                NSMutableDictionary *context = [[NSMutableDictionary alloc] init];
                context[@"recognizer"] = recognizer;
                @synchronized ([TGOnegramSpeechRecognizer class])
                {
                    if (TGOnegramSpeechActiveTasks == nil)
                        TGOnegramSpeechActiveTasks = [[NSMutableSet alloc] init];
                    [TGOnegramSpeechActiveTasks addObject:context];
                }
                __block bool finished = false;
                id task = [recognizer recognitionTaskWithRequest:request resultHandler:^(id result, NSError *error)
                {
                    bool isFinal = result != nil && ((BOOL (*)(id, SEL))objc_msgSend)(result, @selector(isFinal));
                    if (finished || (error == nil && !isFinal))
                        return;
                    finished = true;
                    @synchronized ([TGOnegramSpeechRecognizer class])
                    {
                        [TGOnegramSpeechActiveTasks removeObject:context];
                    }
                    if (isTemporary)
                        [[NSFileManager defaultManager] removeItemAtPath:preparedPath error:nil];
                    if (error != nil && !isFinal)
                    {
                        completion(nil, @"DEVICE_FAILED");
                        return;
                    }
                    id transcription = [(id<TGOnegramSpeechResultRuntime>)result bestTranscription];
                    NSString *text = [(id<TGOnegramSpeechTranscriptionRuntime>)transcription formattedString];
                    completion(text ?: @"", nil);
                }];
                if (task != nil)
                    context[@"task"] = task;
            });
        });
    };
    NSInteger status = ((NSInteger (*)(id, SEL))objc_msgSend)(recognizerClass, @selector(authorizationStatus));
    if (status == 3)
    {
        start();
        return;
    }
    if (status != 0)
    {
        completion(nil, @"DEVICE_DENIED");
        return;
    }
    void (^authorizationHandler)(NSInteger) = ^(NSInteger newStatus)
    {
        if (newStatus == 3)
            start();
        else
            completion(nil, @"DEVICE_DENIED");
    };
    ((void (*)(id, SEL, id))objc_msgSend)(recognizerClass, @selector(requestAuthorization:), authorizationHandler);
}

@end
