#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>
#import <UIKit/UIKit.h>

#include "image/image.h"
#include "media/hls_http.h"
#include "media/hls_variants.h"
#include "media/media_types.h"
#include "media_backend.h"
#include "platform/trace.h"

#include <math.h>

namespace {

constexpr mh::usize kPreviewSide = 640;
constexpr mh::usize kHighDefinitionHeight = 720;
constexpr NSUInteger kMaximumPlaylistSize = 1u << 20;
constexpr NSTimeInterval kPlaylistTimeout = 10;

enum class Colors : mh::u8 { Unknown, StandardDefinition, HighDefinition };

struct PlaybackControl {
    mh::platform::Mutex mutex;
    mh::media::Snapshot latest;
    double requestedTarget { 0 };
    double wantedRate { 1 };
    double wantedGain { 1 };
    unsigned requests { 0 };
    unsigned plays { 0 };
    bool advancing { false };
    bool wantsPlaying { false };
    bool wantsRest { false };
    Colors colors { Colors::Unknown };
    mh::media::Track tracks[mh::media::kMaximumTracks];
    mh::u32 trackCount { 0 };
    mh::u32 chosenTracks { 0 };
    mh::u32 enabledTracks { 0 };
};

struct FilePlayback {
    double target { 0 };
    unsigned seek { 0 };
    bool seekPending { false };
    bool seeking { false };
    bool starting { false };
};

struct StreamPlayback {
    mh::Ref<mh::media::MseSession> session;
    double origin { 0 };
    double target { 0 };
    double position { 0 };
    double nextAttempt { 0 };
    double observed { -1 };
    double movedAt { 0 };
    unsigned failures { 0 };
    unsigned serial { 0 };
    bool relocating { true };
    bool positioned { false };
    bool positioning { false };
    bool advanced { false };
    bool failed { false };
};

}

@protocol MHAudiblePlayer
- (void)setVolume:(float)volume;
- (void)setMuted:(BOOL)muted;
@end

@interface AVPlayerItem (Resolution)
- (void)setPreferredMaximumResolution:(CGSize)size;
@end

@interface MHInlineMedia : NSObject {
@public
    AVPlayer* player;
    AVPlayerItem* item;
    NSURL* address;
    NSURL* fitted;
    void* playlist;
    AVPlayerItemVideoOutput* output;
    AVAssetImageGenerator* generator;
    CGImageRef generated;
    CMTime requested;
    BOOL generating;
    BOOL stopped;
    BOOL video;
    BOOL playing;
    BOOL audible;
    BOOL keepsScreenOn;
    BOOL resting;
    BOOL waking;
    BOOL fitting;
    double gain;
    double playbackRate;
    float refusedRate;
    BOOL gainApplied;
    BOOL tracksApplied;
    mh::u32 chosenTracks;
    mh::u32 enabledTracks;
    unsigned answered;
    unsigned started;
    AVPlayerLayer* layer;
    mh::image::LiveSurface* surface;
    StreamPlayback* stream;
    PlaybackControl control;
    FilePlayback file;
}
@end

@implementation MHInlineMedia
- (void)closePlaylist
{
    [fitted release];
    fitted = nil;
    void* const server = playlist;
    playlist = nullptr;
    if (server)
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{ mh::media::closeHlsPlaylist(server); });
}

- (void)dealloc
{
    [generator cancelAllCGImageGeneration];
    if (generated)
        CGImageRelease(generated);
    [generator release];
    [output release];
    [layer release];
    if (surface)
        mh::Ref<mh::image::LiveSurface>::adopt(surface).reset();
    if (stream) {
        mh::destroyAt(stream);
        mh::memory::deallocate(mh::Pool::Image, stream, sizeof(StreamPlayback));
    }
    [player release];
    [item release];
    [address release];
    [self closePlaylist];
    [super dealloc];
}
@end

