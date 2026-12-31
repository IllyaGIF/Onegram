#import "TGSpoilerThumbnail.h"
#import "TGModenConcersationReplyAssociatedPanel.h"
#import "TGInputPanelOptionsHint.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "TGDatabase.h"
#import "TGStoryMediaAttachment.h"
#import "TGInterfaceAssets.h"
#import "TGTelegraph.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGImageView.h"

#import "TGSharedMediaSignals.h"
#import "TGSharedPhotoSignals.h"
#import "TGSharedVideoSignals.h"
#import "TGSharedMediaUtils.h"

#import "TGReplyHeaderModel.h"
#import "TGReplyHeaderActionModel.h"

#import "TGPresentation.h"
#import "TGPollMediaAttachment.h"
#import "TGStructuredMediaAttachment.h"

@interface TGModenConcersationReplyAssociatedPanel ()
{
    TGMessage *_message;
    
    CGFloat _sendAreaWidth;
    CGFloat _attachmentAreaWidth;
    
    TGModernButton *_closeButton;
    UIView *_wrapperView;
    UIView *_lineView;
    UIColor *_lineColor;
    NSMutableArray *_lineSegmentViews;
    UILabel *_nameLabel;
    UILabel *_contentLabel;
    TGImageView *_imageView;
    UIImageView *_imageIconView;
    
    NSString *_defaultTitle;
    TGMessage *_resolvedAuthorMessage;
    TGMessage *_userResolutionAttemptedMessage;
    id _resolvedAuthor;
    NSString *_resolvedTitle;
    bool _isCondensed;
    NSString *_condensedPrefix;
}

@end

@implementation TGModenConcersationReplyAssociatedPanel

- (NSString *)stickerRepresentation:(TGDocumentMediaAttachment *)fileMedia
{
    __block NSString *stickerRepresentation = @"";
    
    for (id attribute in fileMedia.attributes)
    {
        if ([attribute isKindOfClass:[TGDocumentAttributeSticker class]])
        {
            stickerRepresentation = ((TGDocumentAttributeSticker *)attribute).alt;
            break;
        }
    }
    
    return stickerRepresentation;
}

- (instancetype)initWithMessage:(TGMessage *)message
{
    self = [super init];
    if (self != nil)
    {
        self.backgroundColor = nil;
        self.opaque = false;
        
        UIImage *closeImage = TGImageNamed(@"ReplyPanelClose.png");
        _closeButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, closeImage.size.width, closeImage.size.height)];
        _closeButton.adjustsImageWhenHighlighted = false;
        [_closeButton setBackgroundImage:closeImage forState:UIControlStateNormal];

        _closeButton.extendedEdgeInsets = UIEdgeInsetsMake(16.0f, 16.0f, 16.0f, 16.0f);
        [_closeButton addTarget:self action:@selector(closeButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        _closeButton.tag = -1;
        [self addSubview:_closeButton];
        
        _wrapperView = [[UIView alloc] init];
        [self addSubview:_wrapperView];
        
        UITapGestureRecognizer *gestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
        [_wrapperView addGestureRecognizer:gestureRecognizer];
        
        UIColor *color = UIColorRGB(0x34a5ff);
        _lineColor = color;
        _lineView = [[UIView alloc] init];
        _lineView.backgroundColor = color;
        _lineView.layer.cornerRadius = 1.0f;
        [_wrapperView addSubview:_lineView];
        
        _nameLabel = [[UILabel alloc] init];
        _nameLabel.backgroundColor = nil;
        _nameLabel.opaque = false;
        _nameLabel.font = TGSystemFontOfSize(14.5f);
        
        _contentLabel = [[UILabel alloc] init];
        _contentLabel.backgroundColor = nil;
        _contentLabel.opaque = false;
        _contentLabel.font = TGSystemFontOfSize(14.5f);
        [_wrapperView addSubview:_contentLabel];
        
        [self updateMessage:message];
    }
    return self;
}

