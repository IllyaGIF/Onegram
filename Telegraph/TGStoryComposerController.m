#import "TGStoryComposerController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#endif

#import "TGCollectionItem.h"
#import "TGCollectionItemView.h"
#import "TGCollectionMenuSection.h"
#import "TGFormattedInputItem.h"
#import "TGCheckCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGPrivacyExceptionsController.h"
#import "TGPrivacyRule.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"
#import "TGStoryItem.h"
#import "TGButtonCollectionItem.h"
#import "TGStoryCameraLauncher.h"
#if !defined(ONEGRAM_ARMV6)
#import "TGVideoConverter.h"
#endif
#import "TGStoriesStore.h"
#import "TGStoryScheduler.h"
#import "TGVariantCollectionItem.h"
#import "TGPickerSheet.h"
#import "TGUploadFileSignals.h"
#import "TGTelegraph.h"
#import "TGPresentation.h"

static const CGFloat TGStoryComposerMaxPhotoSide = 1920.0f;
static const NSTimeInterval TGStoryComposerMaxVideoDuration = 60.0;
static const int32_t TGStoryComposerDefaultPeriod = 86400;
static const CGFloat TGStoryComposerPhotoQuality = 0.87f;
static const NSUInteger TGStoryTrackHeaderTailLength = 44;

static uint64_t TGStoryReadBigEndian(const uint8_t *bytes, NSUInteger length)
{
    uint64_t value = 0;
    for (NSUInteger i = 0; i < length; i++)
        value = (value << 8) | bytes[i];
    return value;
}

static bool TGStoryFindBox(NSData *data, NSUInteger start, NSUInteger end, const char *type, NSUInteger *boxStart, NSUInteger *boxEnd)
{
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSUInteger offset = start;
    while (offset + 8 <= end)
    {
        uint64_t size = TGStoryReadBigEndian(bytes + offset, 4);
        NSUInteger header = 8;
        if (size == 1)
        {
            if (offset + 16 > end)
                return false;
            size = TGStoryReadBigEndian(bytes + offset + 8, 8);
            header = 16;
        }
        else if (size == 0)
            size = end - offset;
        if (size < header || size > end - offset)
            return false;
        if (memcmp(bytes + offset + 4, type, 4) == 0)
        {
            *boxStart = offset + header;
            *boxEnd = offset + (NSUInteger)size;
            return true;
        }
        offset += (NSUInteger)size;
    }
    return false;
}

static NSData *TGStoryReadMovieBox(NSString *path)
{
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingAtPath:path];
    if (handle == nil)
        return nil;
    unsigned long long fileSize = [handle seekToEndOfFile];
    unsigned long long offset = 0;
    NSData *result = nil;
    while (offset + 8 <= fileSize)
    {
        [handle seekToFileOffset:offset];
        NSData *header = [handle readDataOfLength:16];
        if (header.length < 8)
            break;
        const uint8_t *bytes = (const uint8_t *)header.bytes;
        uint64_t size = TGStoryReadBigEndian(bytes, 4);
        if (size == 1 && header.length >= 16)
            size = TGStoryReadBigEndian(bytes + 8, 8);
        else if (size == 0)
            size = fileSize - offset;
        if (size < 8 || size > fileSize - offset)
            break;
        if (memcmp(bytes + 4, "moov", 4) == 0 && size < 64 * 1024 * 1024)
        {
            [handle seekToFileOffset:offset];
            result = [handle readDataOfLength:(NSUInteger)size];
            break;
        }
        offset += size;
    }
    [handle closeFile];
    return result;
}

static bool TGStoryTrackIsRotated(const uint8_t *trackHeaderEnd)
{
    const uint8_t *matrix = trackHeaderEnd - TGStoryTrackHeaderTailLength;
    return TGStoryReadBigEndian(matrix, 4) == 0 && TGStoryReadBigEndian(matrix + 4, 4) != 0;
}

static bool TGStoryMovieInfo(NSString *path, NSTimeInterval *duration, CGSize *dimensions)
{
    NSData *moov = TGStoryReadMovieBox(path);
    if (moov.length < 8)
        return false;
    const uint8_t *bytes = (const uint8_t *)moov.bytes;
    NSUInteger moovStart = 0;
    NSUInteger moovEnd = 0;
    if (!TGStoryFindBox(moov, 0, moov.length, "moov", &moovStart, &moovEnd))
        return false;

    NSUInteger mvhdStart = 0;
    NSUInteger mvhdEnd = 0;
    if (TGStoryFindBox(moov, moovStart, moovEnd, "mvhd", &mvhdStart, &mvhdEnd) && mvhdEnd - mvhdStart >= 20)
    {
        uint8_t version = bytes[mvhdStart];
        uint64_t timescale = 0;
        uint64_t length = 0;
        if (version == 1 && mvhdEnd - mvhdStart >= 32)
        {
            timescale = TGStoryReadBigEndian(bytes + mvhdStart + 20, 4);
            length = TGStoryReadBigEndian(bytes + mvhdStart + 24, 8);
        }
        else
        {
            timescale = TGStoryReadBigEndian(bytes + mvhdStart + 12, 4);
            length = TGStoryReadBigEndian(bytes + mvhdStart + 16, 4);
        }
        if (timescale != 0)
            *duration = (NSTimeInterval)length / (NSTimeInterval)timescale;
    }

    NSUInteger offset = moovStart;
    while (offset < moovEnd)
    {
        NSUInteger trakStart = 0;
        NSUInteger trakEnd = 0;
        if (!TGStoryFindBox(moov, offset, moovEnd, "trak", &trakStart, &trakEnd))
            break;
        NSUInteger tkhdStart = 0;
        NSUInteger tkhdEnd = 0;
        if (TGStoryFindBox(moov, trakStart, trakEnd, "tkhd", &tkhdStart, &tkhdEnd) && tkhdEnd - tkhdStart >= TGStoryTrackHeaderTailLength)
        {
            CGFloat width = (CGFloat)(TGStoryReadBigEndian(bytes + tkhdEnd - 8, 4) >> 16);
            CGFloat height = (CGFloat)(TGStoryReadBigEndian(bytes + tkhdEnd - 4, 4) >> 16);
            if (width > 0.0f && height > 0.0f)
            {
                *dimensions = TGStoryTrackIsRotated(bytes + tkhdEnd) ? CGSizeMake(height, width) : CGSizeMake(width, height);
                return true;
            }
        }
        offset = trakEnd;
    }
    return *duration > DBL_EPSILON;
}

