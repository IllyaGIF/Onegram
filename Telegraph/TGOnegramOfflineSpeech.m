#import "TGOnegramOfflineSpeech.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramCore/OGCoreHTTPSFetch.h"
#import "opusfile.h"

#import <AudioToolbox/AudioToolbox.h>
#import <CommonCrypto/CommonDigest.h>
#import <UIKit/UIKit.h>
#import <fcntl.h>
#import <errno.h>
#import <math.h>
#import <objc/message.h>
#import <unistd.h>

#import <pocketsphinx.h>

NSString *const TGOnegramOfflineSpeechModelDidChangeNotification = @"TGOnegramOfflineSpeechModelDidChangeNotification";

static NSString *const TGOnegramOfflineSpeechModelName = @"pocketsphinx-en-us-5.0.4";
static NSString *const TGOnegramOfflineSpeechModelHost = @"raw.githubusercontent.com";
static NSString *const TGOnegramOfflineSpeechModelPath = @"/cmusphinx/pocketsphinx/v5.0.4/model/en-us/";
static const unsigned long long TGOnegramOfflineSpeechMinimumMemory = 200ULL * 1024ULL * 1024ULL;
static const unsigned long long TGOnegramOfflineSpeechSpaceReserve = 16ULL * 1024ULL * 1024ULL;
static const int TGOnegramOfflineSpeechRedirectLimit = 4;
static const int TGOnegramOfflineSpeechSampleRate = 16000;
static const int TGOnegramOfflineSpeechFilterTaps = 33;

static NSArray *TGOnegramOfflineSpeechModelFiles(void)
{
    static NSArray *files = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        files = @[
            @[@"en-us/feat.params", @164ULL, @"c982c5f75e2a30c34d2c9ef1f6b129a5a00e67e3e927565076b58664cc2404c9"],
            @[@"en-us/mdef", @2959176ULL, @"2360f9a86889c1cfee8bd618a0269387911e5fb2920a594f506b18b8c79683b0"],
            @[@"en-us/means", @838732ULL, @"832019e32cac12eb318964f96f469034acb12d0348eeddc3831831a100cb4dd4"],
            @[@"en-us/noisedict", @56ULL, @"7295b07df2c204c4f87c6782b6be1a3859d7006d4e3864181c955d6dab105a33"],
            @[@"en-us/README", @1617ULL, @"8b88de980568509c646d0527b8414beef136964391903b40996d32f737bf752e"],
            @[@"en-us/sendump", @1969024ULL, @"8c9564c0d5bef69ca9d9bf1014abe162f071644cf02cf1fa8a483c3dc165a7a8"],
            @[@"en-us/transition_matrices", @2080ULL, @"c1f7f28ea43177be734be1f88bd7f1b9a853d0e660f8599c67c6eaeca8bb539a"],
            @[@"en-us/variances", @838732ULL, @"b00d696f85e96834fc10f8e5f06428d8c4db6bffdbe5845b6f69bf6efbc48fa5"],
            @[@"cmudict-en-us.dict", @3273623ULL, @"cb01cf8b6a47f5a97ed46b01e96ea8a924d07d1abfd770f787836013df8537da"],
            @[@"en-us.lm.bin", @27114385ULL, @"db21d0642286677699e6dbc859d2e5395570222361999387ce60f6e1d01995d6"]
        ];
    });
    return files;
}

@interface TGOnegramOfflineSpeechTransfer : NSObject
{
@public
    int _fd;
    CC_SHA256_CTX _digest;
    uint64_t _received;
    uint64_t _limit;
    volatile int *_cancelled;
    void (^_progress)(uint64_t received);
}
@end

@implementation TGOnegramOfflineSpeechTransfer
@end

static int TGOnegramOfflineSpeechTransferIsCancelled(void *context)
{
    TGOnegramOfflineSpeechTransfer *transfer = (__bridge TGOnegramOfflineSpeechTransfer *)context;
    return transfer->_cancelled != NULL && *transfer->_cancelled != 0;
}

