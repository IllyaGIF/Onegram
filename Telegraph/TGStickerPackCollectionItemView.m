#import "TGStickerPackCollectionItemView.h"


#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"
#import "TGAnimatedStickerView.h"

#import "TGStickerPackStatusView.h"

#import "TGPresentation.h"

@interface TGStickerPackCollectionItemView ()
{
    UIImageView *_unreadView;
    TGImageView *_imageView;
    UILabel *_emojiLabel;
    TGAnimatedStickerView *_animatedView;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    UIImageView *_reorderingControl;
    UIImageView *_checkView;
    
    TGStickerPackStatusView *_statusView;
    TGActivityIndicatorView *_activityIndicator;
}

@end

@implementation TGStickerPackCollectionItemView


- (void)og_compat_presentImage:(bool)imageVisible emoji:(NSString *)emoji
{
    _imageView.hidden = !imageVisible;
    _emojiLabel.hidden = emoji == nil;
    _emojiLabel.text = emoji;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _imageView = [[TGImageView alloc] init];
        _imageView.contentMode = UIViewContentModeScaleAspectFit;
        [self.editingContentView addSubview:_imageView];
        
        _emojiLabel = [[UILabel alloc] init];
        _emojiLabel.backgroundColor = [UIColor clearColor];
        _emojiLabel.textAlignment = NSTextAlignmentCenter;
        _emojiLabel.font = [UIFont systemFontOfSize:OGInterfaceFontSize(24.0f)];
        _emojiLabel.hidden = true;
        [self.editingContentView addSubview:_emojiLabel];
        
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGBoldSystemFontOfSize(15.0f);
        [self.editingContentView addSubview:_titleLabel];
        
        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.backgroundColor = [UIColor clearColor];
        _subtitleLabel.font = TGSystemFontOfSize(14.0f);
        [self.editingContentView addSubview:_subtitleLabel];
        
        _reorderingControl = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 22.0f, 9.0f)];
        _reorderingControl.alpha = 0.0f;
        [self.contentView addSubview:_reorderingControl];
        
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        self.separatorInset = 60.0f;
#endif
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    _titleLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _subtitleLabel.textColor = presentation.pallete.collectionMenuVariantColor;
    _emojiLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _checkView.image = presentation.images.collectionMenuCheckImage;
    _reorderingControl.image = presentation.images.collectionMenuReorderIcon;
    _unreadView.image = presentation.images.collectionMenuUnreadIcon;
    _activityIndicator.color = presentation.pallete.collectionMenuSpinnerColor;
}

- (void)prepareForReuse
{
    [super prepareForReuse];
    
    [_imageView reset];
    [self og_compat_presentImage:true emoji:nil];
    [_animatedView reset];
    _animatedView.hidden = true;
}

- (void)setSearchStatus:(TGStickerPackItemSearchStatus)searchStatus
{
    bool searching = searchStatus == TGStickerPackItemSearchStatusSearching;
    if (searching && _activityIndicator == nil)
    {
        _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
        _activityIndicator.color = self.presentation.pallete.collectionMenuSpinnerColor;
        _activityIndicator.transform = CGAffineTransformMakeScale(0.85f, 0.85f);
        [self.contentView addSubview:_activityIndicator];
    }
    
    if (searching)
    {
        _activityIndicator.hidden = false;
        [_activityIndicator startAnimating];
    }
    else
    {
        [_activityIndicator stopAnimating];
        _activityIndicator.hidden = true;
    }
    
    if (searchStatus == TGStickerPackItemSearchStatusSearching)
    {
        _titleLabel.text = TGLocalized(@"Channel.Stickers.Searching");
        _subtitleLabel.text = nil;
        _titleLabel.textColor = self.presentation.pallete.collectionMenuTextColor;
        
        [_imageView reset];
    }
    else if (searchStatus == TGStickerPackItemSearchStatusFailed)
    {
        _titleLabel.text = TGLocalized(@"Channel.Stickers.NotFound");
        _titleLabel.textColor = self.presentation.pallete.collectionMenuDestructiveColor;
        _subtitleLabel.text = TGLocalized(@"Channel.Stickers.NotFoundHelp");
        
        [_imageView loadUri:@"embedded-image://" withOptions:@{TGImageViewOptionEmbeddedImage: [UIImage imageNamed:@"StickerPackNotFoundIcon"]}];
    }
    else
    {
        _titleLabel.textColor = self.presentation.pallete.collectionMenuTextColor;
    }
    
    [self setNeedsLayout];
}

- (void)setIsChecked:(bool)isChecked
{
    if (_checkView == nil)
    {
        _checkView = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 14.0f, 11.0f)];
        _checkView.image = self.presentation.images.collectionMenuCheckImage;
        [self addSubview:_checkView];
    }
    _checkView.hidden = !isChecked;
}