namespace mh::media {

bool available()
{
    return [AVPlayer class] != Nil;
}

static NSString* stringFrom(StringView text)
{
    return [[[NSString alloc] initWithBytes:text.data() length:text.length() encoding:NSUTF8StringEncoding] autorelease];
}

bool plays(StringView type, StringView codecs)
{
    if (!available())
        return false;
    @autoreleasepool {
        if ([AVURLAsset respondsToSelector:@selector(isPlayableExtendedMIMEType:)]) {
            NSString* mime = stringFrom(type);
            NSString* list = stringFrom(codecs);
            if (!mime || !list)
                return false;
            return [AVURLAsset isPlayableExtendedMIMEType:[list length] ? [NSString stringWithFormat:@"%@; codecs=\"%@\"", mime, list] : mime];
        }
    }
    static const StringView kTypes[] = { "video/mp4", "video/x-m4v", "video/quicktime", "video/3gpp", "audio/mp4", "audio/x-m4a", "audio/aac",
        "audio/mpeg", "audio/mp3", "audio/wav", "audio/x-wav", "application/vnd.apple.mpegurl", "application/x-mpegurl", "audio/mpegurl", "audio/x-mpegurl" };
    static const StringView kCodecs[] = { "avc1", "mp4a" };
    return matchesMediaType({ kTypes, sizeof(kTypes) / sizeof(*kTypes) }, { kCodecs, sizeof(kCodecs) / sizeof(*kCodecs) }, type, codecs);
}

static AVPlayerLayer* createLayer(AVPlayer* player)
{
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    AVPlayerLayer* const layer = [[AVPlayerLayer playerLayerWithPlayer:player] retain];
    layer.anchorPoint = CGPointZero;
    layer.videoGravity = AVLayerVideoGravityResize;
    CGColorSpaceRef const colors = CGColorSpaceCreateDeviceRGB();
    const CGFloat components[] { 0, 0, 0, 1 };
    CGColorRef const black = CGColorCreate(colors, components);
    layer.backgroundColor = black;
    CGColorRelease(black);
    CGColorSpaceRelease(colors);
    [CATransaction commit];
    return layer;
}

static AVPlayerItemVideoOutput* createOutput()
{
    return [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
        (NSString*)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
    }];
}

static AVAssetImageGenerator* createGenerator(AVAsset* asset)
{
    AVAssetImageGenerator* const generator = [[AVAssetImageGenerator alloc] initWithAsset:asset];
    generator.maximumSize = CGSizeMake(480, 360);
    generator.appliesPreferredTrackTransform = YES;
    generator.requestedTimeToleranceBefore = kCMTimeZero;
    generator.requestedTimeToleranceAfter = kCMTimeZero;
    return generator;
}

static CGSize screenPixels()
{
    UIScreen* const screen = [UIScreen mainScreen];
    const CGSize size = screen.bounds.size;
    return CGSizeMake(size.width * screen.scale, size.height * screen.scale);
}

static bool limitsResolution()
{
    return [AVPlayerItem instancesRespondToSelector:@selector(setPreferredMaximumResolution:)];
}

static bool needsFittedPlaylist(NSURL* url)
{
    return [[url.path pathExtension] caseInsensitiveCompare:@"m3u8"] == NSOrderedSame && !limitsResolution()
        && [NSURLConnection respondsToSelector:@selector(sendAsynchronousRequest:queue:completionHandler:)];
}

static AVPlayerItem* createItem(NSURL* url)
{
    AVPlayerItem* const item = [[AVPlayerItem alloc] initWithURL:url];
    if (limitsResolution()) {
        const CGSize size = screenPixels();
        const CGFloat side = max(size.width, size.height);
        [item setPreferredMaximumResolution:CGSizeMake(side, side)];
    }
    return item;
}

static void fitPlaylist(MHInlineMedia* media);

static void* createPlayer(StringView source, bool video, bool file)
{
    @autoreleasepool {
        NSString* text = [[NSString alloc] initWithBytes:source.data() length:source.length() encoding:NSUTF8StringEncoding];
        NSURL* url = file ? [NSURL fileURLWithPath:text] : [NSURL URLWithString:text];
        [text release];
        if (!url)
            return nullptr;
        MHInlineMedia* media = [[MHInlineMedia alloc] init];
        media->address = [url retain];
        media->fitting = video && !file && needsFittedPlaylist(url);
        media->item = media->fitting ? nil : createItem(url);
        media->player = media->fitting ? [[AVPlayer alloc] init] : [[AVPlayer alloc] initWithPlayerItem:media->item];
        media->video = video;
        media->gain = 1;
        media->playbackRate = 1;
        if (!media->player || (!media->item && !media->fitting)) {
            [media release];
            return nullptr;
        }
        if (video && media->item && !NSClassFromString(@"AVPlayerItemVideoOutput")) {
            media->generator = createGenerator(media->item.asset);
            media->requested = kCMTimeInvalid;
        }
        if (video)
            media->layer = createLayer(media->player);
        if (media->fitting)
            dispatch_async(dispatch_get_main_queue(), ^{ fitPlaylist(media); });
        return media;
    }
}

void* createMsePlayer(StringView source, bool video, const void* owner)
{
    auto session = findMseSession(mseSessionOf(source), owner);
    if (!session)
        return nullptr;
    @autoreleasepool {
        MHInlineMedia* media = [[MHInlineMedia alloc] init];
        media->player = [[AVPlayer alloc] init];
        media->video = video;
        media->gain = 1;
        media->playbackRate = 1;
        media->stream = constructAt<StreamPlayback>(memory::allocate(Pool::Image, sizeof(StreamPlayback)));
        media->stream->session = move(session);
        if (video)
            media->layer = createLayer(media->player);
        return media;
    }
}