static int TGOnegramOfflineSpeechTransferReceive(void *context, const uint8_t *bytes, size_t length, __unused int64_t expectedLength)
{
    TGOnegramOfflineSpeechTransfer *transfer = (__bridge TGOnegramOfflineSpeechTransfer *)context;
    if (transfer->_received + length > transfer->_limit)
        return 1;
    const uint8_t *cursor = bytes;
    size_t remaining = length;
    while (remaining > 0)
    {
        ssize_t written = write(transfer->_fd, cursor, remaining);
        if (written < 0 && errno == EINTR)
            continue;
        if (written <= 0)
            return 1;
        cursor += written;
        remaining -= (size_t)written;
    }
    CC_SHA256_Update(&transfer->_digest, bytes, (CC_LONG)length);
    transfer->_received += length;
    if (transfer->_progress != nil)
        transfer->_progress(transfer->_received);
    return 0;
}

static NSString *TGOnegramOfflineSpeechHex(const unsigned char *digest)
{
    NSMutableString *string = [[NSMutableString alloc] initWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++)
        [string appendFormat:@"%02x", digest[i]];
    return string;
}

static NSString *TGOnegramOfflineSpeechFileDigest(NSString *path)
{
    int fd = open([path fileSystemRepresentation], O_RDONLY);
    if (fd < 0)
        return nil;
    CC_SHA256_CTX context;
    CC_SHA256_Init(&context);
    uint8_t buffer[64 * 1024];
    bool failed = false;
    while (true)
    {
        ssize_t count = read(fd, buffer, sizeof(buffer));
        if (count < 0 && errno == EINTR)
            continue;
        if (count < 0)
        {
            failed = true;
            break;
        }
        if (count == 0)
            break;
        CC_SHA256_Update(&context, buffer, (CC_LONG)count);
    }
    close(fd);
    if (failed)
        return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256_Final(digest, &context);
    return TGOnegramOfflineSpeechHex(digest);
}

typedef struct {
    float coefficients[TGOnegramOfflineSpeechFilterTaps];
    float history[TGOnegramOfflineSpeechFilterTaps];
    int position;
    int phase;
} TGOnegramOfflineSpeechDecimator;

static void TGOnegramOfflineSpeechDecimatorInit(TGOnegramOfflineSpeechDecimator *decimator)
{
    memset(decimator, 0, sizeof(*decimator));
    const double cutoff = 7000.0 / 48000.0;
    const int middle = TGOnegramOfflineSpeechFilterTaps / 2;
    double sum = 0.0;
    for (int i = 0; i < TGOnegramOfflineSpeechFilterTaps; i++)
    {
        int offset = i - middle;
        double sinc = offset == 0 ? 2.0 * cutoff : sin(2.0 * M_PI * cutoff * offset) / (M_PI * offset);
        double window = 0.54 - 0.46 * cos(2.0 * M_PI * i / (TGOnegramOfflineSpeechFilterTaps - 1));
        decimator->coefficients[i] = (float)(sinc * window);
        sum += sinc * window;
    }
    for (int i = 0; i < TGOnegramOfflineSpeechFilterTaps; i++)
        decimator->coefficients[i] = (float)(decimator->coefficients[i] / sum);
}

static int TGOnegramOfflineSpeechDecimate(TGOnegramOfflineSpeechDecimator *decimator, const opus_int16 *stereo, int frames, int16_t *output)
{
    int produced = 0;
    for (int i = 0; i < frames; i++)
    {
        float sample = ((float)stereo[i * 2] + (float)stereo[i * 2 + 1]) * 0.5f;
        decimator->history[decimator->position] = sample;
        decimator->position = (decimator->position + 1) % TGOnegramOfflineSpeechFilterTaps;
        decimator->phase++;
        if (decimator->phase < 3)
            continue;
        decimator->phase = 0;
        float accumulator = 0.0f;
        int index = decimator->position;
        for (int tap = 0; tap < TGOnegramOfflineSpeechFilterTaps; tap++)
        {
            accumulator += decimator->history[index] * decimator->coefficients[tap];
            index = (index + 1) % TGOnegramOfflineSpeechFilterTaps;
        }
        long value = lrintf(accumulator);
        output[produced++] = (int16_t)MAX(-32768L, MIN(32767L, value));
    }
    return produced;
}