- (void)setPallete:(TGConversationAssociatedInputPanelPallete *)pallete
{
    [super setPallete:pallete];
    
    [self setLargeDismissButton:_largeDismissButton];
    _lineColor = pallete.accentColor;
    _lineView.backgroundColor = pallete.accentColor;
    [self updateMessage:_message];
    [self setNeedsLayout];
}

- (void)setLineSegmentCount:(NSUInteger)lineSegmentCount
{
    if (_lineSegmentCount == lineSegmentCount)
        return;
    _lineSegmentCount = lineSegmentCount;
    [self setNeedsLayout];
}

- (void)layoutLineSegments
{
    NSUInteger count = _isCondensed ? 0 : MIN((NSUInteger)4, _lineSegmentCount);
    bool segmented = count > 1;
    _lineView.backgroundColor = segmented ? [UIColor clearColor] : _lineColor;
    if (_lineSegmentViews == nil && segmented)
        _lineSegmentViews = [[NSMutableArray alloc] init];
    while (segmented && _lineSegmentViews.count < count)
    {
        UIView *segmentView = [[UIView alloc] init];
        segmentView.userInteractionEnabled = false;
        segmentView.layer.cornerRadius = 1.0f;
        [_lineView addSubview:segmentView];
        [_lineSegmentViews addObject:segmentView];
    }
    CGFloat spacing = 2.0f;
    CGFloat height = _lineView.bounds.size.height;
    CGFloat segmentHeight = segmented ? MAX(1.0f, (height - spacing * (CGFloat)(count - 1)) / (CGFloat)count) : 0.0f;
    NSUInteger index = 0;
    for (UIView *segmentView in _lineSegmentViews)
    {
        segmentView.hidden = !segmented || index >= count;
        if (!segmentView.hidden)
        {
            segmentView.backgroundColor = _lineColor;
            segmentView.alpha = index == count - 1 ? 1.0f : 0.35f;
            segmentView.frame = CGRectMake(0.0f, (segmentHeight + spacing) * (CGFloat)index, _lineView.bounds.size.width, segmentHeight);
        }
        index++;
    }
}

- (void)scheduleOptionsHint
{
    __weak TGModenConcersationReplyAssociatedPanel *weakSelf = self;
    [TGInputPanelOptionsHint scheduleForKind:TGInputPanelOptionsHintReply present:^bool
    {
        __strong TGModenConcersationReplyAssociatedPanel *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf.window == nil || strongSelf->_isCondensed)
            return false;
        [TGInputPanelOptionsHint fadeLabel:strongSelf->_contentLabel changes:^
        {
            strongSelf->_contentLabel.text = [TGInputPanelOptionsHint textForKind:TGInputPanelOptionsHintReply];
            [strongSelf setNeedsLayout];
            [strongSelf layoutIfNeeded];
        }];
        return true;
    }];
}

- (void)handleTap:(UITapGestureRecognizer *)__unused gestureRecognizer {
    if (self.pressed != nil)
        self.pressed();
}

- (void)setCustomTitle:(NSString *)customTitle {
    _customTitle = customTitle;
    if (customTitle) {
        _nameLabel.text = customTitle;
    } else {
        _nameLabel.text = _defaultTitle;
    }
}

- (void)setLargeDismissButton:(bool)largeDismissButton {
    _largeDismissButton = largeDismissButton;
    
    if (largeDismissButton) {
        UIImage *closeImage = self.pallete.largeCloseIcon;
        _closeButton.frame = CGRectMake(0.0f, 0.0f, closeImage.size.width, closeImage.size.height);
        [_closeButton setBackgroundImage:closeImage forState:UIControlStateNormal];
    } else {
        UIImage *closeImage = self.pallete.closeIcon;
        _closeButton.frame = CGRectMake(0.0f, 0.0f, closeImage.size.width, closeImage.size.height);
        [_closeButton setBackgroundImage:closeImage forState:UIControlStateNormal];
    }
    
    [self setNeedsLayout];
}