static UIImage *TGStoryScaledImage(UIImage *image)
{
    CGSize size = image.size;
    CGFloat scale = MIN(1.0f, TGStoryComposerMaxPhotoSide / MAX(size.width, size.height));
    CGSize targetSize = CGSizeMake(CGFloor(size.width * scale), CGFloor(size.height * scale));
    UIGraphicsBeginImageContextWithOptions(targetSize, true, 1.0f);
    [image drawInRect:CGRectMake(0.0f, 0.0f, targetSize.width, targetSize.height)];
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result;
}

static NSData *TGStoryPhotoData(UIImage *image)
{
    return UIImageJPEGRepresentation(TGStoryScaledImage(image), TGStoryComposerPhotoQuality);
}

static void TGStoryDiscardPreparedVideo(NSString *path, NSString *sourcePath)
{
    if (path.length != 0 && ![path isEqualToString:sourcePath])
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}

static SSignal *TGStoryUploadedVideoSignal(NSString *path, NSString *sourcePath)
{
    return [[TGUploadFileSignals uploadedFileWithPath:path liveData:nil mediaTypeTag:TGNetworkMediaTypeTagVideo] onDispose:^
    {
        TGStoryDiscardPreparedVideo(path, sourcePath);
    }];
}

static SSignal *TGStoryUploadedPhotoSignal(UIImage *image)
{
    return [[SSignal defer:^SSignal *
    {
        NSData *data = TGStoryPhotoData(image);
        if (data.length == 0)
            return [SSignal fail:nil];
        return [TGUploadFileSignals uploadedFileWithData:data mediaTypeTag:TGNetworkMediaTypeTagImage];
    }] startOn:[SQueue concurrentDefaultQueue]];
}

static UIImagePickerController *TGStoryMediaPicker(UIImagePickerControllerSourceType sourceType)
{
    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = sourceType;
    NSArray *availableTypes = [UIImagePickerController availableMediaTypesForSourceType:sourceType];
    NSMutableArray *mediaTypes = [[NSMutableArray alloc] init];
    for (NSString *type in @[@"public.image", @"public.movie"])
    {
        if ([availableTypes containsObject:type])
            [mediaTypes addObject:type];
    }
    if (mediaTypes.count != 0)
        picker.mediaTypes = mediaTypes;
    if ([picker respondsToSelector:@selector(setVideoMaximumDuration:)])
        picker.videoMaximumDuration = TGStoryComposerMaxVideoDuration;
    return picker;
}

@interface TGStoryComposerPreviewItemView : TGCollectionItemView
{
    UIImageView *_imageView;
}

- (void)setImage:(UIImage *)image;

@end

@implementation TGStoryComposerPreviewItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _imageView = [[UIImageView alloc] init];
        _imageView.contentMode = UIViewContentModeScaleAspectFit;
        _imageView.clipsToBounds = true;
        _imageView.layer.cornerRadius = 10.0f;
        _imageView.backgroundColor = [UIColor blackColor];
        [self.contentView addSubview:_imageView];
    }
    return self;
}

- (void)setImage:(UIImage *)image
{
    _imageView.image = image;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat height = self.bounds.size.height - 16.0f;
    CGFloat width = CGFloor(height * 9.0f / 16.0f);
    _imageView.frame = CGRectMake(CGFloor((self.bounds.size.width - width) / 2.0f), 8.0f, width, height);
}

@end

@interface TGStoryComposerPreviewItem : TGCollectionItem

@property (nonatomic, strong) UIImage *image;

@end

@implementation TGStoryComposerPreviewItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.transparent = true;
        self.selectable = false;
        self.highlightable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGStoryComposerPreviewItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, 300.0f);
}

- (void)setImage:(UIImage *)image
{
    _image = image;
    [(TGStoryComposerPreviewItemView *)[self boundView] setImage:image];
}

- (void)bindView:(TGStoryComposerPreviewItemView *)view
{
    [super bindView:view];
    [view setImage:_image];
}

@end

@interface TGStoryComposerLauncher : NSObject <UIImagePickerControllerDelegate, UINavigationControllerDelegate>

@property (nonatomic, weak) UIViewController *parentController;
@property (nonatomic, copy) void (^completion)(NSArray *stories);

- (void)presentWithSourceType:(UIImagePickerControllerSourceType)sourceType;

@end

static NSMutableSet *TGStoryComposerActiveLaunchers(void)
{
    static NSMutableSet *launchers = nil;
    if (launchers == nil)
        launchers = [[NSMutableSet alloc] init];
    return launchers;
}

@implementation TGStoryComposerLauncher