void* create(StringView source, bool video)
{
    return createPlayer(source, video, false);
}

void* createFile(StringView path, bool video, bool stillGrowing)
{
    return stillGrowing ? nullptr : createPlayer(path, video, true);
}

static void keepScreenOn(MHInlineMedia* media, BOOL keeps)
{
    static unsigned count = 0;
    if (media->keepsScreenOn == keeps)
        return;
    media->keepsScreenOn = keeps;
    count = keeps ? count + 1 : count - 1;
    [UIApplication sharedApplication].idleTimerDisabled = count > 0;
}

static void replaceGenerator(MHInlineMedia* media, AVAssetImageGenerator* generator)
{
    AVAssetImageGenerator* previous = nil;
    {
        platform::MutexLocker lock(media->control.mutex);
        previous = media->generator;
        media->generator = generator;
    }
    [previous cancelAllCGImageGeneration];
    [previous release];
}

void destroy(void* opaque)
{
    MHInlineMedia* media = (MHInlineMedia*)opaque;
    if (!media)
        return;
    @autoreleasepool {
        @synchronized(media) {
            media->stopped = YES;
        }
        replaceGenerator(media, nil);
        if (media->stream)
            closeHlsStream(media->stream->session->id, media->stream->session->owner);
        dispatch_async(dispatch_get_main_queue(), ^{
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            keepScreenOn(media, NO);
            [media->player pause];
            media->layer.player = nil;
            [media->player replaceCurrentItemWithPlayerItem:nil];
            [CATransaction commit];
            [media release];
        });
    }
}

static void applyGain(MHInlineMedia* media)
{
    if (media->gainApplied || media->item.status != AVPlayerItemStatusReadyToPlay)
        return;
    if ([media->player respondsToSelector:@selector(setVolume:)]) {
        id<MHAudiblePlayer> player = (id<MHAudiblePlayer>)media->player;
        [player setVolume:static_cast<float>(media->gain)];
        [player setMuted:media->gain == 0];
        media->gainApplied = YES;
        return;
    }
    if (media->stream) {
        media->tracksApplied = NO;
        media->gainApplied = YES;
        return;
    }
    NSArray* tracks = [media->item.asset tracksWithMediaType:AVMediaTypeAudio];
    NSMutableArray* parameters = [NSMutableArray arrayWithCapacity:tracks.count];
    for (AVAssetTrack* track in tracks) {
        AVMutableAudioMixInputParameters* input = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
        [input setVolume:static_cast<float>(media->gain) atTime:kCMTimeZero];
        [parameters addObject:input];
    }
    AVMutableAudioMix* mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = parameters;
    media->item.audioMix = mix;
    media->gainApplied = YES;
}

static bool changesVolume(MHInlineMedia* media)
{
    return !media->stream || [media->player respondsToSelector:@selector(setVolume:)];
}

static Colors colorsNamed(CFTypeRef matrix)
{
    return matrix && CFEqual(matrix, kCVImageBufferYCbCrMatrix_ITU_R_709_2) ? Colors::HighDefinition : Colors::StandardDefinition;
}

static Colors colorsOf(AVAssetTrack* track)
{
    id const description = track.formatDescriptions.lastObject;
    return description ? colorsNamed(CMFormatDescriptionGetExtension(static_cast<CMFormatDescriptionRef>(description), kCVImageBufferYCbCrMatrixKey)) : Colors::Unknown;
}

static void applyTracks(MHInlineMedia* media)
{
    if (media->tracksApplied || media->item.status != AVPlayerItemStatusReadyToPlay)
        return;
    Track known[kMaximumTracks];
    u32 count = 0;
    Colors colors = Colors::Unknown;
    for (AVPlayerItemTrack* track in media->item.tracks) {
        AVAssetTrack* const source = track.assetTrack;
        const bool audio = [source.mediaType isEqualToString:AVMediaTypeAudio];
        if ((!audio && ![source.mediaType isEqualToString:AVMediaTypeVideo]) || count == kMaximumTracks)
            continue;
        if (!audio && colors == Colors::Unknown)
            colors = colorsOf(source);
        const u32 bit = 1u << count;
        const bool silent = audio && media->gain <= 0 && !changesVolume(media);
        bool enabled = track.enabled;
        if (media->chosenTracks & bit)
            enabled = media->enabledTracks & bit;
        else if (audio && !changesVolume(media))
            enabled = true;
        if (track.enabled != (enabled && !silent))
            track.enabled = enabled && !silent;
        Track& described = known[count++];
        described.id = static_cast<u32>(source.trackID);
        described.audio = audio;
        described.enabled = enabled;
        NSString* const language = source.extendedLanguageTag ?: source.languageCode;
        if (language && ![language isEqualToString:@"und"])
            [language getCString:described.language maxLength:sizeof(described.language) encoding:NSASCIIStringEncoding];
    }
    if (!count)
        return;
    media->tracksApplied = YES;
    platform::MutexLocker lock(media->control.mutex);
    for (u32 index = 0; index < count; ++index)
        media->control.tracks[index] = known[index];
    media->control.trackCount = count;
    media->control.colors = colors;
}

