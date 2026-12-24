#import "OGPluginProfile.h"
#import "OGPluginUI.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGHacks.h"

#if OG_PLUGINS_AVAILABLE

#import "OGPlugins.h"

#import "OGPluginSceneView.h"
#import "../Telegraph/TGCollectionMenuController.h"
#import "../Telegraph/TGCollectionMenuSection.h"
#import "../Telegraph/TGCollectionMenuSectionList.h"
#import "../Telegraph/TGCollectionItemView.h"
#import "OGPluginHost.h"
#import "../OnegramRuntime/OGCPUProfiler.h"
#import "../OnegramRuntime/OGDeviceTier.h"
#import "../Telegraph/TGPresentation.h"
#import "../Telegraph/TGProfileActionsCollectionItem.h"
#import <AVFoundation/AVFoundation.h>
#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreText/CoreText.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdint.h>

static char OGPluginProfileStateKey;
static char OGPluginProfileGlassViewKey;
static char OGPluginProfileDepthViewKey;
static char OGPluginProfilePanelKey;
static char OGPluginProfileControlTargetKey;
static char OGProfileTrailOrderKey;

@class OGProfileActionTarget;

@interface OGProfileVideoView : UIView
@property (nonatomic, copy, readonly) NSString *path;
@property (nonatomic, readonly) float volume;
@property (nonatomic) CGFloat dim;
- (instancetype)initWithFrame:(CGRect)frame path:(NSString *)path volume:(float)volume;
- (void)preparePlayer;
- (void)stop;
@end

static char OGProfileVideoStatusContext;
static volatile int32_t OGProfileVideoEstimatedKilobytes = 0;
static volatile int32_t OGProfileVideoPlayers = 0;

static void OGProfileVideoRegisterMemoryCounters(void)
{
    static dispatch_once_t once;
    dispatch_once(&once, ^
    {
        OGCPUProfilerRegisterMemoryCounter(@"profile_video", ^uint64_t
        {
            int32_t value = __sync_fetch_and_add(&OGProfileVideoEstimatedKilobytes, 0);
            return value > 0 ? (uint64_t)value * 1024 : 0;
        });
        OGCPUProfilerRegisterMemoryCounter(@"count.profile_video_players", ^uint64_t
        {
            int32_t value = __sync_fetch_and_add(&OGProfileVideoPlayers, 0);
            return value > 0 ? (uint64_t)value : 0;
        });
    });
}

@implementation OGProfileVideoView
{
    AVPlayer *_player;
    AVPlayerItem *_item;
    AVURLAsset *_asset;
    UIImageView *_still;
    float _volume;
    int32_t _estimatedKilobytes;
}

+ (Class)layerClass
{
    return [AVPlayerLayer class];
}

- (instancetype)initWithFrame:(CGRect)frame path:(NSString *)path volume:(float)volume
{
    if (![path isKindOfClass:[NSString class]] || ![[NSFileManager defaultManager] isReadableFileAtPath:path])
        return nil;
    NSString *resolved = OGPythonAuditReadablePath(path);
    if (resolved == nil)
        return nil;
    self = [super initWithFrame:frame];
    if (self == nil)
        return nil;
    _path = [resolved copy];
    _volume = MAX(0.0f, MIN(0.65f, volume));
    self.userInteractionEnabled = NO;
    self.backgroundColor = [UIColor blackColor];
    [self preparePlayer];
    return self;
}

- (void)preparePlayer
{
    if (_item != nil)
        return;
    _asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:_path] options:nil];
    _item = [AVPlayerItem playerItemWithAsset:_asset];
    [_item addObserver:self forKeyPath:@"status" options:0 context:&OGProfileVideoStatusContext];
    _player = [AVPlayer playerWithPlayerItem:_item];
    OGProfileVideoRegisterMemoryCounters();
    CGFloat scale = [UIScreen mainScreen].scale;
    _estimatedKilobytes = (int32_t)MIN(INT32_MAX, ceilf(MAX(1.0f, self.bounds.size.width * scale) *
                               MAX(1.0f, self.bounds.size.height * scale) * 12 / 1024.0f));
    __sync_fetch_and_add(&OGProfileVideoEstimatedKilobytes, _estimatedKilobytes);
    __sync_fetch_and_add(&OGProfileVideoPlayers, 1);
    _player.actionAtItemEnd = AVPlayerActionAtItemEndNone;
    AVPlayerLayer *layer = (AVPlayerLayer *)self.layer;
    layer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    layer.player = _player;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(itemFinished:) name:AVPlayerItemDidPlayToEndTimeNotification object:_item];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationActive:) name:UIApplicationDidBecomeActiveNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applicationBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(memoryWarning:) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    __weak OGProfileVideoView *weakSelf = self;
    AVURLAsset *asset = _asset;
    [asset loadValuesAsynchronouslyForKeys:@[@"tracks", @"playable", @"duration"] completionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf assetLoaded:asset];
        });
    }];
}

- (void)dealloc
{
    [self stop];
}

- (void)assetLoaded:(AVURLAsset *)asset
{
    if (asset != _asset || _item == nil)
        return;
    NSError *error = nil;
    if ([asset statusOfValueForKey:@"tracks" error:&error] != AVKeyValueStatusLoaded)
    {
        NSLog(@"PROFILEVIDEO tracks failed file=%@ error=%@", asset.URL.lastPathComponent, error);
        [self showStill];
        return;
    }
    AVAssetTrack *video = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
    NSLog(@"PROFILEVIDEO loaded file=%@ playable=%d size=%.0fx%.0f fps=%.1f audio=%lu volume=%.3f",
          asset.URL.lastPathComponent, asset.playable, video.naturalSize.width, video.naturalSize.height,
          video.nominalFrameRate, (unsigned long)[asset tracksWithMediaType:AVMediaTypeAudio].count, _volume);
    if (!asset.playable)
    {
        [self showStill];
        return;
    }
    if (video != nil)
    {
        CGRect oriented = CGRectApplyAffineTransform(CGRectMake(0, 0, video.naturalSize.width, video.naturalSize.height), video.preferredTransform);
        CGFloat displayLimit = MAX(self.bounds.size.width, self.bounds.size.height) * [UIScreen mainScreen].scale;
        if (video.nominalFrameRate > 30.0f ||
            (OGDeviceTierCurrent() == OGDeviceTierLow && MAX(fabs(oriented.size.width), fabs(oriented.size.height)) > displayLimit))
        {
            _item.videoComposition = [self compositionForTrack:video asset:asset];
            NSLog(@"PROFILEVIDEO composition source=%.0fx%.0f output=%.0fx%.0f fps=%.1f target=30", fabs(oriented.size.width), fabs(oriented.size.height), _item.videoComposition.renderSize.width, _item.videoComposition.renderSize.height, video.nominalFrameRate);
        }
    }
    NSMutableArray *parameters = [[NSMutableArray alloc] init];
    for (AVAssetTrack *track in [asset tracksWithMediaType:AVMediaTypeAudio])
    {
        AVMutableAudioMixInputParameters *input = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
        [input setVolume:_volume atTime:kCMTimeZero];
        [parameters addObject:input];
    }
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = parameters;
    _item.audioMix = mix;
}

- (AVVideoComposition *)compositionForTrack:(AVAssetTrack *)track asset:(AVAsset *)asset
{
    CGRect oriented = CGRectApplyAffineTransform(CGRectMake(0.0f, 0.0f, track.naturalSize.width, track.naturalSize.height), track.preferredTransform);
    CGFloat longest = MAX(oriented.size.width, oriented.size.height);
    if (longest <= 0.0f)
        return nil;
    CGFloat limit = MAX(self.bounds.size.width, self.bounds.size.height) * [UIScreen mainScreen].scale;
    CGFloat factor = MIN(1.0f, limit / longest);
    AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
    composition.frameDuration = CMTimeMake(1, 30);
    composition.renderSize = CGSizeMake(MAX(2.0f, 2.0f * roundf(fabs(oriented.size.width) * factor / 2.0f)),
                                        MAX(2.0f, 2.0f * roundf(fabs(oriented.size.height) * factor / 2.0f)));
    AVMutableVideoCompositionInstruction *instruction = [AVMutableVideoCompositionInstruction videoCompositionInstruction];
    instruction.timeRange = CMTimeRangeMake(kCMTimeZero, asset.duration);
    AVMutableVideoCompositionLayerInstruction *layer = [AVMutableVideoCompositionLayerInstruction videoCompositionLayerInstructionWithAssetTrack:track];
    CGAffineTransform placement = CGAffineTransformConcat(track.preferredTransform, CGAffineTransformMakeTranslation(-oriented.origin.x, -oriented.origin.y));
    [layer setTransform:CGAffineTransformConcat(placement, CGAffineTransformMakeScale(factor, factor)) atTime:kCMTimeZero];
    instruction.layerInstructions = @[layer];
    composition.instructions = @[instruction];
    return composition;
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if (context != &OGProfileVideoStatusContext)
    {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (object != _item)
            return;
        if (_item.status == AVPlayerItemStatusFailed)
        {
            NSLog(@"PROFILEVIDEO failed file=%@ error=%@", _asset.URL.lastPathComponent, _item.error);
            [self showStill];
        }
        else if (_item.status == AVPlayerItemStatusReadyToPlay)
            NSLog(@"PROFILEVIDEO ready file=%@ presentation=%.0fx%.0f", _asset.URL.lastPathComponent,
                  _item.presentationSize.width, _item.presentationSize.height);
    });
}

- (void)showStill
{
    if (_still != nil || _asset == nil)
        return;
    _still = [[UIImageView alloc] initWithFrame:self.bounds];
    _still.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _still.contentMode = UIViewContentModeScaleAspectFill;
    _still.clipsToBounds = YES;
    [self insertSubview:_still atIndex:0];
    AVAssetImageGenerator *generator = [AVAssetImageGenerator assetImageGeneratorWithAsset:_asset];
    generator.appliesPreferredTrackTransform = YES;
    CGFloat scale = [UIScreen mainScreen].scale;
    generator.maximumSize = CGSizeMake(MAX(1.0f, self.bounds.size.width * scale), MAX(1.0f, self.bounds.size.height * scale));
    __weak UIImageView *weakStill = _still;
    NSString *file = _asset.URL.lastPathComponent;
    [generator generateCGImagesAsynchronouslyForTimes:@[[NSValue valueWithCMTime:kCMTimeZero]] completionHandler:^(CMTime requested, CGImageRef image, CMTime actual, AVAssetImageGeneratorResult result, NSError *error)
    {
        UIImage *frame = image != NULL ? [UIImage imageWithCGImage:image] : nil;
        if (frame == nil)
            NSLog(@"PROFILEVIDEO still failed file=%@ error=%@", file, error);
        dispatch_async(dispatch_get_main_queue(), ^{
            weakStill.image = frame;
        });
    }];
}

- (void)itemFinished:(NSNotification *)notification
{
    [_player seekToTime:kCMTimeZero];
    if (self.window != nil)
        [_player play];
}

- (void)applicationActive:(NSNotification *)notification
{
    if (self.window != nil)
        [_player play];
}

- (void)applicationBackground:(NSNotification *)notification
{
    [_player pause];
}

- (void)memoryWarning:(NSNotification *)notification
{
    if (self.window == nil)
        [self stop];
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window != nil)
    {
        if (_item == nil)
            [self preparePlayer];
        [_player play];
    }
    else
        [_player pause];
}

- (void)stop
{
    if (_item == nil)
        return;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_item removeObserver:self forKeyPath:@"status" context:&OGProfileVideoStatusContext];
    [_player pause];
    ((AVPlayerLayer *)self.layer).player = nil;
    [_player replaceCurrentItemWithPlayerItem:nil];
    _player = nil;
    _item = nil;
    _asset = nil;
    [_still removeFromSuperview];
    _still = nil;
    if (_estimatedKilobytes != 0)
    {
        __sync_fetch_and_sub(&OGProfileVideoEstimatedKilobytes, _estimatedKilobytes);
        __sync_fetch_and_sub(&OGProfileVideoPlayers, 1);
        _estimatedKilobytes = 0;
    }
}

@end

@interface OGPluginProfileState : NSObject
@property (nonatomic, strong) UIView *banner;
@property (nonatomic, strong) UIView *background;
@property (nonatomic, strong) UIView *avatar;
@property (nonatomic, strong) UIView *avatarDimView;
@property (nonatomic, strong) UIView *avatarFrameView;
@property (nonatomic, strong) UIView *headerThoughtView;
@property (nonatomic, strong) AVAssetImageGenerator *posterGenerator;
@property (nonatomic, strong) CALayer *avatarMask;
@property (nonatomic) CGFloat avatarAlpha;
@property (nonatomic) CGFloat avatarCornerRadius;
@property (nonatomic) BOOL avatarClips;
@property (nonatomic) BOOL avatarRasterizes;
@property (nonatomic, strong) UILabel *emoji;
@property (nonatomic, strong) UIView *decorationFrame;
@property (nonatomic, strong) UIView *decorationEmoji;
@property (nonatomic, strong) UILabel *decorationName;
@property (nonatomic, strong) UIColor *originalNameColor;
@property (nonatomic, strong) CAGradientLayer *decorationNameGradient;
@property (nonatomic, strong) UIView *header;
@property (nonatomic, strong) UIColor *headerColor;
@property (nonatomic, strong) UIView *cardContainer;
@property (nonatomic, weak) UIScrollView *cardScroll;
@property (nonatomic) UIEdgeInsets cardOriginalInset;
@property (nonatomic, strong) NSArray *cardEntries;
@property (nonatomic, strong) NSMutableDictionary *cardViews;
@property (nonatomic) NSUInteger cardMountLimit;
@property (nonatomic) CGFloat cardPrefetchScreens;
@property (nonatomic, strong) NSMutableArray *surfaces;
@property (nonatomic, strong) NSMutableArray *surfaceColors;
@property (nonatomic, strong) NSMutableArray *surfaceClips;
@property (nonatomic, strong) NSHashTable *maskedSurfaces;
@property (nonatomic, strong) NSMutableArray *glassViews;
@property (nonatomic, strong) NSMutableArray *hiddenViews;
@property (nonatomic, strong) NSDictionary *style;
@property (nonatomic) NSUInteger generation;
@property (nonatomic, strong) UIImage *blurredBackground;
@property (nonatomic, strong) UIImage *depthTexture;
@property (nonatomic, strong) NSArray *hitBlocks;
@property (nonatomic, strong) OGProfileActionTarget *actionTarget;
@property (nonatomic, weak) TGProfileActionsCollectionItem *actionsItem;
@property (nonatomic, strong) NSMutableArray *fieldLabels;
@property (nonatomic, strong) NSMutableArray *fieldOriginalTexts;
@property (nonatomic, strong) NSMutableArray *fieldOverlays;
@property (nonatomic, strong) NSMutableDictionary *headerParts;
@property (nonatomic, strong) NSMutableDictionary *headerFrames;
@property (nonatomic, strong) NSMutableSet *headerMoved;
@property (nonatomic, strong) NSMutableDictionary *headerTransforms;
@property (nonatomic, strong) NSMutableDictionary *headerAppearance;
@property (nonatomic, strong) CAGradientLayer *headerNameGradient;
@property (nonatomic, strong) CATextLayer *headerNameGlow;
@property (nonatomic, strong) UIView *headerSectionBlur;
@property (nonatomic, strong) UIView *headerEditSurface;
@property (nonatomic, strong) CAShapeLayer *headerOutline;
@property (nonatomic, strong) CAShapeLayer *editHighlight;
@property (nonatomic) BOOL editing;
@property (nonatomic, strong) NSArray *profileRows;
@property (nonatomic, strong) NSArray *profileOrder;
@property (nonatomic, strong) NSSet *hiddenSections;
@property (nonatomic, strong) NSMutableArray *installedRows;
@property (nonatomic, strong) NSMutableArray *removedNativeRows;
@property (nonatomic, strong) NSMutableArray *removedNativeSections;
@property (nonatomic, weak) UIScrollView *rowScroll;
@property (nonatomic) CGFloat rowReserve;
@property (nonatomic) NSUInteger rowUpdateCount;
@property (nonatomic, strong) NSArray *previousRightButtons;
@property (nonatomic, strong) UIBarButtonItem *paletteItem;
@property (nonatomic, strong) UIView *editBar;
@property (nonatomic, strong) UIView *editTopBar;
@property (nonatomic, strong) UIBarButtonItem *presetsItem;
@property (nonatomic, strong) UIBarButtonItem *previousLeftButton;
@property (nonatomic, weak) UIScrollView *editScroll;
@property (nonatomic) UIEdgeInsets editOriginalInset;
@end

@implementation OGPluginProfileState
@end

static CGFloat OGProfileNumber(id value, CGFloat fallback);
static void OGProfilePresentMedia(UIViewController *controller, NSString *path, NSString *format);

@interface OGProfileRowItem : TGCollectionItem
@property (nonatomic, weak) UIViewController *controller;
@property (nonatomic, copy) NSDictionary *rowData;
@end

@interface OGProfileRowView : TGCollectionItemView
@property (nonatomic, strong) OGPluginSceneView *scene;
@property (nonatomic, strong) NSMutableArray *scenePlanes;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, weak) OGProfileRowItem *profileItem;
@property (nonatomic) CGPoint dragStart;
@property (nonatomic) BOOL rowDragging;
@property (nonatomic) BOOL rowResizing;
- (void)renderRow:(OGProfileRowItem *)row;
@end

@implementation OGProfileRowView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.clipsToBounds = YES;
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = [UIFont systemFontOfSize:16.0f];
        [self addSubview:_titleLabel];
        _detailLabel = [[UILabel alloc] init];
        _detailLabel.backgroundColor = [UIColor clearColor];
        _detailLabel.font = [UIFont systemFontOfSize:13.0f];
        _detailLabel.numberOfLines = 0;
        [self addSubview:_detailLabel];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
        UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(pressed:)];
        press.minimumPressDuration = 0.45;
        [tap requireGestureRecognizerToFail:press];
        [self addGestureRecognizer:tap];
        [self addGestureRecognizer:press];
    }
    return self;
}

- (void)renderRow:(OGProfileRowItem *)row
{
    if (_profileItem == row && _scenePlanes.count > 0)
        return;
    for (OGPluginSceneView *plane in _scenePlanes)
    {
        [plane stop];
        [plane removeFromSuperview];
    }
    _scenePlanes = [[NSMutableArray alloc] init];
    _scene = nil;
    _profileItem = row;
    NSDictionary *description = row.rowData;
    NSArray *planes = [description[@"scenes"] isKindOfClass:[NSArray class]] ? description[@"scenes"] :
                      [description[@"scene"] isKindOfClass:[NSDictionary class]] ? @[description[@"scene"]] : @[];
    for (id sceneData in planes)
    {
        if (![sceneData isKindOfClass:[NSDictionary class]])
            continue;
        OGPluginSceneView *plane = [OGPluginSceneView viewWithDescription:sceneData];
        if (plane == nil)
            continue;
        plane.userInteractionEnabled = NO;
        plane.clipsToBounds = YES;
        plane.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:plane];
        [_scenePlanes addObject:plane];
    }
    _scene = [_scenePlanes firstObject];
    _titleLabel.hidden = _scenePlanes.count != 0;
    _detailLabel.hidden = _scenePlanes.count != 0;
    _titleLabel.text = description[@"title"];
    _detailLabel.text = description[@"subtitle"];
    [self setNeedsLayout];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _titleLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _detailLabel.textColor = [presentation.pallete.collectionMenuTextColor colorWithAlphaComponent:0.65f];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    for (NSUInteger index = 0; index < _scenePlanes.count; index++)
    {
        OGPluginSceneView *plane = _scenePlanes[index];
        NSArray *descriptions = [_profileItem.rowData[@"scenes"] isKindOfClass:[NSArray class]] ? _profileItem.rowData[@"scenes"] :
                                [_profileItem.rowData[@"scene"] isKindOfClass:[NSDictionary class]] ? @[_profileItem.rowData[@"scene"]] : @[];
        NSDictionary *description = index < descriptions.count ? descriptions[index] : nil;
        NSArray *size = description[@"size"];
        CGFloat height = [size isKindOfClass:[NSArray class]] && size.count == 2 ?
                         MIN(self.bounds.size.height, OGProfileNumber(size[1], self.bounds.size.height)) : self.bounds.size.height;
        plane.frame = CGRectMake(0, 0, self.bounds.size.width, height);
    }
    _titleLabel.frame = CGRectMake(16, 5, MAX(1, self.bounds.size.width - 32), 25);
    _detailLabel.frame = CGRectMake(16, 29, MAX(1, self.bounds.size.width - 32), MAX(18, self.bounds.size.height - 34));
}

- (void)sendGesture:(NSString *)gesture
{
    OGProfileRowItem *row = _profileItem;
    if (row == nil || row.controller == nil)
        return;
    NSString *identifier = row.rowData[@"id"];
    if (![identifier isKindOfClass:[NSString class]])
        return;
    OGPluginProfileState *state = objc_getAssociatedObject(row.controller, &OGPluginProfileStateKey);
    if (state.editing && ![identifier isEqualToString:@"cpb_workshop_link"])
        OGPluginUIProfileEditEvent(row.controller, @{ @"target": @"blocks", @"id": identifier, @"gesture": gesture });
    else
        OGPluginUIProfileAction(row.controller, [@"row:" stringByAppendingString:identifier], gesture, NO);
    if ([gesture isEqualToString:@"tap"] && !state.editing && row.controller.presentedViewController == nil)
    {
        NSString *path = row.rowData[@"media_path"];
        NSString *format = row.rowData[@"media_format"];
        if ([path isKindOfClass:[NSString class]] && [format isKindOfClass:[NSString class]])
        {
            OGProfilePresentMedia(row.controller, path, format);
        }
    }
}