- (void)presentWithSourceType:(UIImagePickerControllerSourceType)sourceType
{
    UIViewController *parentController = _parentController;
    if (parentController == nil || ![UIImagePickerController isSourceTypeAvailable:sourceType])
        return;
    UIImagePickerController *picker = TGStoryMediaPicker(sourceType);
    picker.delegate = self;
    [TGStoryComposerActiveLaunchers() addObject:self];
    [parentController presentViewController:picker animated:true completion:nil];
}

- (void)finish
{
    [TGStoryComposerActiveLaunchers() removeObject:self];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker
{
    [picker.presentingViewController dismissViewControllerAnimated:true completion:nil];
    [self finish];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info
{
    UIViewController *parentController = _parentController;
    NSString *mediaType = [info objectForKey:UIImagePickerControllerMediaType];
    TGStoryComposerController *composer = nil;
    if ([mediaType isEqualToString:@"public.movie"])
    {
        NSURL *url = [info objectForKey:UIImagePickerControllerMediaURL];
        if (url != nil)
            composer = [[TGStoryComposerController alloc] initWithVideoPath:url.path previewImage:nil];
    }
    else
    {
        UIImage *image = [info objectForKey:UIImagePickerControllerOriginalImage];
        if (image != nil)
            composer = [[TGStoryComposerController alloc] initWithImage:image];
    }
    composer.completion = _completion;

    [picker.presentingViewController dismissViewControllerAnimated:true completion:nil];
    if (composer != nil && parentController != nil)
    {
        TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[composer]];
        TGDispatchAfter(0.5, dispatch_get_main_queue(), ^
        {
            [parentController presentViewController:navigationController animated:true completion:nil];
        });
    }
    [self finish];
}

@end

@interface TGStoryComposerController () <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
{
    TGStoryItem *_editingStory;
    bool _mediaReplaced;
    UIImage *_image;
    NSString *_videoPath;
    AVAsset *_videoAsset;
    TGVideoEditAdjustments *_videoAdjustments;
    TGStoryPrivacy _privacy;
    NSArray *_excludedPeerIds;
    NSArray *_selectedPeerIds;
    TGStoryAudience *_initialAudience;

    TGStoryComposerPreviewItem *_previewItem;
    TGFormattedInputItem *_captionItem;
    TGCheckCollectionItem *_everyoneItem;
    TGCheckCollectionItem *_contactsItem;
    TGCheckCollectionItem *_closeFriendsItem;
    TGCheckCollectionItem *_selectedItem;
    TGVariantCollectionItem *_audiencePeersItem;
    TGCollectionMenuSection *_audienceSection;
    TGSwitchCollectionItem *_pinnedItem;

    TGPickerSheet *_pickerSheet;
    SMetaDisposable *_publishDisposable;
    TGProgressWindow *_progressWindow;
}

@end

@implementation TGStoryComposerController

+ (void)presentFromController:(UIViewController *)controller completion:(void (^)(NSArray *stories))completion
{
    if (controller == nil)
        return;
    __weak UIViewController *weakController = controller;
    void (^present)(TGStoryComposerController *) = ^(TGStoryComposerController *composer)
    {
        __strong UIViewController *strongController = weakController;
        if (strongController == nil || composer == nil)
            return;
        composer.completion = completion;
        TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[composer]];
        if (iosMajorVersion() <= 4)
            [strongController presentModalViewController:navigationController animated:true];
        else
            [strongController presentViewController:navigationController animated:true completion:nil];
    };
    void (^launch)(UIImagePickerControllerSourceType) = ^(UIImagePickerControllerSourceType sourceType)
    {
        __strong UIViewController *strongController = weakController;
        if (strongController == nil)
            return;
        if (sourceType == UIImagePickerControllerSourceTypePhotoLibrary && [TGStoryCameraLauncher canPresentAssetPicker])
        {
            [TGStoryCameraLauncher presentAssetPickerFromController:strongController completion:present];
            return;
        }
        TGStoryComposerLauncher *launcher = [[TGStoryComposerLauncher alloc] init];
        launcher.parentController = strongController;
        launcher.completion = completion;
        [launcher presentWithSourceType:sourceType];
    };

    if ([TGStoryCameraLauncher canPresentCamera])
    {
        [TGStoryCameraLauncher presentCameraFromController:controller completion:present];
        return;
    }
    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera])
    {
        launch(UIImagePickerControllerSourceTypePhotoLibrary);
        return;
    }
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramStories.TakeMedia") action:@"camera"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramStories.ChooseFromLibrary") action:@"library"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"camera"])
            launch(UIImagePickerControllerSourceTypeCamera);
        else if ([action isEqualToString:@"library"])
            launch(UIImagePickerControllerSourceTypePhotoLibrary);
    } target:controller] showInView:controller.view];
}

- (instancetype)initWithImage:(UIImage *)image
{
    self = [super init];
    if (self != nil)
    {
        _image = image;
        [self commonInitWithPreview:image];
    }
    return self;
}

- (instancetype)initWithVideoPath:(NSString *)videoPath previewImage:(UIImage *)previewImage
{
    self = [super init];
    if (self != nil)
    {
        _videoPath = videoPath;
        [self commonInitWithPreview:previewImage];
    }
    return self;
}

- (instancetype)initWithVideoAsset:(AVAsset *)videoAsset adjustments:(TGVideoEditAdjustments *)adjustments previewImage:(UIImage *)previewImage
{
    self = [super init];
    if (self != nil)
    {
        _videoAsset = videoAsset;
        _videoAdjustments = adjustments;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        if ([videoAsset isKindOfClass:[AVURLAsset class]])
            _videoPath = [(AVURLAsset *)videoAsset URL].path;
#endif
        [self commonInitWithPreview:previewImage];
    }
    return self;
}