static void replaceOutput(MHInlineMedia* media, AVPlayerItemVideoOutput* output)
{
    AVPlayerItemVideoOutput* previous = nil;
    {
        platform::MutexLocker lock(media->control.mutex);
        previous = media->output;
        media->output = output;
    }
    [previous release];
}

static void loadStream(MHInlineMedia* media)
{
    StreamPlayback& stream = *media->stream;
    const double now = CACurrentMediaTime();
    if (now < stream.nextAttempt)
        return;
    stream.nextAttempt = now + .1;
    HlsAddress address;
    if (!openHlsHttp(stream.session->id, stream.session->owner, static_cast<i64>(stream.target * 1000000), address))
        return;
    replaceOutput(media, nil);
    [media->item release];
    media->item = [[AVPlayerItem alloc] initWithURL:[NSURL URLWithString:[NSString stringWithUTF8String:address.url]]];
    [media->player replaceCurrentItemWithPlayerItem:media->item];
    media->gainApplied = NO;
    media->tracksApplied = NO;
    ++stream.serial;
    stream.origin = static_cast<double>(address.origin) / 1000000;
    stream.relocating = false;
    stream.positioned = false;
    stream.positioning = false;
}

static void relocateStream(StreamPlayback& stream, double target)
{
    stream.target = stream.position = target;
    stream.relocating = true;
    stream.nextAttempt = 0;
}

static void positionStream(MHInlineMedia* media)
{
    StreamPlayback& stream = *media->stream;
    const double offset = stream.target - stream.origin;
    if (offset <= .02) {
        stream.positioned = true;
        return;
    }
    const CMTime time = CMTimeMakeWithSeconds(offset, 90000);
    if (![media->player respondsToSelector:@selector(seekToTime:toleranceBefore:toleranceAfter:completionHandler:)]) {
        [media->player seekToTime:time toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
        stream.positioned = true;
        return;
    }
    stream.positioning = true;
    const unsigned serial = stream.serial;
    [media->player seekToTime:time toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL) {
        if (media->stream->serial == serial)
            media->stream->positioned = true;
    }];
}

static void applyRate(MHInlineMedia* media)
{
    const float wanted = static_cast<float>(media->playbackRate);
    const float accepted = media->refusedRate > 0 && wanted >= media->refusedRate ? 1 : wanted;
    if (media->player.rate == accepted)
        return;
    media->player.rate = accepted;
    if (media->player.rate == accepted)
        return;
    if (wanted > 1)
        media->refusedRate = wanted;
    media->player.rate = 1;
}

static double maximumRate(MHInlineMedia* media)
{
    const bool stretchesTime = [media->item respondsToSelector:@selector(audioTimePitchAlgorithm)];
    const bool speedsUp = stretchesTime || ![media->item respondsToSelector:@selector(canPlayFastForward)] || media->item.canPlayFastForward;
    return speedsUp && media->refusedRate == 0 ? 0 : 1;
}

static bool endedAt(const MseSession& session, double position, bool stalled)
{
    return session.ended && !session.error && (position >= session.durationSec - .1 || (stalled && position >= session.durationSec - 1));
}