- (void)tapped:(UITapGestureRecognizer *)gesture
{
    if (gesture.state == UIGestureRecognizerStateRecognized)
        [self sendGesture:@"tap"];
}

- (void)pressed:(UILongPressGestureRecognizer *)gesture
{
    OGProfileRowItem *row = _profileItem;
    OGPluginProfileState *state = objc_getAssociatedObject(row.controller, &OGPluginProfileStateKey);
    if (!state.editing || row == nil)
    {
        if (gesture.state == UIGestureRecognizerStateBegan)
            [self sendGesture:@"long_press"];
        return;
    }
    if (gesture.state == UIGestureRecognizerStateBegan)
    {
        _rowDragging = YES;
        _dragStart = [gesture locationInView:self];
        _rowResizing = _dragStart.x >= self.bounds.size.width - 32 && _dragStart.y >= self.bounds.size.height - 32;
        self.layer.borderWidth = 1.5f;
        self.layer.borderColor = [UIColor colorWithRed:.23f green:.61f blue:1 alpha:.9f].CGColor;
        return;
    }
    if (!_rowDragging)
        return;
    if (gesture.state == UIGestureRecognizerStateEnded)
    {
        CGPoint point = [gesture locationInView:self];
        CGFloat delta = point.y - _dragStart.y;
        NSString *identifier = row.rowData[@"id"];
        if (fabs(delta) < 8)
            [self sendGesture:@"tap"];
        else if (_rowResizing)
            OGPluginUIProfileEditEvent(row.controller, @{ @"target": @"blocks", @"id": identifier,
                @"gesture": @"resize", @"height": @(MAX(12, MIN(1600, self.bounds.size.height + delta))) });
        else
        {
            NSUInteger destination = 0;
            UIScrollView *scroll = ((TGCollectionMenuController *)row.controller).collectionView;
            CGFloat center = [self convertPoint:CGPointMake(0, CGRectGetMidY(self.bounds) + delta) toView:scroll].y;
            for (OGProfileRowItem *candidate in state.installedRows)
            {
                if ([candidate.rowData[@"id"] isEqualToString:@"cpb_workshop_link"])
                    continue;
                UIView *other = [candidate boundView];
                if (other != nil && [other convertPoint:CGPointMake(0, CGRectGetMidY(other.bounds)) toView:scroll].y < center)
                    destination++;
            }
            NSUInteger count = state.installedRows.count;
            destination = MIN(count ? count - 1 : 0, destination);
            OGPluginUIProfileEditEvent(row.controller, @{ @"target": @"blocks", @"id": identifier,
                @"gesture": @"move", @"to_index": @(destination) });
        }
    }
    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled ||
        gesture.state == UIGestureRecognizerStateFailed)
    {
        _rowDragging = NO;
        self.layer.borderWidth = 0;
    }
}

- (void)prepareForReuse
{
    [super prepareForReuse];
    for (OGPluginSceneView *plane in _scenePlanes)
    {
        [plane stop];
        [plane removeFromSuperview];
    }
    [_scenePlanes removeAllObjects];
    _scene = nil;
    _profileItem = nil;
}

@end

@implementation OGProfileRowItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.selectable = NO;
        self.transparent = YES;
    }
    return self;
}

- (Class)itemViewClass
{
    return [OGProfileRowView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, MAX(12.0f, MIN(1600.0f, OGProfileNumber(_rowData[@"height"], 52.0f))));
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];
    [(OGProfileRowView *)view renderRow:self];
}

- (void)unbindView
{
    OGProfileRowView *view = (OGProfileRowView *)self.boundView;
    [view prepareForReuse];
    view.profileItem = nil;
    [super unbindView];
}

@end

static void OGProfileApplyVisibleBlocks(UIViewController *controller);
static void OGProfileUpdateHeader(UIViewController *controller);
static void OGProfileUpdateEditHighlight(OGPluginProfileState *state);
static void OGProfileRebuildRows(UIViewController *controller, OGPluginProfileState *state);

static NSString *OGProfileNativeRowKey(TGCollectionItem *item)
{
    NSString *name = NSStringFromClass([item class]);
    if ([name isEqualToString:@"TGUserInfoPhoneCollectionItem"] || [name isEqualToString:@"TGUserInfoEditingPhoneCollectionItem"])
        return @"phone";
    if ([name isEqualToString:@"TGUserInfoUsernameCollectionItem"])
        return @"username";
    if ([name isEqualToString:@"TGProfileChannelCollectionItem"])
        return @"channel";
    if ([name isEqualToString:@"TGProfileMediaTabsCollectionItem"])
        return @"shared_media";
    if ([name isEqualToString:@"TGOnegramCopyValueCollectionItem"])
        return @"id_dc";
    if ([name isEqualToString:@"TGDisclosureActionCollectionItem"] && [item respondsToSelector:@selector(action)] &&
        ((SEL (*)(id, SEL))objc_msgSend)(item, @selector(action)) == @selector(profileMusicPressed))
        return @"now_playing";
    if ([name isEqualToString:@"TGUserInfoTextCollectionItem"])
    {
        NSString *title = [item respondsToSelector:@selector(title)] ? [(id)item title] : nil;
        if ([title isEqualToString:TGLocalized(@"OnegramProfile.Birthday")])
            return @"birthday";
        if ([title isEqualToString:TGLocalized(@"OnegramProfile.LabelAbout")] || [title isEqualToString:TGLocalized(@"Profile.About")])
            return @"bio";
    }
    if ([name isEqualToString:@"TGUserInfoButtonCollectionItem"])
    {
        NSString *title = [item respondsToSelector:@selector(title)] ? [(id)item title] : nil;
        if ([title isEqualToString:TGLocalized(@"OnegramProfile.Music")])
            return @"now_playing";
    }
    if ([name isEqualToString:@"TGUserInfoVariantCollectionItem"])
    {
        NSString *title = [item respondsToSelector:@selector(title)] ? [(id)item title] : nil;
        if ([title isEqualToString:TGLocalized(@"GroupInfo.SharedMedia")])
            return @"shared_media";
    }
    return nil;
}

static void OGProfileUpdateRowReserve(UIViewController *controller, OGPluginProfileState *state)
{
    if (![controller isKindOfClass:[TGCollectionMenuController class]] || state.profileRows == nil)
        return;
    TGCollectionMenuController *menu = (TGCollectionMenuController *)controller;
    UIScrollView *scroll = menu.collectionView;
    if (scroll == nil || scroll.bounds.size.height <= 0)
        return;
    if (state.rowScroll != scroll)
    {
        state.rowScroll = scroll;
        state.rowReserve = 0;
    }
    BOOL hasMedia = NO;
    for (TGCollectionMenuSection *section in menu.menuSections.sections)
    {
        for (TGCollectionItem *item in section.items)
        {
            if ([OGProfileNativeRowKey(item) isEqualToString:@"shared_media"])
            {
                hasMedia = YES;
                break;
            }
        }
        if (hasMedia)
            break;
    }
    UIEdgeInsets insets = scroll.contentInset;
    CGFloat baseBottom = MAX(0, insets.bottom - state.rowReserve);
    CGFloat remaining = MAX(0, scroll.bounds.size.height - scroll.contentSize.height - insets.top - baseBottom);
    CGFloat reserve = hasMedia ? 0 : MAX(12.0f, remaining + 12.0f);
    if (fabs(reserve - state.rowReserve) >= 0.5f)
    {
        insets.bottom = baseBottom + reserve;
        state.rowReserve = reserve;
        scroll.contentInset = insets;
    }
}

static void OGProfileClearRowReserve(OGPluginProfileState *state)
{
    UIScrollView *scroll = state.rowScroll;
    if (scroll != nil && state.rowReserve > 0)
    {
        UIEdgeInsets insets = scroll.contentInset;
        insets.bottom = MAX(0, insets.bottom - state.rowReserve);
        scroll.contentInset = insets;
    }
    state.rowReserve = 0;
    state.rowScroll = nil;
}

static void OGProfileScheduleRowReserve(UIViewController *controller, OGPluginProfileState *state)
{
    state.rowUpdateCount++;
    NSUInteger version = state.rowUpdateCount;
    __weak UIViewController *weakController = controller;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *strongController = weakController;
        OGPluginProfileState *current = objc_getAssociatedObject(strongController, &OGPluginProfileStateKey);
        if (current == state && current.rowUpdateCount == version)
            OGProfileUpdateRowReserve(strongController, current);
    });
}

static BOOL OGProfileRemoveRows(UIViewController *controller, OGPluginProfileState *state)
{
    if (![controller isKindOfClass:[TGCollectionMenuController class]])
        return NO;
    BOOL changed = state.installedRows.count != 0 || state.removedNativeRows.count != 0 || state.removedNativeSections.count != 0;
    TGCollectionMenuSectionList *list = ((TGCollectionMenuController *)controller).menuSections;
    for (NSDictionary *record in [state.removedNativeSections reverseObjectEnumerator])
    {
        TGCollectionMenuSection *section = record[@"section"];
        if (![list.sections containsObject:section])
            [list insertSection:section atIndex:MIN([record[@"index"] unsignedIntegerValue], list.sections.count)];
    }
    NSArray *sections = list.sections;
    for (TGCollectionMenuSection *section in sections)
    {
        for (NSInteger index = section.items.count - 1; index >= 0; index--)
        {
            if ([section.items[index] isKindOfClass:[OGProfileRowItem class]])
                [section deleteItemAtIndex:(NSUInteger)index];
        }
    }
    for (NSDictionary *record in [state.removedNativeRows reverseObjectEnumerator])
    {
        TGCollectionMenuSection *section = record[@"section"];
        TGCollectionItem *item = record[@"item"];
        if ([sections containsObject:section] && ![section.items containsObject:item])
            [section insertItem:item atIndex:MIN([record[@"index"] unsignedIntegerValue], section.items.count)];
    }
    [state.installedRows removeAllObjects];
    [state.removedNativeRows removeAllObjects];
    [state.removedNativeSections removeAllObjects];
    return changed;
}

static bool OGProfileIsOwnPeer(int64_t peer)
{
    for (NSDictionary *account in [OGPluginsHost() pluginHostAccounts])
        if ([account[@"selected"] boolValue])
            return peer > 0 && [account[@"user_id"] longLongValue] == peer;
    return false;
}

static void OGProfileRebuildRows(UIViewController *controller, OGPluginProfileState *state)
{
    if (![controller isKindOfClass:[TGCollectionMenuController class]] || state == nil)
        return;
    TGCollectionMenuController *menu = (TGCollectionMenuController *)controller;
    OGProfileRemoveRows(controller, state);
    NSArray *sections = menu.menuSections.sections;
    if (state.installedRows == nil)
        state.installedRows = [[NSMutableArray alloc] init];
    if (state.removedNativeRows == nil)
        state.removedNativeRows = [[NSMutableArray alloc] init];
    if (state.removedNativeSections == nil)
        state.removedNativeSections = [[NSMutableArray alloc] init];
    if ([state.hiddenSections containsObject:@"shared_media"])
    {
        for (NSUInteger index = sections.count; index > 0; index--)
        {
            TGCollectionMenuSection *section = sections[index - 1];
            if (section.items.count != 0 && [NSStringFromClass([section.items[0] class]) isEqualToString:@"TGProfileMediaTabsCollectionItem"])
            {
                [state.removedNativeSections addObject:@{ @"section": section, @"index": @(index - 1) }];
                [menu.menuSections deleteSection:index - 1];
            }
        }
        sections = menu.menuSections.sections;
    }
    for (TGCollectionMenuSection *section in sections)
    {
        for (NSInteger index = section.items.count - 1; index >= 0; index--)
        {
            TGCollectionItem *item = section.items[index];
            NSString *key = OGProfileNativeRowKey(item);
            if (key != nil && [state.hiddenSections containsObject:key])
            {
                [state.removedNativeRows addObject:@{ @"section": section, @"item": item, @"index": @((NSUInteger)index) }];
                [section deleteItemAtIndex:(NSUInteger)index];
            }
        }
    }
    for (NSUInteger index = sections.count; index > 0; index--)
    {
        TGCollectionMenuSection *section = sections[index - 1];
        if (section.items.count != 0)
            continue;
        BOOL affected = NO;
        for (NSDictionary *record in state.removedNativeRows)
        {
            if (record[@"section"] == section)
            {
                affected = YES;
                break;
            }
        }
        if (affected)
        {
            [state.removedNativeSections addObject:@{ @"section": section, @"index": @(index - 1) }];
            [menu.menuSections deleteSection:index - 1];
        }
    }
    sections = menu.menuSections.sections;
    NSMutableArray *ordered = [[NSMutableArray alloc] init];
    for (NSDictionary *row in state.profileRows)
    {
        if (![row isKindOfClass:[NSDictionary class]] || ![row[@"id"] isKindOfClass:[NSString class]])
            continue;
        if ([row[@"id"] isEqualToString:@"cpb_workshop_link"] && [state.hiddenSections containsObject:@"workshop"])
            continue;
        if ([row[@"owner_only"] boolValue] && [controller conformsToProtocol:@protocol(OGPluginUIProfileHost)] &&
            !OGProfileIsOwnPeer([(UIViewController<OGPluginUIProfileHost> *)controller pluginUIProfilePeerId]))
            continue;
        [ordered addObject:row];
    }
    NSArray *order = state.profileOrder;
    if (order.count > 0)
        [ordered sortUsingComparator:^NSComparisonResult(NSDictionary *left, NSDictionary *right) {
            NSString *a = [@"custom:" stringByAppendingString:left[@"id"]];
            NSString *b = [@"custom:" stringByAppendingString:right[@"id"]];
            NSUInteger x = [order indexOfObject:a];
            NSUInteger y = [order indexOfObject:b];
            if (x == NSNotFound) x = NSUIntegerMax;
            if (y == NSNotFound) y = NSUIntegerMax;
            return x < y ? NSOrderedAscending : x > y ? NSOrderedDescending : NSOrderedSame;
        }];
    for (NSDictionary *row in ordered)
    {
        NSString *anchor = [row[@"anchor"] isKindOfClass:[NSString class]] ? row[@"anchor"] : @"username";
        NSString *identifier = row[@"id"];
        NSUInteger priority = [order indexOfObject:[@"custom:" stringByAppendingString:identifier]];
        BOOL beforeAnchor = [row[@"placement"] isEqualToString:@"before"];
        BOOL foundPredecessor = NO;
        if (priority != NSNotFound)
        {
            for (NSInteger offset = (NSInteger)priority - 1; offset >= 0; offset--)
            {
                NSString *candidate = order[(NSUInteger)offset];
                if (![candidate isKindOfClass:[NSString class]])
                    continue;
                BOOL available = NO;
                for (TGCollectionMenuSection *section in sections)
                {
                    for (TGCollectionItem *item in section.items)
                    {
                        if ([candidate isEqualToString:OGProfileNativeRowKey(item)] ||
                            ([item isKindOfClass:[OGProfileRowItem class]] && [candidate isEqualToString:[@"custom:" stringByAppendingString:((OGProfileRowItem *)item).rowData[@"id"]]]))
                        {
                            available = YES;
                            break;
                        }
                    }
                    if (available) break;
                }
                if (available)
                {
                    anchor = candidate;
                    foundPredecessor = YES;
                    break;
                }
            }
            if (!foundPredecessor)
            {
                for (NSUInteger offset = priority + 1; offset < order.count; offset++)
                {
                    NSString *candidate = order[offset];
                    BOOL available = NO;
                    for (TGCollectionMenuSection *section in sections)
                    {
                        for (TGCollectionItem *item in section.items)
                        {
                            if ([candidate isEqualToString:OGProfileNativeRowKey(item)])
                            {
                                available = YES;
                                break;
                            }
                        }
                        if (available) break;
                    }
                    if (available)
                    {
                        anchor = candidate;
                        beforeAnchor = YES;
                        break;
                    }
                }
            }
        }
        TGCollectionMenuSection *destination = nil;
        NSUInteger target = 0;
        for (TGCollectionMenuSection *section in sections)
        {
            for (NSUInteger index = 0; index < section.items.count; index++)
            {
                TGCollectionItem *item = section.items[index];
                if ([anchor isEqualToString:OGProfileNativeRowKey(item)] ||
                    ([item isKindOfClass:[OGProfileRowItem class]] && [anchor hasPrefix:@"custom:"] &&
                     [((OGProfileRowItem *)item).rowData[@"id"] isEqualToString:[anchor substringFromIndex:7]]))
                {
                    destination = section;
                    target = index + (beforeAnchor ? 0 : 1);
                }
            }
        }
        if (destination == nil)
        {
            for (TGCollectionMenuSection *section in sections)
            {
                if (section.items.count > 0 && [section.items[0] isKindOfClass:NSClassFromString(@"TGUserInfoCollectionItem")])
                {
                    destination = section;
                    target = section.items.count;
                    break;
                }
            }
        }
        if (destination == nil && sections.count != 0)
        {
            destination = sections[MIN((NSUInteger)1, sections.count - 1)];
            target = destination.items.count;
        }
        if (destination == nil)
            continue;
        if (!beforeAnchor && [anchor isEqualToString:@"username"])
        {
            while (target < destination.items.count && [destination.items[target] isKindOfClass:[OGProfileRowItem class]])
                target++;
        }
        OGProfileRowItem *item = [[OGProfileRowItem alloc] init];
        item.rowData = row;
        item.controller = controller;
        item.presentation = menu.presentation;
        [destination insertItem:item atIndex:MIN(target, destination.items.count)];
        [state.installedRows addObject:item];
    }
    [menu.collectionView reloadData];
    [menu.collectionLayout invalidateLayout];
    [menu.collectionView layoutIfNeeded];
    [menu updateItemPositions];
    OGProfileScheduleRowReserve(controller, state);
}
static NSHashTable *OGProfileOpenControllers(void)
{
    static NSHashTable *controllers;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ controllers = TGWeakObjectHashTable(); });
    return controllers;
}

static void OGProfileTrimTrail(UIViewController *current, NSUInteger depth)
{
    static NSUInteger sequence = 0;
    objc_setAssociatedObject(current, &OGProfileTrailOrderKey, @(++sequence), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSArray *ordered = [[OGProfileOpenControllers() allObjects] sortedArrayUsingComparator:^NSComparisonResult(id left, id right)
    {
        NSUInteger a = [objc_getAssociatedObject(left, &OGProfileTrailOrderKey) unsignedIntegerValue];
        NSUInteger b = [objc_getAssociatedObject(right, &OGProfileTrailOrderKey) unsignedIntegerValue];
        return a < b ? NSOrderedAscending : a > b ? NSOrderedDescending : NSOrderedSame;
    }];
    NSUInteger excess = ordered.count > depth ? ordered.count - depth : 0;
    for (NSUInteger index = 0; index < excess; index++)
        [OGPluginProfile resetController:ordered[index]];
}

static CGFloat OGProfileNumber(id value, CGFloat fallback)
{
    return [value isKindOfClass:[NSNumber class]] ? [value doubleValue] : fallback;
}

@interface OGProfileMediaController : UIViewController
@property (nonatomic, copy) NSString *mediaPath;
@property (nonatomic, copy) NSString *mediaFormat;
@property (nonatomic, strong) OGPluginSceneView *scene;
@end

@implementation OGProfileMediaController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    CGSize size = self.view.bounds.size;
    NSDictionary *description = @{ @"size": @[@(MAX(1, size.width)), @(MAX(1, size.height))],
                                   @"layers": @[@{ @"kind": @"image", @"path": self.mediaPath,
                                      @"format": self.mediaFormat, @"fit": @"contain",
                                      @"frame": @[@0, @0, @(MAX(1, size.width)), @(MAX(1, size.height))] }] };
    self.scene = [OGPluginSceneView viewWithDescription:description];
    self.scene.frame = self.view.bounds;
    self.scene.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.scene];
    UITapGestureRecognizer *dismiss = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissViewer:)];
    [self.view addGestureRecognizer:dismiss];
}