- (instancetype)initForEditingStory:(TGStoryItem *)story previewImage:(UIImage *)previewImage
{
    self = [super init];
    if (self != nil)
    {
        _editingStory = story;
        [self commonInitWithPreview:previewImage];
        [self setTitleText:TGLocalized(@"OnegramStories.EditStory")];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(saveEditPressed)] animated:false];
        [_captionItem setText:story.caption ?: @"" entities:story.captionEntities];
        _pinnedItem.isOn = story.pinned;
        _initialAudience = story.audience ?: [self audienceFromStoryFlags:story];
        if (_initialAudience.privacy == TGStoryPrivacySelected)
            _selectedPeerIds = _initialAudience.peerIds;
        else
            _excludedPeerIds = _initialAudience.peerIds;
        [self setPrivacy:_initialAudience.privacy];
        NSMutableArray *items = [[NSMutableArray alloc] init];
        if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera])
            [items addObject:[[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramStories.ReplaceWithCamera") action:@selector(replaceWithCameraPressed)]];
        if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary])
            [items addObject:[[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramStories.ReplaceFromLibrary") action:@selector(replaceFromLibraryPressed)]];
        if (items.count != 0)
        {
            [items addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"OnegramStories.ReplaceMediaInfo")]];
            [self.menuSections insertSection:[[TGCollectionMenuSection alloc] initWithItems:items] atIndex:1];
        }
    }
    return self;
}

- (void)replaceWithCameraPressed
{
    [self presentReplacementPickerWithSourceType:UIImagePickerControllerSourceTypeCamera];
}

- (void)replaceFromLibraryPressed
{
    [self presentReplacementPickerWithSourceType:UIImagePickerControllerSourceTypePhotoLibrary];
}

- (void)presentReplacementPickerWithSourceType:(UIImagePickerControllerSourceType)sourceType
{
    if (![UIImagePickerController isSourceTypeAvailable:sourceType])
        return;
    UIImagePickerController *picker = TGStoryMediaPicker(sourceType);
    picker.delegate = self;
    if (iosMajorVersion() <= 4)
        [self presentModalViewController:picker animated:true];
    else
        [self presentViewController:picker animated:true completion:nil];
}