@interface TGOnegramOfflineSpeechSession : NSObject
{
@public
    ps_decoder_t *_decoder;
    ps_endpointer_t *_endpointer;
    int16_t *_frame;
    size_t _frameSize;
    size_t _frameFill;
    bool _inUtterance;
    NSMutableArray *_segments;
}
@end

@implementation TGOnegramOfflineSpeechSession

- (void)finishUtterance
{
    if (!_inUtterance)
        return;
    _inUtterance = false;
    ps_end_utt(_decoder);
    const char *hypothesis = ps_get_hyp(_decoder, NULL);
    if (hypothesis != NULL && hypothesis[0] != 0)
    {
        NSString *text = [[NSString alloc] initWithUTF8String:hypothesis];
        if (text.length != 0)
            [_segments addObject:text];
    }
}

- (void)processSpeech:(const int16_t *)speech count:(size_t)count
{
    if (speech == NULL || count == 0)
        return;
    if (!_inUtterance)
    {
        ps_start_utt(_decoder);
        _inUtterance = true;
    }
    ps_process_raw(_decoder, speech, count, FALSE, FALSE);
}

- (void)appendSamples:(const int16_t *)samples count:(size_t)count
{
    size_t offset = 0;
    while (offset < count)
    {
        size_t take = MIN(_frameSize - _frameFill, count - offset);
        memcpy(_frame + _frameFill, samples + offset, take * sizeof(int16_t));
        _frameFill += take;
        offset += take;
        if (_frameFill == _frameSize)
        {
            const int16 *speech = ps_endpointer_process(_endpointer, _frame);
            [self processSpeech:speech count:_frameSize];
            if (!ps_endpointer_in_speech(_endpointer))
                [self finishUtterance];
            _frameFill = 0;
        }
    }
}

- (NSString *)finish
{
    size_t count = 0;
    const int16 *speech = ps_endpointer_end_stream(_endpointer, _frame, _frameFill, &count);
    [self processSpeech:speech count:count];
    [self finishUtterance];
    return [_segments componentsJoinedByString:@" "];
}

@end

@interface TGOnegramOfflineSpeech ()
{
    dispatch_queue_t _downloadQueue;
    dispatch_queue_t _decodeQueue;
    TGOnegramOfflineSpeechModelState _state;
    float _progress;
    NSString *_lastErrorType;
    volatile int _cancelled;
    ps_decoder_t *_decoder;
}

@end

@implementation TGOnegramOfflineSpeech

+ (instancetype)sharedInstance
{
    static TGOnegramOfflineSpeech *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        instance = [[TGOnegramOfflineSpeech alloc] init];
    });
    return instance;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _downloadQueue = dispatch_queue_create("org.onegram.offline-speech.download", NULL);
        _decodeQueue = dispatch_queue_create("org.onegram.offline-speech.decode", NULL);
        _state = [self modelIsInstalled] ? TGOnegramOfflineSpeechModelStateInstalled : TGOnegramOfflineSpeechModelStateNotInstalled;
        err_set_logfp(NULL);
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(memoryWarning:) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    }
    return self;
}

- (void)memoryWarning:(NSNotification *)__unused notification
{
    dispatch_async(_decodeQueue, ^
    {
        [self releaseDecoder];
    });
}

- (void)releaseDecoder
{
    if (_decoder != NULL)
    {
        ps_free(_decoder);
        _decoder = NULL;
    }
}

#pragma mark - State

- (NSString *)modelsDirectory
{
    NSString *library = [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) lastObject];
    return [[library stringByAppendingPathComponent:@"Onegram"] stringByAppendingPathComponent:@"SpeechModels"];
}

- (NSString *)modelDirectory
{
    return [[self modelsDirectory] stringByAppendingPathComponent:TGOnegramOfflineSpeechModelName];
}

- (NSString *)stagingDirectory
{
    return [[self modelsDirectory] stringByAppendingPathComponent:[TGOnegramOfflineSpeechModelName stringByAppendingString:@".partial"]];
}