- (void)dismissViewer:(UITapGestureRecognizer *)gesture
{
    if (gesture.state == UIGestureRecognizerStateRecognized)
        [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    [self.scene stop];
}

@end

static void OGProfilePresentMedia(UIViewController *controller, NSString *path, NSString *format)
{
    OGProfileMediaController *viewer = [[OGProfileMediaController alloc] init];
    viewer.mediaPath = path;
    viewer.mediaFormat = format;
    [controller presentViewController:viewer animated:YES completion:nil];
}

@interface OGProfileActionTarget : NSObject
@property (nonatomic, weak) UIViewController *controller;
@property (nonatomic, strong) NSDictionary *dragEntry;
@property (nonatomic) CGPoint dragPoint;
@property (nonatomic) CGRect dragFrame;
@property (nonatomic) BOOL resizing;
- (void)tap:(UITapGestureRecognizer *)gesture;
- (void)longPress:(UILongPressGestureRecognizer *)gesture;
- (void)headerTap:(UITapGestureRecognizer *)gesture;
- (void)pressAction:(NSString *)identifier;
- (void)profileControl:(UIControl *)control;
- (void)presetsTapped;
- (void)paletteTapped;
@end

static TGProfileActionsCollectionItem *OGProfileActionsItem(UIViewController *controller)
{
    if (![controller isKindOfClass:[TGCollectionMenuController class]])
        return nil;
    for (TGCollectionMenuSection *section in ((TGCollectionMenuController *)controller).menuSections.sections)
    {
        for (id item in section.items)
        {
            if ([item isKindOfClass:[TGProfileActionsCollectionItem class]])
                return item;
        }
    }
    return nil;
}

@implementation OGProfileActionTarget

- (NSDictionary *)entryAt:(CGPoint)point frame:(CGRect *)output
{
    OGPluginProfileState *state = objc_getAssociatedObject(self.controller, &OGPluginProfileStateKey);
    CGFloat sceneWidth = OGProfileNumber(state.style[@"card_width"], 320.0f);
    CGFloat ratio = sceneWidth > 0 ? state.cardContainer.bounds.size.width / sceneWidth : 1.0f;
    for (NSDictionary *entry in state.hitBlocks)
    {
        NSArray *coordinates = entry[@"frame"];
        if (![entry[@"id"] isKindOfClass:[NSString class]] || ![coordinates isKindOfClass:[NSArray class]] || coordinates.count != 4)
            continue;
        CGRect frame = CGRectMake(OGProfileNumber(coordinates[0], 0) * ratio,
                                  OGProfileNumber(coordinates[1], 0),
                                  OGProfileNumber(coordinates[2], 0) * ratio,
                                  OGProfileNumber(coordinates[3], 0));
        if (CGRectContainsPoint(frame, point))
        {
            if (output != NULL)
                *output = frame;
            return entry;
        }
    }
    return nil;
}

- (void)hit:(UIGestureRecognizer *)gesture name:(NSString *)name
{
    UIViewController *controller = self.controller;
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    if (state == nil || state.cardContainer == nil || state.hitBlocks.count == 0)
        return;
    CGPoint point = [gesture locationInView:state.cardContainer];
    NSDictionary *entry = [self entryAt:point frame:NULL];
    if (entry != nil)
    {
        NSString *identifier = entry[@"id"];
        if (state.editing)
        {
            OGPluginUIProfileEditEvent(controller, @{ @"target": @"blocks", @"id": identifier, @"gesture": name });
            return;
        }
        OGPluginUIProfileAction(controller, identifier, name, NO);
        if ([name isEqualToString:@"tap"] && [entry[@"media_path"] isKindOfClass:[NSString class]] &&
            [entry[@"media_format"] isKindOfClass:[NSString class]] && controller.presentedViewController == nil)
        {
            OGProfileMediaController *viewer = [[OGProfileMediaController alloc] init];
            viewer.mediaPath = entry[@"media_path"];
            viewer.mediaFormat = entry[@"media_format"];
            [controller presentViewController:viewer animated:YES completion:nil];
        }
        return;
    }
}

- (void)tap:(UITapGestureRecognizer *)gesture
{
    if (gesture.state == UIGestureRecognizerStateRecognized)
        [self hit:gesture name:@"tap"];
}

- (void)longPress:(UILongPressGestureRecognizer *)gesture
{
    OGPluginProfileState *state = objc_getAssociatedObject(self.controller, &OGPluginProfileStateKey);
    if (!state.editing)
    {
        if (gesture.state == UIGestureRecognizerStateBegan)
            [self hit:gesture name:@"long_press"];
        return;
    }
    CGPoint point = [gesture locationInView:state.cardContainer];
    if (gesture.state == UIGestureRecognizerStateBegan)
    {
        self.dragEntry = [self entryAt:point frame:&_dragFrame];
        self.dragPoint = point;
        self.resizing = self.dragEntry != nil && point.x >= CGRectGetMaxX(self.dragFrame) - 30;
    }
    if (self.dragEntry == nil)
        return;
    if (gesture.state == UIGestureRecognizerStateChanged)
    {
        CGRect frame = self.dragFrame;
        if (self.resizing)
            frame.size.height = MAX(32, MIN(1600, self.dragFrame.size.height + point.y - self.dragPoint.y));
        else
            frame.origin.y += point.y - self.dragPoint.y;
        state.editHighlight.path = [UIBezierPath bezierPathWithRoundedRect:frame cornerRadius:8].CGPath;
        return;
    }
    if (gesture.state == UIGestureRecognizerStateEnded)
    {
        CGFloat delta = point.y - self.dragPoint.y;
        if (fabs(delta) > 8)
        {
            NSString *identifier = self.dragEntry[@"id"];
            if (self.resizing)
                OGPluginUIProfileEditEvent(self.controller, @{ @"id": identifier, @"target": @"blocks", @"gesture": @"resize",
                                         @"height": @(MAX(32, MIN(1600, self.dragFrame.size.height + delta))) });
            else
            {
                NSUInteger destination = 0;
                CGFloat center = CGRectGetMidY(self.dragFrame) + delta;
                for (NSDictionary *entry in state.hitBlocks)
                {
                    NSArray *frame = entry[@"frame"];
                    if (frame.count == 4 && center >= OGProfileNumber(frame[1], 0) + OGProfileNumber(frame[3], 0) / 2)
                        destination++;
                }
                NSUInteger count = state.hitBlocks.count;
                destination = MIN(count > 0 ? count - 1 : 0, destination);
                OGPluginUIProfileEditEvent(self.controller, @{ @"id": identifier, @"target": @"blocks", @"gesture": @"move",
                                         @"to_index": @(destination) });
            }
        }
        else
            OGPluginUIProfileEditEvent(self.controller, @{ @"id": self.dragEntry[@"id"], @"target": @"blocks", @"gesture": @"tap" });
    }
    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled ||
        gesture.state == UIGestureRecognizerStateFailed)
    {
        self.dragEntry = nil;
        OGProfileUpdateEditHighlight(state);
    }
}

- (void)headerTap:(UITapGestureRecognizer *)gesture
{
    OGPluginProfileState *state = objc_getAssociatedObject(self.controller, &OGPluginProfileStateKey);
    if (gesture.state != UIGestureRecognizerStateRecognized || !state.editing)
        return;
    CGPoint point = [gesture locationInView:state.headerEditSurface];
    for (NSString *target in @[@"name", @"avatar", @"status", @"bio", @"actions", @"banner"])
    {
        UIView *part = state.headerParts[target];
        if (part == nil && [target isEqualToString:@"banner"])
            part = state.banner;
        if (part != nil && CGRectContainsPoint([part convertRect:part.bounds toView:state.headerEditSurface], point))
        {
            OGPluginUIProfileEditEvent(self.controller, @{ @"target": target, @"gesture": @"tap" });
            return;
        }
    }
}

- (void)pressAction:(NSString *)identifier
{
    if (identifier.length == 0)
        return;
    OGPluginProfileState *state = objc_getAssociatedObject(self.controller, &OGPluginProfileStateKey);
    if (state.editing)
        OGPluginUIProfileEditEvent(self.controller, @{ @"target": @"actions", @"gesture": @"tap" });
    else
        OGPluginUIProfileAction(self.controller, identifier, @"tap", YES);
}

- (void)paletteTapped
{
    OGPluginProfileState *state = objc_getAssociatedObject(self.controller, &OGPluginProfileStateKey);
    OGPluginUIProfileEditEvent(self.controller, @{ @"target": @"palette", @"gesture": state.editing ? @"palette" : @"start" });
}

- (void)presetsTapped
{
    OGPluginUIProfileEditEvent(self.controller, @{ @"target": @"palette", @"gesture": @"presets" });
}

- (void)profileControl:(UIControl *)control
{
    NSArray *actions = @[@"cancel", @"save", @"workshop", @"publish", @"ai", @"presets", @"palette"];
    if (control.tag < 0 || control.tag >= (NSInteger)actions.count)
        return;
    NSString *action = actions[control.tag];
    OGPluginUIProfileEditEvent(self.controller, @{ @"target": @"toolbar", @"gesture": action });
}

@end

static UIColor *OGProfileColor(id value)
{
    if (![value isKindOfClass:[NSString class]] ||
        ([value length] != 7 && [value length] != 9) || ![value hasPrefix:@"#"])
        return nil;
    NSScanner *scanner = [NSScanner scannerWithString:[value substringFromIndex:1]];
    unsigned int components = 0;
    if (![scanner scanHexInt:&components] || !scanner.isAtEnd)
        return nil;
    CGFloat alpha = [value length] == 9 ? ((components >> 24) & 255) / 255.0f : 1.0f;
    return [UIColor colorWithRed:((components >> 16) & 255) / 255.0f green:((components >> 8) & 255) / 255.0f blue:(components & 255) / 255.0f alpha:alpha];
}

static UIImage *OGProfileBlurred(UIImage *image, CGFloat radius)
{
    if (image.CGImage == NULL || radius <= 0.0f)
        return image;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ dlopen("/System/Library/Frameworks/CoreImage.framework/CoreImage", RTLD_LAZY | RTLD_LOCAL); });
    Class imageClass = NSClassFromString(@"CIImage");
    Class filterClass = NSClassFromString(@"CIFilter");
    Class contextClass = NSClassFromString(@"CIContext");
    if (imageClass == Nil || filterClass == Nil || contextClass == Nil)
        return image;
    id input = ((id (*)(id, SEL, CGImageRef))objc_msgSend)(imageClass, @selector(imageWithCGImage:), image.CGImage);
    id filter = ((id (*)(id, SEL, id))objc_msgSend)(filterClass, @selector(filterWithName:), @"CIGaussianBlur");
    if (filter == nil)
        return image;
    [filter setValue:input forKey:@"inputImage"];
    [filter setValue:@(radius) forKey:@"inputRadius"];
    id context = ((id (*)(id, SEL, id))objc_msgSend)(contextClass, @selector(contextWithOptions:), @{@"kCIContextUseSoftwareRenderer": @YES});
    CGImageRef rendered = ((CGImageRef (*)(id, SEL, id, CGRect))objc_msgSend)(context, @selector(createCGImage:fromRect:),
                                                                              [filter valueForKey:@"outputImage"],
                                                                              CGRectMake(0, 0, image.size.width, image.size.height));
    if (rendered == NULL)
        return image;
    UIImage *result = [UIImage imageWithCGImage:rendered];
    CGImageRelease(rendered);
    return result;
}

static CGImageRef OGProfileThumbnail(NSString *path, NSUInteger width, NSUInteger height)
{
    if (path.length == 0 || ![path isAbsolutePath])
        return NULL;
    NSString *resolved = OGPythonAuditReadablePath(path);
    if (resolved == nil)
        return NULL;
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:resolved error:NULL];
    if (attributes == nil || [attributes fileSize] > 12 * 1024 * 1024)
        return NULL;
    NSURL *url = [NSURL fileURLWithPath:resolved];
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (source == NULL)
        return NULL;
    NSUInteger limit = MAX(1, MIN(1024, MAX(width, height)));
    NSDictionary *options = @{ (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                               (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
                               (id)kCGImageSourceThumbnailMaxPixelSize: @(limit),
                               (id)kCGImageSourceShouldCache: @YES };
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    return image;
}

static CGGradientRef OGProfileGradient(NSArray *values, CGFloat alpha)
{
    NSMutableArray *colors = [[NSMutableArray alloc] init];
    for (id value in values)
    {
        __attribute__((objc_precise_lifetime)) UIColor *color = OGProfileColor(value);
        if (color != nil)
        {
            __attribute__((objc_precise_lifetime)) UIColor *shade = [color colorWithAlphaComponent:alpha];
            [colors addObject:(__bridge id)shade.CGColor];
        }
    }
    if (colors.count < 2)
        return NULL;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
    CGColorSpaceRelease(space);
    return gradient;
}

static void OGProfileDrawGradient(CGContextRef context, CGGradientRef gradient, NSDictionary *style, CGSize size, BOOL fade)
{
    CGFloat degrees = OGProfileNumber(style[fade ? @"fade_angle" : @"angle"], 90.0f);
    CGFloat angle = degrees * (CGFloat)M_PI / 180.0f;
    CGFloat centerX = fade ? OGProfileNumber(style[@"fade_center_x"], 0.5f) : 0.5f;
    CGFloat centerY = fade ? OGProfileNumber(style[@"fade_center_y"], 0.5f) : 0.5f;
    CGFloat radiusFactor = MAX(.2f, MIN(2, OGProfileNumber(style[fade ? @"fade_radius" : @"radius"], 1))) * .5f;
    NSString *kind = style[fade ? @"fade" : @"gradient_type"];
    if ([kind isEqualToString:@"radial"])
    {
        CGFloat x = (fade ? centerX : OGProfileNumber(style[@"center_x"], .5f)) * size.width;
        CGFloat y = (fade ? centerY : OGProfileNumber(style[@"center_y"], .5f)) * size.height;
        CGFloat radius = MAX(1, radiusFactor * MAX(size.width, size.height));
        CGContextDrawRadialGradient(context, gradient, CGPointMake(x, y), 0.0f,
                                    CGPointMake(x, y), radius,
                                    kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    }
    else
    {
        CGPoint delta = CGPointMake(sinf(angle) * radiusFactor * size.width,
                                    -cosf(angle) * radiusFactor * size.height);
        CGPoint center = CGPointMake(centerX * size.width, centerY * size.height);
        CGContextDrawLinearGradient(context, gradient,
                                    CGPointMake(center.x - delta.x, center.y - delta.y),
                                    CGPointMake(center.x + delta.x, center.y + delta.y),
                                    kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    }
}

static UIImage *OGProfileRender(NSDictionary *style, CGSize size)
{
    NSUInteger width = MAX(1, MIN(1024, (NSUInteger)ceilf(size.width)));
    NSUInteger height = MAX(1, MIN(1024, (NSUInteger)ceilf(size.height)));
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (context == NULL)
        return nil;
    CGSize dimensions = CGSizeMake(width, height);
    NSString *mode = style[@"mode"];
    if ([mode isEqualToString:@"image"])
    {
        CGImageRef image = OGProfileThumbnail(style[@"image"], width, height);
        if (image != NULL)
        {
            CGFloat scale = MAX((CGFloat)width / CGImageGetWidth(image), (CGFloat)height / CGImageGetHeight(image));
            CGFloat scaledWidth = CGImageGetWidth(image) * scale;
            CGFloat scaledHeight = CGImageGetHeight(image) * scale;
            CGContextDrawImage(context, CGRectMake((width - scaledWidth) / 2.0f, (height - scaledHeight) / 2.0f, scaledWidth, scaledHeight), image);
            CGImageRelease(image);
        }
    }
    else if ([mode isEqualToString:@"gradient"])
    {
        CGGradientRef gradient = OGProfileGradient(style[@"gradient_colors"], 1.0f);
        if (gradient != NULL)
        {
            OGProfileDrawGradient(context, gradient, style, dimensions, NO);
            CGGradientRelease(gradient);
        }
    }
    else if ([mode isEqualToString:@"color"])
    {
        UIColor *color = OGProfileColor(style[@"color"]);
        if (color != nil)
        {
            CGContextSetFillColorWithColor(context, color.CGColor);
            CGContextFillRect(context, CGRectMake(0, 0, width, height));
        }
    }
    CGFloat dim = MAX(0.0f, MIN(1.0f, OGProfileNumber(style[@"dim"], 0.0f)));
    if (dim > 0.0f)
    {
        CGContextSetFillColorWithColor(context, [UIColor colorWithWhite:0 alpha:dim].CGColor);
        CGContextFillRect(context, CGRectMake(0, 0, width, height));
    }
    NSString *fade = style[@"fade"];
    if ([fade isKindOfClass:[NSString class]] && ![fade isEqualToString:@"none"])
    {
        CGColorSpaceRef maskSpace = CGColorSpaceCreateDeviceRGB();
        __attribute__((objc_precise_lifetime)) UIColor *opaque = [UIColor colorWithWhite:1 alpha:1];
        __attribute__((objc_precise_lifetime)) UIColor *transparent = [UIColor colorWithWhite:1 alpha:0];
        NSArray *colors = @[(__bridge id)opaque.CGColor, (__bridge id)transparent.CGColor];
        CGGradientRef mask = CGGradientCreateWithColors(maskSpace, (__bridge CFArrayRef)colors, NULL);
        CGColorSpaceRelease(maskSpace);
        if (mask != NULL)
        {
            CGContextSetBlendMode(context, kCGBlendModeDestinationIn);
            OGProfileDrawGradient(context, mask, style, dimensions, YES);
            CGContextSetBlendMode(context, kCGBlendModeNormal);
            CGGradientRelease(mask);
        }
    }
    CGFloat blendRadius = style[@"blend_radius"] != nil ?
        MIN(height, MAX(8.0f * [UIScreen mainScreen].scale,
                        height * MAX(2, MIN(60, OGProfileNumber(style[@"blend_radius"], 16))) / 100.0f)) : 0;
    if (blendRadius > 0)
    {
        CGColorSpaceRef blendSpace = CGColorSpaceCreateDeviceRGB();
        __attribute__((objc_precise_lifetime)) UIColor *solid = [UIColor whiteColor];
        __attribute__((objc_precise_lifetime)) UIColor *clear = [UIColor clearColor];
        NSArray *colors = @[(__bridge id)solid.CGColor, (__bridge id)solid.CGColor, (__bridge id)clear.CGColor];
        CGFloat positions[] = {0, MAX(0, 1.0f - blendRadius / MAX(1.0f, height)), 1};
        CGGradientRef gradient = CGGradientCreateWithColors(blendSpace, (__bridge CFArrayRef)colors, positions);
        CGColorSpaceRelease(blendSpace);
        if (gradient != NULL)
        {
            CGContextSetBlendMode(context, kCGBlendModeDestinationIn);
            CGContextDrawLinearGradient(context, gradient, CGPointMake(width / 2.0f, height),
                                        CGPointMake(width / 2.0f, 0), kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
            CGContextSetBlendMode(context, kCGBlendModeNormal);
            CGGradientRelease(gradient);
        }
    }
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    if (image == NULL)
        return nil;
    UIImage *result = [UIImage imageWithCGImage:image scale:1.0f orientation:UIImageOrientationUp];
    CGImageRelease(image);
    return result;
}

static NSCache *OGProfileImages(void)
{
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [[NSCache alloc] init];
        cache.totalCostLimit = 8 * 1024 * 1024;
        cache.countLimit = 16;
    });
    return cache;
}

static UIImage *OGProfileDepthTexture(CGFloat depth)
{
    NSArray *key = @[@"depth", @(depth)];
    UIImage *cached = [OGProfileImages() objectForKey:key];
    if (cached != nil)
        return cached;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, 4, 128, 8, 16, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    if (context == NULL)
    {
        CGColorSpaceRelease(space);
        return nil;
    }
    NSArray *colors = @[(id)[UIColor colorWithWhite:1 alpha:depth * 0.28f].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0.0f].CGColor,
                        (id)[UIColor colorWithWhite:0 alpha:depth * 0.35f].CGColor];
    CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
    CGColorSpaceRelease(space);
    if (gradient != NULL)
    {
        CGContextDrawLinearGradient(context, gradient, CGPointMake(0, 128), CGPointZero,
                                    kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
        CGGradientRelease(gradient);
    }
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    if (image == NULL)
        return nil;
    UIImage *result = [UIImage imageWithCGImage:image];
    CGImageRelease(image);
    if (result != nil)
        [OGProfileImages() setObject:result forKey:key cost:2048];
    return result;
}

static id OGProfileItem(id controller)
{
    for (NSString *key in @[@"userInfoItem", @"_groupInfoItem"])
    {
        @try
        {
            id item = [controller valueForKey:key];
            if (item != nil)
                return item;
        }
        @catch (NSException *exception) { }
    }
    return nil;
}

static UIView *OGProfileAvatarView(id controller)
{
    id item = OGProfileItem(controller);
    SEL selector = NSSelectorFromString(@"avatarView");
    id view = [item respondsToSelector:selector] ? ((id (*)(id, SEL))objc_msgSend)(item, selector) : nil;
    return [view isKindOfClass:[UIView class]] ? view : nil;
}

static id OGProfileBoundItemView(id controller)
{
    id item = OGProfileItem(controller);
    SEL selector = NSSelectorFromString(@"boundView");
    id view = [item respondsToSelector:selector] ? ((id (*)(id, SEL))objc_msgSend)(item, selector) : nil;
    return [view isKindOfClass:[UIView class]] ? view : nil;
}

static id OGProfileNamedLabel(id object, NSString *key)
{
    if (object == nil)
        return nil;
    @try
    {
        id value = [object valueForKey:key];
        return [value respondsToSelector:@selector(setText:)] && [value respondsToSelector:@selector(text)] ? value : nil;
    }
    @catch (__unused NSException *exception)
    {
        return nil;
    }
}

static UIView *OGProfilePart(id object, NSString *key)
{
    if (object == nil)
        return nil;
    @try
    {
        id value = [object valueForKey:key];
        return [value isKindOfClass:[UIView class]] ? value : nil;
    }
    @catch (__unused NSException *exception)
    {
        return nil;
    }
}

static CGRect OGProfileRootRect(UIView *view, CGRect frame, UIView *root)
{
    return view.superview != nil ? [view.superview convertRect:frame toView:root] : frame;
}

static UIBezierPath *OGProfileAvatarPath(NSDictionary *style, CGRect bounds)
{
    NSString *shape = style[@"shape"];
    CGFloat width = bounds.size.width;
    CGFloat height = bounds.size.height;
    CGFloat extent = MIN(width, height) / 2.0f;
    if (width <= 0 || height <= 0 || [shape isEqualToString:@"circle"])
        return [UIBezierPath bezierPathWithOvalInRect:bounds];
    if ([shape isEqualToString:@"roundrect"])
        return [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:MAX(0, MIN(extent, OGProfileNumber(style[@"radius"], 18)))];
    if ([shape isEqualToString:@"square"])
        return [UIBezierPath bezierPathWithRect:bounds];
    NSMutableArray *points = [[NSMutableArray alloc] init];
    CGFloat cx = CGRectGetMidX(bounds);
    CGFloat cy = CGRectGetMidY(bounds);
    if ([shape isEqualToString:@"flower"] && OGProfileNumber(style[@"round"], 0) == 0)
    {
        UIBezierPath *flower = [UIBezierPath bezierPath];
        CGFloat inner = .8f * extent;
        [flower moveToPoint:CGPointMake(cx, cy - inner)];
        for (NSUInteger index = 0; index < 8; index++)
        {
            CGFloat control = ((index + .5f) * 2.0f * (CGFloat)M_PI / 8.0f) - (CGFloat)M_PI_2;
            CGFloat end = ((index + 1.0f) * 2.0f * (CGFloat)M_PI / 8.0f) - (CGFloat)M_PI_2;
            [flower addQuadCurveToPoint:CGPointMake(cx + cosf(end) * inner, cy + sinf(end) * inner)
                          controlPoint:CGPointMake(cx + cosf(control) * extent, cy + sinf(control) * extent)];
        }
        [flower closePath];
        return flower;
    }
    if ([shape isEqualToString:@"custom"])
    {
        NSArray *vertices = style[@"points"];
        if ([vertices isKindOfClass:[NSArray class]] && vertices.count >= 3 && vertices.count <= 64)
        {
            for (NSArray *vertex in vertices)
            {
                if (![vertex isKindOfClass:[NSArray class]] || vertex.count < 2 ||
                    ![vertex[0] isKindOfClass:[NSNumber class]] || ![vertex[1] isKindOfClass:[NSNumber class]])
                    continue;
                CGFloat x = MAX(0, MIN(1, OGProfileNumber(vertex[0], .5)));
                CGFloat y = MAX(0, MIN(1, OGProfileNumber(vertex[1], .5)));
                [points addObject:[NSValue valueWithCGPoint:CGPointMake(bounds.origin.x + x * width, bounds.origin.y + y * height)]];
            }
        }
    }
    else
    {
        NSInteger count = [shape isEqualToString:@"hexagon"] ? 6 : [shape isEqualToString:@"pentagon"] ? 5 :
            [shape isEqualToString:@"star"] ? 10 : [shape isEqualToString:@"heart"] ? 72 :
            [shape isEqualToString:@"flower"] ? 16 : 0;
        for (NSInteger index = 0; index < count; index++)
        {
            CGFloat angle = (CGFloat)(2.0 * M_PI * index / count - M_PI_2);
            CGFloat x = 0;
            CGFloat y = 0;
            if ([shape isEqualToString:@"heart"])
            {
                CGFloat t = (CGFloat)(2.0 * M_PI * index / count);
                CGFloat sine = sinf(t);
                x = 16.0f * sine * sine * sine * extent / 17.0f;
                y = -(13.0f * cosf(t) - 5.0f * cosf(2 * t) - 2.0f * cosf(3 * t) - cosf(4 * t)) * extent / 17.0f;
            }
            else
            {
                CGFloat radius = [shape isEqualToString:@"star"] && index % 2 ? .42f * extent :
                    [shape isEqualToString:@"flower"] && index % 2 ? .8f * extent : extent;
                x = cosf(angle) * radius;
                y = sinf(angle) * radius;
            }
            [points addObject:[NSValue valueWithCGPoint:CGPointMake(cx + x, cy + y)]];
        }
    }
    if (points.count < 3)
        return [UIBezierPath bezierPathWithOvalInRect:bounds];
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGFloat rounding = MAX(0, MIN(.48f, OGProfileNumber(style[@"round"], 0) / 200.0f));
    if ([shape isEqualToString:@"flower"])
        rounding = MAX(rounding, .38f);
    for (NSUInteger index = 0; index < points.count; index++)
    {
        CGPoint previous = [points[(index + points.count - 1) % points.count] CGPointValue];
        CGPoint current = [points[index] CGPointValue];
        CGPoint next = [points[(index + 1) % points.count] CGPointValue];
        CGPoint before = CGPointMake(current.x + (previous.x - current.x) * rounding,
                                     current.y + (previous.y - current.y) * rounding);
        CGPoint after = CGPointMake(current.x + (next.x - current.x) * rounding,
                                    current.y + (next.y - current.y) * rounding);
        if (index == 0)
            [path moveToPoint:before];
        else
            [path addLineToPoint:before];
        if (rounding > 0)
            [path addQuadCurveToPoint:after controlPoint:current];
        else
            [path addLineToPoint:current];
    }
    [path closePath];
    return path;
}

static UIFont *OGProfileNameFont(NSDictionary *style, UIFont *original)
{
    if (original == nil)
        return nil;
    NSInteger index = (NSInteger)OGProfileNumber(style[@"font_index"], 0);
    CGFloat size = original.pointSize;
    if (index == 1)
        return [UIFont systemFontOfSize:size];
    NSString *fontName = index == 2 ? @"TimesNewRomanPS-BoldMT" : index == 3 ? @"Courier-Bold" :
        index == 4 ? @"Helvetica-BoldOblique" : index == 5 ? @"HelveticaNeue-CondensedBold" : nil;
    if (fontName != nil)
        return [UIFont fontWithName:fontName size:size] ?: original;
    if (index != 6)
        return original;
    NSString *path = style[@"font_path"];
    path = OGPythonAuditReadablePath(path);
    if (path == nil)
        return original;
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    if ([attributes fileSize] == 0 || [attributes fileSize] > 4 * 1024 * 1024)
        return original;
    static NSMutableDictionary *registered;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ registered = [[NSMutableDictionary alloc] init]; });
    NSString *cached = registered[path];
    if (cached != nil)
        return [UIFont fontWithName:cached size:size] ?: original;
    CGDataProviderRef provider = CGDataProviderCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path]);
    if (provider == NULL)
        return original;
    CGFontRef font = CGFontCreateWithDataProvider(provider);
    CGDataProviderRelease(provider);
    if (font == NULL)
        return original;
    CFErrorRef error = NULL;
    CTFontManagerRegisterGraphicsFont(font, &error);
    if (error != NULL)
        CFRelease(error);
    CFStringRef postScriptName = CGFontCopyPostScriptName(font);
    NSString *name = postScriptName == NULL ? nil : [(__bridge NSString *)postScriptName copy];
    if (postScriptName != NULL)
        CFRelease(postScriptName);
    CGFontRelease(font);
    if (name != nil)
        registered[path] = name;
    return name != nil ? ([UIFont fontWithName:name size:size] ?: original) : original;
}