- (void)dismissReplacementPicker:(UIImagePickerController *)picker
{
    if (iosMajorVersion() <= 4)
        [picker dismissModalViewControllerAnimated:true];
    else
        [picker.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker
{
    [self dismissReplacementPicker:picker];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info
{
    NSString *mediaType = [info objectForKey:UIImagePickerControllerMediaType];
    if ([mediaType isEqualToString:@"public.movie"])
    {
        NSURL *url = [info objectForKey:UIImagePickerControllerMediaURL];
        if (url.path.length != 0)
        {
            _image = nil;
            _videoAsset = nil;
            _videoAdjustments = nil;
            _videoPath = url.path;
            _mediaReplaced = true;
            _previewItem.image = nil;
            [self generateVideoPreview];
        }
    }
    else
    {
        UIImage *image = [info objectForKey:UIImagePickerControllerOriginalImage];
        if (image != nil)
        {
            _image = image;
            _videoPath = nil;
            _videoAsset = nil;
            _videoAdjustments = nil;
            _mediaReplaced = true;
            _previewItem.image = image;
        }
    }
    [self dismissReplacementPicker:picker];
}

- (SSignal *)replacementMediaSignal
{
    if (!_mediaReplaced)
        return [SSignal single:[NSNull null]];
    if (_image != nil)
    {
        return [TGStoryUploadedPhotoSignal(_image) map:^id(TLInputFile *file)
        {
            return [TGStoriesSignals uploadedPhotoMediaWithFile:file] ?: [NSNull null];
        }];
    }
    if (_videoPath != nil || _videoAsset != nil)
    {
        NSString *sourcePath = _videoPath;
        return [[self preparedVideoSignal] mapToSignal:^SSignal *(NSString *path)
        {
            NSTimeInterval duration = 0.0;
            CGSize dimensions = CGSizeZero;
            TGStoryMovieInfo(path, &duration, &dimensions);
            return [TGStoryUploadedVideoSignal(path, sourcePath) map:^id(TLInputFile *file)
            {
                return [TGStoriesSignals uploadedVideoMediaWithFile:file thumbnail:nil duration:MIN(duration, TGStoryComposerMaxVideoDuration) dimensions:dimensions] ?: [NSNull null];
            }];
        }];
    }
    return [SSignal fail:nil];
}

- (void)saveEditPressed
{
    TGStoryItem *story = _editingStory;
    if (story == nil)
        return;
    [self.view endEditing:true];
    NSString *caption = _captionItem.text ?: @"";
    NSArray *captionEntities = _captionItem.entities;
    bool captionChanged = _captionItem.edited;
    TGStoryAudience *audience = [self audience];
    if ([audience isEqual:_initialAudience])
        audience = nil;
    bool pinned = _pinnedItem.isOn;
    bool pinnedChanged = pinned != story.pinned;
    if (!_mediaReplaced && !captionChanged && audience == nil && !pinnedChanged)
    {
        [self finishEditingWithStories:@[] changed:false];
        return;
    }
    self.navigationItem.rightBarButtonItem.enabled = false;
    _progressWindow = [[TGProgressWindow alloc] init];
    [_progressWindow show:true];

    int64_t peerId = story.peerId;
    int32_t storyId = story.storyId;
    bool mediaReplaced = _mediaReplaced;
    SSignal *editSignal = [[self replacementMediaSignal] mapToSignal:^SSignal *(id media)
    {
        TGTLDynamicObject *inputMedia = [media isKindOfClass:[TGTLDynamicObject class]] ? media : nil;
        if (mediaReplaced && inputMedia == nil)
            return [SSignal fail:nil];
        return [TGStoriesSignals editStoryId:storyId peerId:peerId media:inputMedia caption:captionChanged ? caption : nil entities:captionEntities audience:audience];
    }];
    if (pinnedChanged)
    {
        editSignal = [editSignal mapToSignal:^SSignal *(NSArray *stories)
        {
            return [[TGStoriesSignals setStories:peerId storyIds:@[@(storyId)] pinned:pinned] map:^id(__unused id result)
            {
                return stories;
            }];
        }];
    }

    __weak TGStoryComposerController *weakSelf = self;
    [_publishDisposable setDisposable:[[editSignal deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *stories)
    {
        __strong TGStoryComposerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf editCompleted:[stories isKindOfClass:[NSArray class]] ? stories : @[]];
    } error:^(__unused id error)
    {
        __strong TGStoryComposerController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf->_progressWindow dismiss:true];
        strongSelf->_progressWindow = nil;
        strongSelf.navigationItem.rightBarButtonItem.enabled = true;
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramStories.EditFailed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (void)editCompleted:(NSArray *)stories
{
    [_progressWindow dismissWithSuccess];
    _progressWindow = nil;
    for (TGStoryItem *story in stories)
        [[TGStoriesStore instance] updateStory:story];
    [[TGStoriesStore instance] refresh];
    [self finishEditingWithStories:stories changed:true];
}

- (void)finishEditingWithStories:(NSArray *)stories changed:(bool)changed
{
    void (^completion)(NSArray *, bool) = _editCompletion;
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
    if (completion != nil)
        completion(stories, changed);
}

- (void)commonInitWithPreview:(UIImage *)preview
{
    _publishDisposable = [[SMetaDisposable alloc] init];
    [self setTitleText:TGLocalized(@"OnegramStories.NewStory")];
    [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)] animated:false];
    [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"OnegramStories.Publish") style:UIBarButtonItemStyleDone target:self action:@selector(publishPressed)] animated:false];

    _previewItem = [[TGStoryComposerPreviewItem alloc] init];
    _previewItem.image = preview;

    _captionItem = [[TGFormattedInputItem alloc] init];
    _captionItem.placeholder = TGLocalized(@"OnegramStories.CaptionPlaceholder");
    _captionItem.maxLength = TGStoryCaptionMaxLength;
    __weak TGStoryComposerController *weakSelf = self;
    _captionItem.heightChanged = ^
    {
        __strong TGStoryComposerController *strongSelf = weakSelf;
        [strongSelf.collectionLayout invalidateLayout];
        [strongSelf.collectionView layoutSubviews];
    };

    TGCollectionMenuSection *previewSection = [[TGCollectionMenuSection alloc] initWithItems:@[_previewItem]];
    previewSection.insets = UIEdgeInsetsMake(8.0f, 0.0f, 8.0f, 0.0f);
    [self.menuSections addSection:previewSection];
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[_captionItem]]];

    _everyoneItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramStories.PrivacyEveryone") action:@selector(everyonePressed)];
    _contactsItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramStories.PrivacyContacts") action:@selector(contactsPressed)];
    _closeFriendsItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramStories.PrivacyCloseFriends") action:@selector(closeFriendsPressed)];
    _selectedItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"Story.Privacy.CategorySelectedContacts") action:@selector(selectedPressed)];
    _audiencePeersItem = [[TGVariantCollectionItem alloc] initWithTitle:@"" action:@selector(audiencePeersPressed)];
    _audienceSection = [[TGCollectionMenuSection alloc] initWithItems:@[
        [[TGHeaderCollectionItem alloc] initWithTitle:[TGLocalized(@"OnegramStories.WhoCanSee") uppercaseString]],
        _everyoneItem,
        _contactsItem,
        _closeFriendsItem,
        _selectedItem
    ]];
    [self.menuSections addSection:_audienceSection];

    _pinnedItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramStories.KeepOnProfile") isOn:true];
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
        _pinnedItem,
        [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"OnegramStories.KeepOnProfileInfo")]
    ]]];

    if (_editingStory == nil)
    {
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramStories.PublishLater") action:@selector(publishLaterPressed)],
            [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"OnegramStories.ScheduledInfo")]
        ]]];
    }

    [self setPrivacy:TGStoryPrivacyEveryone];

    if ((_videoPath != nil || _videoAsset != nil) && (preview == nil || _videoAdjustments != nil))
        [self generateVideoPreview];
}

- (void)dealloc
{
    [_publishDisposable dispose];
    [_progressWindow dismiss:false];
}