- (bool)modelIsInstalled
{
    NSString *directory = [self modelDirectory];
    NSFileManager *fileManager = [[NSFileManager alloc] init];
    for (NSArray *file in TGOnegramOfflineSpeechModelFiles())
    {
        NSDictionary *attributes = [fileManager attributesOfItemAtPath:[directory stringByAppendingPathComponent:file[0]] error:NULL];
        if (attributes == nil || [attributes fileSize] != [file[1] unsignedLongLongValue])
            return false;
    }
    return true;
}

- (bool)deviceSupported
{
    return [[NSProcessInfo processInfo] physicalMemory] >= TGOnegramOfflineSpeechMinimumMemory;
}

- (TGOnegramOfflineSpeechModelState)modelState
{
    @synchronized (self)
    {
        return _state;
    }
}

- (float)downloadProgress
{
    @synchronized (self)
    {
        return _progress;
    }
}

- (NSString *)lastDownloadErrorType
{
    @synchronized (self)
    {
        return _lastErrorType;
    }
}

- (uint64_t)modelDownloadSize
{
    uint64_t total = 0;
    for (NSArray *file in TGOnegramOfflineSpeechModelFiles())
        total += [file[1] unsignedLongLongValue];
    return total;
}

- (NSString *)modelLocaleIdentifier
{
    return @"en_US";
}

- (void)setState:(TGOnegramOfflineSpeechModelState)state progress:(float)progress errorType:(NSString *)errorType
{
    @synchronized (self)
    {
        _state = state;
        _progress = progress;
        _lastErrorType = errorType;
    }
    TGDispatchOnMainThread(^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramOfflineSpeechModelDidChangeNotification object:self];
    });
}

#pragma mark - Download

- (void)downloadModel
{
    @synchronized (self)
    {
        if (_state != TGOnegramOfflineSpeechModelStateNotInstalled)
            return;
        _cancelled = 0;
    }
    [self setState:TGOnegramOfflineSpeechModelStateDownloading progress:0.0f errorType:nil];
    dispatch_async(_downloadQueue, ^
    {
        NSString *errorType = [self performDownload];
        if (errorType == nil)
            [self setState:TGOnegramOfflineSpeechModelStateInstalled progress:1.0f errorType:nil];
        else
            [self setState:TGOnegramOfflineSpeechModelStateNotInstalled progress:0.0f errorType:[errorType isEqualToString:@"CANCELLED"] ? nil : errorType];
    });
}

- (void)cancelDownload
{
    _cancelled = 1;
}

- (void)removeModel
{
    [self cancelDownload];
    dispatch_async(_downloadQueue, ^
    {
        dispatch_sync(_decodeQueue, ^
        {
            [self releaseDecoder];
            NSFileManager *fileManager = [[NSFileManager alloc] init];
            [fileManager removeItemAtPath:[self modelDirectory] error:NULL];
            [fileManager removeItemAtPath:[self stagingDirectory] error:NULL];
        });
        [self setState:TGOnegramOfflineSpeechModelStateNotInstalled progress:0.0f errorType:nil];
    });
}

- (void)excludeFromBackup:(NSString *)path
{
    NSURL *url = [NSURL fileURLWithPath:path];
    SEL selector = NSSelectorFromString(@"setResourceValue:forKey:error:");
    if (![url respondsToSelector:selector])
        return;
    NSError *error = nil;
    BOOL (*setValue)(id, SEL, id, NSString *, NSError **) = (BOOL (*)(id, SEL, id, NSString *, NSError **))objc_msgSend;
    if (!setValue(url, selector, @YES, @"NSURLIsExcludedFromBackupKey", &error))
        TGLog(@"OFFLINE_SPEECH backup.exclude failed %@", error);
}

