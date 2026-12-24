#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>

#include "image/image.h"
#include "media_backend.h"

#include <math.h>

@interface MHInlineMedia : NSObject {
@public
    AVPlayer* player;
    AVPlayerItem* item;
    AVPlayerItemVideoOutput* output;
    AVAssetImageGenerator* generator;
    CGImageRef generated;
    CMTime requested;
    BOOL generating;
    BOOL stopped;
    BOOL video;
    double gain;
    double playbackRate;
    BOOL gainApplied;
}
@end

@implementation MHInlineMedia
- (void)dealloc
{
    [generator cancelAllCGImageGeneration];
    if (generated)
        CGImageRelease(generated);
    [generator release];
    [output release];
    [player release];
    [item release];
    [super dealloc];
}
@end

namespace mh::media {

bool available()
{
    return true;
}

static void* createPlayer(StringView source, bool video, bool file)
{
    @autoreleasepool {
        NSString* text = [[NSString alloc] initWithBytes:source.data() length:source.length() encoding:NSUTF8StringEncoding];
        NSURL* url = file ? [NSURL fileURLWithPath:text] : [NSURL URLWithString:text];
        [text release];
        if (!url)
            return nullptr;
        MHInlineMedia* media = [[MHInlineMedia alloc] init];
        media->item = [[AVPlayerItem alloc] initWithURL:url];
        media->player = [[AVPlayer alloc] initWithPlayerItem:media->item];
        media->video = video;
        media->gain = 1;
        media->playbackRate = 1;
        if (!media->player || !media->item) {
            [media release];
            return nullptr;
        }
        if (video && NSClassFromString(@"AVPlayerItemVideoOutput")) {
            media->output = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
                (NSString*)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)
            }];
            [media->item addOutput:media->output];
        } else if (video) {
            media->generator = [[AVAssetImageGenerator alloc] initWithAsset:media->item.asset];
            media->generator.maximumSize = CGSizeMake(480, 360);
            media->generator.appliesPreferredTrackTransform = YES;
            media->requested = kCMTimeInvalid;
        }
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

void destroy(void* opaque)
{
    MHInlineMedia* media = (MHInlineMedia*)opaque;
    if (!media)
        return;
    @autoreleasepool {
        @synchronized(media) {
            media->stopped = YES;
        }
        [media->player pause];
        [media->generator cancelAllCGImageGeneration];
        [media release];
    }
}