- (void)setSingleLineMode:(bool)singleLineMode
{
    if (_isCondensed == singleLineMode)
        return;

    _isCondensed = singleLineMode;
    [self updateMessage:_message];
    [self setNeedsLayout];
}

- (bool)singleLineMode
{
    return _isCondensed;
}

- (void)setSingleLinePrefix:(NSString *)singleLinePrefix
{
    if (_condensedPrefix == singleLinePrefix || [_condensedPrefix isEqualToString:singleLinePrefix])
        return;

    _condensedPrefix = [singleLinePrefix copy];
    [self updateMessage:_message];
}

- (NSString *)singleLinePrefix
{
    return _condensedPrefix;
}

- (NSString *)contentText
{
    return _contentLabel.text;
}

- (void)setFrame:(CGRect)frame
{
    [super setFrame:frame];
    
    self.alpha = frame.size.height >= FLT_EPSILON;
}

- (void)closeButtonPressed
{
    if (_dismiss)
        _dismiss();
}

- (CGFloat)preferredHeight
{
    return _isCondensed ? 28.0f : 41.0f;
}

- (void)setSendAreaWidth:(CGFloat)sendAreaWidth attachmentAreaWidth:(CGFloat)attachmentAreaWidth
{
    _sendAreaWidth = sendAreaWidth;
    _attachmentAreaWidth = attachmentAreaWidth;
}

- (void)setTitleFont:(UIFont *)titleFont {
    _nameLabel.font = titleFont;
    [self setNeedsLayout];
}

- (void)setLineInsets:(UIEdgeInsets)lineInsets {
    _lineInsets = lineInsets;
    [self setNeedsLayout];
}