- (NSString *)performDownload
{
    NSFileManager *fileManager = [[NSFileManager alloc] init];
    NSString *staging = [self stagingDirectory];
    NSError *error = nil;
    if (![fileManager createDirectoryAtPath:[staging stringByAppendingPathComponent:@"en-us"] withIntermediateDirectories:true attributes:nil error:&error])
    {
        TGLog(@"OFFLINE_SPEECH staging.failed %@", error);
        return @"STORAGE";
    }

    uint64_t total = [self modelDownloadSize];
    uint64_t completed = 0;
    NSMutableArray *pending = [[NSMutableArray alloc] init];
    for (NSArray *file in TGOnegramOfflineSpeechModelFiles())
    {
        NSString *path = [staging stringByAppendingPathComponent:file[0]];
        NSDictionary *attributes = [fileManager attributesOfItemAtPath:path error:NULL];
        if (attributes != nil && [attributes fileSize] == [file[1] unsignedLongLongValue] && [TGOnegramOfflineSpeechFileDigest(path) isEqualToString:file[2]])
            completed += [file[1] unsignedLongLongValue];
        else
            [pending addObject:file];
    }

    uint64_t required = total - completed + TGOnegramOfflineSpeechSpaceReserve;
    NSDictionary *system = [fileManager attributesOfFileSystemForPath:staging error:NULL];
    NSNumber *freeSpace = system[NSFileSystemFreeSize];
    if (freeSpace != nil && [freeSpace unsignedLongLongValue] < required)
        return @"SPACE";

    for (NSArray *file in pending)
    {
        NSString *path = [staging stringByAppendingPathComponent:file[0]];
        uint64_t base = completed;
        NSString *errorType = [self downloadFile:file toPath:path progress:^(uint64_t received)
        {
            float progress = total == 0 ? 0.0f : (float)((double)(base + received) / (double)total);
            bool post = false;
            @synchronized (self)
            {
                if (progress - _progress >= 0.01f)
                {
                    _progress = progress;
                    post = true;
                }
            }
            if (post)
            {
                TGDispatchOnMainThread(^
                {
                    [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramOfflineSpeechModelDidChangeNotification object:self];
                });
            }
        }];
        if (errorType != nil)
            return errorType;
        completed += [file[1] unsignedLongLongValue];
    }

    if (_cancelled)
        return @"CANCELLED";

    NSString *destination = [self modelDirectory];
    [fileManager removeItemAtPath:destination error:NULL];
    if (![fileManager moveItemAtPath:staging toPath:destination error:&error])
    {
        TGLog(@"OFFLINE_SPEECH install.failed %@", error);
        return @"STORAGE";
    }
    [self excludeFromBackup:[self modelsDirectory]];
    return nil;
}

- (NSString *)downloadFile:(NSArray *)file toPath:(NSString *)path progress:(void (^)(uint64_t received))progress
{
    NSString *current = [NSString stringWithFormat:@"https://%@%@%@", TGOnegramOfflineSpeechModelHost, TGOnegramOfflineSpeechModelPath, file[0]];
    NSURL *url = [NSURL URLWithString:current];
    uint64_t expectedSize = [file[1] unsignedLongLongValue];
    for (int hop = 0; hop <= TGOnegramOfflineSpeechRedirectLimit; hop++)
    {
        if (url == nil || ![[[url scheme] lowercaseString] isEqualToString:@"https"] || ([url port] != nil && [[url port] intValue] != 443))
            return @"NETWORK";
        NSString *resource = (__bridge_transfer NSString *)CFURLCopyPath((__bridge CFURLRef)url);
        NSString *query = (__bridge_transfer NSString *)CFURLCopyQueryString((__bridge CFURLRef)url, NULL);
        if (resource.length == 0)
            resource = @"/";
        if (query.length != 0)
            resource = [resource stringByAppendingFormat:@"?%@", query];

        int fd = open([path fileSystemRepresentation], O_WRONLY | O_CREAT | O_TRUNC, 0644);
        if (fd < 0)
            return @"STORAGE";
        TGOnegramOfflineSpeechTransfer *transfer = [[TGOnegramOfflineSpeechTransfer alloc] init];
        transfer->_fd = fd;
        transfer->_limit = expectedSize;
        transfer->_cancelled = &_cancelled;
        transfer->_progress = progress;
        CC_SHA256_Init(&transfer->_digest);

        const char *headers[] = {"User-Agent: Onegram", "Accept: application/octet-stream", NULL};
        OGCoreFetchRequest request;
        memset(&request, 0, sizeof(request));
        request.host = [[url host] UTF8String];
        request.port = 443;
        request.path = [resource UTF8String];
        request.headers = headers;
        request.idleTimeoutSeconds = 30;
        request.maximumBodyLength = expectedSize;
        request.isCancelled = TGOnegramOfflineSpeechTransferIsCancelled;
        request.receiveBody = TGOnegramOfflineSpeechTransferReceive;
        request.context = (__bridge void *)transfer;

        OGCoreFetchHead head;
        OGCoreFetchStatus status = OGCoreHTTPSFetch(&request, &head);
        bool closed = close(fd) == 0;
        if (status != OGCoreFetchStatusOK)
        {
            TGLog(@"OFFLINE_SPEECH fetch.failed %@ status=%d", file[0], (int)status);
            if (status == OGCoreFetchStatusCancelled || _cancelled)
                return @"CANCELLED";
            if (status == OGCoreFetchStatusRejected)
                return @"STORAGE";
            if (status == OGCoreFetchStatusCertificate)
                return @"CERTIFICATE";
            return @"NETWORK";
        }
        if (!closed)
            return @"STORAGE";
        if (head.statusCode == 200)
        {
            unsigned char digest[CC_SHA256_DIGEST_LENGTH];
            CC_SHA256_Final(digest, &transfer->_digest);
            if (transfer->_received != expectedSize || ![TGOnegramOfflineSpeechHex(digest) isEqualToString:file[2]])
            {
                unlink([path fileSystemRepresentation]);
                return @"CHECKSUM";
            }
            return nil;
        }
        if ((head.statusCode == 301 || head.statusCode == 302 || head.statusCode == 303 || head.statusCode == 307 || head.statusCode == 308) && head.location[0] != 0)
        {
            NSString *location = [[NSString alloc] initWithUTF8String:head.location];
            url = location == nil ? nil : [[NSURL URLWithString:location relativeToURL:url] absoluteURL];
            continue;
        }
        TGLog(@"OFFLINE_SPEECH fetch.status %@ code=%d", file[0], head.statusCode);
        return @"NETWORK";
    }
    return @"NETWORK";
}

