#import "TGOnegramDownloadCollectionItem.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"
#import "TGOnegramDownloads.h"
#import "TGSharedMediaController.h"
#import "TGSharedMediaFileThumbnailView.h"
#import "TGSharedMediaUtils.h"
#import "TGSharedFileSignals.h"
#import "TGSharedVideoSignals.h"
#import "TGMusicPlayerItemSignals.h"

static const CGFloat TGOnegramDownloadItemHeight = 56.0f;
static const CGFloat TGOnegramDownloadItemTextInset = 65.0f;
static const CGFloat TGOnegramDownloadItemIconSize = 42.0f;

@interface TGOnegramDownloadCollectionItemView : TGCollectionItemView
{
    TGImageView *_thumbnailView;
    TGSharedMediaFileThumbnailView *_genericIconView;
    UILabel *_extensionLabel;
    UILabel *_titleLabel;
    UILabel *_descriptionLabel;
    UIImageView *_statusIconView;
    UIView *_progressView;

    TGOnegramDownloadItem *_downloadItem;
    NSString *_thumbnailKey;
}

@property (nonatomic, weak) TGOnegramDownloadCollectionItem *item;

- (void)setDownloadItem:(TGOnegramDownloadItem *)downloadItem animated:(bool)animated;

@end

@implementation TGOnegramDownloadCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.separatorInset = TGOnegramDownloadItemTextInset;
        self.isAccessibilityElement = true;
        self.accessibilityTraits = UIAccessibilityTraitButton;

        _thumbnailView = [[TGImageView alloc] init];
        _thumbnailView.contentMode = UIViewContentModeScaleAspectFill;
        _thumbnailView.clipsToBounds = true;
        _thumbnailView.hidden = true;
        [self addSubview:_thumbnailView];

        _genericIconView = [[TGSharedMediaFileThumbnailView alloc] init];
        _genericIconView.hidden = true;
        [self addSubview:_genericIconView];

        _extensionLabel = [[UILabel alloc] init];
        _extensionLabel.backgroundColor = [UIColor clearColor];
        _extensionLabel.textColor = [UIColor whiteColor];
        _extensionLabel.font = TGMediumSystemFontOfSize(13.0f);
        _extensionLabel.textAlignment = NSTextAlignmentCenter;
        _extensionLabel.hidden = true;
        [self addSubview:_extensionLabel];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGMediumSystemFontOfSize(16.0f);
        _titleLabel.numberOfLines = 1;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [self addSubview:_titleLabel];

        _descriptionLabel = [[UILabel alloc] init];
        _descriptionLabel.backgroundColor = [UIColor clearColor];
        _descriptionLabel.font = TGSystemFontOfSize(13.0f);
        _descriptionLabel.numberOfLines = 1;
        _descriptionLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_descriptionLabel];

        _statusIconView = [[UIImageView alloc] init];
        _statusIconView.hidden = true;
        [self addSubview:_statusIconView];

        _progressView = [[UIView alloc] init];
        _progressView.hidden = true;
        _progressView.userInteractionEnabled = false;
        [self addSubview:_progressView];

        UILongPressGestureRecognizer *longPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPressGesture:)];
        [self addGestureRecognizer:longPressRecognizer];
    }
    return self;
}

- (void)prepareForReuse
{
    [super prepareForReuse];

    [_thumbnailView reset];
    _thumbnailKey = nil;
    _downloadItem = nil;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];

    bool classicLightStyle = [TGPresentation classicThemeStyle] && !presentation.pallete.isDark;
    _titleLabel.textColor = classicLightStyle ? UIColorRGB(0x111111) : presentation.pallete.collectionMenuTextColor;
    _descriptionLabel.textColor = classicLightStyle ? UIColorRGB(0x7f7f7f) : presentation.pallete.collectionMenuVariantColor;
    _progressView.backgroundColor = presentation.pallete.collectionMenuAccentColor;
    [self updateStatusAnimated:false];
}

- (void)longPressGesture:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan)
        return;
    TGOnegramDownloadCollectionItem *item = _item;
    if (item.longPressed != nil && _downloadItem != nil)
        item.longPressed(_downloadItem);
}