static Snapshot advanceStream(MHInlineMedia* media)
{
    constexpr unsigned maximumFailures = 4;
    constexpr unsigned maximumInterruptions = 9;
    constexpr double longestPause = 8;
    constexpr double frozenAfter = 1;
    StreamPlayback& stream = *media->stream;
    Snapshot result;
    MseSession& session = *stream.session;
    const auto status = media->item ? media->item.status : AVPlayerItemStatusUnknown;
    if (!stream.relocating && (status == AVPlayerItemStatusFailed || media->player.status == AVPlayerStatusFailed)) {
        NSError* const error = media->item.error ?: media->player.error;
        ++stream.failures;
        platform::trace::event("media.failure", platform::trace::navigation(), "count=%u position=%.1f code=%ld", stream.failures, stream.position,
            static_cast<long>(error.code));
        stream.failed = stream.failures >= (stream.advanced ? maximumInterruptions : maximumFailures);
        relocateStream(stream, stream.position);
        stream.nextAttempt = CACurrentMediaTime() + min(longestPause, ldexp(.25, static_cast<int>(stream.failures)));
    }
    if (stream.relocating)
        loadStream(media);
    const bool ready = !stream.relocating && media->item.status == AVPlayerItemStatusReadyToPlay;
    if (ready && !stream.positioned && !stream.positioning)
        positionStream(media);
    const bool positioned = ready && stream.positioned;
    bool stalled = positioned && (media->player.rate == 0 || !media->item.playbackLikelyToKeepUp);
    if (positioned) {
        applyGain(media);
        applyTracks(media);
        const double current = CMTimeGetSeconds(media->player.currentTime);
        const double now = CACurrentMediaTime();
        if (current != stream.observed || media->player.rate == 0) {
            stream.observed = current;
            stream.movedAt = now;
        }
        stalled = stalled || now - stream.movedAt >= frozenAfter;
        if (isfinite(current) && current >= 0) {
            stream.position = stream.origin + current;
            if (stream.position > stream.target + 1) {
                stream.failures = 0;
                stream.advanced = true;
            }
        }
    }
    {
        platform::MutexLocker lock(session.mutex);
        session.playbackUs = static_cast<i64>(stream.position * 1000000);
        bool configured = !session.buffers.isEmpty() && !isnan(session.durationSec);
        for (const auto& buffer : session.buffers)
            configured = configured && (buffer.audio.configured || buffer.video.configured);
        if (session.error)
            result.status = static_cast<u8>(session.error + 2);
        else if (stream.failed)
            result.status = 4;
        else if (configured)
            result.status = 1;
        result.duration = session.durationSec;
        if (const auto* track = media->video ? session.track(false) : nullptr) {
            result.width = track->config ? track->config->width : 0;
            result.height = track->config ? track->config->height : 0;
        }
        result.ended = positioned && endedAt(session, stream.position, stalled);
        if (result.ended)
            stream.position = session.durationSec;
    }
    if (positioned) {
        const double length = CMTimeGetSeconds(media->item.duration);
        if (result.ended)
            [media->player pause];
        else if (isfinite(length) && stream.position - stream.origin >= length - .1)
            relocateStream(stream, stream.position);
        else if (media->playing && (media->player.rate != 0 || media->item.playbackLikelyToKeepUp || media->item.playbackBufferFull))
            applyRate(media);
        else if (!media->playing && media->player.rate != 0)
            [media->player pause];
    } else if (stream.relocating && media->player.rate != 0) {
        [media->player pause];
    }
    result.seeking = !positioned;
    result.maximumRate = positioned ? maximumRate(media) : 0;
    result.time = stream.position;
    result.playing = positioned && media->playing && !stalled && !result.ended;
    return result;
}

static void positionFile(MHInlineMedia* media)
{
    FilePlayback& file = media->file;
    file.seekPending = false;
    const CMTime time = CMTimeMakeWithSeconds(file.target, 90000);
    if (![media->player respondsToSelector:@selector(seekToTime:toleranceBefore:toleranceAfter:completionHandler:)]) {
        [media->player seekToTime:time toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
        return;
    }
    file.seeking = true;
    const unsigned serial = ++file.seek;
    [media->player seekToTime:time toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL) {
        if (media->file.seek == serial)
            media->file.seeking = false;
    }];
}

static Snapshot advanceFile(MHInlineMedia* media)
{
    FilePlayback& file = media->file;
    Snapshot result;
    const auto status = media->item.status;
    if (status == AVPlayerItemStatusFailed || media->player.status == AVPlayerStatusFailed) {
        result.status = 2;
        return result;
    }
    if (status == AVPlayerItemStatusReadyToPlay && file.seekPending)
        positionFile(media);
    if (!media->playing) {
        if (media->player.rate != 0)
            [media->player pause];
    } else if (file.starting || (media->player.rate != 0 && media->player.rate != static_cast<float>(media->playbackRate))) {
        media->player.rate = static_cast<float>(media->playbackRate);
    }
    file.starting = false;
    if (status != AVPlayerItemStatusReadyToPlay)
        return result;
    applyGain(media);
    applyTracks(media);
    result.status = 1;
    result.seeking = file.seekPending || file.seeking;
    const double current = result.seeking ? file.target : CMTimeGetSeconds(media->player.currentTime);
    result.time = isfinite(current) && current >= 0 ? current : 0;
    const CMTime duration = media->item.duration;
    result.duration = CMTIME_IS_INDEFINITE(duration) ? INFINITY : CMTimeGetSeconds(duration);
    const CGSize size = media->item.presentationSize;
    if (media->video && size.width > 0 && size.width <= 16384 && size.height > 0 && size.height <= 16384) {
        result.width = static_cast<u32>(size.width);
        result.height = static_cast<u32>(size.height);
    }
    result.playing = media->player.rate != 0;
    result.ended = !result.seeking && isfinite(result.duration) && result.duration > 0 && result.time >= result.duration - .025 && !result.playing;
    return result;
}