#pragma mark - Recognition

- (ps_decoder_t *)loadDecoder
{
    if (_decoder != NULL)
        return _decoder;
    NSString *directory = [self modelDirectory];
    ps_config_t *config = ps_config_init(NULL);
    if (config == NULL)
        return NULL;
    ps_config_set_str(config, "hmm", [[directory stringByAppendingPathComponent:@"en-us"] fileSystemRepresentation]);
    ps_config_set_str(config, "lm", [[directory stringByAppendingPathComponent:@"en-us.lm.bin"] fileSystemRepresentation]);
    ps_config_set_str(config, "dict", [[directory stringByAppendingPathComponent:@"cmudict-en-us.dict"] fileSystemRepresentation]);
    ps_config_set_bool(config, "mmap", TRUE);
    ps_config_set_int(config, "samprate", TGOnegramOfflineSpeechSampleRate);
    _decoder = ps_init(config);
    ps_config_free(config);
    return _decoder;
}

- (bool)feedOpusFileAtPath:(NSString *)path session:(TGOnegramOfflineSpeechSession *)session
{
    int openError = 0;
    OggOpusFile *opusFile = op_open_file([path fileSystemRepresentation], &openError);
    if (opusFile == NULL)
        return false;
    TGOnegramOfflineSpeechDecimator decimator;
    TGOnegramOfflineSpeechDecimatorInit(&decimator);
    enum { TGOnegramOfflineSpeechOpusFrames = 5760 };
    opus_int16 *buffer = malloc(sizeof(opus_int16) * TGOnegramOfflineSpeechOpusFrames * 2);
    int16_t *output = malloc(sizeof(int16_t) * (TGOnegramOfflineSpeechOpusFrames / 3 + 1));
    bool success = buffer != NULL && output != NULL;
    while (success)
    {
        int frames = op_read_stereo(opusFile, buffer, TGOnegramOfflineSpeechOpusFrames * 2);
        if (frames == OP_HOLE)
            continue;
        if (frames < 0)
        {
            success = false;
            break;
        }
        if (frames == 0)
            break;
        int produced = TGOnegramOfflineSpeechDecimate(&decimator, buffer, frames, output);
        if (produced > 0)
            [session appendSamples:output count:(size_t)produced];
    }
    free(buffer);
    free(output);
    op_free(opusFile);
    return success;
}