- (SSignal *)thumbnailSignalForDownloadItem:(TGOnegramDownloadItem *)downloadItem
{
    CGSize size = CGSizeMake(90.0f, 90.0f);
    if ([downloadItem.media isKindOfClass:[TGVideoMediaAttachment class]])
        return [TGSharedVideoSignals squareVideoThumbnail:(TGVideoMediaAttachment *)downloadItem.media ofSize:size threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:nil];

    TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)downloadItem.media;
    for (id attribute in document.attributes)
    {
        if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]])
        {
            return [[TGMusicPlayerItemSignals albumArtForDocument:document messageId:downloadItem.messageId thumbnail:true] catch:^SSignal *(__unused id error)
            {
                return [SSignal single:[UIImage imageNamed:@"MusicPlayerSmallAlbumArtPlaceholder"]];
            }];
        }
    }
    if (document.thumbnailInfo != nil && !document.thumbnailInfo.empty)
        return [TGSharedFileSignals squareFileThumbnail:document ofSize:size threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:nil];
    return nil;
}

- (void)updateThumbnail
{
    NSString *thumbnailKey = _downloadItem.key;
    if (TGStringCompare(thumbnailKey, _thumbnailKey))
        return;
    _thumbnailKey = thumbnailKey;

    SSignal *signal = _downloadItem != nil ? [self thumbnailSignalForDownloadItem:_downloadItem] : nil;
    if (signal != nil)
    {
        _genericIconView.hidden = true;
        _extensionLabel.hidden = true;
        _thumbnailView.hidden = false;
        [_thumbnailView setSignal:signal];
        return;
    }

    [_thumbnailView reset];
    _thumbnailView.hidden = true;
    NSString *fileName = _downloadItem.fileName;
    NSString *extension = [[fileName pathExtension] lowercaseString];
    [_genericIconView setStyle:TGSharedMediaFileThumbnailViewStyleRounded colors:[TGSharedMediaController thumbnailColorsForFileName:fileName]];
    _genericIconView.hidden = false;
    _extensionLabel.text = extension.length > 5 ? [extension substringToIndex:5] : extension;
    _extensionLabel.hidden = false;
}

- (NSString *)descriptionText
{
    NSMutableArray *components = [[NSMutableArray alloc] init];
    NSString *sizeText = _downloadItem.size > 0 ? [TGStringUtils stringForFileSize:_downloadItem.size] : nil;
    switch (_downloadItem.state)
    {
        case TGOnegramDownloadStateDownloading:
            if (sizeText != nil)
                [components addObject:[[NSString alloc] initWithFormat:TGLocalized(@"DownloadingStatus"), [TGStringUtils stringForFileSize:(int64_t)(_downloadItem.size * _downloadItem.progress)], sizeText]];
            else
                [components addObject:TGLocalized(@"OnegramDownloads.Downloading")];
            break;
        case TGOnegramDownloadStatePaused:
            [components addObject:TGLocalized(@"OnegramDownloads.Paused")];
            if (sizeText != nil)
                [components addObject:sizeText];
            break;
        case TGOnegramDownloadStateAvailable:
        case TGOnegramDownloadStateMissing:
            if (sizeText != nil)
                [components addObject:sizeText];
            break;
    }
    if (_downloadItem.peerTitle.length != 0)
        [components addObject:_downloadItem.peerTitle];
    if (![_downloadItem isInProgress] && _downloadItem.date != 0)
        [components addObject:[TGDateUtils stringForMessageListDate:_downloadItem.date]];
    return [components componentsJoinedByString:@" • "];
}

- (CGRect)progressFrame
{
    CGRect contentFrame = [self classicIOS6GroupedFrame];
    CGFloat originX = contentFrame.origin.x + TGOnegramDownloadItemTextInset + ([TGPresentation classicThemeStyle] ? 0.0f : self.safeAreaInset.left);
    CGFloat width = MAX(0.0f, CGRectGetMaxX(contentFrame) - originX);
    CGFloat progress = MAX(0.0f, MIN(1.0f, _downloadItem.progress));
    return CGRectMake(originX, self.bounds.size.height - 2.0f, CGFloor(width * progress), 2.0f);
}

- (void)updateStatusAnimated:(bool)animated
{
    UIImage *statusImage = nil;
    switch (_downloadItem.state)
    {
        case TGOnegramDownloadStateDownloading:
            statusImage = self.presentation.images.sharedMediaPauseIcon;
            break;
        case TGOnegramDownloadStatePaused:
        case TGOnegramDownloadStateMissing:
            statusImage = self.presentation.images.sharedMediaDownloadIcon;
            break;
        case TGOnegramDownloadStateAvailable:
            break;
    }
    if (_downloadItem == nil)
        statusImage = nil;
    _statusIconView.image = statusImage;
    _statusIconView.hidden = statusImage == nil;

    bool showProgress = _downloadItem != nil && [_downloadItem isInProgress];
    if (showProgress)
    {
        bool wasHidden = _progressView.hidden;
        _progressView.hidden = false;
        _progressView.alpha = _downloadItem.state == TGOnegramDownloadStatePaused ? 0.4f : 1.0f;
        CGRect progressFrame = [self progressFrame];
        if (animated && !wasHidden)
        {
            [UIView animateWithDuration:0.2 delay:0.0 options:UIViewAnimationOptionCurveLinear | UIViewAnimationOptionBeginFromCurrentState animations:^
            {
                _progressView.frame = progressFrame;
            } completion:nil];
        }
        else
            _progressView.frame = progressFrame;
    }
    else
        _progressView.hidden = true;
}