+ (NSString *)previewUriForDocument:(TGDocumentMediaAttachment *)documentMedia
{
    NSMutableString *uri = [[NSMutableString alloc] initWithString:@"sticker-preview://?"];
    if (documentMedia.documentId != 0)
    {
        [uri appendFormat:@"documentId=%" PRId64 "", documentMedia.documentId];
        
        TGMediaOriginInfo *originInfo = documentMedia.originInfo ?: [TGMediaOriginInfo mediaOriginInfoForDocumentAttachment:documentMedia];
        if (originInfo != nil)
            [uri appendFormat:@"&origin_info=%@", [originInfo stringRepresentation]];
    }
    else
    {
        [uri appendFormat:@"localDocumentId=%" PRId64 "", documentMedia.localDocumentId];
    }
    [uri appendFormat:@"&accessHash=%" PRId64 "", documentMedia.accessHash];
    [uri appendFormat:@"&datacenterId=%" PRId32 "", (int32_t)documentMedia.datacenterId];
    
    NSString *legacyThumbnailUri = [documentMedia.thumbnailInfo imageUrlForLargestSize:NULL];
    if (legacyThumbnailUri != nil)
        [uri appendFormat:@"&legacyThumbnailUri=%@", [TGStringUtils stringByEscapingForURL:legacyThumbnailUri]];
    [uri appendFormat:@"&fileName=%@&size=%d", [TGStringUtils stringByEscapingForURL:[documentMedia safeFileName]], documentMedia.size];
    NSString *documentMimeType = documentMedia.mimeType;
    if (documentMimeType.length != 0)
        [uri appendFormat:@"&mimeType=%@", [TGStringUtils stringByEscapingForURL:documentMimeType]];
    
    [uri appendFormat:@"&width=68&height=68"];
    [uri appendFormat:@"&highQuality=1"];
    return uri;
}

- (void)setStickerPack:(TGStickerPack *)stickerPack
{
    NSString *title = stickerPack.title;
    if ([stickerPack.packReference isKindOfClass:[TGStickerPackBuiltinReference class]])
        title = TGLocalized(@"StickerPack.BuiltinPackName");
    _titleLabel.text = title;
    
    _subtitleLabel.text = _hidesStickerCount ? nil : [[NSString alloc] initWithFormat:TGLocalized([TGStringUtils integerValueFormat:@"StickerPack.StickerCount_" value:stickerPack.documents.count]), [[NSString alloc] initWithFormat:@"%d", (int)stickerPack.documents.count]];
    
    if (((TGStickerPackIdReference *)stickerPack.packReference).shortName.length == 0) {
        [self setOptionText:TGLocalized(@"StickerSettings.ContextHide")];
    } else {
        [self setOptionText:TGLocalized(@"Common.Delete")];
    }
    [self setIndicatorMode:TGEditableCollectionItemViewIndicatorDelete];
    
    _titleLabel.alpha = 1.0f;
    _subtitleLabel.alpha = _titleLabel.alpha;
    _imageView.alpha = _titleLabel.alpha;
    _animatedView.alpha = _titleLabel.alpha;
    
    if (stickerPack.documents.count != 0)
    {
        TGDocumentMediaAttachment *documentMedia = stickerPack.documents[0];
        NSString *uri = [TGStickerPackCollectionItemView previewUriForDocument:documentMedia];
        
        NSString *alt = @"";
        NSUInteger stickerAt = [(documentMedia.attributes ?: @[]) indexOfObjectPassingTest:^BOOL(id attribute, __unused NSUInteger idx, __unused BOOL *stop)
        {
            return [attribute isKindOfClass:[TGDocumentAttributeSticker class]];
        }];
        if (stickerAt != NSNotFound)
            alt = ((TGDocumentAttributeSticker *)[documentMedia.attributes objectAtIndex:stickerAt]).alt;
        bool animated = [TGAnimatedStickerView isAnimatedStickerDocument:documentMedia];
        bool showAltFallback = !animated && alt.length != 0 && [documentMedia.mimeType isEqualToString:@"video/webm"];
        if (animated)
        {
            [_imageView reset];
            [self og_compat_presentImage:false emoji:nil];
            if (_animatedView == nil)
            {
                _animatedView = [[TGAnimatedStickerView alloc] initWithFrame:_imageView.frame];
                _animatedView.playing = false;
                [self.editingContentView insertSubview:_animatedView aboveSubview:_imageView];
            }
            _animatedView.hidden = false;
            [_animatedView setDocument:documentMedia placeholderUri:uri];
        }
        else if (showAltFallback)
        {
            [_animatedView reset];
            _animatedView.hidden = true;
            [_imageView reset];
            [self og_compat_presentImage:false emoji:alt];
        }
        else
        {
            [_animatedView reset];
            _animatedView.hidden = true;
            [self og_compat_presentImage:true emoji:nil];
            [_imageView loadUri:uri withOptions:@{}];
        }
    }
    
    [self setNeedsLayout];
}