- (bool)feedAudioFileAtPath:(NSString *)path session:(TGOnegramOfflineSpeechSession *)session
{
    ExtAudioFileRef file = NULL;
    if (ExtAudioFileOpenURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], &file) != noErr || file == NULL)
        return false;
    AudioStreamBasicDescription format;
    memset(&format, 0, sizeof(format));
    format.mSampleRate = TGOnegramOfflineSpeechSampleRate;
    format.mFormatID = kAudioFormatLinearPCM;
    format.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked;
    format.mChannelsPerFrame = 1;
    format.mBitsPerChannel = 16;
    format.mBytesPerFrame = 2;
    format.mFramesPerPacket = 1;
    format.mBytesPerPacket = 2;
    if (ExtAudioFileSetProperty(file, kExtAudioFileProperty_ClientDataFormat, sizeof(format), &format) != noErr)
    {
        ExtAudioFileDispose(file);
        return false;
    }
    enum { TGOnegramOfflineSpeechAudioFrames = 4096 };
    int16_t buffer[TGOnegramOfflineSpeechAudioFrames];
    bool success = true;
    while (true)
    {
        AudioBufferList list;
        list.mNumberBuffers = 1;
        list.mBuffers[0].mNumberChannels = 1;
        list.mBuffers[0].mDataByteSize = sizeof(buffer);
        list.mBuffers[0].mData = buffer;
        UInt32 frames = TGOnegramOfflineSpeechAudioFrames;
        if (ExtAudioFileRead(file, &frames, &list) != noErr)
        {
            success = false;
            break;
        }
        if (frames == 0)
            break;
        [session appendSamples:buffer count:frames];
    }
    ExtAudioFileDispose(file);
    return success;
}

- (bool)fileIsOgg:(NSString *)path
{
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingAtPath:path];
    NSData *data = [handle readDataOfLength:4];
    [handle closeFile];
    return data.length == 4 && memcmp(data.bytes, "OggS", 4) == 0;
}

- (void)recognizeFileAtPath:(NSString *)path completion:(void (^)(NSString *text, NSString *errorType))completion
{
    if (![self deviceSupported])
    {
        completion(nil, @"OFFLINE_MEMORY");
        return;
    }
    if ([self modelState] != TGOnegramOfflineSpeechModelStateInstalled)
    {
        completion(nil, @"OFFLINE_MODEL");
        return;
    }
    dispatch_async(_decodeQueue, ^
    {
        NSString *text = nil;
        NSString *errorType = nil;
        @autoreleasepool
        {
            ps_decoder_t *decoder = [self loadDecoder];
            ps_endpointer_t *endpointer = decoder == NULL ? NULL : ps_endpointer_init(0.0, 0.0, PS_VAD_LOOSE, TGOnegramOfflineSpeechSampleRate, 0.0);
            if (decoder == NULL || endpointer == NULL)
            {
                if (endpointer != NULL)
                    ps_endpointer_free(endpointer);
                errorType = @"OFFLINE_FAILED";
            }
            else
            {
                TGOnegramOfflineSpeechSession *session = [[TGOnegramOfflineSpeechSession alloc] init];
                session->_decoder = decoder;
                session->_endpointer = endpointer;
                session->_frameSize = ps_endpointer_frame_size(endpointer);
                session->_frame = malloc(sizeof(int16_t) * session->_frameSize);
                session->_segments = [[NSMutableArray alloc] init];
                if (session->_frame == NULL)
                    errorType = @"OFFLINE_FAILED";
                else
                {
                    bool decoded = [self fileIsOgg:path] ? [self feedOpusFileAtPath:path session:session] : [self feedAudioFileAtPath:path session:session];
                    if (decoded)
                        text = [session finish];
                    else
                    {
                        if (session->_inUtterance)
                        {
                            session->_inUtterance = false;
                            ps_end_utt(decoder);
                        }
                        errorType = @"OFFLINE_AUDIO";
                    }
                    free(session->_frame);
                }
                ps_endpointer_free(endpointer);
            }
        }
        completion(errorType == nil ? (text ?: @"") : nil, errorType);
    });
}

@end