static void showLayer(MHInlineMedia* media, u32 width, u32 height)
{
    if (media->surface || !width || !height || !media->layer.readyForDisplay)
        return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    media->layer.bounds = CGRectMake(0, 0, width, height);
    [CATransaction commit];
    auto created = image::LiveSurface::create(width, height, true);
    created->adoptLayer([media->layer retain], [](void* layer) { [static_cast<AVPlayerLayer*>(layer) release]; });
    created->setReady(true);
    __atomic_store_n(&media->surface, created.leak(), __ATOMIC_RELEASE);
}

static void attachItem(MHInlineMedia* media, AVPlayerItem* item)
{
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [media->item release];
    media->item = item;
    media->layer.player = item ? media->player : nil;
    [media->player replaceCurrentItemWithPlayerItem:item];
    [CATransaction commit];
    media->gainApplied = NO;
    media->tracksApplied = NO;
}

static void rest(MHInlineMedia* media)
{
    media->resting = YES;
    media->waking = NO;
    keepScreenOn(media, NO);
    [media->player pause];
    if (media->stream) {
        relocateStream(*media->stream, media->stream->position);
    } else {
        FilePlayback& file = media->file;
        const double current = CMTimeGetSeconds(media->player.currentTime);
        if (!file.seekPending && !file.seeking && media->item.status == AVPlayerItemStatusReadyToPlay && isfinite(current) && current >= 0)
            file.target = current;
        file.seekPending = true;
        file.seeking = false;
        ++file.seek;
    }
    replaceOutput(media, nil);
    replaceGenerator(media, nil);
    attachItem(media, nil);
}

static void openAddress(MHInlineMedia* media)
{
    media->waking = YES;
    attachItem(media, createItem(media->fitted ?: media->address));
    if (media->video && !NSClassFromString(@"AVPlayerItemVideoOutput")) {
        media->requested = kCMTimeInvalid;
        replaceGenerator(media, createGenerator(media->item.asset));
    }
    media->file.starting = media->playing;
}

static void adoptPlaylist(MHInlineMedia* media, NSURLResponse* response, NSData* data)
{
    const bool answered = ![response isKindOfClass:[NSHTTPURLResponse class]] || static_cast<NSHTTPURLResponse*>(response).statusCode == 200;
    if (!answered || ![data length] || [data length] > kMaximumPlaylistSize)
        return;
    const char* const address = [[response.URL absoluteString] UTF8String];
    net::Url base;
    if (!address || !net::Url::parse(StringView::fromCString(address), nullptr, base))
        return;
    const CGSize pixels = screenPixels();
    Vector<u8, Pool::Image> playlist;
    if (!fitHlsVariants(StringView(static_cast<const char*>([data bytes]), [data length]), base, { static_cast<u32>(pixels.width), static_cast<u32>(pixels.height) }, playlist))
        return;
    HlsAddress local;
    media->playlist = openHlsPlaylist(move(playlist), local);
    if (media->playlist)
        media->fitted = [[NSURL alloc] initWithString:[NSString stringWithUTF8String:local.url]];
}

static void fitPlaylist(MHInlineMedia* media)
{
    if (media->stopped)
        return;
    NSURLRequest* const request = [NSURLRequest requestWithURL:media->address cachePolicy:NSURLRequestUseProtocolCachePolicy timeoutInterval:kPlaylistTimeout];
    [NSURLConnection sendAsynchronousRequest:request queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse* response, NSData* data, NSError*) {
        media->fitting = NO;
        if (media->stopped)
            return;
        adoptPlaylist(media, response, data);
        if (!media->resting)
            openAddress(media);
    }];
}

static void wake(MHInlineMedia* media)
{
    media->resting = NO;
    if (media->stream) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        media->layer.player = media->player;
        [CATransaction commit];
        return;
    }
    if (!media->fitting)
        openAddress(media);
}