- (void)setDownloadItem:(TGOnegramDownloadItem *)downloadItem animated:(bool)animated
{
    _downloadItem = downloadItem;
    _titleLabel.text = downloadItem.title;
    _titleLabel.lineBreakMode = downloadItem.fileName.length != 0 && TGStringCompare(downloadItem.fileName, downloadItem.title) ? NSLineBreakByTruncatingMiddle : NSLineBreakByTruncatingTail;
    _descriptionLabel.text = [self descriptionText];
    [self updateThumbnail];
    UIImage *previousStatusImage = _statusIconView.image;
    [self updateStatusAnimated:animated];
    self.accessibilityLabel = [[NSString alloc] initWithFormat:@"%@, %@", _titleLabel.text ?: @"", _descriptionLabel.text ?: @""];
    if (!animated || previousStatusImage != _statusIconView.image)
        [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    bool classic = [TGPresentation classicThemeStyle];
    CGRect contentFrame = [self classicIOS6GroupedFrame];
    CGFloat originX = contentFrame.origin.x + (classic ? 0.0f : self.safeAreaInset.left);
    CGFloat maxX = CGRectGetMaxX(contentFrame) - 12.0f - (classic ? 0.0f : self.safeAreaInset.right);
    CGFloat textX = originX + TGOnegramDownloadItemTextInset;
    CGFloat textWidth = MAX(0.0f, maxX - textX);

    CGRect iconFrame = CGRectMake(originX + 11.0f, CGFloor((self.bounds.size.height - TGOnegramDownloadItemIconSize) / 2.0f), TGOnegramDownloadItemIconSize, TGOnegramDownloadItemIconSize);
    _thumbnailView.frame = iconFrame;
    _genericIconView.frame = iconFrame;
    _extensionLabel.frame = CGRectMake(iconFrame.origin.x + 2.0f, iconFrame.origin.y + 13.0f, iconFrame.size.width - 4.0f, 18.0f);

    CGFloat titleHeight = ceil(OGPlatformFontLineHeight(_titleLabel.font));
    CGFloat detailHeight = ceil(OGPlatformFontLineHeight(_descriptionLabel.font));
    CGFloat top = CGFloor((self.bounds.size.height - titleHeight - detailHeight - 2.0f) / 2.0f);
    CGFloat detailTop = top + titleHeight + 2.0f;
    _titleLabel.frame = CGRectMake(textX, top, textWidth, titleHeight);

    CGFloat descriptionX = textX;
    if (!_statusIconView.hidden)
    {
        CGSize statusSize = _statusIconView.image.size;
        _statusIconView.frame = CGRectMake(textX, detailTop + CGFloor((detailHeight - statusSize.height) / 2.0f), statusSize.width, statusSize.height);
        descriptionX += statusSize.width + 4.0f;
    }
    _descriptionLabel.frame = CGRectMake(descriptionX, detailTop, MAX(0.0f, maxX - descriptionX), detailHeight);

    if (!_progressView.hidden)
    {
        [_progressView.layer removeAllAnimations];
        _progressView.frame = [self progressFrame];
    }
}

@end

@implementation TGOnegramDownloadCollectionItem

- (instancetype)initWithDownloadItem:(TGOnegramDownloadItem *)downloadItem
{
    self = [super init];
    if (self != nil)
    {
        _downloadItem = downloadItem;
        self.highlightable = true;
        self.selectable = true;
        self.deselectAutomatically = true;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGOnegramDownloadCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGOnegramDownloadItemHeight);
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];

    TGOnegramDownloadCollectionItemView *itemView = (TGOnegramDownloadCollectionItemView *)view;
    itemView.item = self;
    [itemView setDownloadItem:_downloadItem animated:false];
}

- (void)unbindView
{
    ((TGOnegramDownloadCollectionItemView *)self.boundView).item = nil;

    [super unbindView];
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (_pressed != nil)
        _pressed(_downloadItem);
}

- (void)setDownloadItem:(TGOnegramDownloadItem *)downloadItem animated:(bool)animated
{
    _downloadItem = downloadItem;
    [(TGOnegramDownloadCollectionItemView *)self.boundView setDownloadItem:downloadItem animated:animated];
}

@end