- (void)generateVideoPreview
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (iosMajorVersion() < 4)
        return;
    AVAsset *sourceAsset = _videoAsset;
    NSString *sourcePath = _videoPath;
    AVAsset *asset = sourceAsset != nil ? sourceAsset : [[AVURLAsset alloc] initWithURL:[NSURL fileURLWithPath:sourcePath] options:nil];
    TGVideoEditAdjustments *adjustments = _videoAdjustments;
    __weak TGStoryComposerController *weakSelf = self;
    [[SQueue concurrentDefaultQueue] dispatch:^
    {
        AVAssetImageGenerator *generator = [[AVAssetImageGenerator alloc] initWithAsset:asset];
        generator.appliesPreferredTrackTransform = true;
        generator.maximumSize = CGSizeMake(1280.0f, 1280.0f);
        CMTime time = kCMTimeZero;
#if !defined(ONEGRAM_ARMV6)
        if (adjustments != nil && adjustments.trimStartValue > DBL_EPSILON)
            time = CMTimeMakeWithSeconds(adjustments.trimStartValue, NSEC_PER_SEC);
#endif
        CGImageRef imageRef = [generator copyCGImageAtTime:time actualTime:NULL error:NULL];
        if (imageRef == NULL)
            return;
        UIImage *image = [[UIImage alloc] initWithCGImage:imageRef];
        CGImageRelease(imageRef);
#if !defined(ONEGRAM_ARMV6)
        CGSize originalSize = adjustments.originalSize;
        if (adjustments != nil && originalSize.width > FLT_EPSILON && originalSize.height > FLT_EPSILON && ([adjustments cropAppliedForAvatar:false] || [adjustments hasPainting]))
        {
            CGRect cropRect = adjustments.cropRect;
            CGRect scaledCropRect = CGRectMake(cropRect.origin.x * image.size.width / originalSize.width, cropRect.origin.y * image.size.height / originalSize.height, cropRect.size.width * image.size.width / originalSize.width, cropRect.size.height * image.size.height / originalSize.height);
            UIImage *renderedImage = TGPhotoEditorCrop(image, adjustments.paintingData.image, adjustments.cropOrientation, 0.0f, scaledCropRect, adjustments.cropMirrored, TGScaleToFill(originalSize, CGSizeMake(720.0f, 720.0f)), originalSize, true);
            if (renderedImage != nil)
                image = renderedImage;
        }
#endif
        TGDispatchOnMainThread(^
        {
            __strong TGStoryComposerController *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_videoAsset == sourceAsset && strongSelf->_videoPath == sourcePath)
                strongSelf->_previewItem.image = image;
        });
    }];
#endif
}

- (void)setPrivacy:(TGStoryPrivacy)privacy
{
    _privacy = privacy;
    _everyoneItem.isChecked = privacy == TGStoryPrivacyEveryone;
    _contactsItem.isChecked = privacy == TGStoryPrivacyContacts;
    _closeFriendsItem.isChecked = privacy == TGStoryPrivacyCloseFriends;
    _selectedItem.isChecked = privacy == TGStoryPrivacySelected;
    [self updateAudiencePeersItem];
}

- (TGStoryAudience *)audienceFromStoryFlags:(TGStoryItem *)story
{
    TGStoryPrivacy privacy = TGStoryPrivacyEveryone;
    if (story.selectedContacts)
        privacy = TGStoryPrivacySelected;
    else if (story.closeFriends)
        privacy = TGStoryPrivacyCloseFriends;
    else if (story.contacts)
        privacy = TGStoryPrivacyContacts;
    return [[TGStoryAudience alloc] initWithPrivacy:privacy peerIds:nil];
}

- (TGStoryAudience *)audience
{
    return [[TGStoryAudience alloc] initWithPrivacy:_privacy peerIds:_privacy == TGStoryPrivacySelected ? _selectedPeerIds : _excludedPeerIds];
}

- (void)updateAudiencePeersItem
{
    NSUInteger currentIndex = [_audienceSection.items indexOfObject:_audiencePeersItem];
    bool visible = _privacy != TGStoryPrivacyCloseFriends;
    if (visible)
    {
        bool selected = _privacy == TGStoryPrivacySelected;
        NSArray *peerIds = selected ? _selectedPeerIds : _excludedPeerIds;
        TGPrivacyRule *peers = [[TGPrivacyRule alloc] initWithAudience:TGPrivacyAudienceContacts allowedPeerIds:nil disallowedPeerIds:peerIds allowsPremium:false allowsBots:false allowsCloseFriends:false];
        _audiencePeersItem.title = TGLocalized(selected ? @"Story.Privacy.CategorySelectedContacts" : @"Story.Privacy.ExcludedPeople");
        _audiencePeersItem.variant = [peers disallowedSummary];
    }
    if (visible == (currentIndex != NSNotFound))
        return;
    NSUInteger sectionIndex = [self.menuSections.sections indexOfObject:_audienceSection];
    if (sectionIndex == NSNotFound)
        return;
    [self.menuSections beginRecordingChanges];
    if (visible)
        [self.menuSections insertItem:_audiencePeersItem toSection:sectionIndex atIndex:_audienceSection.items.count];
    else
        [self.menuSections deleteItemFromSection:sectionIndex atIndex:currentIndex];
    [self.menuSections commitRecordedChanges:self.collectionView];
}

- (void)selectedPressed
{
    [self setPrivacy:TGStoryPrivacySelected];
    if (_selectedPeerIds.count == 0)
        [self audiencePeersPressed];
}

- (void)audiencePeersPressed
{
    [self.view endEditing:true];
    bool selected = _privacy == TGStoryPrivacySelected;
    __weak TGStoryComposerController *weakSelf = self;
    [TGPrivacyExceptionsController openFromController:self title:TGLocalized(selected ? @"Story.Privacy.CategorySelectedContacts" : @"Story.Privacy.ExcludedPeople") peerIds:selected ? _selectedPeerIds : _excludedPeerIds category:TGPrivacyPeersCategoryNone categorySelected:false changed:^(NSArray *peerIds, __unused bool categorySelected)
    {
        __strong TGStoryComposerController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (selected)
            strongSelf->_selectedPeerIds = peerIds;
        else
            strongSelf->_excludedPeerIds = peerIds;
        [strongSelf updateAudiencePeersItem];
    }];
}

- (void)everyonePressed
{
    [self setPrivacy:TGStoryPrivacyEveryone];
}