static void schedule(MHInlineMedia* media)
{
    if (media->control.advancing)
        return;
    media->control.advancing = true;
    dispatch_async(dispatch_get_main_queue(), ^{
        PlaybackControl& control = media->control;
        unsigned request = 0;
        bool wantsRest = false;
        {
            platform::MutexLocker lock(control.mutex);
            control.advancing = false;
            request = control.requests;
            media->playing = control.wantsPlaying;
            media->playbackRate = control.wantedRate;
            media->gainApplied = media->gainApplied && media->gain == control.wantedGain;
            media->gain = control.wantedGain;
            wantsRest = control.wantsRest;
            media->tracksApplied = media->tracksApplied && media->chosenTracks == control.chosenTracks && media->enabledTracks == control.enabledTracks;
            media->chosenTracks = control.chosenTracks;
            media->enabledTracks = control.enabledTracks;
            media->file.starting = media->file.starting || media->started != control.plays;
            media->started = control.plays;
            if (request != media->answered) {
                media->answered = request;
                media->file.target = control.requestedTarget;
                media->file.seekPending = true;
                if (media->stream)
                    relocateStream(*media->stream, control.requestedTarget);
            }
        }
        if (media->stopped)
            return;
        if (wantsRest && !media->resting)
            rest(media);
        else if (!wantsRest && media->resting)
            wake(media);
        if (media->resting || media->fitting)
            return;
        if (media->fitted && media->item.status == AVPlayerItemStatusFailed) {
            [media closePlaylist];
            replaceOutput(media, nil);
            openAddress(media);
        }
        if (media->playing && media->gain > 0 && !media->audible) {
            media->audible = YES;
            [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:nil];
        }
        const Snapshot result = media->stream ? advanceStream(media) : advanceFile(media);
        if (media->video && !media->output && media->item.status == AVPlayerItemStatusReadyToPlay && NSClassFromString(@"AVPlayerItemVideoOutput")) {
            AVPlayerItemVideoOutput* const output = createOutput();
            [media->item addOutput:output];
            replaceOutput(media, output);
        }
        keepScreenOn(media, media->video && media->playing && !result.ended);
        showLayer(media, result.width, result.height);
        if (media->waking) {
            if (!result.status)
                return;
            media->waking = NO;
            media->file.starting = media->playing;
        }
        platform::MutexLocker lock(control.mutex);
        if (request == control.requests)
            control.latest = result;
    });
}

template <class Change> static void change(MHInlineMedia* media, Change apply)
{
    platform::MutexLocker lock(media->control.mutex);
    apply(media->control);
    schedule(media);
}

void configure(void* opaque, bool muted, double volume)
{
    change(static_cast<MHInlineMedia*>(opaque), [&](PlaybackControl& control) { control.wantedGain = muted ? 0 : volume; });
}

void setPlaybackRate(void* opaque, double rate)
{
    if (!isfinite(rate) || rate <= 0)
        return;
    change(static_cast<MHInlineMedia*>(opaque), [&](PlaybackControl& control) { control.wantedRate = rate; });
}

void play(void* opaque)
{
    change(static_cast<MHInlineMedia*>(opaque), [](PlaybackControl& control) {
        control.wantsPlaying = true;
        ++control.plays;
    });
}

void pause(void* opaque)
{
    change(static_cast<MHInlineMedia*>(opaque), [](PlaybackControl& control) { control.wantsPlaying = false; });
}

void setResting(void* opaque, bool resting)
{
    change(static_cast<MHInlineMedia*>(opaque), [&](PlaybackControl& control) {
        control.wantsRest = resting;
        control.latest.playing = control.latest.playing && !resting;
    });
}

void seek(void* opaque, double seconds)
{
    if (!isfinite(seconds) || seconds < 0 || seconds > 1e10)
        return;
    change(static_cast<MHInlineMedia*>(opaque), [&](PlaybackControl& control) {
        control.requestedTarget = seconds;
        ++control.requests;
        control.latest.time = seconds;
        control.latest.seeking = true;
        control.latest.playing = false;
        control.latest.ended = false;
    });
}

Snapshot snapshot(void* opaque)
{
    Snapshot result;
    change(static_cast<MHInlineMedia*>(opaque), [&](PlaybackControl& control) { result = control.latest; });
    return result;
}

u32 tracks(void* opaque, Track* out, u32 capacity)
{
    auto& control = static_cast<MHInlineMedia*>(opaque)->control;
    platform::MutexLocker lock(control.mutex);
    const u32 count = control.trackCount < capacity ? control.trackCount : capacity;
    for (u32 index = 0; index < count; ++index)
        out[index] = control.tracks[index];
    return count;
}

void chooseTrack(void* opaque, u32 index, bool enabled)
{
    change(static_cast<MHInlineMedia*>(opaque), [&](PlaybackControl& control) {
        if (index >= control.trackCount)
            return;
        control.chosenTracks |= 1u << index;
        control.enabledTracks = enabled ? control.enabledTracks | 1u << index : control.enabledTracks & ~(1u << index);
        control.tracks[index].enabled = enabled;
    });
}