- (void)setCentersContentVertically:(bool)centersContentVertically
{
    if (_centersContentVertically == centersContentVertically)
        return;
    _centersContentVertically = centersContentVertically;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    [UIView performWithoutAnimation:^
    {
        bool centered = _centersContentVertically && !_isCondensed;
        CGSize boundsSize = CGSizeMake(self.bounds.size.width, centered ? self.bounds.size.height : [self preferredHeight]);
        
        CGFloat attachmentAreaWidth = _attachmentAreaWidth + self.safeAreaInset.left;
        CGFloat sendAreaWidth = _sendAreaWidth + self.safeAreaInset.right;
        
        _wrapperView.frame = CGRectMake(attachmentAreaWidth, 0.0f, boundsSize.width - attachmentAreaWidth - 40.0f - sendAreaWidth, boundsSize.height);

        _nameLabel.hidden = _imageView.hidden = _imageIconView.hidden = _isCondensed;

        if (_isCondensed)
        {
            CGRect closeFrame = _closeButton.frame;
            closeFrame.origin.y = CGFloor((boundsSize.height - CGRectGetHeight(closeFrame)) / 2.0f);
            closeFrame.origin.x = boundsSize.width - CGRectGetWidth(closeFrame) - sendAreaWidth;
            _closeButton.frame = closeFrame;
            CGRect condensedArea = CGRectMake(0.0f, 0.0f, _wrapperView.bounds.size.width, boundsSize.height);
            CGRect textArea = UIEdgeInsetsInsetRect(condensedArea, UIEdgeInsetsMake(0.0f, 12.0f, 0.0f, 4.0f));
            textArea.size.width = MAX(0.0f, textArea.size.width);
            _contentLabel.frame = textArea;
            _lineView.frame = CGRectMake(4.0f, 4.0f, 2.0f, condensedArea.size.height - 8.0f);
            [self layoutLineSegments];
            return;
        }

        CGFloat leftPadding = 0.0f;
        if (_imageView != nil)
        {
            leftPadding += 40.0f;
            _imageView.frame = CGRectMake(12.0f, centered ? CGFloor((boundsSize.height - 35.0f) / 2.0f) : 6.0f, 35.0f, 35.0f);
            
            _imageIconView.frame = CGRectMake(TGRetinaFloor((_imageView.frame.size.width - _imageIconView.frame.size.width) / 2.0f), TGRetinaFloor((_imageView.frame.size.height - _imageIconView.frame.size.height) / 2.0f), _imageIconView.frame.size.width, _imageIconView.frame.size.height);
        }
        
        CGSize nameSize = [_nameLabel.text sizeWithFont:_nameLabel.font];
        nameSize.width = MIN(nameSize.width, boundsSize.width - attachmentAreaWidth - 40.0f - sendAreaWidth - leftPadding);
        
        CGSize contentLabelSize = [_contentLabel.text sizeWithFont:_contentLabel.font];
        contentLabelSize.width = MIN(contentLabelSize.width, boundsSize.width - attachmentAreaWidth - 40.0f - sendAreaWidth - leftPadding);
        
        if (_largeDismissButton) {
            _closeButton.frame = CGRectMake(boundsSize.width - sendAreaWidth - _closeButton.frame.size.width, CGFloor((boundsSize.height - _closeButton.frame.size.height) / 2.0f + (centered ? 0.0f : 4.0f)), _closeButton.frame.size.width, _closeButton.frame.size.height);
        } else {
            _closeButton.frame = CGRectMake(boundsSize.width - sendAreaWidth - _closeButton.frame.size.width - 7.0f, centered ? CGFloor((boundsSize.height - _closeButton.frame.size.height) / 2.0f) : 11.0f, _closeButton.frame.size.width, _closeButton.frame.size.height);
        }

        CGFloat nameTop = 5.0f;
        CGFloat contentTop = 24.0f;
        CGRect lineFrame = CGRectMake(4.0f, 6.0f, 2.0f, boundsSize.height - 6.0f);
        if (centered)
        {
            CGFloat textHeight = contentTop - nameTop + CGCeil(contentLabelSize.height);
            nameTop = CGFloor((boundsSize.height - textHeight) / 2.0f);
            contentTop = nameTop + 19.0f;
            lineFrame = CGRectMake(4.0f, nameTop + 2.0f, 2.0f, textHeight - 4.0f);
        }
        _lineView.frame = CGRectMake(lineFrame.origin.x, lineFrame.origin.y + _lineInsets.top, lineFrame.size.width, lineFrame.size.height - _lineInsets.top - _lineInsets.bottom);
        _nameLabel.frame = CGRectMake(16.0f + leftPadding, nameTop, CGCeil(nameSize.width), CGCeil(nameSize.height));
        _contentLabel.frame = CGRectMake(16.0f + leftPadding, contentTop, CGCeil(contentLabelSize.width), CGCeil(contentLabelSize.height));
        [self layoutLineSegments];
    }];
}

- (TGUser *)resolveUser:(int64_t)userId pendingUserIds:(NSMutableArray *)pendingUserIds
{
    if (![NSThread isMainThread])
        return [TGDatabaseInstance() loadUser:userId];
    TGUser *user = [TGDatabaseInstance() loadCachedUser:userId];
    if (user == nil && userId != 0)
        [pendingUserIds addObject:@(userId)];
    return user;
}

- (void)resolvePendingUserIds:(NSArray *)userIds forMessage:(TGMessage *)message
{
    __weak TGModenConcersationReplyAssociatedPanel *weakSelf = self;
    [TGDatabaseInstance() dispatchOnDatabaseThread:^
    {
        for (NSNumber *userId in userIds)
            [TGDatabaseInstance() loadUser:[userId longLongValue]];
        TGDispatchOnMainThread(^
        {
            __strong TGModenConcersationReplyAssociatedPanel *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_message == message)
            {
                strongSelf->_userResolutionAttemptedMessage = message;
                [strongSelf updateMessage:message];
            }
        });
    } synchronous:false];
}