- (void)contactsPressed
{
    [self setPrivacy:TGStoryPrivacyContacts];
}

- (void)closeFriendsPressed
{
    [self setPrivacy:TGStoryPrivacyCloseFriends];
}

- (void)cancelPressed
{
    [_publishDisposable setDisposable:nil];
    [self finishEditingWithStories:@[] changed:false];
}

- (void)publishPressed
{
    [self.view endEditing:true];

    int64_t peerId = TGTelegraphInstance.clientUserId;
    NSString *caption = _captionItem.text;
    NSArray *captionEntities = _captionItem.entities;
    TGStoryAudience *audience = [self audience];
    bool pinned = _pinnedItem.isOn;
    NSArray *stickers = _stickers;

    SSignal *publishSignal = nil;
    if (_image != nil)
    {
        publishSignal = [TGStoryUploadedPhotoSignal(_image) mapToSignal:^SSignal *(TLInputFile *file)
        {
            return [TGStoriesSignals sendPhotoStoryWithFile:file stickers:stickers peerId:peerId caption:caption entities:captionEntities audience:audience period:TGStoryComposerDefaultPeriod pinned:pinned];
        }];
    }
    else if (_videoPath != nil || _videoAsset != nil)
    {
        NSString *sourcePath = _videoPath;
        publishSignal = [[self preparedVideoSignal] mapToSignal:^SSignal *(NSString *path)
        {
            NSTimeInterval duration = 0.0;
            CGSize dimensions = CGSizeZero;
            TGStoryMovieInfo(path, &duration, &dimensions);
            return [TGStoryUploadedVideoSignal(path, sourcePath) mapToSignal:^SSignal *(TLInputFile *file)
            {
                return [TGStoriesSignals sendVideoStoryWithFile:file thumbnail:nil stickers:stickers duration:MIN(duration, TGStoryComposerMaxVideoDuration) dimensions:dimensions peerId:peerId caption:caption entities:captionEntities audience:audience period:TGStoryComposerDefaultPeriod pinned:pinned];
            }];
        }];
    }
    else
        publishSignal = [SSignal fail:nil];

    self.navigationItem.rightBarButtonItem.enabled = false;
    _progressWindow = [[TGProgressWindow alloc] init];
    [_progressWindow show:true];

    __weak TGStoryComposerController *weakSelf = self;
    [_publishDisposable setDisposable:[[[[[TGStoriesSignals canSendStory:peerId] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:@1];
    }] mapToSignal:^SSignal *(NSNumber *remains)
    {
        if ([remains intValue] <= 0)
            return [SSignal fail:@"limit"];
        return publishSignal;
    }] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *stories)
    {
        __strong TGStoryComposerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf publishCompleted:stories];
    } error:^(id error)
    {
        __strong TGStoryComposerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf publishFailed:[error isEqual:@"limit"]];
    } completed:nil]];
}

- (void)publishLaterPressed
{
    [self.view endEditing:true];
    __weak TGStoryComposerController *weakSelf = self;
    _pickerSheet = [[TGPickerSheet alloc] initWithDateSelection:^(NSTimeInterval date)
    {
        [weakSelf scheduleWithDate:date];
    } banTimeout:true];
    _pickerSheet.emptyValue = @"";
    [_pickerSheet show];
}

- (void)scheduleWithDate:(NSTimeInterval)date
{
    if (_progressWindow != nil || date <= [[NSDate date] timeIntervalSince1970])
        return;
    TGScheduledStory *story = [[TGScheduledStory alloc] init];
    story.video = _image == nil;
    story.caption = _captionItem.text;
    story.captionEntities = _captionItem.entities;
    story.stickers = [_stickers filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"class == %@", [TGDocumentMediaAttachment class]]];
    story.audience = [self audience];
    story.period = TGStoryComposerDefaultPeriod;
    story.pinned = _pinnedItem.isOn;
    story.date = date;

    SSignal *mediaSignal = nil;
    if (_image != nil)
    {
        UIImage *image = _image;
        mediaSignal = [[SSignal defer:^SSignal *
        {
            return [SSignal single:TGStoryPhotoData(image)];
        }] startOn:[SQueue concurrentDefaultQueue]];
    }
    else
        mediaSignal = [self preparedVideoSignal];

    self.navigationItem.rightBarButtonItem.enabled = false;
    _progressWindow = [[TGProgressWindow alloc] init];
    [_progressWindow show:true];
    __weak TGStoryComposerController *weakSelf = self;
    [_publishDisposable setDisposable:[[mediaSignal deliverOn:[SQueue mainQueue]] startWithNext:^(id media)
    {
        __strong TGStoryComposerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf storeScheduledStory:story media:media];
    } error:^(__unused id error)
    {
        __strong TGStoryComposerController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf schedulingFailed];
    } completed:nil]];
}