static void OGProfileUpdateHeader(UIViewController *controller)
{
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    NSDictionary *parts = state.headerParts;
    if (parts.count == 0)
        return;
    NSDictionary *layout = [state.style[@"header_layout"] isKindOfClass:[NSDictionary class]] ? state.style[@"header_layout"] : @{};
    NSDictionary *anchors = [layout[@"anchors"] isKindOfClass:[NSDictionary class]] ? layout[@"anchors"] : @{};
    NSDictionary *mods = [layout[@"modifications"] isKindOfClass:[NSDictionary class]] ? layout[@"modifications"] : @{};
    UIView *root = controller.view;
    for (NSString *name in @[@"avatar", @"name", @"status", @"actions", @"title", @"section", @"bio"])
    {
        UIView *view = parts[name];
        NSValue *frame = state.headerFrames[name];
        if (view == nil || frame == nil || view.superview == nil)
            continue;
        NSDictionary *anchor = [anchors[name] isKindOfClass:[NSDictionary class]] ? anchors[name] : nil;
        NSInteger target = (NSInteger)OGProfileNumber(anchor[@"to"], 0);
        NSDictionary *change = [mods[[name isEqualToString:@"status"] ? @"subtitle" : name] isKindOfClass:[NSDictionary class]] ?
            mods[[name isEqualToString:@"status"] ? @"subtitle" : name] : nil;
        BOOL moved = target > 0 || fabs(OGProfileNumber(change[@"x"], 0)) > .0001 || fabs(OGProfileNumber(change[@"y"], 0)) > .0001 ||
            fabs(OGProfileNumber(change[@"scale_x"], OGProfileNumber(change[@"scale"], 1)) - 1) > .0001 ||
            fabs(OGProfileNumber(change[@"scale_y"], OGProfileNumber(change[@"scale"], 1)) - 1) > .0001 ||
            fabs(OGProfileNumber(change[@"rotation"], 0)) > .0001;
        if (!moved)
        {
            if ([state.headerMoved containsObject:name])
            {
                view.transform = [state.headerTransforms[name] CGAffineTransformValue];
                view.frame = [frame CGRectValue];
                [state.headerMoved removeObject:name];
            }
            continue;
        }
        if (state.headerMoved == nil)
            state.headerMoved = [NSMutableSet set];
        [state.headerMoved addObject:name];
        view.transform = [state.headerTransforms[name] CGAffineTransformValue];
        view.frame = [frame CGRectValue];
        CGRect base = OGProfileRootRect(view, [frame CGRectValue], root);
        if (target > 0)
        {
            UIView *targetView = nil;
            if (target == 3) targetView = parts[@"avatar"];
            if (target == 4) targetView = parts[@"name"];
            if (target == 5) targetView = parts[@"status"];
            if (target == 6) targetView = parts[@"actions"];
            if (target == 7) targetView = parts[@"title"];
            CGRect destination = target == 1 ? root.bounds : target == 2 && state.header != nil ?
                [state.header convertRect:state.header.bounds toView:root] : CGRectZero;
            if (targetView != nil && targetView != view)
                destination = [targetView convertRect:targetView.bounds toView:root];
            if (!CGRectIsEmpty(destination))
            {
                CGFloat tx = MAX(0, MIN(2, OGProfileNumber(anchor[@"to_x"], 1))) / 2;
                CGFloat ty = MAX(0, MIN(2, OGProfileNumber(anchor[@"to_y"], 1))) / 2;
                CGFloat fx = MAX(0, MIN(2, OGProfileNumber(anchor[@"from_x"], 1))) / 2;
                CGFloat fy = MAX(0, MIN(2, OGProfileNumber(anchor[@"from_y"], 1))) / 2;
                base.origin.x = CGRectGetMinX(destination) + destination.size.width * tx - base.size.width * fx +
                    MAX(-600, MIN(600, OGProfileNumber(anchor[@"x"], 0)));
                base.origin.y = CGRectGetMinY(destination) + destination.size.height * ty - base.size.height * fy +
                    MAX(-600, MIN(600, OGProfileNumber(anchor[@"y"], 0)));
            }
        }
        NSString *modKey = [name isEqualToString:@"status"] ? @"subtitle" : name;
        NSDictionary *mod = [mods[modKey] isKindOfClass:[NSDictionary class]] ? mods[modKey] : nil;
        if (mod != nil)
        {
            base.origin.x += MAX(-.45f, MIN(.45f, OGProfileNumber(mod[@"x"], 0))) * root.bounds.size.width;
            base.origin.y += MAX(-.45f, MIN(.45f, OGProfileNumber(mod[@"y"], 0))) * root.bounds.size.height;
        }
        view.frame = [view.superview convertRect:base fromView:root];
        CGFloat scaleX = MAX(.1f, MIN(3, OGProfileNumber(mod[@"scale_x"], OGProfileNumber(mod[@"scale"], 1))));
        CGFloat scaleY = MAX(.1f, MIN(3, OGProfileNumber(mod[@"scale_y"], OGProfileNumber(mod[@"scale"], 1))));
        CGFloat angle = MAX(-180, MIN(180, OGProfileNumber(mod[@"rotation"], 0))) * (CGFloat)M_PI / 180;
        view.transform = CGAffineTransformScale(CGAffineTransformRotate([state.headerTransforms[name] CGAffineTransformValue], angle), scaleX, scaleY);
    }
    UIView *name = parts[@"name"];
    if (state.headerNameGradient != nil && name.superview != nil)
    {
        state.headerNameGradient.frame = name.frame;
        CATextLayer *mask = (CATextLayer *)state.headerNameGradient.mask;
        mask.frame = CGRectMake(0, 0, name.bounds.size.width, name.bounds.size.height);
        if ([name respondsToSelector:@selector(text)])
            mask.string = [(id)name text];
        if ([name respondsToSelector:@selector(font)])
        {
            UIFont *font = [(id)name font];
            mask.font = (__bridge CFTypeRef)font.fontName;
            mask.fontSize = font.pointSize;
        }
    }
    if (state.headerNameGlow != nil && name.superview != nil)
    {
        state.headerNameGlow.frame = name.frame;
        if ([name respondsToSelector:@selector(text)])
            state.headerNameGlow.string = [(id)name text];
        if ([name respondsToSelector:@selector(font)])
        {
            UIFont *font = [(id)name font];
            state.headerNameGlow.font = (__bridge CFTypeRef)font.fontName;
            state.headerNameGlow.fontSize = font.pointSize;
        }
    }
    if (state.headerOutline != nil && state.headerEditSurface != nil)
    {
        UIBezierPath *outlines = [UIBezierPath bezierPath];
        for (NSString *key in @[@"avatar", @"name", @"status", @"bio", @"actions"])
        {
            UIView *part = parts[key];
            if (part == nil || part.hidden || part.superview == nil)
                continue;
            CGRect frame = [part convertRect:part.bounds toView:state.headerEditSurface];
            [outlines appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectInset(frame, -3, -3) cornerRadius:6]];
        }
        state.headerOutline.frame = state.headerEditSurface.bounds;
        state.headerOutline.path = outlines.CGPath;
    }
    UIView *avatar = parts[@"avatar"];
    if (avatar != nil && avatar.superview != nil)
    {
        if (state.avatarFrameView != nil)
            state.avatarFrameView.frame = CGRectInset(avatar.frame, -10, -10);
        if (state.headerThoughtView != nil)
        {
            CGFloat available = CGRectGetWidth(avatar.superview.bounds) - CGRectGetMaxX(avatar.frame) - 8;
            CGFloat width = MIN(236, MAX(120, available));
            CGFloat x = available >= 120 ? CGRectGetMaxX(avatar.frame) + 8 :
                MAX(8, CGRectGetWidth(avatar.superview.bounds) - width - 8);
            state.headerThoughtView.frame = CGRectMake(x, CGRectGetMinY(avatar.frame) + 2, width, width * 96.0f / 236.0f);
        }
    }
}

static void OGProfileUpdateEditHighlight(OGPluginProfileState *state)
{
    if (!state.editing)
        return;
    if (state.editHighlight != nil && state.cardContainer != nil)
    {
        UIBezierPath *path = [UIBezierPath bezierPath];
        CGFloat sceneWidth = OGProfileNumber(state.style[@"card_width"], 320.0f);
        CGFloat ratio = sceneWidth > 0 ? state.cardContainer.bounds.size.width / sceneWidth : 1;
        for (NSDictionary *entry in state.hitBlocks)
        {
            NSArray *frame = entry[@"frame"];
            if (![frame isKindOfClass:[NSArray class]] || frame.count != 4)
                continue;
            CGRect rect = CGRectMake(OGProfileNumber(frame[0], 0) * ratio,
                                     OGProfileNumber(frame[1], 0),
                                     OGProfileNumber(frame[2], 0) * ratio,
                                     OGProfileNumber(frame[3], 0));
            [path appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectInset(rect, 2, 2) cornerRadius:8]];
        }
        state.editHighlight.frame = state.cardContainer.bounds;
        state.editHighlight.path = path.CGPath;
    }
    for (OGProfileRowItem *item in state.installedRows)
    {
        UIView *view = [item boundView];
        if (view != nil && ![item.rowData[@"id"] isEqualToString:@"cpb_workshop_link"])
        {
            view.layer.borderWidth = 1.2f;
            view.layer.borderColor = [UIColor colorWithRed:.22f green:.62f blue:1 alpha:.9f].CGColor;
            view.layer.cornerRadius = 7.0f;
        }
    }
}