- (void)updateMessage:(TGMessage *)message {
    _message = message;
    
    [_imageView removeFromSuperview];
    _imageView = nil;
    
    [_imageIconView removeFromSuperview];
    _imageIconView = nil;
    
    _message = message;
    bool isSavedMessages = message.cid == TGTelegraphInstance.clientUserId;
    
    TGConversationAssociatedInputPanelPallete *pallete = self.pallete;
    if (pallete == nil)
        pallete = TGPresentation.current.associatedInputPanelPallete;

    UIColor *color = pallete.accentColor;
    if (color == nil)
        color = TGAccentColor();
    
    NSString *title = @"";
    id author = nil;
    bool authorResolved = message != nil && message == _resolvedAuthorMessage;
    NSMutableArray *pendingUserIds = [[NSMutableArray alloc] init];
    
    if (authorResolved)
    {
        author = _resolvedAuthor;
        title = _resolvedTitle;
    }
    else if (!isSavedMessages)
    {
        if (TGPeerIdIsChannel(message.cid) && TGMessageSortKeySpace(message.sortKey) == TGMessageSpaceImportant) {
            TGConversation *conversation = [TGDatabaseInstance() loadChannels:@[@(message.cid)]][@(message.cid)];
            author = conversation;
            if (conversation != nil) {
                title = conversation.chatTitle;
            }
        } else {
            TGUser *user = [self resolveUser:message.fromUid pendingUserIds:pendingUserIds];
            author = user;
            title = user.displayName;
        }
    }
    else
    {
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            if (attachment.type == TGForwardedMessageMediaAttachmentType)
            {
                int64_t forwardPeerId = ((TGForwardedMessageMediaAttachment *)attachment).forwardPeerId;
                if (TGPeerIdIsChannel(forwardPeerId))
                {
                    TGConversation *conversation = [TGDatabaseInstance() loadChannels:@[@(forwardPeerId)]][@(forwardPeerId)];
                    author = conversation;
                    if (conversation != nil)
                        title = conversation.chatTitle;
                }
                else
                {
                    TGUser *user = [self resolveUser:forwardPeerId pendingUserIds:pendingUserIds];
                    author = user;
                    title = user.displayName;
                }
                
                break;
            }
        }
        
        if (author == nil)
        {
            if (TGPeerIdIsChannel(message.cid) && TGMessageSortKeySpace(message.sortKey) == TGMessageSpaceImportant) {
                TGConversation *conversation = [TGDatabaseInstance() loadChannels:@[@(message.cid)]][@(message.cid)];
                author = conversation;
                if (conversation != nil) {
                    title = conversation.chatTitle;
                }
            } else {
                TGUser *user = [self resolveUser:message.fromUid pendingUserIds:pendingUserIds];
                author = user;
                title = user.displayName;
            }
        }
    }
    if (pendingUserIds.count != 0 && message != _userResolutionAttemptedMessage)
        [self resolvePendingUserIds:pendingUserIds forMessage:message];
    else if (!authorResolved)
    {
        _resolvedAuthorMessage = message;
        _resolvedAuthor = author;
        _resolvedTitle = title;
    }
    _defaultTitle = title;
    
    if (_customTitle != nil) {
        title = _customTitle;
    }
    
    _nameLabel.textColor = color;
    _nameLabel.text = title;
    [_wrapperView addSubview:_nameLabel];
    
    SSignal *imageSignal = nil;
    UIImage *imageIcon = nil;
    NSString *text = message.text;
    UIColor *textColor = pallete.textColor;
    if (textColor == nil)
        textColor = [UIColor blackColor];
    NSLineBreakMode lineBreakMode = NSLineBreakByTruncatingTail;
    
    UIColor *mediaTextColor = pallete.secondaryTextColor;
    if (mediaTextColor == nil)
        mediaTextColor = UIColorRGB(0x8e8e93);
    
    for (TGMediaAttachment *attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
        {
            if (message.caption.length > 0)
                text = message.caption;
            else
                text = TGLocalized(@"Message.Photo");
            textColor = mediaTextColor;
            
            imageSignal = [TGSharedPhotoSignals squarePhotoThumbnail:(TGImageMediaAttachment *)attachment ofSize:CGSizeMake(35.0f, 35.0f) threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:[TGSharedMediaSignals pixelProcessingBlockForRoundCornersOfRadius:[TGReplyHeaderModel thumbnailCornerRadius]] downloadLargeImage:true placeholder:nil];
        }
        else if ([attachment isKindOfClass:[TGVideoMediaAttachment class]])
        {
            TGVideoMediaAttachment *videoAttachment = (TGVideoMediaAttachment *)attachment;
            if (message.caption.length > 0)
                text = message.caption;
            else
                text = videoAttachment.roundMessage ? TGLocalized(@"Message.VideoMessage") : TGLocalized(@"Message.Video");
            CGFloat cornerRadius = videoAttachment.roundMessage ? 17.5f : [TGReplyHeaderModel thumbnailCornerRadius];
            textColor = mediaTextColor;
            
            imageSignal = [TGSharedVideoSignals squareVideoThumbnail:(TGVideoMediaAttachment *)attachment ofSize:CGSizeMake(35.0f, 35.0f) threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:[TGSharedMediaSignals pixelProcessingBlockForRoundCornersOfRadius:cornerRadius]];
        }
        else if ([attachment isKindOfClass:[TGAudioMediaAttachment class]])
        {
            text = TGLocalized(@"Message.Audio");
            textColor = mediaTextColor;
        }
        else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]])
        {
            bool isSticker = false;
            bool isVoice = false;
            bool isMusic = false;
            TGDocumentAttributeAudio *audioAttribute = nil;
            for (id attribute in ((TGDocumentMediaAttachment *)attachment).attributes)
            {
                if ([attribute isKindOfClass:[TGDocumentAttributeSticker class]])
                {
                    isSticker = true;
                    break;
                }
                else if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]]) {
                    audioAttribute = (TGDocumentAttributeAudio *)attribute;
                    isVoice = audioAttribute.isVoice;
                    isMusic = !isVoice;
                }
            }
            
            if (isSticker)
            {
                NSString *stickerRepresentation = [self stickerRepresentation:(TGDocumentMediaAttachment *)attachment];
                if (stickerRepresentation.length != 0)
                    text = [[NSString alloc] initWithFormat:@"%@ %@", stickerRepresentation, TGLocalized(@"Message.Sticker")];
                else
                    text = TGLocalized(@"Message.Sticker");
                textColor = mediaTextColor;
            }
            else if ([(TGDocumentMediaAttachment *)attachment isAnimated]) {
                text = TGLocalized(@"Message.Animation");
                textColor = mediaTextColor;
                
                TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)attachment;
                if (document.thumbnailInfo != nil) {
                    TGImageMediaAttachment *imageMedia = [[TGImageMediaAttachment alloc] init];
                    imageMedia.imageInfo = document.thumbnailInfo;
                    imageSignal = [TGSharedPhotoSignals squarePhotoThumbnail:imageMedia ofSize:CGSizeMake(35.0f, 35.0f) threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:[TGSharedMediaSignals pixelProcessingBlockForRoundCornersOfRadius:[TGReplyHeaderModel thumbnailCornerRadius]] downloadLargeImage:true placeholder:nil];
                }
            }
            else if (isVoice) {
                text = TGLocalized(@"Message.Audio");
                textColor = mediaTextColor;
            }
            else if (isMusic) {
                NSString *title = ((TGDocumentMediaAttachment *)attachment).fileName;
                if (audioAttribute.title.length > 0)
                {
                    title = audioAttribute.title;
                    
                    if (audioAttribute.performer.length > 0)
                        title = [NSString stringWithFormat:@"%@ — %@", audioAttribute.performer, title];
                }
                
                text = title;
                textColor = mediaTextColor;
            }
            else
            {
                text = ((TGDocumentMediaAttachment *)attachment).fileName;
                lineBreakMode = NSLineBreakByTruncatingMiddle;
                textColor = mediaTextColor;
            }
        }
        else if ([attachment isKindOfClass:[TGLocationMediaAttachment class]])
        {
            if (((TGLocationMediaAttachment *)attachment).period > 0)
                text = TGLocalized(@"Message.LiveLocation");
            else
                text = TGLocalized(@"Message.Location");
            textColor = mediaTextColor;
        }
        else if ([attachment isKindOfClass:[TGContactMediaAttachment class]])
        {
            text = TGLocalized(@"Message.Contact");
            textColor = mediaTextColor;
        }
        else if ([attachment isKindOfClass:[TGStoryMediaAttachment class]])
        {
            text = TGLocalized(@"Message.Story");
            textColor = mediaTextColor;
            break;
        }
        else if ([attachment isKindOfClass:[TGStructuredMediaAttachment class]])
        {
            text = [(TGStructuredMediaAttachment *)attachment previewText];
            textColor = mediaTextColor;
        }
        else if ([attachment isKindOfClass:[TGPollMediaAttachment class]])
        {
            text = [(TGPollMediaAttachment *)attachment previewText];
            textColor = mediaTextColor;
        }
        else if ([attachment isKindOfClass:[TGActionMediaAttachment class]])
        {
            text = [TGReplyHeaderActionModel messageTextForActionMedia:(TGActionMediaAttachment *)attachment otherAttachments:message.mediaAttachments author:author];
        }
        else if ([attachment isKindOfClass:[TGGameMediaAttachment class]]) {
            text = ((TGGameMediaAttachment *)attachment).title;
            textColor = mediaTextColor;
            
            TGGameMediaAttachment *gameMedia = (TGGameMediaAttachment *)attachment;
            if (gameMedia.photo != nil) {
                imageSignal = [TGSharedPhotoSignals squarePhotoThumbnail:gameMedia.photo ofSize:CGSizeMake(35.0f, 35.0f) threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:[TGSharedMediaSignals pixelProcessingBlockForRoundCornersOfRadius:[TGReplyHeaderModel thumbnailCornerRadius]] downloadLargeImage:true placeholder:nil];
            } else if (gameMedia.document != nil && gameMedia.document.thumbnailInfo != nil) {
                TGImageMediaAttachment *imageMedia = [[TGImageMediaAttachment alloc] init];
                imageMedia.imageInfo = gameMedia.document.thumbnailInfo;
                imageSignal = [TGSharedPhotoSignals squarePhotoThumbnail:imageMedia ofSize:CGSizeMake(35.0f, 35.0f) threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:[TGSharedMediaSignals pixelProcessingBlockForRoundCornersOfRadius:[TGReplyHeaderModel thumbnailCornerRadius]] downloadLargeImage:true placeholder:nil];
            }
        }
        else if ([attachment isKindOfClass:[TGInvoiceMediaAttachment class]]) {
            text = ((TGInvoiceMediaAttachment *)attachment).title;
            textColor = mediaTextColor;
        }
    }
    
    if ([message hasSelfDestructMedia]) {
        imageSignal = nil;
    }
    
    if (_isCondensed)
        imageSignal = nil;
    
    if (imageSignal != nil && [TGSpoilerThumbnail coversMessage:message])
        imageSignal = [TGSpoilerThumbnail coveredThumbnailSignal:imageSignal size:CGSizeMake(35.0f, 35.0f) cornerRadius:[TGReplyHeaderModel thumbnailCornerRadius]];

    if (imageSignal != nil)
    {
        _imageView = [[TGImageView alloc] init];
        [_wrapperView addSubview:_imageView];
        
        [_imageView setSignal:imageSignal];
        
        if (imageIcon != nil)
        {
            _imageIconView = [[UIImageView alloc] initWithImage:imageIcon];
            [_imageView addSubview:_imageIconView];
        }
    }
    
    NSString *flattened = [(text ?: @"") stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    bool prefixed = _isCondensed && _condensedPrefix.length != 0;
    _contentLabel.text = prefixed ? [NSString stringWithFormat:@"%@ · %@", _condensedPrefix, flattened] : flattened;
    _contentLabel.textColor = textColor;
    _contentLabel.lineBreakMode = lineBreakMode;
    _contentLabel.numberOfLines = 1;
}

@end