- (void)storeScheduledStory:(TGScheduledStory *)story media:(id)media
{
    if (story.video)
    {
        NSTimeInterval duration = 0.0;
        CGSize dimensions = CGSizeZero;
        TGStoryMovieInfo(media, &duration, &dimensions);
        story.duration = MIN(duration, TGStoryComposerMaxVideoDuration);
        story.dimensions = dimensions;
    }
    bool stored = [[TGStoryScheduler instance] addStory:story photoData:story.video ? nil : media videoPath:story.video ? media : nil previewImage:_previewItem.image];
    if (story.video)
        TGStoryDiscardPreparedVideo(media, _videoPath);
    if (!stored)
    {
        [self schedulingFailed];
        return;
    }
    [_progressWindow dismissWithSuccess];
    _progressWindow = nil;
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)schedulingFailed
{
    [_progressWindow dismiss:true];
    _progressWindow = nil;
    self.navigationItem.rightBarButtonItem.enabled = true;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramStories.ScheduleFailed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

#if !defined(ONEGRAM_ARMV6)
- (SSignal *)convertedVideoAssetSignal
{
    AVAsset *asset = _videoAsset;
    TGVideoEditAdjustments *sourceAdjustments = _videoAdjustments;
    return [[SSignal defer:^SSignal *
    {
        TGVideoEditAdjustments *adjustments = sourceAdjustments;
        if (adjustments == nil)
        {
            NSArray *tracks = [asset tracksWithMediaType:AVMediaTypeVideo];
            if (tracks.count == 0)
                return [SSignal fail:nil];
            AVAssetTrack *track = [tracks objectAtIndex:0];
            CGSize naturalSize = track.naturalSize;
            CGSize originalSize = CGRectApplyAffineTransform(CGRectMake(0.0f, 0.0f, naturalSize.width, naturalSize.height), track.preferredTransform).size;
            adjustments = [TGVideoEditAdjustments editAdjustmentsWithOriginalSize:originalSize preset:TGMediaVideoConversionPresetCompressedHigh];
        }
        NSTimeInterval duration = [adjustments trimApplied] ? (adjustments.trimEndValue - adjustments.trimStartValue) : CMTimeGetSeconds(asset.duration);
        TGMediaVideoConversionPreset preset = adjustments.preset == TGMediaVideoConversionPresetCompressedDefault ? TGMediaVideoConversionPresetCompressedHigh : adjustments.preset;
        adjustments = [adjustments editAdjustmentsWithPreset:preset maxDuration:duration > TGStoryComposerMaxVideoDuration ? TGStoryComposerMaxVideoDuration : 0.0];

        SSignal *convertSignal = iosMajorVersion() < 8 ? [TGVideoConverter convertSignalForAVAsset:asset adjustments:adjustments liveUpload:false passthrough:false] : [TGMediaVideoConverter convertAVAsset:asset adjustments:adjustments watcher:nil];
        return [[[convertSignal filter:^bool(id value)
        {
            return [value isKindOfClass:[TGMediaVideoConversionResult class]] || [value isKindOfClass:[NSDictionary class]];
        }] take:1] mapToSignal:^SSignal *(id value)
        {
            NSURL *fileURL = [value isKindOfClass:[TGMediaVideoConversionResult class]] ? ((TGMediaVideoConversionResult *)value).fileURL : [(NSDictionary *)value objectForKey:@"fileUrl"];
            if (fileURL.path.length == 0)
                return [SSignal fail:nil];
            return [SSignal single:fileURL.path];
        }];
    }] startOn:[SQueue concurrentDefaultQueue]];
}
#endif

- (SSignal *)preparedVideoSignal
{
#if !defined(ONEGRAM_ARMV6)
    if (_videoAsset != nil)
        return [self convertedVideoAssetSignal];
#endif
    NSString *sourcePath = _videoPath;
    if (sourcePath.length == 0)
        return [SSignal fail:nil];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (iosMajorVersion() >= 4)
    {
        return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
        {
            AVURLAsset *asset = [[AVURLAsset alloc] initWithURL:[NSURL fileURLWithPath:sourcePath] options:nil];
            NSString *preset = [[AVAssetExportSession exportPresetsCompatibleWithAsset:asset] containsObject:AVAssetExportPreset1280x720] ? AVAssetExportPreset1280x720 : AVAssetExportPresetMediumQuality;
            AVAssetExportSession *session = [[AVAssetExportSession alloc] initWithAsset:asset presetName:preset];
            if (session == nil)
            {
                [subscriber putError:nil];
                return nil;
            }
            NSString *outputPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"story-%x.mp4", (int)arc4random()]];
            session.outputURL = [NSURL fileURLWithPath:outputPath];
            session.outputFileType = AVFileTypeMPEG4;
            session.shouldOptimizeForNetworkUse = true;
            if (CMTimeGetSeconds(asset.duration) > TGStoryComposerMaxVideoDuration)
                session.timeRange = CMTimeRangeMake(kCMTimeZero, CMTimeMakeWithSeconds(TGStoryComposerMaxVideoDuration, 600));
            [session exportAsynchronouslyWithCompletionHandler:^
            {
                if (session.status == AVAssetExportSessionStatusCompleted)
                {
                    [subscriber putNext:outputPath];
                    [subscriber putCompletion];
                }
                else
                {
                    [[NSFileManager defaultManager] removeItemAtPath:outputPath error:NULL];
                    [subscriber putError:nil];
                }
            }];
            return [[SBlockDisposable alloc] initWithBlock:^
            {
                [session cancelExport];
            }];
        }];
    }
#endif
    return [SSignal single:sourcePath];
}

- (void)publishCompleted:(NSArray *)stories
{
    [_progressWindow dismissWithSuccess];
    _progressWindow = nil;
    [[TGStoriesStore instance] addStories:stories forPeerId:TGTelegraphInstance.clientUserId];
    [[TGStoriesStore instance] refresh];
    void (^completion)(NSArray *) = _completion;
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
    if (completion != nil)
        completion(stories);
}

- (void)publishFailed:(bool)limitReached
{
    [_progressWindow dismiss:true];
    _progressWindow = nil;
    self.navigationItem.rightBarButtonItem.enabled = true;
    [TGCustomAlertView presentAlertWithTitle:nil message:limitReached ? TGLocalized(@"OnegramStories.LimitReached") : TGLocalized(@"OnegramStories.PublishFailed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

@end
