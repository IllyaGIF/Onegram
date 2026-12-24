#import "AVURLAsset+TGMediaItem.h"
#import "TGMediaAssetImageSignals.h"

#import "TGPhotoEditorUtils.h"

#if !defined(ONEGRAM_ARMV6)
@implementation AVURLAsset (TGMediaItem)

- (bool)isVideo
{
    return true;
}

- (NSString *)uniqueIdentifier
{
    return self.URL.absoluteString;
}

- (CGSize)originalSize
{
    NSArray *tracks = self.tracks;
    if (tracks.count == 0)
        return CGSizeZero;
    
    AVAssetTrack *firstTrack = tracks[0];
    CGRect trackBounds = CGRectZero;
    trackBounds.size = firstTrack.naturalSize;
    return CGRectApplyAffineTransform(trackBounds, firstTrack.preferredTransform).size;
}

- (SSignal *)thumbnailImageSignal
{
    CGFloat thumbnailImageSide = TGPhotoThumbnailSizeForCurrentScreen().width;
    CGSize size = TGScaleToSize(self.originalSize, CGSizeMake(thumbnailImageSide, thumbnailImageSide));
    
    return [TGMediaAssetImageSignals videoThumbnailForAVAsset:self size:size timestamp:kCMTimeZero];
}

- (SSignal *)screenImageSignal:(NSTimeInterval)__unused position
{
    return nil;
}

- (SSignal *)originalImageSignal:(NSTimeInterval)__unused position
{
    return nil;
}

@end
#endif
