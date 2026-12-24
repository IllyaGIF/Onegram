#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <AVFoundation/AVFoundation.h>

@interface OGMediaCompressionTask : NSObject

@property (nonatomic, copy) NSString *source;
@property (nonatomic, copy) NSString *destination;
@property (nonatomic, copy) void (^completion)(NSString *, NSString *);
@property (nonatomic, strong) AVAssetExportSession *exporter;
@property (nonatomic) BOOL includeAudio;
@property (atomic) BOOL cancelled;
@property (atomic) BOOL finished;

- (void)start;
- (void)cancel;

@end

static NSMutableSet *OGCompressionTasks(void)
{
    static NSMutableSet *tasks;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ tasks = [[NSMutableSet alloc] init]; });
    return tasks;
}

@implementation OGMediaCompressionTask

- (void)complete:(NSString *)path error:(NSString *)error
{
    @synchronized (self)
    {
        if (_finished)
            return;
        _finished = YES;
    }
    if (_cancelled)
    {
        path = nil;
        error = @"Video compression cancelled";
    }
    if (path == nil)
        [[NSFileManager defaultManager] removeItemAtPath:_destination error:NULL];
    dispatch_async(dispatch_get_main_queue(), ^{
        void (^callback)(NSString *, NSString *) = self.completion;
        self.completion = nil;
        self.exporter = nil;
        if (callback != nil)
            callback(path, error);
        [OGCompressionTasks() removeObject:self];
    });
}

- (void)prepare
{
    @autoreleasepool
    {
        if (_cancelled)
        {
            [self complete:nil error:@"Video compression cancelled"];
            return;
        }
        AVURLAsset *sourceAsset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:_source] options:nil];
        NSArray *videoTracks = [sourceAsset tracksWithMediaType:AVMediaTypeVideo];
        if (videoTracks.count == 0 || !CMTIME_IS_VALID(sourceAsset.duration) || CMTIME_COMPARE_INLINE(sourceAsset.duration, <=, kCMTimeZero))
        {
            [self complete:nil error:@"Input video has no decodable track"];
            return;
        }
        AVAsset *asset = sourceAsset;
        if (!_includeAudio)
        {
            AVMutableComposition *composition = [AVMutableComposition composition];
            AVMutableCompositionTrack *video = [composition addMutableTrackWithMediaType:AVMediaTypeVideo
                                                                       preferredTrackID:kCMPersistentTrackID_Invalid];
            NSError *insertError = nil;
            AVAssetTrack *original = [videoTracks objectAtIndex:0];
            if (![video insertTimeRange:CMTimeRangeMake(kCMTimeZero, sourceAsset.duration)
                               ofTrack:original atTime:kCMTimeZero error:&insertError])
            {
                [self complete:nil error:insertError.localizedDescription ?: @"Could not read video track"];
                return;
            }
            video.preferredTransform = original.preferredTransform;
            asset = composition;
        }
        NSArray *presets = [AVAssetExportSession exportPresetsCompatibleWithAsset:asset];
        NSString *preset = [presets containsObject:AVAssetExportPreset1280x720] ? AVAssetExportPreset1280x720 :
                           ([presets containsObject:AVAssetExportPresetMediumQuality] ? AVAssetExportPresetMediumQuality : nil);
        if (preset == nil)
        {
            [self complete:nil error:@"No compatible H.264 export preset on this device"];
            return;
        }
        AVAssetExportSession *exporter = [[AVAssetExportSession alloc] initWithAsset:asset presetName:preset];
        if (exporter == nil || ![exporter.supportedFileTypes containsObject:AVFileTypeMPEG4])
        {
            [self complete:nil error:@"MP4 export is unsupported on this device"];
            return;
        }
        exporter.outputFileType = AVFileTypeMPEG4;
        exporter.outputURL = [NSURL fileURLWithPath:_destination];
        exporter.shouldOptimizeForNetworkUse = YES;
        @synchronized (self)
        {
            if (_cancelled)
            {
                [self complete:nil error:@"Video compression cancelled"];
                return;
            }
            _exporter = exporter;
        }
        [exporter exportAsynchronouslyWithCompletionHandler:^{
            if (exporter.status != AVAssetExportSessionStatusCompleted)
            {
                [self complete:nil error:exporter.error.localizedDescription ?: @"Video export failed"];
                return;
            }
            NSDictionary *originalAttributes = [[NSFileManager defaultManager] attributesOfItemAtPath:self.source error:NULL];
            NSDictionary *resultAttributes = [[NSFileManager defaultManager] attributesOfItemAtPath:self.destination error:NULL];
            unsigned long long originalSize = [originalAttributes fileSize];
            unsigned long long resultSize = [resultAttributes fileSize];
            if (resultSize == 0 || resultSize >= originalSize * .9)
            {
                [[NSFileManager defaultManager] removeItemAtPath:self.destination error:NULL];
                [self complete:self.source error:nil];
            }
            else
                [self complete:self.destination error:nil];
        }];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(300 * NSEC_PER_SEC)),
                       dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            if (!self.finished)
            {
                [self cancel];
                [self complete:nil error:@"Video compression timed out"];
            }
        });
    }
}

- (void)start
{
    [OGCompressionTasks() addObject:self];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{ [self prepare]; });
}

- (void)cancel
{
    _cancelled = YES;
    AVAssetExportSession *exporter = _exporter;
    if (exporter != nil)
        [exporter cancelExport];
}

@end

@interface OGPluginMediaCompression : NSObject

+ (id)compressVideo:(NSString *)source options:(NSDictionary *)options completion:(void (^)(NSString *, NSString *))completion;

@end

@implementation OGPluginMediaCompression

+ (id)compressVideo:(NSString *)source options:(NSDictionary *)options completion:(void (^)(NSString *, NSString *))completion
{
    if (![NSThread isMainThread] || ![source isKindOfClass:[NSString class]] ||
        ![options isKindOfClass:[NSDictionary class]] || completion == nil)
        return nil;
    NSString *destination = options[@"path"];
    if (![destination isKindOfClass:[NSString class]] || ![source isAbsolutePath] ||
        ![destination isAbsolutePath] || ![[[destination pathExtension] lowercaseString] isEqualToString:@"mp4"])
        return nil;
    NSString *resolvedSource = OGPythonAuditReadablePath(source);
    NSString *resolvedDestination = OGPythonAuditWritablePath(destination);
    if (resolvedSource == nil || resolvedDestination == nil ||
        [[NSFileManager defaultManager] fileExistsAtPath:resolvedDestination])
        return nil;
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:resolvedSource error:NULL];
    if (attributes == nil || [attributes fileSize] == 0 || [attributes fileSize] > 96 * 1024 * 1024)
        return nil;
    OGMediaCompressionTask *task = [[OGMediaCompressionTask alloc] init];
    task.source = resolvedSource;
    task.destination = resolvedDestination;
    task.includeAudio = [options[@"include_audio"] boolValue];
    task.completion = completion;
    [task start];
    return task;
}

@end

#endif