static void OGProfileInstallHeader(UIViewController *controller)
{
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    id item = OGProfileBoundItemView(controller);
    UIView *avatar = OGProfileAvatarView(controller);
    state.header = avatar.superview;
    state.headerColor = state.header.backgroundColor;
    UIView *name = OGProfileNamedLabel(item, @"nameLabel");
    id status = OGProfileNamedLabel(item, @"statusLabel") ?: OGProfileNamedLabel(state.header, @"statusLabel");
    id bio = OGProfileNamedLabel(item, @"aboutLabel") ?: OGProfileNamedLabel(item, @"bioLabel");
    NSMutableDictionary *parts = [NSMutableDictionary dictionary];
    if (avatar != nil) parts[@"avatar"] = avatar;
    if ([name isKindOfClass:[UIView class]]) parts[@"name"] = name;
    if ([status isKindOfClass:[UIView class]]) { parts[@"status"] = status; parts[@"subtitle"] = status; }
    if ([bio isKindOfClass:[UIView class]]) parts[@"bio"] = bio;
    UIView *actions = OGProfilePart(item, @"actionsView") ?: OGProfilePart(state.header, @"actionsView") ?: OGProfilePart(item, @"callButton");
    UIView *title = OGProfilePart(item, @"titleLabel") ?: OGProfilePart(state.header, @"titleLabel") ?: OGProfilePart(item, @"aboutTitleLabel");
    UIView *section = OGProfilePart(item, @"sectionView") ?: OGProfilePart(state.header, @"sectionView") ?: OGProfilePart(item, @"brandedStatusBackgroundView");
    if (actions != nil) parts[@"actions"] = actions;
    if (title != nil) parts[@"title"] = title;
    if (section != nil) parts[@"section"] = section;
    state.headerParts = parts;
    state.headerFrames = [NSMutableDictionary dictionary];
    state.headerTransforms = [NSMutableDictionary dictionary];
    state.headerAppearance = [NSMutableDictionary dictionary];
    for (NSString *key in parts)
    {
        UIView *view = parts[key];
        state.headerFrames[key] = [NSValue valueWithCGRect:view.frame];
        state.headerTransforms[key] = [NSValue valueWithCGAffineTransform:view.transform];
    }
    NSDictionary *effects = [state.style[@"header_effects"] isKindOfClass:[NSDictionary class]] ? state.style[@"header_effects"] : @{};
    NSDictionary *nameEffect = [effects[@"name"] isKindOfClass:[NSDictionary class]] ? effects[@"name"] : @{};
    NSDictionary *bioEffect = [effects[@"bio"] isKindOfClass:[NSDictionary class]] ? effects[@"bio"] : @{};
    NSDictionary *headerEffect = [effects[@"header"] isKindOfClass:[NSDictionary class]] ? effects[@"header"] : @{};
    NSDictionary *palette = [headerEffect[@"palette"] isKindOfClass:[NSDictionary class]] ? headerEffect[@"palette"] : @{};
    UIColor *headerTint = OGProfileColor(palette[@"key_windowBackgroundWhite"]);
    if (headerTint != nil && state.header != nil)
        state.header.backgroundColor = headerTint;
    for (NSString *key in @[@"name", @"status", @"bio"])
    {
        id label = parts[key];
        if (![label isKindOfClass:[UIView class]])
            continue;
        NSMutableDictionary *snapshot = [NSMutableDictionary dictionary];
        if ([label respondsToSelector:@selector(textColor)])
            snapshot[@"color"] = [(id)label textColor] ?: [NSNull null];
        if ([label respondsToSelector:@selector(font)])
        {
            UIFont *font = [(id)label font];
            snapshot[@"font"] = font ?: [NSNull null];
        }
        if ([label respondsToSelector:@selector(textAlignment)])
            snapshot[@"align"] = @([(id)label textAlignment]);
        CALayer *layer = [(UIView *)label layer];
        snapshot[@"shadowColor"] = layer.shadowColor != NULL ? (__bridge id)layer.shadowColor : [NSNull null];
        snapshot[@"shadowRadius"] = @(layer.shadowRadius);
        snapshot[@"shadowOpacity"] = @(layer.shadowOpacity);
        snapshot[@"shadowOffset"] = [NSValue valueWithCGSize:layer.shadowOffset];
        state.headerAppearance[key] = snapshot;
        id statusColor = headerEffect[@"hint_color"];
        if (statusColor == nil)
            statusColor = headerEffect[@"text_color"];
        id rawColor = [key isEqualToString:@"name"] ? nameEffect[@"color"] :
            [key isEqualToString:@"bio"] ? bioEffect[@"color"] : statusColor;
        if (rawColor == nil || rawColor == [NSNull null])
            rawColor = [key isEqualToString:@"name"] ? palette[@"key_profile_title"] :
                [key isEqualToString:@"bio"] ? palette[@"key_windowBackgroundWhiteBlackText"] :
                palette[@"key_profile_status"] ?: palette[@"key_actionBarDefaultSubtitle"];
        UIColor *color = OGProfileColor(rawColor);
        if (color != nil && [label respondsToSelector:@selector(setTextColor:)])
            [(id)label setTextColor:color];
    }
    if (name != nil)
    {
        CGFloat scale = MAX(.5, MIN(2, OGProfileNumber(nameEffect[@"font_scale"], 1)));
        UIFont *baseFont = [state.headerAppearance[@"name"][@"font"] isKindOfClass:[UIFont class]] ? state.headerAppearance[@"name"][@"font"] : nil;
        if (baseFont != nil && [name respondsToSelector:@selector(setFont:)])
        {
            UIFont *selected = OGProfileNameFont(nameEffect, baseFont);
            if (selected != baseFont || fabs(scale - 1) > .01)
                [(id)name setFont:[selected fontWithSize:baseFont.pointSize * scale]];
        }
        NSInteger anchor = (NSInteger)OGProfileNumber(state.style[@"name_anchor"], 0);
        if ([name respondsToSelector:@selector(setTextAlignment:)])
            [(id)name setTextAlignment:anchor == 1 ? NSTextAlignmentLeft : anchor == 2 ? NSTextAlignmentRight : NSTextAlignmentCenter];
        NSDictionary *shadow = [nameEffect[@"shadow"] isKindOfClass:[NSDictionary class]] ? nameEffect[@"shadow"] : nil;
        NSDictionary *glow = [nameEffect[@"glow"] isKindOfClass:[NSDictionary class]] && [nameEffect[@"glow"][@"enabled"] boolValue] ? nameEffect[@"glow"] : nil;
        NSDictionary *style = shadow ?: glow;
        if (style != nil)
        {
            CALayer *layer = [(UIView *)name layer];
            UIColor *shade = OGProfileColor(style[@"color"]);
            layer.shadowColor = shade.CGColor;
            layer.shadowRadius = MAX(0, MIN(64, OGProfileNumber(style[@"radius"], 0)));
            layer.shadowOpacity = MAX(0, MIN(1, OGProfileNumber(style[@"strength"], 0)));
            NSArray *offset = style[@"offset"];
            layer.shadowOffset = [offset isKindOfClass:[NSArray class]] && offset.count == 2 ?
                CGSizeMake(OGProfileNumber(offset[0], 0), OGProfileNumber(offset[1], 0)) : CGSizeZero;
        }
        if (glow != nil && shadow != nil && name.superview != nil)
        {
            CATextLayer *halo = [CATextLayer layer];
            UIColor *shade = OGProfileColor(glow[@"color"]) ?: [UIColor whiteColor];
            halo.contentsScale = [UIScreen mainScreen].scale;
            halo.foregroundColor = [shade colorWithAlphaComponent:.12].CGColor;
            halo.shadowColor = shade.CGColor;
            halo.shadowRadius = MAX(0, MIN(64, OGProfileNumber(glow[@"radius"], 0)));
            halo.shadowOpacity = MAX(0, MIN(1, OGProfileNumber(glow[@"strength"], 0)));
            halo.shadowOffset = CGSizeZero;
            halo.alignmentMode = kCAAlignmentCenter;
            [name.superview.layer insertSublayer:halo below:name.layer];
            state.headerNameGlow = halo;
        }
        NSArray *gradient = nameEffect[@"gradient"];
        NSInteger effect = (NSInteger)OGProfileNumber(nameEffect[@"effect"], 0);
        CGFloat duration = MAX(.2, MIN(12, (1.0f / .35f) / MAX(.1, OGProfileNumber(nameEffect[@"effect_speed"], 1))));
        UIColor *baseColor = OGProfileColor(nameEffect[@"color"]) ?: [(id)name textColor] ?: [UIColor whiteColor];
        UIColor *first = [gradient isKindOfClass:[NSArray class]] && gradient.count >= 2 ? OGProfileColor(gradient[0]) : nil;
        UIColor *second = [gradient isKindOfClass:[NSArray class]] && gradient.count >= 2 ? OGProfileColor(gradient[1]) : nil;
        NSArray *tones = nil;
        if (effect == 2)
            tones = @[first ?: baseColor, second ?: [UIColor whiteColor], first ?: baseColor];
        else if (effect == 3)
            tones = @[baseColor, baseColor, [UIColor whiteColor], baseColor, baseColor];
        else if (effect == 6)
            tones = @[[UIColor colorWithRed:1 green:.23 blue:.18 alpha:1],
                      [UIColor colorWithRed:1 green:.58 blue:0 alpha:1],
                      [UIColor colorWithRed:1 green:.87 blue:.32 alpha:1],
                      [UIColor colorWithRed:1 green:.58 blue:0 alpha:1],
                      [UIColor colorWithRed:1 green:.23 blue:.18 alpha:1]];
        else if (effect == 7)
            tones = @[[UIColor whiteColor], [UIColor colorWithRed:.5 green:.86 blue:1 alpha:1],
                      [UIColor colorWithRed:.2 green:.55 blue:.93 alpha:1],
                      [UIColor colorWithRed:.5 green:.86 blue:1 alpha:1], [UIColor whiteColor]];
        else if (effect == 4)
        {
            NSMutableArray *rainbow = [NSMutableArray array];
            for (NSUInteger index = 0; index < 7; index++)
                [rainbow addObject:[UIColor colorWithHue:index / 6.0f saturation:1 brightness:1 alpha:1]];
            tones = rainbow;
        }
        else if (first != nil && second != nil)
            tones = @[first, second];
        if (tones.count >= 2 && name.superview != nil)
        {
            NSMutableArray *effectColors = [NSMutableArray arrayWithCapacity:tones.count];
            for (UIColor *tone in tones)
                [effectColors addObject:(__bridge id)tone.CGColor];
            CAGradientLayer *layer = [CAGradientLayer layer];
            layer.colors = effectColors;
            CGFloat angle = OGProfileNumber(nameEffect[@"gradient_angle"], 0) * (CGFloat)M_PI / 180.0f;
            CGPoint axis = CGPointMake(cosf(angle) * .5f, sinf(angle) * .5f);
            layer.startPoint = CGPointMake(.5f - axis.x, .5f - axis.y);
            layer.endPoint = CGPointMake(.5f + axis.x, .5f + axis.y);
            CATextLayer *mask = [CATextLayer layer];
            mask.contentsScale = [UIScreen mainScreen].scale;
            NSInteger anchor = (NSInteger)OGProfileNumber(state.style[@"name_anchor"], 0);
            mask.alignmentMode = anchor == 1 ? kCAAlignmentLeft : anchor == 2 ? kCAAlignmentRight : kCAAlignmentCenter;
            layer.mask = mask;
            [name.superview.layer addSublayer:layer];
            state.headerNameGradient = layer;
            [(id)name setTextColor:[UIColor clearColor]];
            CALayer *textLayer = [(UIView *)name layer];
            layer.shadowColor = textLayer.shadowColor;
            layer.shadowRadius = textLayer.shadowRadius;
            layer.shadowOpacity = textLayer.shadowOpacity;
            layer.shadowOffset = textLayer.shadowOffset;
            if (effect >= 2 && effect != 5)
            {
                CGPoint shift = CGPointMake(cosf(angle), sinf(angle));
                CGFloat sign = effect == 3 ? -1.0f : 1.0f;
                CABasicAnimation *start = [CABasicAnimation animationWithKeyPath:@"startPoint"];
                start.fromValue = [NSValue valueWithCGPoint:CGPointMake(layer.startPoint.x - shift.x * sign,
                                                                        layer.startPoint.y - shift.y * sign)];
                start.toValue = [NSValue valueWithCGPoint:CGPointMake(layer.startPoint.x + shift.x * sign,
                                                                      layer.startPoint.y + shift.y * sign)];
                CABasicAnimation *end = [CABasicAnimation animationWithKeyPath:@"endPoint"];
                end.fromValue = [NSValue valueWithCGPoint:CGPointMake(layer.endPoint.x - shift.x * sign,
                                                                      layer.endPoint.y - shift.y * sign)];
                end.toValue = [NSValue valueWithCGPoint:CGPointMake(layer.endPoint.x + shift.x * sign,
                                                                    layer.endPoint.y + shift.y * sign)];
                CAAnimationGroup *motion = [CAAnimationGroup animation];
                motion.animations = @[start, end];
                motion.duration = duration;
                motion.autoreverses = effect == 3;
                motion.repeatCount = HUGE_VALF;
                [layer addAnimation:motion forKey:@"og.profile.gradient.motion"];
            }
        }
        if (effect == 1 || effect == 5)
        {
            CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
            animation.values = effect == 1 ? @[@0.31, @1, @0.31] : @[@0.98, @0.61, @1, @0.7, @0.98];
            animation.duration = duration;
            animation.repeatCount = HUGE_VALF;
            animation.additive = NO;
            CALayer *animatedLayer = state.headerNameGradient ?: [(UIView *)name layer];
            [animatedLayer addAnimation:animation forKey:@"og.profile.name.effect"];
        }
    }
    NSDictionary *bioFade = [bioEffect[@"fade"] isKindOfClass:[NSDictionary class]] ? bioEffect[@"fade"] : nil;
    if ([bioFade[@"hide_system_gradient"] boolValue])
    {
        UIView *fade = OGProfilePart(item, @"aboutGradientView") ?: OGProfilePart(item, @"aboutMoreGradientView");
        if (fade != nil)
        {
            state.headerAppearance[@"fadeView"] = fade;
            state.headerAppearance[@"fadeHidden"] = @(fade.hidden);
            fade.hidden = YES;
        }
    }
    if ([headerEffect[@"section_blur_enabled"] boolValue] && section != nil)
    {
        state.headerAppearance[@"sectionBackground"] = section.backgroundColor ?: [NSNull null];
        section.backgroundColor = [UIColor clearColor];
        UIToolbar *blur = [[UIToolbar alloc] initWithFrame:section.bounds];
        blur.userInteractionEnabled = NO;
        blur.translucent = YES;
        blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [section insertSubview:blur atIndex:0];
        state.headerSectionBlur = blur;
    }
    OGProfileUpdateHeader(controller);
    if (state.editing)
    {
        if (state.actionTarget == nil)
        {
            state.actionTarget = [[OGProfileActionTarget alloc] init];
            state.actionTarget.controller = controller;
        }
        UIView *surface = avatar.superview ?: controller.view;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:state.actionTarget action:@selector(headerTap:)];
        objc_setAssociatedObject(tap, &OGPluginProfileControlTargetKey, state.actionTarget, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        tap.cancelsTouchesInView = NO;
        [surface addGestureRecognizer:tap];
        state.headerEditSurface = surface;
        state.headerAppearance[@"editGesture"] = tap;
        CAShapeLayer *outline = [CAShapeLayer layer];
        outline.fillColor = [UIColor clearColor].CGColor;
        outline.strokeColor = [UIColor colorWithRed:.22 green:.62 blue:1 alpha:.9].CGColor;
        outline.lineWidth = 1.5;
        outline.lineDashPattern = @[@4, @3];
        [surface.layer addSublayer:outline];
        state.headerOutline = outline;
        OGProfileUpdateHeader(controller);
    }
}

static void OGProfileSetLabel(OGPluginProfileState *state, id label, NSString *text)
{
    if (label == nil || ![text isKindOfClass:[NSString class]])
        return;
    if (state.fieldLabels == nil)
    {
        state.fieldLabels = [[NSMutableArray alloc] init];
        state.fieldOriginalTexts = [[NSMutableArray alloc] init];
    }
    [state.fieldLabels addObject:label];
    [state.fieldOriginalTexts addObject:[label text] ?: @""];
    [label setText:text];
}

static void OGProfilePrepareImage(UIImageView *view, NSDictionary *style, NSUInteger generation, UIViewController *controller)
{
    if (view == nil || ![style isKindOfClass:[NSDictionary class]] || [style[@"mode"] isEqualToString:@"none"])
        return;
    CGFloat scale = [UIScreen mainScreen].scale;
    CGSize size = CGSizeMake(MAX(1, MIN(1024, view.bounds.size.width * scale)), MAX(1, MIN(1024, view.bounds.size.height * scale)));
    NSString *path = style[@"image"];
    NSDictionary *attributes = [path isKindOfClass:[NSString class]] ? [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL] : nil;
    NSArray *key = @[style, @(size.width), @(size.height), attributes[NSFileModificationDate] ?: [NSNull null]];
    UIImage *cached = [OGProfileImages() objectForKey:key];
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    BOOL background = state.background == view;
    NSDictionary *blockStyle = state.style[@"blocks"];
    CGFloat radius = OGProfileNumber(blockStyle[@"blur"], 0.0f);
    BOOL needsBlur = background && [blockStyle[@"enabled"] boolValue] && radius > 0.0f;
    NSArray *blurKey = @[key, @"blur", @(radius)];
    UIImage *cachedBlur = needsBlur ? [OGProfileImages() objectForKey:blurKey] : nil;
    if (cached != nil)
        view.image = cached;
    if (cachedBlur != nil)
    {
        state.blurredBackground = cachedBlur;
        OGProfileApplyVisibleBlocks(controller);
    }
    if (cached != nil && (!needsBlur || cachedBlur != nil))
        return;
    __weak UIViewController *weakController = controller;
    __weak UIImageView *weakView = view;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        @autoreleasepool
        {
            UIImage *image = cached ?: OGProfileRender(style, size);
            UIImage *blurred = nil;
            if (needsBlur && image != nil)
            {
                blurred = OGProfileBlurred(image, radius);
                if (blurred != nil)
                    [OGProfileImages() setObject:blurred forKey:blurKey cost:(NSUInteger)(blurred.size.width * blurred.size.height * 4)];
            }
            if (image != nil && cached == nil)
                [OGProfileImages() setObject:image forKey:key cost:(NSUInteger)(image.size.width * image.size.height * 4)];
            dispatch_async(dispatch_get_main_queue(), ^{
                UIViewController *strongController = weakController;
                OGPluginProfileState *current = objc_getAssociatedObject(strongController, &OGPluginProfileStateKey);
                if (current != nil && current.generation == generation && weakView.superview != nil)
                {
                    weakView.image = image;
                    if (blurred != nil)
                    {
                        current.blurredBackground = blurred;
                        OGProfileApplyVisibleBlocks(strongController);
                    }
                }
            });
        }
    });
}

static void OGProfilePrepareSurfaceMask(UIView *view, NSDictionary *style, NSUInteger generation, UIViewController *controller)
{
    if (![style[@"fade"] isKindOfClass:[NSString class]] && OGProfileNumber(style[@"blend_radius"], 0) <= 0)
        return;
    CGFloat scale = [UIScreen mainScreen].scale;
    CGSize size = CGSizeMake(MAX(1, MIN(1024, ceilf(view.bounds.size.width * scale))),
                             MAX(1, MIN(1024, ceilf(view.bounds.size.height * scale))));
    NSMutableDictionary *maskStyle = [style mutableCopy];
    maskStyle[@"mode"] = @"color";
    maskStyle[@"color"] = @"#FFFFFF";
    maskStyle[@"dim"] = @0;
    __weak UIView *weakView = view;
    __weak UIViewController *weakController = controller;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^
    {
        @autoreleasepool
        {
            UIImage *image = OGProfileRender(maskStyle, size);
            dispatch_async(dispatch_get_main_queue(), ^
            {
                UIView *surface = weakView;
                OGPluginProfileState *current = objc_getAssociatedObject(weakController, &OGPluginProfileStateKey);
                if (surface == nil || image == nil || current == nil || current.generation != generation || surface.superview == nil)
                    return;
                CALayer *mask = [CALayer layer];
                mask.frame = surface.bounds;
                mask.contents = (__bridge id)image.CGImage;
                surface.layer.mask = mask;
                [current.maskedSurfaces addObject:surface];
            });
        }
    });
}

static void OGProfilePrepareVideoPoster(UIImageView *view, NSString *path, NSUInteger generation, UIViewController *controller)
{
    path = OGPythonAuditReadablePath(path);
    if (path == nil)
        return;
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
    AVAssetImageGenerator *generator = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
    generator.appliesPreferredTrackTransform = YES;
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    if (state == nil || state.generation != generation)
        return;
    state.posterGenerator = generator;
    CGFloat scale = [UIScreen mainScreen].scale;
    generator.maximumSize = CGSizeMake(MAX(1, view.bounds.size.width * scale), MAX(1, view.bounds.size.height * scale));
    __weak UIImageView *weakView = view;
    __weak UIViewController *weakController = controller;
    [generator generateCGImagesAsynchronouslyForTimes:@[[NSValue valueWithCMTime:kCMTimeZero]] completionHandler:
        ^(__unused CMTime requested, CGImageRef frame, __unused CMTime actual,
          __unused AVAssetImageGeneratorResult result, __unused NSError *error)
    {
        UIImage *image = frame != NULL ? [UIImage imageWithCGImage:frame] : nil;
        dispatch_async(dispatch_get_main_queue(), ^
        {
            UIImageView *surface = weakView;
            OGPluginProfileState *current = objc_getAssociatedObject(weakController, &OGPluginProfileStateKey);
            if (surface != nil && current != nil && current.generation == generation && surface.superview != nil)
                surface.image = image;
        });
    }];
}

static OGProfileVideoView *OGProfileReusableVideo(UIView *surface, id style)
{
    if (![surface isKindOfClass:[OGProfileVideoView class]] || ![style isKindOfClass:[NSDictionary class]] || ![style[@"mode"] isEqualToString:@"video"])
        return nil;
    OGProfileVideoView *video = (OGProfileVideoView *)surface;
    float volume = MAX(0.0f, MIN(0.65f, [style[@"sound"] boolValue] ? (float)OGProfileNumber(style[@"volume"], 0.0f) : 0.0f));
    CGFloat dim = MAX(0.0f, MIN(1.0f, OGProfileNumber(style[@"dim"], 0.0f)));
    if (![video.path isEqualToString:style[@"path"]] || fabsf(video.volume - volume) > 0.001f || fabs(video.dim - dim) > 0.001)
        return nil;
    return video;
}

static UIView *OGProfileSurfaceView(NSDictionary *style, CGRect frame, OGPluginProfileState *state, BOOL background, OGProfileVideoView *reusable)
{
    CGFloat opacity = MAX(0.0f, MIN(1.0f, OGProfileNumber(style[@"opacity"], 1.0f)));
    UIView *surface = nil;
    if (reusable != nil)
    {
        reusable.frame = frame;
        surface = reusable;
    }
    else if ([style[@"mode"] isEqualToString:@"video"])
    {
        float volume = [style[@"sound"] boolValue] ? (float)OGProfileNumber(style[@"volume"], 0.0f) : 0.0f;
        OGProfileVideoView *video = [[OGProfileVideoView alloc] initWithFrame:frame path:style[@"path"] volume:volume];
        if (video == nil)
            return nil;
        CGFloat dim = MAX(0.0f, MIN(1.0f, OGProfileNumber(style[@"dim"], 0.0f)));
        video.dim = dim;
        if (dim > 0.0f)
        {
            UIView *shade = [[UIView alloc] initWithFrame:video.bounds];
            shade.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            shade.userInteractionEnabled = NO;
            shade.backgroundColor = [UIColor colorWithWhite:0.0f alpha:dim];
            [video addSubview:shade];
        }
        surface = video;
    }
    else if ([style[@"mode"] isEqualToString:@"image"] && [style[@"image"] isKindOfClass:[NSString class]] &&
             ([style[@"format"] isEqualToString:@"gif"] || [style[@"format"] isEqualToString:@"webp"] ||
              [style[@"format"] isEqualToString:@"apng"]))
    {
        NSDictionary *scene = @{@"size": @[@(MAX(1, frame.size.width)), @(MAX(1, frame.size.height))],
                                @"layers": @[@{@"kind": @"image", @"path": style[@"image"],
                                              @"format": style[@"format"], @"fit": @"cover",
                                              @"frame": @[@0, @0, @(MAX(1, frame.size.width)), @(MAX(1, frame.size.height))]}]};
        OGPluginSceneView *animated = [OGPluginSceneView viewWithDescription:scene];
        if (animated == nil)
            return nil;
        animated.frame = frame;
        animated.userInteractionEnabled = NO;
        animated.clipsToBounds = YES;
        CGFloat dim = MAX(0.0f, MIN(1.0f, OGProfileNumber(style[@"dim"], 0)));
        if (dim > 0)
        {
            UIView *shade = [[UIView alloc] initWithFrame:animated.bounds];
            shade.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            shade.userInteractionEnabled = NO;
            shade.backgroundColor = [UIColor colorWithWhite:0 alpha:dim];
            [animated addSubview:shade];
        }
        surface = animated;
    }
    else
    {
        UIImageView *image = [[UIImageView alloc] initWithFrame:frame];
        image.contentMode = UIViewContentModeScaleToFill;
        image.userInteractionEnabled = NO;
        surface = image;
    }
    surface.alpha = opacity;
    if (background)
        state.background = surface;
    else
        state.banner = surface;
    return surface;
}

static UIView *OGProfileBlockSurface(UIView *cell)
{
    SEL contentSelector = NSSelectorFromString(@"contentView");
    UIView *surface = [cell respondsToSelector:contentSelector] ? ((id (*)(id, SEL))objc_msgSend)(cell, contentSelector) : cell;
    return [surface isKindOfClass:[UIView class]] ? surface : nil;
}

@interface OGProfileSectionPanel : UIView

@property (nonatomic) CGFloat radius;
@property (nonatomic) UIRectCorner corners;

@end

@implementation OGProfileSectionPanel