- (void)setUnread:(bool)unread {
    if ((_unreadView != nil) != unread) {
        if (unread) {
            if (_unreadView == nil) {
                _unreadView = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 6.0f, 6.0f)];
                _unreadView.image = self.presentation.images.collectionMenuUnreadIcon;
                [self addSubview:_unreadView];
            }
        } else {
            [_unreadView removeFromSuperview];
            _unreadView = nil;
        }
        [self setNeedsLayout];
    }
}

- (void)setStatus:(TGStickerPackItemStatus)status {
    if (status == TGStickerPackItemStatusNone) {
        [_statusView removeFromSuperview];
        _statusView = nil;
    } else {
        if (_statusView == nil) {
            _statusView = [[TGStickerPackStatusView alloc] init];
            _statusView.presentation = self.presentation;
            __weak TGStickerPackCollectionItemView *weakSelf = self;
            _statusView.install = ^{
                __strong TGStickerPackCollectionItemView *strongSelf = weakSelf;
                if (strongSelf != nil && strongSelf->_addStickerPack) {
                    strongSelf->_addStickerPack();
                }
            };
            [self addSubview:_statusView];
        }
        [_statusView setStatus:status];
    }
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    CGRect bounds = self.bounds;
    
    CGFloat leftInset = (self.showsDeleteIndicator ? 38.0f : 0.0f) + self.safeAreaInset.left;
    CGFloat rightInset = (self.showsDeleteIndicator ? 38.0f : 0.0f) + self.safeAreaInset.right;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
    self.separatorInset = 60.0f + leftInset;
#endif
    
    [super layoutSubviews];
    
    _imageView.frame = CGRectMake(13.0f + leftInset , CGFloor((self.frame.size.height - 34.0f) / 2.0f), 34.0f, 34.0f);
    _emojiLabel.frame = _imageView.frame;
    _animatedView.frame = _imageView.frame;
    _activityIndicator.center = _imageView.center;
    
    CGFloat titleSubtitleSpacing = 2.0f;
    CGFloat titleInset = 0.0f;
    if (_unreadView != nil) {
        titleInset = 11.0f;
    }
    
    CGSize titleSize = [_titleLabel.text sizeWithFont:_titleLabel.font];
    titleSize.width = MIN(self.frame.size.width - leftInset - 60.0f - 8.0f - rightInset - titleInset, titleSize.width);
    CGSize subtitleSize = [_subtitleLabel.text sizeWithFont:_subtitleLabel.font];
    
    CGFloat verticalOrigin = _subtitleLabel.text.length > 0 ? CGFloor((self.frame.size.height - titleSize.height - subtitleSize.height - titleSubtitleSpacing) / 2.0f) : CGFloor((self.frame.size.height - titleSize.height) / 2.0f);
    
    if (_unreadView != nil) {
        titleInset = 11.0f;
        _unreadView.frame = CGRectMake(leftInset + 60.0f + 1.0f, verticalOrigin + 7.0f, 6.0f, 6.0f);
    }
    
    _titleLabel.frame = CGRectMake(leftInset + 60.0f + titleInset, verticalOrigin, titleSize.width, titleSize.height);
    _subtitleLabel.frame = CGRectMake(leftInset + 60.0f, verticalOrigin + 1.0f + titleSize.height + titleSubtitleSpacing, subtitleSize.width, subtitleSize.height);
    
    _reorderingControl.alpha = self.showsDeleteIndicator ? 1.0f : 0.0f;
    _reorderingControl.frame = CGRectMake(self.contentView.frame.size.width - 15.0f - _reorderingControl.frame.size.width - self.safeAreaInset.right, CGFloor((self.contentView.frame.size.height - _reorderingControl.frame.size.height) / 2.0f), _reorderingControl.frame.size.width, _reorderingControl.frame.size.height);
    
    if (_statusView != nil) {
        _statusView.frame = CGRectMake(bounds.size.width - _statusView.frame.size.width - self.safeAreaInset.right, CGFloor((bounds.size.height - _statusView.frame.size.height) / 2.0f), _statusView.frame.size.width, _statusView.frame.size.height);
    }
    
    if (_checkView != nil) {
        CGSize checkSize = _checkView.frame.size;
        _checkView.frame = CGRectMake(bounds.size.width - 15.0f - checkSize.width - self.safeAreaInset.right, 24.0f, checkSize.width, checkSize.height);
    }
}

- (void)deleteAction
{
    if (_deleteStickerPack)
        _deleteStickerPack();
}

@end