static void applyGain(MHInlineMedia* media)
{
    if (media->gainApplied || media->item.status != AVPlayerItemStatusReadyToPlay)
        return;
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

void configure(void* opaque, bool muted, double volume)
{
    MHInlineMedia* media = (MHInlineMedia*)opaque;
    @autoreleasepool {
        double gain = muted ? 0 : volume;
        if (media->gain != gain) {
            media->gain = gain;
            media->gainApplied = NO;
        }
        applyGain(media);
    }
}

void setPlaybackRate(void* opaque, double rate)
{
    if (!isfinite(rate) || rate <= 0)
        return;
    MHInlineMedia* media = (MHInlineMedia*)opaque;
    media->playbackRate = rate;
    if (media->player.rate != 0)
        media->player.rate = static_cast<float>(rate);
}

void play(void* opaque)
{
    @autoreleasepool {
        MHInlineMedia* media = (MHInlineMedia*)opaque;
        applyGain(media);
        media->player.rate = static_cast<float>(media->playbackRate);
    }
}

void pause(void* opaque)
{
    [((MHInlineMedia*)opaque)->player pause];
}

void seek(void* opaque, double seconds)
{
    if (!isfinite(seconds) || seconds < 0 || seconds > 1e10)
        return;
    @autoreleasepool {
        MHInlineMedia* media = (MHInlineMedia*)opaque;
        [media->player seekToTime:CMTimeMakeWithSeconds(seconds, 600)];
    }
}

Snapshot snapshot(void* opaque)
{
    MHInlineMedia* media = (MHInlineMedia*)opaque;
    Snapshot result;
    @autoreleasepool {
        AVPlayerItemStatus status = media->item.status;
        if (status == AVPlayerItemStatusFailed || media->player.status == AVPlayerStatusFailed) {
            result.status = 2;
            return result;
        }
        if (status != AVPlayerItemStatusReadyToPlay)
            return result;
        applyGain(media);
        result.status = 1;
        double current = CMTimeGetSeconds(media->player.currentTime);
        result.time = isfinite(current) && current >= 0 ? current : 0;
        const auto duration = media->item.duration;
        result.duration = CMTIME_IS_INDEFINITE(duration) ? INFINITY : CMTimeGetSeconds(duration);
        CGSize size = media->item.presentationSize;
        if (media->video && size.width > 0 && size.width <= 16384 && size.height > 0 && size.height <= 16384) {
            result.width = static_cast<u32>(size.width);
            result.height = static_cast<u32>(size.height);
        }
        result.playing = media->player.rate != 0;
        result.ended = isfinite(result.duration) && result.duration > 0 && result.time >= result.duration - .025 && !result.playing;
    }
    return result;
}

static Ref<image::Image> platformFrame(MHInlineMedia* media)
{
    CMTime time = media->player.currentTime;
    if (![media->output hasNewPixelBufferForItemTime:time])
        return {};
    CVPixelBufferRef buffer = [media->output copyPixelBufferForItemTime:time itemTimeForDisplay:nullptr];
    if (!buffer)
        return {};
    Ref<image::Image> result;
    if (CVPixelBufferLockBaseAddress(buffer, kCVPixelBufferLock_ReadOnly) == kCVReturnSuccess) {
        const u8* data = static_cast<const u8*>(CVPixelBufferGetBaseAddress(buffer));
        usize width = CVPixelBufferGetWidth(buffer);
        usize height = CVPixelBufferGetHeight(buffer);
        usize pitch = CVPixelBufferGetBytesPerRow(buffer);
        if (data && width && height && width <= 8192 && height <= 8192 && pitch >= width * 4 && CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA) {
            usize step = ((width > height ? width : height) + 639) / 640;
            u32 outWidth = static_cast<u32>((width + step - 1) / step);
            u32 outHeight = static_cast<u32>((height + step - 1) / step);
            Vector<u8, Pool::Image> rgba;
            rgba.resize(static_cast<usize>(outWidth) * outHeight * 4);
            for (u32 y = 0; y < outHeight; ++y) {
                for (u32 x = 0; x < outWidth; ++x) {
                    const u8* source = data + y * step * pitch + x * step * 4;
                    u8* pixel = rgba.data() + (y * outWidth + x) * 4;
                    pixel[0] = source[2];
                    pixel[1] = source[1];
                    pixel[2] = source[0];
                    pixel[3] = 255;
                }
            }
            result = image::Image::createFromRgba(outWidth, outHeight, rgba.data());
        }
        CVPixelBufferUnlockBaseAddress(buffer, kCVPixelBufferLock_ReadOnly);
    }
    CVPixelBufferRelease(buffer);
    return result;
}

static Ref<image::Image> generatedFrame(MHInlineMedia* media)
{
    CGImageRef image = nullptr;
    CMTime time = media->player.currentTime;
    @synchronized(media) {
        image = media->generated;
        media->generated = nullptr;
        if (!media->generating && CMTIME_IS_NUMERIC(time) && (!CMTIME_IS_NUMERIC(media->requested) || fabs(CMTimeGetSeconds(CMTimeSubtract(time, media->requested))) >= .125)) {
            media->generating = YES;
            media->requested = time;
            [media->generator generateCGImagesAsynchronouslyForTimes:@[[NSValue valueWithCMTime:time]]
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
    if (!image)
        return {};
    usize width = CGImageGetWidth(image);
    usize height = CGImageGetHeight(image);
    Ref<image::Image> result;
    if (width && height && width <= 640 && height <= 640) {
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

Ref<image::Image> frame(void* opaque)
{
    MHInlineMedia* media = (MHInlineMedia*)opaque;
    @autoreleasepool {
        if (media->output)
            return platformFrame(media);
        return media->generator ? generatedFrame(media) : Ref<image::Image>();
    }
}

}