- (void)layoutSubviews
{
    [super layoutSubviews];
    CAShapeLayer *mask = (CAShapeLayer *)self.layer.mask;
    if (![mask isKindOfClass:[CAShapeLayer class]])
    {
        mask = [CAShapeLayer layer];
        self.layer.mask = mask;
    }
    mask.frame = self.bounds;
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:self.bounds byRoundingCorners:self.corners
                                                     cornerRadii:CGSizeMake(self.radius, self.radius)];
    mask.path = path.CGPath;
}

@end

static UIRectCorner OGProfileSectionCorners(UIView *cell)
{
    if (![cell isKindOfClass:[TGCollectionItemView class]])
        return UIRectCornerAllCorners;
    int position = 0;
    @try
    {
        position = [[cell valueForKey:@"itemPosition"] intValue];
    }
    @catch (__unused NSException *exception)
    {
        return UIRectCornerAllCorners;
    }
    UIRectCorner corners = 0;
    if ((position & TGCollectionItemViewPositionFirstInBlock) != 0)
        corners |= UIRectCornerTopLeft | UIRectCornerTopRight;
    if ((position & TGCollectionItemViewPositionLastInBlock) != 0)
        corners |= UIRectCornerBottomLeft | UIRectCornerBottomRight;
    return corners;
}

static OGProfileSectionPanel *OGProfileSectionPanelForCell(UIView *cell)
{
    UIView *backing = [cell respondsToSelector:@selector(backgroundView)] ? ((id (*)(id, SEL))objc_msgSend)(cell, @selector(backgroundView)) : nil;
    return [backing isKindOfClass:[UIView class]] ? objc_getAssociatedObject(backing, &OGPluginProfilePanelKey) : nil;
}

static void OGProfilePositionGlass(UIViewController *controller, UIView *surface, CGRect frame)
{
    UIImageView *glass = surface != nil ? objc_getAssociatedObject(surface, &OGPluginProfileGlassViewKey) : nil;
    if (glass == nil)
        return;
    CGPoint origin = CGPointZero;
    UIView *view = surface;
    for (NSUInteger depth = 0; view.superview != nil && depth < 4 && ![view isKindOfClass:[TGCollectionItemView class]]; depth++)
    {
        origin.x += view.frame.origin.x;
        origin.y += view.frame.origin.y;
        view = view.superview;
    }
    CGSize size = controller.view.bounds.size;
    glass.frame = CGRectMake(-frame.origin.x - origin.x, -frame.origin.y - origin.y, size.width, size.height);
}