static Ref<image::Image> platformFrame(AVPlayerItemVideoOutput* output, Colors colors, FrameUse use)
{
    const CMTime time = [output itemTimeForHostTime:CACurrentMediaTime()];
    if (use != FrameUse::FirstPixels && ![output hasNewPixelBufferForItemTime:time])
        return {};
    CVPixelBufferRef buffer = [output copyPixelBufferForItemTime:time itemTimeForDisplay:nullptr];
    if (!buffer)
        return {};
    Ref<image::Image> result;
    if (CVPixelBufferLockBaseAddress(buffer, kCVPixelBufferLock_ReadOnly) == kCVReturnSuccess) {
        const usize width = CVPixelBufferGetWidth(buffer);
        const usize height = CVPixelBufferGetHeight(buffer);
        if (width && height && width <= 8192 && height <= 8192 && CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange && CVPixelBufferGetPlaneCount(buffer) == 2) {
            const usize step = use == FrameUse::Preview ? (max(width, height) + kPreviewSide - 1) / kPreviewSide : 1;
            if (CFTypeRef const matrix = CVBufferGetAttachment(buffer, kCVImageBufferYCbCrMatrixKey, nullptr))
                colors = colorsNamed(matrix);
            else if (colors == Colors::Unknown && height >= kHighDefinitionHeight)
                colors = Colors::HighDefinition;
            image::VideoPlanes planes {};
            planes.luma = static_cast<const u8*>(CVPixelBufferGetBaseAddressOfPlane(buffer, 0));
            planes.chroma = static_cast<const u8*>(CVPixelBufferGetBaseAddressOfPlane(buffer, 1));
            planes.lumaPitch = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0);
            planes.chromaPitch = CVPixelBufferGetBytesPerRowOfPlane(buffer, 1);
            planes.width = static_cast<u32>(width);
            planes.height = static_cast<u32>(height);
            planes.standardDefinition = colors != Colors::HighDefinition;
            if (planes.luma && planes.chroma)
                result = image::Image::createFromVideo(planes, static_cast<u32>(step));
        }
        CVPixelBufferUnlockBaseAddress(buffer, kCVPixelBufferLock_ReadOnly);
    }
    CVPixelBufferRelease(buffer);
    return result;
}

static Ref<image::Image> generatedFrame(MHInlineMedia* media, AVAssetImageGenerator* generator, double position, FrameUse use)
{
    CGImageRef image = nullptr;
    const CMTime time = CMTimeMakeWithSeconds(position, 90000);
    @synchronized(media) {
        image = media->generated;
        media->generated = nullptr;
        if (!media->generating && CMTIME_IS_NUMERIC(time) && (!CMTIME_IS_NUMERIC(media->requested) || fabs(CMTimeGetSeconds(CMTimeSubtract(time, media->requested))) >= .125)) {
            media->generating = YES;
            media->requested = time;
            [generator generateCGImagesAsynchronouslyForTimes:@[[NSValue valueWithCMTime:time]]
                completionHandler:^(CMTime, CGImageRef frame, CMTime, AVAssetImageGeneratorResult result, NSError*) {
                    @synchronized(media) {
                        media->generating = NO;
                        if (!media->stopped && result == AVAssetImageGeneratorSucceeded && frame) {
                            if (media->generated)
                                CGImageRelease(media->generated);
                            media->generated = CGImageRetain(frame);
                        }
                    }
                }];
        }
    }
    if (use == FrameUse::FirstPixels) {
        CGImageRelease(image);
        generator.maximumSize = CGSizeZero;
        image = [generator copyCGImageAtTime:time actualTime:nullptr error:nullptr];
    }
    if (!image)
        return {};
    const usize maximumSide = use == FrameUse::Preview ? 640 : 4096;
    usize width = CGImageGetWidth(image);
    usize height = CGImageGetHeight(image);
    Ref<image::Image> result;
    if (width && height && width <= maximumSide && height <= maximumSide) {
        Vector<u8, Pool::Image> rgba;
        rgba.resize(width * height * 4);
        CGColorSpaceRef colors = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(rgba.data(), width, height, 8, width * 4, colors, static_cast<CGBitmapInfo>(kCGImageAlphaPremultipliedLast) | kCGBitmapByteOrder32Big);
        if (context) {
            CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
            CGContextRelease(context);
            result = image::Image::createFromRgba(static_cast<u32>(width), static_cast<u32>(height), rgba.data());
        }
        CGColorSpaceRelease(colors);
    }
    CGImageRelease(image);
    return result;
}

Ref<image::Image> frame(void* opaque, FrameUse use)
{
    MHInlineMedia* media = (MHInlineMedia*)opaque;
    @autoreleasepool {
        AVPlayerItemVideoOutput* output = nil;
        AVAssetImageGenerator* generator = nil;
        double position = 0;
        Colors colors = Colors::Unknown;
        change(media, [&](PlaybackControl& control) {
            output = [[media->output retain] autorelease];
            generator = [[media->generator retain] autorelease];
            position = control.latest.time;
            colors = control.colors;
        });
        if (output)
            return platformFrame(output, colors, use);
        return generator ? generatedFrame(media, generator, position, use) : Ref<image::Image>();
    }
}

Ref<image::LiveSurface> surface(void* opaque, u32, u32)
{
    image::LiveSurface* const shown = __atomic_load_n(&static_cast<MHInlineMedia*>(opaque)->surface, __ATOMIC_ACQUIRE);
    return shown ? Ref<image::LiveSurface>::retain(shown) : Ref<image::LiveSurface>();
}

}