static void OGProfileApplyBlockToCell(UIViewController *controller, UIView *cell, CGRect frame)
{
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    NSDictionary *blocks = state.style[@"blocks"];
    if (state == nil || ![blocks[@"enabled"] boolValue] || ![cell isKindOfClass:[UIView class]])
        return;
    UIColor *base = OGProfileColor(blocks[@"color"]);
    UIView *surface = OGProfileBlockSurface(cell);
    if (base == nil || surface == nil)
        return;
    UIView *backing = [cell respondsToSelector:@selector(backgroundView)] ? ((id (*)(id, SEL))objc_msgSend)(cell, @selector(backgroundView)) : nil;
    if (![state.surfaces containsObject:surface])
    {
        if (![backing isKindOfClass:[UIView class]] || backing.backgroundColor == nil || CGColorGetAlpha(backing.backgroundColor.CGColor) <= 0.0f)
            return;
        [state.surfaces addObject:surface];
        [state.surfaceColors addObject:surface.backgroundColor ?: [UIColor clearColor]];
        [state.surfaceClips addObject:@(surface.clipsToBounds)];
        [state.surfaces addObject:backing];
        [state.surfaceColors addObject:backing.backgroundColor];
        [state.surfaceClips addObject:@(backing.clipsToBounds)];
        for (UIView *subview in backing.subviews)
        {
            if ([subview isKindOfClass:[UIImageView class]] && !subview.hidden)
            {
                subview.hidden = YES;
                [state.hiddenViews addObject:subview];
            }
        }
    }
    if (![backing isKindOfClass:[UIView class]])
        return;
    backing.backgroundColor = [UIColor clearColor];
    surface.backgroundColor = [UIColor clearColor];
    CGFloat opacity = MAX(0.0f, MIN(1.0f, OGProfileNumber(blocks[@"opacity"], 1.0f)));
    CGFloat depth = MAX(0.0f, MIN(1.0f, OGProfileNumber(blocks[@"depth"], 0.0f)));
    CGFloat radius = MAX(0.0f, MIN(30.0f, OGProfileNumber(blocks[@"radius"], 12.0f)));
    OGProfileSectionPanel *panel = objc_getAssociatedObject(backing, &OGPluginProfilePanelKey);
    if (panel == nil)
    {
        panel = [[OGProfileSectionPanel alloc] initWithFrame:CGRectZero];
        panel.userInteractionEnabled = NO;
        panel.clipsToBounds = YES;
        panel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(backing, &OGPluginProfilePanelKey, panel, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (panel.superview != backing)
    {
        [backing insertSubview:panel atIndex:0];
        [state.glassViews addObject:panel];
    }
    CGFloat inset = MIN(10.0f, backing.bounds.size.width / 8.0f);
    panel.frame = CGRectMake(inset, 0, MAX(1.0f, backing.bounds.size.width - inset * 2.0f), backing.bounds.size.height);
    panel.radius = radius;
    panel.corners = OGProfileSectionCorners(cell);
    panel.backgroundColor = [base colorWithAlphaComponent:opacity];
    [panel setNeedsLayout];
    UIImageView *glass = objc_getAssociatedObject(panel, &OGPluginProfileGlassViewKey);
    if (state.blurredBackground != nil)
    {
        if (glass == nil)
        {
            glass = [[UIImageView alloc] initWithFrame:CGRectZero];
            glass.userInteractionEnabled = NO;
            glass.contentMode = UIViewContentModeScaleToFill;
            objc_setAssociatedObject(panel, &OGPluginProfileGlassViewKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (glass.superview != panel)
            [panel insertSubview:glass atIndex:0];
        glass.image = state.blurredBackground;
        glass.alpha = MAX(0.0f, MIN(1.0f, 1.0f - opacity + depth * 0.15f));
        OGProfilePositionGlass(controller, panel, frame);
    }
    if (state.depthTexture != nil && depth > 0.0f)
    {
        UIImageView *shine = objc_getAssociatedObject(panel, &OGPluginProfileDepthViewKey);
        if (shine == nil)
        {
            shine = [[UIImageView alloc] initWithFrame:panel.bounds];
            shine.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            shine.userInteractionEnabled = NO;
            objc_setAssociatedObject(panel, &OGPluginProfileDepthViewKey, shine, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (shine.superview != panel)
        {
            if (glass.superview == panel)
                [panel insertSubview:shine aboveSubview:glass];
            else
                [panel insertSubview:shine atIndex:0];
        }
        shine.image = state.depthTexture;
    }
}

static UIScrollView *OGProfileCollectionView(UIViewController *controller)
{
    SEL selector = NSSelectorFromString(@"visibleCells");
    for (UIView *child in controller.view.subviews)
    {
        if ([child isKindOfClass:[UIScrollView class]] && [child respondsToSelector:selector])
            return (UIScrollView *)child;
    }
    return nil;
}

static NSArray *OGProfileVisibleCells(UIScrollView *collection)
{
    return ((id (*)(id, SEL))objc_msgSend)(collection, NSSelectorFromString(@"visibleCells"));
}

static void OGProfileApplyVisibleBlocks(UIViewController *controller)
{
    UIScrollView *collection = OGProfileCollectionView(controller);
    if (collection == nil)
        return;
    for (UIView *cell in OGProfileVisibleCells(collection))
        OGProfileApplyBlockToCell(controller, cell, [collection convertRect:cell.frame toView:controller.view]);
}

static IMP OGProfileOriginalCellForItem;
static IMP OGProfileOriginalDidScroll;

static void OGProfileMountCardScenes(OGPluginProfileState *state)
{
    UIScrollView *scroll = state.cardScroll;
    UIView *container = state.cardContainer;
    if (scroll == nil || container == nil || state.cardEntries.count == 0)
        return;
    CGRect visible = [scroll convertRect:scroll.bounds toView:container];
    visible = CGRectInset(visible, 0.0f, -scroll.bounds.size.height * state.cardPrefetchScreens);
    NSMutableIndexSet *wanted = [[NSMutableIndexSet alloc] init];
    NSUInteger limit = state.cardMountLimit;
    [state.cardEntries enumerateObjectsUsingBlock:^(NSDictionary *entry, NSUInteger index, BOOL *stop)
    {
        CGFloat offset = [entry[@"offset"] floatValue];
        CGFloat height = [entry[@"height"] floatValue];
        if (offset + height >= CGRectGetMinY(visible) && offset <= CGRectGetMaxY(visible))
        {
            [wanted addIndex:index];
            if (wanted.count >= limit)
                *stop = YES;
        }
    }];
    for (NSNumber *key in [state.cardViews allKeys])
    {
        if ([wanted containsIndex:key.unsignedIntegerValue])
            continue;
        [(OGPluginSceneView *)state.cardViews[key] stop];
        [state.cardViews removeObjectForKey:key];
    }
    CGFloat width = container.bounds.size.width;
    [wanted enumerateIndexesUsingBlock:^(NSUInteger index, __unused BOOL *stop)
    {
        if (state.cardViews[@(index)] != nil)
            return;
        NSDictionary *entry = state.cardEntries[index];
        OGPluginSceneView *scene = [OGPluginSceneView viewWithDescription:entry[@"scene"]];
        if (scene == nil)
            return;
        scene.frame = CGRectMake(0, [entry[@"offset"] floatValue], width, [entry[@"height"] floatValue]);
        scene.clipsToBounds = YES;
        scene.userInteractionEnabled = NO;
        scene.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [container addSubview:scene];
        state.cardViews[@(index)] = scene;
    }];
}

static void OGProfileLayoutDecoration(UIViewController *controller)
{
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    if (state == nil)
        return;
    OGProfileUpdateRowReserve(controller, state);
    NSDictionary *backgroundStyle = [state.style[@"background"] isKindOfClass:[NSDictionary class]] ? state.style[@"background"] : nil;
    if ([backgroundStyle[@"compat"] boolValue] && state.background != nil)
    {
        UIScrollView *scroll = OGProfileCollectionView(controller);
        if (scroll != nil && state.background.superview == scroll)
        {
            state.background.frame = CGRectMake(scroll.contentOffset.x, scroll.contentOffset.y,
                                                scroll.bounds.size.width, scroll.bounds.size.height);
        }
    }
    if (state.banner != nil && state.banner.superview != nil && state.banner.superview.bounds.size.height > 1.0f)
    {
        UIView *host = state.banner.superview;
        state.banner.frame = CGRectMake(0, 0, host.bounds.size.width, host.bounds.size.height);
    }
    if (state.maskedSurfaces.count != 0)
    {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        for (UIView *surface in [state.maskedSurfaces allObjects])
            surface.layer.mask.frame = surface.bounds;
        [CATransaction commit];
    }
    if (state.cardContainer != nil && state.cardScroll != nil)
    {
        CGRect cardFrame = state.cardContainer.frame;
        cardFrame.origin.y = state.cardScroll.contentSize.height;
        cardFrame.size.width = state.cardScroll.bounds.size.width;
        state.cardContainer.frame = cardFrame;
        OGProfileMountCardScenes(state);
        OGProfileUpdateEditHighlight(state);
    }
    OGProfileUpdateHeader(controller);
    UIView *avatar = OGProfileAvatarView(controller);
    if (state.decorationFrame != nil && avatar != nil)
        state.decorationFrame.frame = CGRectInset(avatar.frame, -5.0f, -5.0f);
    UILabel *name = state.decorationName;
    if (name == nil && state.decorationEmoji != nil && avatar.superview != nil)
    {
        @try
        {
            id value = [avatar.superview valueForKey:@"nameLabel"];
            if ([value isKindOfClass:[UILabel class]])
                name = value;
        }
        @catch (__unused NSException *exception) { }
    }
    if (name == nil)
        return;
    if (state.decorationEmoji != nil)
        state.decorationEmoji.frame = CGRectMake(CGRectGetMaxX(name.frame) + 3.0f, CGRectGetMidY(name.frame) - 11.0f, 22.0f, 22.0f);
    if (state.decorationNameGradient != nil)
    {
        state.decorationNameGradient.frame = name.frame;
        CATextLayer *mask = (CATextLayer *)state.decorationNameGradient.mask;
        mask.frame = CGRectMake(0, 0, name.bounds.size.width, name.bounds.size.height);
        mask.string = name.text;
        mask.font = (__bridge CFTypeRef)name.font.fontName;
        mask.fontSize = name.font.pointSize;
    }
}

static id OGProfileCellForItem(UIViewController *controller, SEL selector, UIScrollView *collection, NSIndexPath *indexPath)
{
    UIView *cell = ((id (*)(id, SEL, id, id))OGProfileOriginalCellForItem)(controller, selector, collection, indexPath);
    if (objc_getAssociatedObject(controller, &OGPluginProfileStateKey) == nil || ![cell isKindOfClass:[UIView class]])
        return cell;
    SEL attributesSelector = NSSelectorFromString(@"layoutAttributesForItemAtIndexPath:");
    id attributes = [collection respondsToSelector:attributesSelector] ? ((id (*)(id, SEL, id))objc_msgSend)(collection, attributesSelector, indexPath) : nil;
    CGRect frame = [attributes respondsToSelector:@selector(frame)] ? [attributes frame] : cell.frame;
    OGProfileApplyBlockToCell(controller, cell, [collection convertRect:frame toView:controller.view]);
    OGProfileLayoutDecoration(controller);
    return cell;
}

static void OGProfileDidScroll(UIViewController *controller, SEL selector, UIScrollView *scrollView)
{
    ((void (*)(id, SEL, id))OGProfileOriginalDidScroll)(controller, selector, scrollView);
    OGProfileLayoutDecoration(controller);
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    if (state.blurredBackground == nil || scrollView != OGProfileCollectionView(controller))
        return;
    for (UIView *cell in OGProfileVisibleCells(scrollView))
        OGProfilePositionGlass(controller, OGProfileSectionPanelForCell(cell), [scrollView convertRect:cell.frame toView:controller.view]);
}

static void OGProfileInstallBindings(void)
{
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class controller = NSClassFromString(@"TGCollectionMenuController");
        Method cellForItem = class_getInstanceMethod(controller, NSSelectorFromString(@"collectionView:cellForItemAtIndexPath:"));
        Method didScroll = class_getInstanceMethod(controller, @selector(scrollViewDidScroll:));
        if (cellForItem != NULL)
            OGProfileOriginalCellForItem = method_setImplementation(cellForItem, (IMP)OGProfileCellForItem);
        if (didScroll != NULL)
            OGProfileOriginalDidScroll = method_setImplementation(didScroll, (IMP)OGProfileDidScroll);
    });
}

static UIImage *OGProfilePaletteImage(void)
{
    CGSize size = CGSizeMake(25, 25);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, [UIColor colorWithRed:.18f green:.56f blue:.91f alpha:1].CGColor);
    CGContextSetLineWidth(context, 1.8f);
    CGContextAddArc(context, 12.5f, 12.5f, 10.0f, 0, 2.0f * M_PI, 0);
    CGContextStrokePath(context);
    NSArray *colors = @[[UIColor colorWithRed:.97f green:.35f blue:.39f alpha:1],
                        [UIColor colorWithRed:.97f green:.72f blue:.26f alpha:1],
                        [UIColor colorWithRed:.28f green:.78f blue:.53f alpha:1],
                        [UIColor colorWithRed:.55f green:.43f blue:.93f alpha:1]];
    for (NSUInteger index = 0; index < 4; index++)
    {
        CGContextSetFillColorWithColor(context, ((UIColor *)colors[index]).CGColor);
        CGFloat angle = M_PI * (0.78f + index * 0.44f);
        CGFloat x = 12.5f + cosf(angle) * 5.8f;
        CGFloat y = 12.5f + sinf(angle) * 5.8f;
        CGContextFillEllipseInRect(context, CGRectMake(x - 1.3f, y - 1.3f, 2.6f, 2.6f));
    }
    CGContextSetFillColorWithColor(context, [UIColor colorWithRed:.18f green:.56f blue:.91f alpha:1].CGColor);
    CGContextFillEllipseInRect(context, CGRectMake(14, 14, 4, 4));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

typedef enum {
    OGProfileGlyphClose,
    OGProfileGlyphCheck,
    OGProfileGlyphSpark,
    OGProfileGlyphGrid
} OGProfileGlyph;

static UIImage *OGProfileGlyphImage(OGProfileGlyph glyph, CGFloat side, UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), NO, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, side * 0.09f);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGFloat unit = side / 24.0f;
    if (glyph == OGProfileGlyphClose)
    {
        CGContextMoveToPoint(context, 6 * unit, 6 * unit);
        CGContextAddLineToPoint(context, 18 * unit, 18 * unit);
        CGContextMoveToPoint(context, 18 * unit, 6 * unit);
        CGContextAddLineToPoint(context, 6 * unit, 18 * unit);
        CGContextStrokePath(context);
    }
    else if (glyph == OGProfileGlyphCheck)
    {
        CGContextMoveToPoint(context, 5 * unit, 12.5f * unit);
        CGContextAddLineToPoint(context, 10 * unit, 17.5f * unit);
        CGContextAddLineToPoint(context, 19 * unit, 7 * unit);
        CGContextStrokePath(context);
    }
    else if (glyph == OGProfileGlyphSpark)
    {
        CGContextMoveToPoint(context, 12 * unit, 3 * unit);
        CGContextAddQuadCurveToPoint(context, 13 * unit, 11 * unit, 21 * unit, 12 * unit);
        CGContextAddQuadCurveToPoint(context, 13 * unit, 13 * unit, 12 * unit, 21 * unit);
        CGContextAddQuadCurveToPoint(context, 11 * unit, 13 * unit, 3 * unit, 12 * unit);
        CGContextAddQuadCurveToPoint(context, 11 * unit, 11 * unit, 12 * unit, 3 * unit);
        CGContextFillPath(context);
    }
    else
    {
        CGContextSetLineWidth(context, side * 0.07f);
        for (NSUInteger index = 0; index < 4; index++)
        {
            CGRect cell = CGRectMake((index % 2 == 0 ? 4.5f : 13.5f) * unit, (index < 2 ? 4.5f : 13.5f) * unit, 6 * unit, 6 * unit);
            CGContextAddPath(context, [UIBezierPath bezierPathWithRoundedRect:cell cornerRadius:1.6f * unit].CGPath);
        }
        CGContextStrokePath(context);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIButton *OGProfileRoundControl(OGProfileGlyph glyph, NSInteger tag, NSString *title, OGProfileActionTarget *target)
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.tag = tag;
    button.frame = CGRectMake(0, 0, 34, 34);
    button.accessibilityLabel = title;
    button.backgroundColor = [UIColor colorWithWhite:0.11f alpha:0.82f];
    button.layer.cornerRadius = 17.0f;
    [button setImage:OGProfileGlyphImage(glyph, 20.0f, [UIColor whiteColor]) forState:UIControlStateNormal];
    [button addTarget:target action:@selector(profileControl:) forControlEvents:UIControlEventTouchUpInside];
    objc_setAssociatedObject(button, &OGPluginProfileControlTargetKey, target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return button;
}

@interface OGProfileEditTopBar : UIView
@end

@implementation OGProfileEditTopBar

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat left = 12.0f;
    for (UIView *view in self.subviews)
    {
        CGRect frame = view.frame;
        frame.origin.y = floorf((self.bounds.size.height - frame.size.height) / 2.0f);
        if (view.tag == 4)
            frame.origin.x = self.bounds.size.width - 12.0f - frame.size.width;
        else
        {
            frame.origin.x = left;
            left += frame.size.width + 8.0f;
        }
        view.frame = frame;
    }
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}

@end

static UIBarButtonItem *OGProfileLeftItem(UIViewController *controller)
{
    if ([controller respondsToSelector:@selector(setLeftBarButtonItem:animated:)])
    {
        @try
        {
            id item = [controller valueForKey:@"leftBarButtonItem"];
            return [item isKindOfClass:[UIBarButtonItem class]] ? item : nil;
        }
        @catch (__unused NSException *exception)
        {
            return nil;
        }
    }
    return controller.navigationItem.leftBarButtonItem;
}

static void OGProfileSetLeftItem(UIViewController *controller, UIBarButtonItem *item)
{
    if ([controller respondsToSelector:@selector(setLeftBarButtonItem:animated:)])
        ((void (*)(id, SEL, id, BOOL))objc_msgSend)(controller, @selector(setLeftBarButtonItem:animated:), item, NO);
    else
        controller.navigationItem.leftBarButtonItem = item;
}

static NSArray *OGProfileRightItems(UIViewController *controller)
{
    if ([controller respondsToSelector:@selector(setRightBarButtonItems:animated:)])
    {
        @try
        {
            id items = [controller valueForKey:@"rightBarButtonItems"];
            return [items isKindOfClass:[NSArray class]] ? items : @[];
        }
        @catch (__unused NSException *exception)
        {
            return @[];
        }
    }
    if ([controller.navigationItem respondsToSelector:@selector(rightBarButtonItems)])
        return controller.navigationItem.rightBarButtonItems ?: @[];
    UIBarButtonItem *item = controller.navigationItem.rightBarButtonItem;
    return item != nil ? @[item] : @[];
}

static void OGProfileSetRightItems(UIViewController *controller, NSArray *items)
{
    if ([controller respondsToSelector:@selector(setRightBarButtonItems:animated:)])
        ((void (*)(id, SEL, id, BOOL))objc_msgSend)(controller, @selector(setRightBarButtonItems:animated:), items, NO);
    else if ([controller.navigationItem respondsToSelector:@selector(setRightBarButtonItems:animated:)])
        [controller.navigationItem setRightBarButtonItems:items animated:NO];
    else
        controller.navigationItem.rightBarButtonItem = [items firstObject];
}

static void OGProfileInstallControls(UIViewController *controller, OGPluginProfileState *state)
{
    NSDictionary *labels = state.style[@"profile_edit_labels"];
    if (![labels isKindOfClass:[NSDictionary class]])
        return;
    if (![controller conformsToProtocol:@protocol(OGPluginUIProfileHost)] ||
        !OGProfileIsOwnPeer([(UIViewController<OGPluginUIProfileHost> *)controller pluginUIProfilePeerId]))
        return;
    if (state.actionTarget == nil)
        state.actionTarget = [[OGProfileActionTarget alloc] init];
    state.actionTarget.controller = controller;
    UINavigationController *navigation = controller.navigationController;
    BOOL rootLike = navigation == nil || controller.parentViewController != navigation || navigation.viewControllers.firstObject == controller;
    if (rootLike && state.presetsItem == nil && OGProfileLeftItem(controller) == nil)
    {
        UIButton *grid = [UIButton buttonWithType:UIButtonTypeCustom];
        grid.frame = CGRectMake(0, 0, 34, 34);
        grid.accessibilityLabel = labels[@"presets"];
        [grid setImage:OGProfileGlyphImage(OGProfileGlyphGrid, 22.0f, [UIColor colorWithWhite:0.86f alpha:1.0f]) forState:UIControlStateNormal];
        [grid addTarget:state.actionTarget action:@selector(presetsTapped) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(grid, &OGPluginProfileControlTargetKey, state.actionTarget, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        state.previousLeftButton = nil;
        state.presetsItem = [[UIBarButtonItem alloc] initWithCustomView:grid];
        OGProfileSetLeftItem(controller, state.presetsItem);
    }
    if (state.paletteItem == nil || ![OGProfileRightItems(controller) containsObject:state.paletteItem])
    {
        state.previousRightButtons = [OGProfileRightItems(controller) copy];
        NSString *title = [labels[@"palette"] isKindOfClass:[NSString class]] ? labels[@"palette"] : @"Palette";
        UIButton *paletteButton = [UIButton buttonWithType:UIButtonTypeCustom];
        paletteButton.frame = CGRectMake(0, 0, 38, 38);
        paletteButton.accessibilityLabel = title;
        [paletteButton setImage:OGProfilePaletteImage() forState:UIControlStateNormal];
        [paletteButton addTarget:state.actionTarget action:@selector(paletteTapped) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(paletteButton, &OGPluginProfileControlTargetKey, state.actionTarget, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIBarButtonItem *palette = [[UIBarButtonItem alloc] initWithCustomView:paletteButton];
        state.paletteItem = palette;
        NSMutableArray *items = [NSMutableArray arrayWithArray:state.previousRightButtons ?: @[]];
        [items addObject:palette];
        OGProfileSetRightItems(controller, items);
    }
    if (!state.editing)
        return;
    UIScrollView *scroll = [controller isKindOfClass:[TGCollectionMenuController class]] ? ((TGCollectionMenuController *)controller).collectionView : nil;
    UIEdgeInsets insets = scroll != nil ? scroll.contentInset : UIEdgeInsetsZero;
    OGProfileEditTopBar *top = [[OGProfileEditTopBar alloc] initWithFrame:CGRectMake(0, insets.top, controller.view.bounds.size.width, 46)];
    top.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleBottomMargin;
    top.backgroundColor = [UIColor clearColor];
    [top addSubview:OGProfileRoundControl(OGProfileGlyphClose, 0, labels[@"cancel"], state.actionTarget)];
    [top addSubview:OGProfileRoundControl(OGProfileGlyphCheck, 1, labels[@"save"], state.actionTarget)];
    [top addSubview:OGProfileRoundControl(OGProfileGlyphSpark, 4, labels[@"ai"], state.actionTarget)];
    [controller.view addSubview:top];
    state.editTopBar = top;
    NSString *publishTitle = [labels[@"publish"] isKindOfClass:[NSString class]] ? labels[@"publish"] : @"Publish";
    UIButton *publish = [UIButton buttonWithType:UIButtonTypeCustom];
    publish.tag = 3;
    publish.frame = CGRectMake(16, MAX(0, controller.view.bounds.size.height - insets.bottom - 56), MAX(1, controller.view.bounds.size.width - 32), 46);
    publish.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    publish.backgroundColor = [UIColor colorWithRed:0.91f green:0.79f blue:0.69f alpha:1.0f];
    publish.layer.cornerRadius = 23.0f;
    publish.titleLabel.font = [UIFont boldSystemFontOfSize:15.0f];
    [publish setTitle:publishTitle forState:UIControlStateNormal];
    [publish setTitleColor:[UIColor colorWithRed:0.17f green:0.13f blue:0.11f alpha:1.0f] forState:UIControlStateNormal];
    [publish setTitleColor:[UIColor colorWithRed:0.17f green:0.13f blue:0.11f alpha:0.5f] forState:UIControlStateHighlighted];
    [publish addTarget:state.actionTarget action:@selector(profileControl:) forControlEvents:UIControlEventTouchUpInside];
    objc_setAssociatedObject(publish, &OGPluginProfileControlTargetKey, state.actionTarget, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [controller.view addSubview:publish];
    state.editBar = publish;
    if (scroll != nil)
    {
        state.editScroll = scroll;
        state.editOriginalInset = insets;
        insets.bottom += 66.0f;
        scroll.contentInset = insets;
    }
    OGProfileUpdateEditHighlight(state);
}

@implementation OGPluginProfile

+ (BOOL)isSectionHidden:(NSString *)identifier forController:(UIViewController *)controller
{
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    return [state.hiddenSections containsObject:identifier];
}

+ (void)prepareRowsForController:(UIViewController *)controller
{
    if (![NSThread isMainThread])
        return;
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    if (state != nil && state.profileRows != nil)
    {
        state.rowUpdateCount++;
        OGProfileClearRowReserve(state);
        OGProfileRemoveRows(controller, state);
    }
}

+ (void)applyRows:(NSArray *)rows order:(NSArray *)order hiddenSections:(NSArray *)hidden toController:(UIViewController *)controller
{
    if (![NSThread isMainThread] || ![controller isKindOfClass:[TGCollectionMenuController class]])
        return;
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    if (state == nil)
    {
        state = [[OGPluginProfileState alloc] init];
        state.generation = 1;
        objc_setAssociatedObject(controller, &OGPluginProfileStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    state.profileRows = [rows isKindOfClass:[NSArray class]] ? [rows copy] : @[];
    state.profileOrder = [order isKindOfClass:[NSArray class]] ? [order copy] : @[];
    state.hiddenSections = [NSSet setWithArray:[hidden isKindOfClass:[NSArray class]] ? hidden : @[]];
    OGProfileRebuildRows(controller, state);
}

+ (void)refreshRowsForController:(UIViewController *)controller
{
    if (![NSThread isMainThread])
        return;
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    if (state != nil && state.profileRows != nil)
        OGProfileRebuildRows(controller, state);
}

+ (void)resetController:(UIViewController *)controller
{
    if (controller == nil || ![NSThread isMainThread])
        return;
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    if (state == nil)
        return;
    state.generation++;
    for (NSString *key in state.headerParts)
    {
        UIView *view = state.headerParts[key];
        NSValue *transform = state.headerTransforms[key];
        NSValue *frame = state.headerFrames[key];
        if (transform != nil && [state.headerMoved containsObject:key])
            view.transform = [transform CGAffineTransformValue];
        if (frame != nil && [state.headerMoved containsObject:key])
            view.frame = [frame CGRectValue];
        NSDictionary *appearance = state.headerAppearance[key];
        id color = appearance[@"color"];
        id font = appearance[@"font"];
        if (color != nil && [view respondsToSelector:@selector(setTextColor:)])
            [(id)view setTextColor:color == [NSNull null] ? nil : color];
        if (font != nil && font != [NSNull null] && [view respondsToSelector:@selector(setFont:)])
            [(id)view setFont:font];
        if (appearance[@"align"] != nil && [view respondsToSelector:@selector(setTextAlignment:)])
            [(id)view setTextAlignment:[appearance[@"align"] integerValue]];
        if (appearance[@"shadowRadius"] != nil)
        {
            CALayer *layer = view.layer;
            id shade = appearance[@"shadowColor"];
            layer.shadowColor = shade == [NSNull null] ? NULL : (__bridge CGColorRef)shade;
            layer.shadowRadius = [appearance[@"shadowRadius"] doubleValue];
            layer.shadowOpacity = [appearance[@"shadowOpacity"] floatValue];
            layer.shadowOffset = [appearance[@"shadowOffset"] CGSizeValue];
        }
        [view.layer removeAnimationForKey:@"og.profile.name.effect"];
    }
    UIView *fadeView = state.headerAppearance[@"fadeView"];
    if (fadeView != nil)
        fadeView.hidden = [state.headerAppearance[@"fadeHidden"] boolValue];
    [state.headerNameGradient removeFromSuperlayer];
    [state.headerNameGlow removeFromSuperlayer];
    [state.headerOutline removeFromSuperlayer];
    [state.headerSectionBlur removeFromSuperview];
    if (state.headerAppearance[@"sectionBackground"] != nil)
    {
        UIView *section = state.headerParts[@"section"];
        id original = state.headerAppearance[@"sectionBackground"];
        section.backgroundColor = original == [NSNull null] ? nil : original;
    }
    UIGestureRecognizer *editGesture = state.headerAppearance[@"editGesture"];
    if (editGesture != nil)
        [state.headerEditSurface removeGestureRecognizer:editGesture];
    [state.editHighlight removeFromSuperlayer];
    if (OGProfileRemoveRows(controller, state))
        [((TGCollectionMenuController *)controller).collectionView reloadData];
    state.rowUpdateCount++;
    OGProfileClearRowReserve(state);
    [state.editBar removeFromSuperview];
    [state.editTopBar removeFromSuperview];
    if (state.presetsItem != nil)
        OGProfileSetLeftItem(controller, state.previousLeftButton);
    state.presetsItem = nil;
    if (state.editScroll != nil)
        state.editScroll.contentInset = state.editOriginalInset;
    if (state.paletteItem != nil && state.previousRightButtons != nil)
        OGProfileSetRightItems(controller, state.previousRightButtons);
    state.paletteItem = nil;
    [OGProfileOpenControllers() removeObject:controller];
    [state.posterGenerator cancelAllCGImageGeneration];
    if (state.avatar != nil)
    {
        state.avatar.alpha = state.avatarAlpha;
        state.avatar.layer.mask = state.avatarMask;
        state.avatar.layer.cornerRadius = state.avatarCornerRadius;
        state.avatar.clipsToBounds = state.avatarClips;
        state.avatar.layer.shouldRasterize = state.avatarRasterizes;
    }
    [state.avatarDimView removeFromSuperview];
    if ([state.avatarFrameView isKindOfClass:[OGPluginSceneView class]])
        [(OGPluginSceneView *)state.avatarFrameView stop];
    [state.avatarFrameView removeFromSuperview];
    if ([state.headerThoughtView isKindOfClass:[OGPluginSceneView class]])
        [(OGPluginSceneView *)state.headerThoughtView stop];
    [state.headerThoughtView removeFromSuperview];
    if (state.header != nil)
        state.header.backgroundColor = state.headerColor;
    for (NSUInteger index = 0; index < state.surfaces.count; index++)
    {
        [state.surfaces[index] setBackgroundColor:state.surfaceColors[index]];
        [state.surfaces[index] setClipsToBounds:[state.surfaceClips[index] boolValue]];
        objc_setAssociatedObject(state.surfaces[index], &OGPluginProfileGlassViewKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(state.surfaces[index], &OGPluginProfileDepthViewKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(state.surfaces[index], &OGPluginProfilePanelKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (UIView *glass in state.glassViews)
        [glass removeFromSuperview];
    for (UIView *hidden in state.hiddenViews)
        hidden.hidden = NO;
    for (NSUInteger index = 0; index < state.fieldLabels.count; index++)
        [state.fieldLabels[index] setText:state.fieldOriginalTexts[index]];
    for (UIView *overlay in state.fieldOverlays)
        [overlay removeFromSuperview];
    state.actionsItem.extraActions = nil;
    state.actionsItem.buttonColor = nil;
    state.actionsItem.buttonStyle = nil;
    state.actionsItem = nil;
    state.actionTarget.controller = nil;
    if (state.cardScroll != nil)
        state.cardScroll.contentInset = state.cardOriginalInset;
    for (UIView *view in state.cardContainer.subviews)
    {
        if ([view isKindOfClass:[OGPluginSceneView class]])
            [(OGPluginSceneView *)view stop];
    }
    [state.cardContainer removeFromSuperview];
    [state.emoji removeFromSuperview];
    [self resetDecorationForController:controller];
    for (UIView *surface in @[state.banner ?: [NSNull null], state.background ?: [NSNull null]])
    {
        if ([surface isKindOfClass:[OGProfileVideoView class]])
            [(OGProfileVideoView *)surface stop];
        if ([surface isKindOfClass:[OGPluginSceneView class]])
            [(OGPluginSceneView *)surface stop];
        if ([surface isKindOfClass:[UIView class]])
            [surface removeFromSuperview];
    }
    objc_setAssociatedObject(controller, &OGPluginProfileStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

+ (void)resetDecorationForController:(UIViewController *)controller
{
    if (![NSThread isMainThread])
        return;
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    [state.decorationFrame removeFromSuperview];
    [state.decorationEmoji removeFromSuperview];
    [state.decorationNameGradient removeFromSuperlayer];
    if (state.decorationName != nil)
        state.decorationName.textColor = state.originalNameColor;
    state.decorationFrame = nil;
    state.decorationEmoji = nil;
    state.decorationName = nil;
    state.originalNameColor = nil;
    state.decorationNameGradient = nil;
}

+ (void)applyAvatarFrameView:(UIView *)frame nameEmojiView:(UIView *)emoji nameColor:(UIColor *)color gradient:(NSArray *)gradient toController:(UIViewController *)controller
{
    if (![NSThread isMainThread] || controller == nil)
        return;
    UIView *avatar = OGProfileAvatarView(controller);
    if (avatar == nil || avatar.superview == nil)
        return;
    OGProfileInstallBindings();
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    if (state == nil)
    {
        state = [[OGPluginProfileState alloc] init];
        state.surfaces = [[NSMutableArray alloc] init];
        state.surfaceColors = [[NSMutableArray alloc] init];
        state.surfaceClips = [[NSMutableArray alloc] init];
        state.maskedSurfaces = TGWeakObjectHashTable();
        state.glassViews = [[NSMutableArray alloc] init];
        state.hiddenViews = [[NSMutableArray alloc] init];
        objc_setAssociatedObject(controller, &OGPluginProfileStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [self resetDecorationForController:controller];
    state.decorationFrame = frame;
    state.decorationEmoji = emoji;
    state.decorationName = nil;
    if (frame != nil)
    {
        frame.frame = CGRectInset(avatar.frame, -5.0f, -5.0f);
        frame.userInteractionEnabled = NO;
        [avatar.superview addSubview:frame];
    }
    UILabel *name = nil;
    @try
    {
        id label = [avatar.superview valueForKey:@"nameLabel"];
        if ([label isKindOfClass:[UILabel class]])
            name = label;
    }
    @catch (__unused NSException *exception) { }
    if (name == nil)
        return;
    if (color != nil || gradient.count >= 2)
    {
        state.decorationName = name;
        state.originalNameColor = name.textColor;
        if (gradient.count >= 2)
        {
            NSMutableArray *colors = [[NSMutableArray alloc] initWithCapacity:gradient.count];
            for (UIColor *entry in gradient)
                [colors addObject:(id)entry.CGColor];
            CAGradientLayer *layer = [CAGradientLayer layer];
            layer.frame = name.frame;
            layer.colors = colors;
            layer.startPoint = CGPointMake(0.0f, 0.5f);
            layer.endPoint = CGPointMake(1.0f, 0.5f);
            CATextLayer *mask = [CATextLayer layer];
            mask.frame = CGRectMake(0, 0, name.bounds.size.width, name.bounds.size.height);
            mask.string = name.text;
            mask.font = (__bridge CFTypeRef)name.font.fontName;
            mask.fontSize = name.font.pointSize;
            mask.contentsScale = [UIScreen mainScreen].scale;
            mask.alignmentMode = kCAAlignmentLeft;
            layer.mask = mask;
            [name.superview.layer addSublayer:layer];
            state.decorationNameGradient = layer;
            name.textColor = [UIColor clearColor];
        }
        else
            name.textColor = color;
    }
    if (emoji != nil)
    {
        state.decorationEmoji = emoji;
        emoji.userInteractionEnabled = NO;
        emoji.frame = CGRectMake(CGRectGetMaxX(name.frame) + 3.0f, CGRectGetMidY(name.frame) - 11.0f, 22.0f, 22.0f);
        [name.superview addSubview:emoji];
    }
    OGProfileLayoutDecoration(controller);
}

+ (void)applyStyle:(NSDictionary *)style toController:(UIViewController *)controller
{
    if (![NSThread isMainThread] || controller.view == nil || ![style isKindOfClass:[NSDictionary class]])
        return;
    NSDictionary *sound = [style[@"media_sound"] isKindOfClass:[NSDictionary class]] ? style[@"media_sound"] : nil;
    NSDictionary *sourceBanner = [style[@"banner"] isKindOfClass:[NSDictionary class]] ? style[@"banner"] : nil;
    NSDictionary *sourceBackground = [style[@"background"] isKindOfClass:[NSDictionary class]] ? style[@"background"] : nil;
    if ([sourceBanner[@"mode"] isEqualToString:@"video"] && [sourceBackground[@"mode"] isEqualToString:@"video"] &&
        [sourceBanner[@"sound"] boolValue] && [sourceBackground[@"sound"] boolValue])
    {
        BOOL backgroundAudio = [sound[@"source"] isEqualToString:@"background"];
        NSMutableDictionary *muted = [(backgroundAudio ? sourceBanner : sourceBackground) mutableCopy];
        muted[@"sound"] = @NO;
        NSMutableDictionary *adjusted = [style mutableCopy];
        adjusted[backgroundAudio ? @"banner" : @"background"] = muted;
        style = adjusted;
    }
    OGPluginProfileState *previous = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    NSDictionary *incomingBanner = style[@"banner"];
    NSDictionary *incomingBackground = style[@"background"];
    BOOL singleVideo = [incomingBanner[@"mode"] isEqualToString:@"video"] &&
                       [incomingBackground[@"mode"] isEqualToString:@"video"] &&
                       [incomingBanner[@"path"] isKindOfClass:[NSString class]] &&
                       [incomingBanner[@"path"] isEqualToString:incomingBackground[@"path"]];
    OGProfileVideoView *reusableBackground = singleVideo ? nil : OGProfileReusableVideo(previous.background, incomingBackground);
    OGProfileVideoView *reusableBanner = OGProfileReusableVideo(previous.banner, style[@"banner"]);
    if (reusableBackground != nil)
        previous.background = nil;
    if (reusableBanner != nil)
        previous.banner = nil;
    [self resetController:controller];
    OGPluginProfileState *state = [[OGPluginProfileState alloc] init];
    state.style = [style copy];
    state.editing = [style[@"inplace_editing"] boolValue];
    state.hitBlocks = [style[@"card_actions"] isKindOfClass:[NSArray class]] ? style[@"card_actions"] : nil;
    state.generation = 1;
    state.surfaces = [[NSMutableArray alloc] init];
    state.surfaceColors = [[NSMutableArray alloc] init];
    state.surfaceClips = [[NSMutableArray alloc] init];
    state.maskedSurfaces = TGWeakObjectHashTable();
    state.glassViews = [[NSMutableArray alloc] init];
    state.hiddenViews = [[NSMutableArray alloc] init];
    OGProfileInstallBindings();
    objc_setAssociatedObject(controller, &OGPluginProfileStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [OGProfileOpenControllers() addObject:controller];
    NSDictionary *headerEffects = [style[@"header_effects"] isKindOfClass:[NSDictionary class]] ? style[@"header_effects"] : nil;
    NSDictionary *headerSettings = [headerEffects[@"header"] isKindOfClass:[NSDictionary class]] ? headerEffects[@"header"] : nil;
    OGProfileTrimTrail(controller, (NSUInteger)MAX(1.0f, MIN(32.0f, OGProfileNumber(headerSettings[@"trail_depth"], 3.0f))));

    UIView *root = controller.view;
    UIView *avatar = OGProfileAvatarView(controller);
    NSDictionary *background = style[@"background"];
    if ([background isKindOfClass:[NSDictionary class]] && ![background[@"mode"] isEqualToString:@"none"])
    {
        UIScrollView *scroll = [background[@"compat"] boolValue] ? OGProfileCollectionView(controller) : nil;
        UIView *host = scroll ?: root;
        CGRect backgroundFrame = scroll != nil ? CGRectMake(scroll.contentOffset.x, scroll.contentOffset.y,
                                                            scroll.bounds.size.width, scroll.bounds.size.height) : root.bounds;
        UIView *surface = nil;
        if (singleVideo)
        {
            UIImageView *poster = [[UIImageView alloc] initWithFrame:backgroundFrame];
            poster.contentMode = UIViewContentModeScaleAspectFill;
            poster.clipsToBounds = YES;
            poster.backgroundColor = [UIColor blackColor];
            poster.userInteractionEnabled = NO;
            poster.alpha = MAX(0, MIN(1, OGProfileNumber(background[@"opacity"], 1)));
            CGFloat dim = MAX(0, MIN(1, OGProfileNumber(background[@"dim"], 0)));
            if (dim > 0)
            {
                UIView *shade = [[UIView alloc] initWithFrame:poster.bounds];
                shade.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                shade.backgroundColor = [UIColor colorWithWhite:0 alpha:dim];
                shade.userInteractionEnabled = NO;
                [poster addSubview:shade];
            }
            state.background = poster;
            surface = poster;
        }
        else
            surface = OGProfileSurfaceView(background, backgroundFrame, state, YES, reusableBackground);
        if (surface != nil)
        {
            surface.autoresizingMask = scroll != nil ? UIViewAutoresizingNone : UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [host insertSubview:surface atIndex:0];
            if ([surface isKindOfClass:[OGProfileVideoView class]])
            {
                [state.surfaces addObject:root];
                [state.surfaceColors addObject:root.backgroundColor ?: [UIColor clearColor]];
                [state.surfaceClips addObject:@(root.clipsToBounds)];
                root.backgroundColor = [UIColor blackColor];
                OGProfilePrepareSurfaceMask(surface, background, state.generation, controller);
            }
            else if (singleVideo)
            {
                OGProfilePrepareVideoPoster((UIImageView *)surface, background[@"path"], state.generation, controller);
                OGProfilePrepareSurfaceMask(surface, background, state.generation, controller);
            }
            else if ([surface isKindOfClass:[OGPluginSceneView class]])
                OGProfilePrepareSurfaceMask(surface, background, state.generation, controller);
            else
                OGProfilePrepareImage((UIImageView *)surface, background, state.generation, controller);
            for (UIView *subview in root.subviews)
            {
                if ([subview isKindOfClass:[UIScrollView class]] && subview.backgroundColor != nil)
                {
                    [state.surfaces addObject:subview];
                    [state.surfaceColors addObject:subview.backgroundColor];
                    [state.surfaceClips addObject:@(subview.clipsToBounds)];
                    subview.backgroundColor = [UIColor clearColor];
                }
            }
        }
    }

    NSDictionary *banner = style[@"banner"];
    if ([banner isKindOfClass:[NSDictionary class]] && ![banner[@"mode"] isEqualToString:@"none"])
    {
        UIView *header = avatar.superview ?: root;
        CGFloat height = header.bounds.size.height > 1.0f ? header.bounds.size.height :
            avatar != nil ? MAX(150.0f, CGRectGetMaxY(avatar.frame) + 15.0f) : 180.0f;
        UIView *surface = OGProfileSurfaceView(banner, CGRectMake(0, 0, header.bounds.size.width, height), state, NO, reusableBanner);
        if (surface != nil)
        {
            surface.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            [header insertSubview:surface atIndex:0];
            if ([surface isKindOfClass:[OGProfileVideoView class]] || [surface isKindOfClass:[OGPluginSceneView class]])
                OGProfilePrepareSurfaceMask(surface, banner, state.generation, controller);
            else
                OGProfilePrepareImage((UIImageView *)surface, banner, state.generation, controller);
        }
    }

    NSDictionary *avatarStyle = style[@"avatar"];
    if ([avatarStyle isKindOfClass:[NSDictionary class]] && avatar != nil)
    {
        state.avatar = avatar;
        state.avatarAlpha = avatar.alpha;
        state.avatarMask = avatar.layer.mask;
        state.avatarCornerRadius = avatar.layer.cornerRadius;
        state.avatarClips = avatar.clipsToBounds;
        state.avatarRasterizes = avatar.layer.shouldRasterize;
        avatar.alpha = state.avatarAlpha * OGProfileNumber(avatarStyle[@"opacity"], 1.0f);
        avatar.layer.cornerRadius = 0.0f;
        avatar.clipsToBounds = NO;
        avatar.layer.shouldRasterize = YES;
        avatar.layer.rasterizationScale = [UIScreen mainScreen].scale;
        UIBezierPath *outline = OGProfileAvatarPath(avatarStyle, avatar.bounds);
        CAShapeLayer *mask = [CAShapeLayer layer];
        mask.frame = avatar.bounds;
        mask.path = outline.CGPath;
        if ([avatarStyle[@"fade"] boolValue])
        {
            CAGradientLayer *fade = [CAGradientLayer layer];
            fade.frame = avatar.bounds;
            __attribute__((objc_precise_lifetime)) UIColor *opaque = [UIColor whiteColor];
            __attribute__((objc_precise_lifetime)) UIColor *transparent = [UIColor clearColor];
            fade.colors = @[(__bridge id)opaque.CGColor, (__bridge id)transparent.CGColor];
            fade.startPoint = CGPointMake(0.5f, 0.0f);
            fade.endPoint = CGPointMake(0.5f, MAX(0.01f, OGProfileNumber(avatarStyle[@"fade_radius"], 0.75f)));
            fade.mask = mask;
            avatar.layer.mask = fade;
        }
        else
            avatar.layer.mask = mask;
        CGFloat dim = MAX(0, MIN(1, OGProfileNumber(avatarStyle[@"dim"], 0)));
        if (dim > 0)
        {
            UIView *shade = [[UIView alloc] initWithFrame:avatar.bounds];
            shade.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            shade.backgroundColor = [UIColor colorWithWhite:0 alpha:dim];
            shade.userInteractionEnabled = NO;
            [avatar addSubview:shade];
            state.avatarDimView = shade;
        }
    }

    OGProfileApplyVisibleBlocks(controller);
    NSDictionary *actionsStyle = style[@"actions_style"];
    UIColor *buttonColor = [actionsStyle isKindOfClass:[NSDictionary class]] ? OGProfileColor(actionsStyle[@"color"]) : nil;
    if (buttonColor == nil)
    {
        NSDictionary *headerEffects = style[@"header_effects"];
        NSDictionary *headerColors = [headerEffects isKindOfClass:[NSDictionary class]] ? headerEffects[@"header"] : nil;
        buttonColor = OGProfileColor(headerColors[@"action_color"]);
    }
    NSDictionary *headerStyle = [style[@"header_effects"] isKindOfClass:[NSDictionary class]] ? style[@"header_effects"] : nil;
    NSDictionary *headerButtons = [headerStyle[@"actions"] isKindOfClass:[NSDictionary class]] ? headerStyle[@"actions"] : nil;
    NSMutableDictionary *buttonStyle = headerButtons != nil ? [headerButtons mutableCopy] : [NSMutableDictionary dictionary];
    if ([actionsStyle isKindOfClass:[NSDictionary class]])
        buttonStyle[@"blur"] = @(MAX(0.0f, MIN(12.0f, OGProfileNumber(actionsStyle[@"blur"], 0.0f))));
    if (buttonColor != nil || buttonStyle.count > 0)
    {
        TGProfileActionsCollectionItem *item = OGProfileActionsItem(controller);
        if (buttonColor != nil)
            item.buttonColor = [buttonColor colorWithAlphaComponent:MAX(0.0f, MIN(1.0f, OGProfileNumber(actionsStyle[@"opacity"], 1.0f)))];
        item.buttonStyle = buttonStyle;
        state.actionsItem = item;
    }
    NSArray *cardScenes = [style[@"card_scenes"] isKindOfClass:[NSArray class]] ? style[@"card_scenes"] : nil;
    UIScrollView *cardScroll = OGProfileCollectionView(controller);
    if (cardScroll != nil && cardScenes.count > 0)
    {
        NSDictionary *virtualization = [style[@"card_virtualization"] isKindOfClass:[NSDictionary class]] ? style[@"card_virtualization"] : nil;
        NSMutableArray *entries = [[NSMutableArray alloc] init];
        UIView *cardContainer = [[UIView alloc] initWithFrame:CGRectZero];
        cardContainer.userInteractionEnabled = state.hitBlocks.count > 0 || state.editing;
        cardContainer.backgroundColor = [UIColor clearColor];
        CGFloat cardHeight = 0.0f;
        for (id entry in cardScenes)
        {
            if (![entry isKindOfClass:[NSDictionary class]])
                continue;
            NSDictionary *description = entry[@"scene"];
            if (![description isKindOfClass:[NSDictionary class]])
                continue;
            NSArray *size = description[@"size"];
            CGFloat offset = OGProfileNumber(entry[@"offset"], 0);
            CGFloat sceneWidth = [size isKindOfClass:[NSArray class]] && size.count == 2 ? OGProfileNumber(size[0], 0) : 0;
            CGFloat sceneHeight = [size isKindOfClass:[NSArray class]] && size.count == 2 ? OGProfileNumber(size[1], 0) : 0;
            if (offset < 0.0f || sceneWidth <= 0.0f || sceneWidth > 2048.0f || sceneHeight <= 0.0f || sceneHeight > 2048.0f || offset + sceneHeight > 262144.0f)
                continue;
            [entries addObject:@{ @"scene": description, @"offset": @(offset), @"height": @(sceneHeight) }];
            cardHeight = MAX(cardHeight, offset + sceneHeight);
        }
        if (cardHeight > 0.0f)
        {
            cardContainer.frame = CGRectMake(0, cardScroll.contentSize.height, cardScroll.bounds.size.width, cardHeight);
            state.cardOriginalInset = cardScroll.contentInset;
            state.cardScroll = cardScroll;
            state.cardContainer = cardContainer;
            state.cardEntries = entries;
            state.cardViews = [[NSMutableDictionary alloc] init];
            state.cardMountLimit = (NSUInteger)MAX(1.0f, MIN(16.0f, OGProfileNumber(virtualization[@"max_mounted"], 4.0f)));
            state.cardPrefetchScreens = MAX(0.0f, MIN(2.0f, OGProfileNumber(virtualization[@"prefetch_screens"], 1.0f)));
            [cardScroll addSubview:cardContainer];
            OGProfileMountCardScenes(state);
            if (state.editing)
            {
                CAShapeLayer *highlight = [CAShapeLayer layer];
                highlight.fillColor = [UIColor clearColor].CGColor;
                highlight.strokeColor = [UIColor colorWithRed:.22 green:.62 blue:1 alpha:.9].CGColor;
                highlight.lineWidth = 2;
                highlight.lineDashPattern = @[@5, @4];
                [cardContainer.layer addSublayer:highlight];
                state.editHighlight = highlight;
                OGProfileUpdateEditHighlight(state);
            }
            UIEdgeInsets insets = state.cardOriginalInset;
            insets.bottom += cardHeight;
            cardScroll.contentInset = insets;
            if (state.hitBlocks.count > 0)
            {
                OGProfileActionTarget *target = state.actionTarget ?: [[OGProfileActionTarget alloc] init];
                target.controller = controller;
                state.actionTarget = target;
                UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:target action:@selector(tap:)];
                UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:target action:@selector(longPress:)];
                objc_setAssociatedObject(tap, &OGPluginProfileControlTargetKey, target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                objc_setAssociatedObject(press, &OGPluginProfileControlTargetKey, target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                press.minimumPressDuration = 0.45;
                tap.cancelsTouchesInView = NO;
                [tap requireGestureRecognizerToFail:press];
                [cardContainer addGestureRecognizer:tap];
                [cardContainer addGestureRecognizer:press];
            }
        }
    }
    NSDictionary *blockStyle = style[@"blocks"];
    CGFloat depth = OGProfileNumber(blockStyle[@"depth"], 0.0f);
    if ([blockStyle[@"enabled"] boolValue] && depth > 0.0f)
    {
        __weak UIViewController *weakController = controller;
        NSUInteger generation = state.generation;
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
            UIImage *texture = OGProfileDepthTexture(depth);
            dispatch_async(dispatch_get_main_queue(), ^{
                UIViewController *strongController = weakController;
                OGPluginProfileState *current = objc_getAssociatedObject(strongController, &OGPluginProfileStateKey);
                if (current != nil && current.generation == generation)
                {
                    current.depthTexture = texture;
                    OGProfileApplyVisibleBlocks(strongController);
                }
            });
        });
    }

    NSDictionary *emoji = style[@"emoji_status"];
    if (avatar != nil && [emoji[@"enabled"] boolValue] && [emoji[@"text"] isKindOfClass:[NSString class]] && [emoji[@"text"] length] != 0)
    {
        UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(CGRectGetMaxX(avatar.frame) - 13.0f, CGRectGetMaxY(avatar.frame) - 21.0f, 30.0f, 28.0f)];
        label.font = [UIFont systemFontOfSize:21.0f];
        label.text = emoji[@"text"];
        label.backgroundColor = [UIColor clearColor];
        label.userInteractionEnabled = NO;
        [avatar.superview addSubview:label];
        state.emoji = label;
    }
    OGProfileInstallHeader(controller);
    NSDictionary *frame = style[@"avatar_frame_scene"];
    if (avatar != nil && avatar.superview != nil && [frame isKindOfClass:[NSDictionary class]] &&
        [frame[@"scene"] isKindOfClass:[NSDictionary class]])
    {
        OGPluginSceneView *view = [OGPluginSceneView viewWithDescription:frame[@"scene"]];
        if (view != nil)
        {
            view.userInteractionEnabled = NO;
            [avatar.superview addSubview:view];
            state.avatarFrameView = view;
        }
    }
    NSDictionary *thought = style[@"header_thought"];
    if (avatar != nil && avatar.superview != nil && [thought isKindOfClass:[NSDictionary class]] &&
        [thought[@"scene"] isKindOfClass:[NSDictionary class]])
    {
        OGPluginSceneView *view = [OGPluginSceneView viewWithDescription:thought[@"scene"]];
        if (view != nil)
        {
            view.userInteractionEnabled = NO;
            [avatar.superview addSubview:view];
            state.headerThoughtView = view;
            NSDictionary *shadow = thought[@"shadow"];
            UIColor *shade = OGProfileColor(shadow[@"color"]);
            if (shade != nil)
            {
                view.layer.shadowColor = shade.CGColor;
                view.layer.shadowOpacity = MAX(0, MIN(1, OGProfileNumber(shadow[@"opacity"], 0)));
                view.layer.shadowRadius = MAX(0, MIN(32, OGProfileNumber(shadow[@"radius"], 0)));
                NSArray *offset = shadow[@"offset"];
                if ([offset isKindOfClass:[NSArray class]] && offset.count == 2)
                    view.layer.shadowOffset = CGSizeMake(OGProfileNumber(offset[0], 0), OGProfileNumber(offset[1], 0));
            }
        }
    }
    OGProfileUpdateHeader(controller);
    OGProfileInstallControls(controller, state);
}

+ (UIView *)cardViewForPeer:(int64_t)peer
{
    if (![NSThread isMainThread] || peer <= 0)
        return nil;
    for (UIViewController *controller in [OGProfileOpenControllers() allObjects])
    {
        if (![controller conformsToProtocol:@protocol(OGPluginUIProfileHost)] ||
            [(UIViewController<OGPluginUIProfileHost> *)controller pluginUIProfilePeerId] != peer)
            continue;
        OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
        if (state.cardContainer.window != nil && !state.cardContainer.hidden && state.cardViews.count > 0)
            return state.cardContainer;
        for (OGProfileRowItem *item in state.installedRows)
        {
            OGProfileRowView *row = (OGProfileRowView *)[item boundView];
            if (row.window != nil && row.scenePlanes.count != 0)
                return row;
        }
    }
    return nil;
}

+ (void)applyFields:(NSDictionary *)fields buttons:(NSArray *)buttons toController:(UIViewController *)controller
{
    if (![NSThread isMainThread] || controller == nil ||
        (![fields isKindOfClass:[NSDictionary class]] && ![buttons isKindOfClass:[NSArray class]]))
        return;
    UIView *avatar = OGProfileAvatarView(controller);
    UIView *header = avatar.superview ?: controller.view;
    OGPluginProfileState *state = objc_getAssociatedObject(controller, &OGPluginProfileStateKey);
    if (state == nil)
    {
        state = [[OGPluginProfileState alloc] init];
        state.generation = 1;
        objc_setAssociatedObject(controller, &OGPluginProfileStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (state.fieldOverlays == nil)
        state.fieldOverlays = [[NSMutableArray alloc] init];
    if ([fields isKindOfClass:[NSDictionary class]])
    {
        id itemView = OGProfileBoundItemView(controller);
        id name = OGProfileNamedLabel(itemView, @"nameLabel");
        OGProfileSetLabel(state, name, fields[@"name"]);
        id status = OGProfileNamedLabel(itemView, @"statusLabel");
        if (status == nil)
            status = OGProfileNamedLabel(header, @"statusLabel");
        OGProfileSetLabel(state, status, fields[@"status"]);
        id bio = OGProfileNamedLabel(itemView, @"aboutLabel");
        if (bio == nil)
            bio = OGProfileNamedLabel(itemView, @"bioLabel");
        OGProfileSetLabel(state, bio, fields[@"bio"]);
        NSString *avatarPath = fields[@"avatar"];
        if ([avatarPath isKindOfClass:[NSString class]] && avatar != nil && avatar.superview != nil)
        {
            UIImageView *picture = [[UIImageView alloc] initWithFrame:avatar.frame];
            picture.contentMode = UIViewContentModeScaleAspectFill;
            picture.clipsToBounds = NO;
            NSDictionary *avatarStyle = state.style[@"avatar"];
            CAShapeLayer *shapeMask = [CAShapeLayer layer];
            shapeMask.frame = picture.bounds;
            shapeMask.path = OGProfileAvatarPath([avatarStyle isKindOfClass:[NSDictionary class]] ? avatarStyle : @{}, picture.bounds).CGPath;
            picture.layer.mask = shapeMask;
            picture.alpha = MAX(0, MIN(1, OGProfileNumber(avatarStyle[@"opacity"], 1)));
            picture.userInteractionEnabled = NO;
            [avatar.superview addSubview:picture];
            [state.fieldOverlays addObject:picture];
            NSUInteger generation = state.generation;
            __weak UIViewController *weakController = controller;
            __weak UIImageView *weakPicture = picture;
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
                CGImageRef thumbnail = OGProfileThumbnail(avatarPath, 320, 320);
                UIImage *image = thumbnail != NULL ? [UIImage imageWithCGImage:thumbnail] : nil;
                if (thumbnail != NULL)
                    CGImageRelease(thumbnail);
                dispatch_async(dispatch_get_main_queue(), ^{
                    OGPluginProfileState *current = objc_getAssociatedObject(weakController, &OGPluginProfileStateKey);
                    if (current == state && current.generation == generation && weakPicture.superview != nil)
                        weakPicture.image = image;
                });
            });
        }
        NSArray *gifts = fields[@"gifts"];
        if ([gifts isKindOfClass:[NSArray class]] && gifts.count > 0 && header != nil)
        {
            NSMutableArray *labels = [[NSMutableArray alloc] init];
            for (id value in [gifts subarrayWithRange:NSMakeRange(0, MIN(8, gifts.count))])
                if ([value isKindOfClass:[NSString class]])
                    [labels addObject:value];
            UILabel *giftsLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, CGRectGetMaxY(avatar.frame) + 36,
                                                                            MAX(0, header.bounds.size.width - 24), 22)];
            giftsLabel.text = [labels componentsJoinedByString:@"  "];
            giftsLabel.font = [UIFont systemFontOfSize:12.0f];
            giftsLabel.textAlignment = NSTextAlignmentCenter;
            giftsLabel.backgroundColor = [UIColor clearColor];
            giftsLabel.userInteractionEnabled = NO;
            [header addSubview:giftsLabel];
            [state.fieldOverlays addObject:giftsLabel];
        }
    }
    if (![buttons isKindOfClass:[NSArray class]])
        return;
    TGProfileActionsCollectionItem *item = OGProfileActionsItem(controller);
    if (item == nil)
        return;
    OGProfileActionTarget *target = state.actionTarget;
    if (target == nil)
    {
        target = [[OGProfileActionTarget alloc] init];
        target.controller = controller;
        state.actionTarget = target;
    }
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSDictionary *entry in buttons)
    {
        if (actions.count == 2)
            break;
        if (![entry isKindOfClass:[NSDictionary class]] || ![entry[@"id"] isKindOfClass:[NSString class]])
            continue;
        NSString *identifier = entry[@"id"];
        NSString *title = [entry[@"count"] isKindOfClass:[NSNumber class]] ? [entry[@"count"] stringValue] :
            [entry[@"title"] isKindOfClass:[NSString class]] ? entry[@"title"] : @"";
        bool selected = [entry[@"selected"] boolValue];
        TGProfileActionIcon icon = [entry[@"icon"] isEqual:@"heart"] ? (selected ? TGProfileActionIconHeartFilled : TGProfileActionIconHeart) : TGProfileActionIconBolt;
        __weak OGProfileActionTarget *weakTarget = target;
        [actions addObject:[[TGProfileAction alloc] initWithTitle:title icon:icon selected:selected handler:^
        {
            [weakTarget pressAction:identifier];
        }]];
    }
    item.extraActions = actions;
    state.actionsItem = item;
}

@end

#endif
