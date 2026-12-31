/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGAudioMessageViewModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGModernViewContext.h"
#import "TGTelegraphConversationMessageAssetsSource.h"
#import "TGModernConversationItem.h"
#import "TGTextMessageBackgroundViewModel.h"
#import "TGModernLabelViewModel.h"
#import "TGModernFlatteningViewModel.h"
#import "TGModernDateViewModel.h"
#import "TGModernColorViewModel.h"
#import "TGAudioSliderViewModel.h"
#import "TGModernTextViewModel.h"
#import "TGModernImageViewModel.h"

#import "TGAudioSliderView.h"
#import "TGModernViewInlineMediaContext.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDoubleTapGestureRecognizer.h"

#import "TGReplyHeaderModel.h"

#import "TGAudioWaveformSignal.h"

#import "TGPreparedLocalDocumentMessage.h"

#import "TGTelegraph.h"

#import "TGMusicPlayer.h"

#import "TGDocumentMessageIconModel.h"
#import "TGMessageImageView.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "TGDocumentMessageIconView.h"

#import "TGReusableLabel.h"

#import "TGAudioMediaAttachment+Telegraph.h"

#import "TGPresentation.h"
#import "TGGlossyMessagesStyle.h"
#import "TGMessagesStyle.h"
#import "TGVoiceTranscription.h"
#import "../OnegramUI/Core/OGConversationAppearance.h"

typedef enum {
    TGAudioMessageButtonPlay = 0,
    TGAudioMessageButtonPause = 1,
    TGAudioMessageButtonDownload = 2,
    TGAudioMessageButtonCancel = 3
} TGAudioMessageButtonType;

@interface TGAudioMessageViewModel () <TGModernViewInlineMediaContextDelegate, TGAudioSliderViewDelegate, TGMessageImageViewDelegate>
{
    bool _progressVisible;
    bool _mediaIsAvailable;
    float _progress;
    
    int32_t _duration;
    int32_t _size;
    NSString *_fileType;
    
    CGPoint _boundOffset;
    
    TGModernTextViewModel *_textModel;
    TGDocumentMessageIconModel *_iconModel;
    
    TGAudioSliderViewModel *_sliderModel;
    
    CGFloat _headerHeight;
    
    TGMusicPlayerStatus *_status;
    
    bool _updatedWaveform;
    TGAudioMediaAttachment *_audioMedia;
    TGDocumentMediaAttachment *_documentMedia;
    
    id<SDisposable> _playingAudioMessageIdDisposable;
    
    bool _isSecret;
    bool _wasPausedBeforeScrubbing;
    
    TGModernImageViewModel *_viewOnceBadgeModel;
    TGModernImageViewModel *_transcribeModel;
    int64_t _transcriptionPeerId;
    int _transcribeButtonState;
    CGFloat _messagesWaveformWidth;
}

@end

static CTFontRef textFontForSize(CGFloat size)
{
    static CTFontRef font = NULL;
    static int cachedSize = 0;
    
    if ((int)size != cachedSize || font == NULL)
    {
        font = TGCoreTextSystemFontOfSize(size);
        cachedSize = (int)size;
    }
    
    return font;
}

static UIImage *TGAudioMessageViewOnceBadgeImage(UIColor *color)
{
    const CGFloat size = 16.0f;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    
    CGRect rect = CGRectMake(0.0f, 0.0f, size, size);
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextFillEllipseInRect(context, rect);
    
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillEllipseInRect(context, CGRectInset(rect, 1.0f, 1.0f));
    
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    UIFont *font = TGBoldSystemFontOfSize(10.0f);
    NSString *label = @"1";
    CGSize labelSize = OGPlatformSingleLineTextSize(label, font);
    OGPlatformDrawSingleLineText(label, font, CGPointMake(floor((size - labelSize.width) / 2.0f), floor((size - labelSize.height) / 2.0f)));
    
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static const CGFloat TGAudioMessageTranscribeButtonWidth = 30.0f;
static const CGFloat TGAudioMessageTranscribeButtonHeight = 22.0f;
static const CGFloat TGAudioMessageTranscribeButtonSpacing = 6.0f;

static UIImage *TGAudioMessageTranscribeButtonImage(UIColor *color, int state)
{
    CGSize size = CGSizeMake(TGAudioMessageTranscribeButtonWidth, TGAudioMessageTranscribeButtonHeight);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();

    [[color colorWithAlphaComponent:0.16f] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0f, 0.0f, size.width, size.height) cornerRadius:7.0f] fill];

    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    if (state == 1)
    {
        for (int i = 0; i < 3; i++)
            CGContextFillEllipseInRect(context, CGRectMake(7.5f + i * 6.0f, 9.5f, 3.0f, 3.0f));
    }
    else if (state == 2)
    {
        CGContextSetLineWidth(context, 1.7f);
        CGContextSetLineCap(context, kCGLineCapRound);
        CGContextSetLineJoin(context, kCGLineJoinRound);
        CGContextMoveToPoint(context, 10.0f, 13.5f);
        CGContextAddLineToPoint(context, 15.0f, 8.5f);
        CGContextAddLineToPoint(context, 20.0f, 13.5f);
        CGContextStrokePath(context);
    }
    else
    {
        UIFont *font = TGBoldSystemFontOfSize(12.0f);
        NSString *label = @"Aa";
        CGSize labelSize = OGPlatformSingleLineTextSize(label, font);
        OGPlatformDrawSingleLineText(label, font, CGPointMake(floor((size.width - labelSize.width) / 2.0f), floor((size.height - labelSize.height) / 2.0f)));
    }

    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@implementation TGAudioMessageViewModel

- (NSString *)displayTextForMessage:(TGMessage *)message
{
    NSString *transcription = _transcribeModel != nil ? [TGVoiceTranscription displayTextForMessageId:message.mid peerId:message.cid] : nil;
    if (transcription.length == 0)
        return message.caption;
    if (message.caption.length == 0)
        return transcription;
    return [[NSString alloc] initWithFormat:@"%@\n\n%@", message.caption, transcription];
}

- (void)updateTranscribeButton:(bool)force
{
    if (_transcribeModel == nil)
        return;
    TGVoiceTranscriptionEntry *entry = [TGVoiceTranscription entryForMessageId:_mid peerId:_transcriptionPeerId];
    int state = 0;
    if (entry != nil && entry.expanded)
        state = entry.state == TGVoiceTranscriptionStateLoading ? 1 : 2;
    if (!force && state == _transcribeButtonState)
        return;
    _transcribeButtonState = state;
    UIImage *image = TGAudioMessageTranscribeButtonImage(_incomingAppearance ? _context.presentation.pallete.chatIncomingAccentColor : _context.presentation.pallete.chatOutgoingAccentColor, state);
    _transcribeModel.image = image;
    UIImageView *buttonView = (UIImageView *)[_transcribeModel boundView];
    if (buttonView != nil)
        buttonView.image = image;
}

- (bool)_transcribeButtonContainsPoint:(CGPoint)point
{
    if (_transcribeModel == nil)
        return false;
    CGPoint contentOrigin = _contentModel.frame.origin;
    return CGRectContainsPoint(CGRectInset(CGRectOffset(_transcribeModel.frame, -contentOrigin.x, -contentOrigin.y), -8.0f, -10.0f), point);
}

- (instancetype)initWithMessage:(TGMessage *)message duration:(int32_t)duration size:(int32_t)size fileType:(NSString *)fileType authorPeer:(id)authorPeer viaUser:(TGUser *)viaUser context:(TGModernViewContext *)context
{
    self = [super initWithMessage:message authorPeer:authorPeer viaUser:viaUser context:context];
    if (self != nil)
    {
        _backgroundModel.voiceMessage = true;
        for (id attachment in message.mediaAttachments) {
            if ([attachment isKindOfClass:[TGAudioMediaAttachment class]]) {
                _audioMedia = attachment;
                break;
            } else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]]) {
                _documentMedia = attachment;
                break;
            }
        }
        
        _authorPeerId = message.fromUid;
        
        _iconModel = [[TGDocumentMessageIconModel alloc] init];
        _iconModel.presentation = context.presentation;
        _iconModel.skipDrawInContext = true;
        CGFloat buttonDiameter = [TGPresentation brandedIOS6Style] ? [TGPresentation brandedIOS6ConversationAppearance].voiceButtonFrame.size.width : ([TGPresentation messagesStyle] ? [TGMessagesStyle audioButtonDiameter] : 37.0f);
        _iconModel.frame = CGRectMake(0.0f, 0.0f, buttonDiameter, buttonDiameter);
        _iconModel.incoming = _incomingAppearance;
        _iconModel.diameter = buttonDiameter;
        [self addSubmodel:_iconModel];
        
        if ([message isViewOnceMedia])
        {
            UIColor *outgoingBadgeColor = [TGPresentation messagesStyle] ? context.presentation.pallete.chatOutgoingBubbleColor : context.presentation.pallete.chatOutgoingAccentColor;
            _viewOnceBadgeModel = [[TGModernImageViewModel alloc] initWithImage:TGAudioMessageViewOnceBadgeImage(_incomingAppearance ? context.presentation.pallete.chatIncomingAccentColor : outgoingBadgeColor)];
            _viewOnceBadgeModel.frame = CGRectMake(0.0f, 0.0f, 16.0f, 16.0f);
            [self addSubmodel:_viewOnceBadgeModel];
        }
        
        _transcriptionPeerId = message.cid;
        if (![message isViewOnceMedia] && [TGVoiceTranscription isAvailableForMessageId:message.mid peerId:message.cid])
        {
            _transcribeModel = [[TGModernImageViewModel alloc] initWithImage:nil];
            _transcribeModel.frame = CGRectMake(0.0f, 0.0f, TGAudioMessageTranscribeButtonWidth, TGAudioMessageTranscribeButtonHeight);
            [self addSubmodel:_transcribeModel];
            [self updateTranscribeButton:true];
        }

        _textModel = [[TGModernTextViewModel alloc] initWithText:[self displayTextForMessage:message] font:textFontForSize(TGGetMessageViewModelLayoutConstants()->textFontSize)];
        _textModel.underlineAllLinks = _incomingAppearance ? _context.presentation.pallete.underlineAllIncomingLinks : _context.presentation.pallete.underlineAllOutgoingLinks;
        _textModel.textCheckingResults = message.textCheckingResults;
        _textModel.textColor = _incomingAppearance ? _context.presentation.pallete.chatIncomingTextColor : _context.presentation.pallete.chatOutgoingTextColor;
        _textModel.linkColor = _incomingAppearance ? _context.presentation.pallete.chatIncomingLinkColor : _context.presentation.pallete.chatOutgoingLinkColor;
        if ([TGPresentation glossyMessagesStyle])
        {
            _textModel.shadowColor = [TGGlossyMessagesStyle balloonTextShadowColorOutgoing:!_incomingAppearance];
            _textModel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        }
        if (message.isBroadcast)
            _textModel.additionalTrailingWidth += 10.0f;
        [_contentModel addSubmodel:_textModel];

        _duration = duration;
        _size = size;
        _fileType = fileType;
        
        _sliderModel = [[TGAudioSliderViewModel alloc] init];
        _sliderModel.presentation = context.presentation;
        if (_audioMedia != nil) {
            _sliderModel.audioId = _audioMedia.audioId;
            _sliderModel.localAudioId = _audioMedia.localAudioId;
        } else if (_documentMedia != nil) {
            _sliderModel.audioId = _documentMedia.documentId;
            _sliderModel.localAudioId = _documentMedia.localDocumentId;
        }
        _sliderModel.incoming = _incomingAppearance;
        _sliderModel.duration = _duration;
        [self addSubmodel:_sliderModel];
        
        [self updateButtonText:false];
        
        _isSecret = TGPeerIdIsSecretChat(message.cid);
        bool listenedStatus = true;
        if (_isSecret) {
            listenedStatus = [_context isSecretMessageViewed:message.mid];
        } else {
            listenedStatus = !_context.viewStatusEnabled || message.contentProperties[@"contentsRead"] != nil;
        }
        _sliderModel.listenedStatus = listenedStatus;
        
        [self updateWaveform];
    }
    return self;
}

- (void)updateButtonText:(bool)animated
{
    if (_progressVisible)
    {
        _sliderModel.manualPositionAdjustmentEnabled = false;
    }
    else
    {
        _sliderModel.viewUserInteractionDisabled = _status == nil;
        
        [_sliderModel setStatus:_status];
        
        _sliderModel.manualPositionAdjustmentEnabled = _status != nil;
    }
    
    if (_progressVisible)
    {
        [_iconModel setOverlayType:TGMessageImageViewOverlayProgress animated:false];
        [_iconModel setProgress:_progress animated:animated];
    }
    else if (!_mediaIsAvailable)
    {
        [_iconModel setOverlayType:TGMessageImageViewOverlayDownload animated:false];
        [_iconModel setProgress:0.0f animated:false];
    }
    else
    {
        [_iconModel setOverlayType:!(_status == nil || _status.paused) ? TGMessageImageViewOverlayPauseMedia : TGMessageImageViewOverlayPlayMedia animated:animated];
    }
}

- (void)updateMessage:(TGMessage *)message viewStorage:(TGModernViewStorage *)viewStorage sizeUpdated:(bool *)sizeUpdated
{
    [super updateMessage:message viewStorage:viewStorage sizeUpdated:sizeUpdated];
    
    [self updateButtonText:false];
    
    bool listenedStatus = true;
    if (TGPeerIdIsSecretChat(message.cid)) {
        listenedStatus = [_context isSecretMessageViewed:message.mid];
    } else {
        listenedStatus = !_context.viewStatusEnabled || message.contentProperties[@"contentsRead"] != nil;
    }
    _sliderModel.listenedStatus = listenedStatus;
    
    for (id attachment in message.mediaAttachments) {
        if ([attachment isKindOfClass:[TGAudioMediaAttachment class]]) {
            _audioMedia = attachment;
            break;
        } else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]]) {
            _documentMedia = attachment;
            break;
        }
    }
    
    [self updateTranscribeButton:false];
    NSString *displayText = [self displayTextForMessage:message];
    if (!TGStringCompare(_textModel.text, displayText)) {
        _textModel.text = displayText;
        _textModel.textCheckingResults = message.textCheckingResults;
        if (sizeUpdated != NULL)
           *sizeUpdated = true;
    }
    
    [self updateWaveform];
}

- (void)updateMessageAttributes
{
    [super updateMessageAttributes];
    
    if (_isSecret)
    {
        bool isMessageViewed = [_context isSecretMessageViewed:_mid];
        _sliderModel.listenedStatus = isMessageViewed;
    }
}

- (void)updateMediaAvailability:(bool)mediaIsAvailable viewStorage:(TGModernViewStorage *)__unused viewStorage delayDisplay:(bool)delayDisplay
{
    [super updateMediaAvailability:mediaIsAvailable viewStorage:viewStorage delayDisplay:delayDisplay];
    
    _mediaIsAvailable = mediaIsAvailable;
    
    [self updateButtonText:false];
    
    [self updateWaveform];
}
        
- (void)updateProgress:(bool)progressVisible progress:(float)progress viewStorage:(TGModernViewStorage *)viewStorage animated:(bool)animated
{
    bool progressWasVisible = _progressVisible;
    float previousProgress = _progress;
    
    [super updateProgress:progressVisible progress:progress viewStorage:viewStorage animated:animated];
    
    _progressVisible = progressVisible;
    _progress = progress;
    
    [self updateButtonText:((progressWasVisible && !_progressVisible) || (_progressVisible && ABS(_progress - previousProgress) > FLT_EPSILON)) && animated];
}

- (void)bindSpecialViewsToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage atItemPosition:(CGPoint)itemPosition
{
    _boundOffset = itemPosition;
    
    [super bindSpecialViewsToContainer:container viewStorage:viewStorage atItemPosition:itemPosition];
    
    [_iconModel bindViewToContainer:container viewStorage:viewStorage];
    [_iconModel boundView].frame = CGRectOffset([_iconModel boundView].frame, itemPosition.x, itemPosition.y);
    ((TGDocumentMessageIconView *)[_iconModel boundView]).delegate = self;
    
    [_sliderModel bindViewToContainer:container viewStorage:viewStorage];
    [_sliderModel boundView].frame = CGRectOffset([_sliderModel boundView].frame, itemPosition.x, itemPosition.y);

    [self subscribeStatus];
}

- (void)subscribeStatus {
    [_playingAudioMessageIdDisposable dispose];
    if (_context.playingAudioMessageStatus != nil)
    {
        TGMessageViewModelReference *messageLifetimeReference1 = [self lifetimeReference];
        _playingAudioMessageIdDisposable = [_context.playingAudioMessageStatus startWithNext:^(TGMusicPlayerStatus *status)
        {
            [messageLifetimeReference1 withValue:^(void *value)
            {
                __strong TGAudioMessageViewModel *strongSelf = (__bridge TGAudioMessageViewModel *)value;
                if (strongSelf != nil)
                {
                    if (status != nil && [(NSNumber *)status.item.key intValue] == strongSelf->_mid) {
                        strongSelf->_status = status;
                    } else {
                        strongSelf->_status = nil;
                    }
                    [strongSelf updateButtonText:false];
                }
            }];
        }];
    }
}

- (void)bindViewToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage
{
    _boundOffset = CGPointZero;
    
    [self updateInlineMediaContext];
    
    [self updateEditingState:nil viewStorage:nil animationDelay:-1.0];
    
    [super bindViewToContainer:container viewStorage:viewStorage];
    
    ((TGDocumentMessageIconView *)[_iconModel boundView]).delegate = self;
    
    ((TGAudioSliderView *)[_sliderModel boundView]).delegate = self;
    
    [self subscribeStatus];
}

- (void)unbindView:(TGModernViewStorage *)viewStorage
{
    UIView *iconView = [_iconModel boundView];
    ((TGDocumentMessageIconView *)iconView).delegate = nil;
    
    ((TGAudioSliderView *)[_sliderModel boundView]).delegate = nil;

    [super unbindView:viewStorage];
    
    [_playingAudioMessageIdDisposable dispose];
    _playingAudioMessageIdDisposable = nil;
}

- (void)activateMedia
{
    if (_mediaIsAvailable)
    {
        if (_status != nil && !_status.paused)
        {
            if (_context.pauseAudioMessage)
                _context.pauseAudioMessage();
        }
        else if (_status != nil && _status.paused)
        {
            if (_context.resumeAudioMessage)
                _context.resumeAudioMessage();
        }
        else
        {
            if (_context.playAudioMessageId)
                _context.playAudioMessageId(_mid);
        }
    }
    else
        [_context.companionHandle requestAction:@"mediaDownloadRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
}

- (void)cancelMediaDownload
{
    [_context.companionHandle requestAction:@"mediaProgressCancelRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
}

- (void)messageImageViewActionButtonPressed:(TGMessageImageView *)messageImageView withAction:(TGMessageImageViewActionType)action
{
    if (messageImageView == [_iconModel boundView])
    {
        if (action == TGMessageImageViewActionCancelDownload)
            [self cancelMediaDownload];
        else
            [self activateMedia];
    }
}

- (CGFloat)messagesRowTopForHeaderHeight:(CGFloat)headerHeight
{
    return headerHeight > FLT_EPSILON ? headerHeight + 6.0f : 0.0f;
}

- (void)layoutContentForHeaderHeight:(CGFloat)headerHeight
{
    _headerHeight = headerHeight;
    
    if (_textModel.text.length != 0 && ![_textModel.text isEqualToString:@" "]) {
        CGRect textFrame = _textModel.frame;
        
        CGFloat textInset = [TGPresentation brandedIOS6Style] ? CGRectGetMaxY([TGPresentation brandedIOS6ConversationAppearance].voiceWaveformFrame) + 2.0f : 48.0f;
        textFrame.origin = CGPointMake(1, textInset + headerHeight);
        if ([TGPresentation messagesStyle])
            textFrame.origin.y = [self messagesRowTopForHeaderHeight:headerHeight] + [TGMessagesStyle minimumBubbleHeight] - 12.0f + TGGetMessageViewModelLayoutConstants()->textBubbleTextOffsetTop + [TGMessagesStyle textTopOffsetForFont:_textModel.font outgoing:!_incomingAppearance];
        _textModel.frame = textFrame;
        headerHeight += textFrame.size.height;
    } else {
        _textModel.frame = CGRectZero;
    }
}

- (CGSize)contentSizeForContainerSize:(CGSize)__unused containerSize needsContentsUpdate:(bool *)__unused needsContentsUpdate infoWidth:(CGFloat)infoWidth
{
    CGSize textSize = CGSizeZero;
    bool messagesStyle = [TGPresentation messagesStyle];
    if (messagesStyle)
        _textModel.additionalLineSpacing = [TGMessagesStyle textAdditionalLineSpacingForFont:_textModel.font];
    
    int layoutFlags = TGReusableLabelLayoutMultiline | TGReusableLabelLayoutHighlightLinks;
    
    if (_context.commandsEnabled)
        layoutFlags |= TGReusableLabelLayoutHighlightCommands;
    
    bool updateContents = [_textModel layoutNeedsUpdatingForContainerSize:containerSize additionalTrailingWidth:infoWidth layoutFlags:layoutFlags];
    _textModel.layoutFlags = layoutFlags;
    _textModel.additionalTrailingWidth = infoWidth;
    if (updateContents)
        [_textModel layoutForContainerSize:containerSize];
    
    if (needsContentsUpdate != NULL && updateContents)
       *needsContentsUpdate = updateContents;

    if (messagesStyle)
    {
        CGFloat occupiedWidth = 28.0f + [TGMessagesStyle audioTimeWidthForDuration:_duration];
        if (_transcribeModel != nil)
            occupiedWidth += TGAudioMessageTranscribeButtonWidth + [TGMessagesStyle audioTrailingInset];
        _messagesWaveformWidth = [TGMessagesStyle audioWaveformWidthForDuration:_duration maximumWidth:containerSize.width - occupiedWidth];
        
        bool hasHeader = _authorNameModel != nil || _viaUserModel != nil || _forwardedHeaderModel != nil || _replyHeaderModel != nil;
        CGSize size = CGSizeMake(occupiedWidth + _messagesWaveformWidth, [TGMessagesStyle minimumBubbleHeight] - 12.0f + (hasHeader ? 6.0f : 0.0f));
        if (_textModel.text.length != 0 && ![_textModel.text isEqualToString:@" "])
        {
            size.width = MAX(size.width, _textModel.frame.size.width);
            size.height += 6.0f + [TGMessagesStyle textBottomForLayoutHeight:_textModel.frame.size.height font:_textModel.font outgoing:!_incomingAppearance];
        }
        else if (infoWidth > FLT_EPSILON)
            size.height += TGMessageFontMetric(14.0f);
        return size;
    }
    
    if ([TGPresentation brandedIOS6Style])
    {
        OGConversationAppearance *appearance = [TGPresentation brandedIOS6ConversationAppearance];
        CGFloat voiceWidth = appearance.voiceBubbleBodySize.width - appearance.bubbleContentPadding.left - appearance.bubbleTimeTrailingInset;
        CGFloat voiceHeight = appearance.voiceBubbleBodySize.height - appearance.bubbleContentPadding.top - appearance.bubbleContentPadding.bottom;
        if (_transcribeModel != nil)
            voiceWidth += TGAudioMessageTranscribeButtonWidth + TGAudioMessageTranscribeButtonSpacing;
        if (_textModel.text.length != 0 && ![_textModel.text isEqualToString:@" "])
        {
            textSize = _textModel.frame.size;
            voiceWidth = MAX(voiceWidth, textSize.width);
            voiceHeight += textSize.height + 10.0f;
        }
        return CGSizeMake(voiceWidth, voiceHeight);
    }
    
    CGFloat width = MAX(160, MIN(205, _duration * 30));
    
    CGFloat minVoiceLength = 2.0f;
    CGFloat maxVoiceLength = 50.0f;
    CGFloat maxVoiceWidth = 205.0f;
    CGFloat minVoiceWidth = 124.0f;
    
    CGFloat calcDuration = MAX(minVoiceLength, MIN(maxVoiceLength, _duration));


    width = minVoiceWidth + (maxVoiceWidth - minVoiceWidth) * (calcDuration - minVoiceLength) / (maxVoiceLength - minVoiceLength);
    width = CGFloor(width);
    if (_transcribeModel != nil)
        width += TGAudioMessageTranscribeButtonWidth + TGAudioMessageTranscribeButtonSpacing;
    
    CGFloat height = 50.0f;
    
    if (_textModel.text.length != 0 && ![_textModel.text isEqualToString:@" "]) {
        textSize = _textModel.frame.size;
        width = MAX(width, CGCeil(textSize.width));
        textSize.height += 10.0f + [self timeRowSpacingForTextModel:_textModel];
        if (infoWidth < FLT_EPSILON) {
            height -= 10.0f;
        }
    } else {
        height += (infoWidth > (width - 60.0f) ? 12.0f : 0.0f);
        if (infoWidth < FLT_EPSILON) {
            height -= 2.0f;
        }
    }
        
    return CGSizeMake(width, height + textSize.height);
}

- (void)layoutForContainerSize:(CGSize)containerSize
{
    [super layoutForContainerSize:containerSize];
    
    if ([TGPresentation brandedIOS6Style])
    {
        OGConversationAppearance *appearance = [TGPresentation brandedIOS6ConversationAppearance];
        UIEdgeInsets bubbleInsets = [TGPresentation brandedIOS6BubbleImageInsetsOutgoing:!_incomingAppearance];
        CGPoint bodyOrigin = CGPointMake(_backgroundModel.frame.origin.x + bubbleInsets.left, _backgroundModel.frame.origin.y + bubbleInsets.top + _headerHeight);
        _iconModel.diameter = appearance.voiceButtonFrame.size.width;
        _iconModel.frame = CGRectOffset(appearance.voiceButtonFrame, bodyOrigin.x, bodyOrigin.y);
        CGRect sliderFrame = CGRectOffset(appearance.voiceWaveformFrame, bodyOrigin.x, bodyOrigin.y);
        sliderFrame.size.width = CGRectGetMaxX(appearance.voiceDurationFrame) - appearance.voiceWaveformFrame.origin.x;
        _sliderModel.frame = sliderFrame;
        if (_transcribeModel != nil)
            _transcribeModel.frame = CGRectMake(CGRectGetMaxX(sliderFrame) + TGAudioMessageTranscribeButtonSpacing, CGFloor(CGRectGetMidY(_iconModel.frame) - TGAudioMessageTranscribeButtonHeight / 2.0f), TGAudioMessageTranscribeButtonWidth, TGAudioMessageTranscribeButtonHeight);
        _dateModel.textColor = UIColorRGB(0x595959);
    }
    else if ([TGPresentation messagesStyle])
    {
        CGFloat diameter = [TGMessagesStyle audioButtonDiameter];
        CGFloat inset = [TGMessagesStyle audioButtonInset];
        CGFloat spacing = [TGMessagesStyle audioItemSpacing];
        CGFloat bodyX = _backgroundModel.frame.origin.x + (_incomingAppearance ? [TGMessagesStyle bubbleTailWidth] : 0.0f);
        CGFloat rowY = _backgroundModel.frame.origin.y + [self messagesRowTopForHeaderHeight:_headerHeight];
        _iconModel.diameter = diameter;
        _iconModel.frame = CGRectMake(bodyX + inset, rowY + inset, diameter, diameter);
        CGRect sliderFrame = CGRectMake(CGRectGetMaxX(_iconModel.frame) + spacing, rowY + inset, _messagesWaveformWidth + spacing + [TGMessagesStyle audioTimeWidthForDuration:_duration], diameter);
        _sliderModel.frame = sliderFrame;
        if (_transcribeModel != nil)
            _transcribeModel.frame = CGRectMake(CGRectGetMaxX(sliderFrame) + [TGMessagesStyle audioTrailingInset], CGFloor(CGRectGetMidY(sliderFrame) - TGAudioMessageTranscribeButtonHeight / 2.0f), TGAudioMessageTranscribeButtonWidth, TGAudioMessageTranscribeButtonHeight);
    }
    else
    {
        _iconModel.diameter = 37.0f;
        _iconModel.frame = CGRectMake(_backgroundModel.frame.origin.x + (_incomingAppearance ? 14.0f : 9.0f), _headerHeight + _backgroundModel.frame.origin.y + 12.0f, 37.0f, 37.0f);
        CGFloat trackOriginX = CGRectGetMaxX(_iconModel.frame) + 5.0f;
        CGRect sliderFrame = CGRectMake(trackOriginX, _iconModel.frame.origin.y - 3.0f, CGRectGetMaxX(_backgroundModel.frame) - trackOriginX - 13.0f + (_incomingAppearance ? 5.0f : 0.0f), 14.0f);
        if (_transcribeModel != nil)
        {
            sliderFrame.size.width -= TGAudioMessageTranscribeButtonWidth + TGAudioMessageTranscribeButtonSpacing;
            _transcribeModel.frame = CGRectMake(CGRectGetMaxX(sliderFrame) + TGAudioMessageTranscribeButtonSpacing, CGFloor(CGRectGetMidY(_iconModel.frame) - TGAudioMessageTranscribeButtonHeight / 2.0f), TGAudioMessageTranscribeButtonWidth, TGAudioMessageTranscribeButtonHeight);
        }
        _sliderModel.frame = sliderFrame;
    }
    
    if (_viewOnceBadgeModel != nil)
        _viewOnceBadgeModel.frame = CGRectMake(CGRectGetMaxX(_iconModel.frame) - ([TGPresentation messagesStyle] ? 10.0f : 13.0f), CGRectGetMaxY(_iconModel.frame) - 13.0f, 16.0f, 16.0f);
}

- (void)audioSliderView:(TGAudioSliderView *)__unused audioSliderView didUpdateProgress:(CGFloat)progress
{
    _iconModel.playbackProgress = progress;
}

- (void)audioSliderViewDidBeginPositionAdjustment:(TGAudioSliderView *)__unused audioSliderView
{
    _wasPausedBeforeScrubbing = false;
    if (_status != nil) {
        _wasPausedBeforeScrubbing  = _status.paused;
        [TGTelegraphInstance.musicPlayer controlPause];
    }
}

- (void)audioSliderViewDidEndPositionAdjustment:(TGAudioSliderView *)__unused audioSliderView atPosition:(CGFloat)position smallChange:(bool)smallChange
{
    if (_status != nil) {
        if (smallChange && !_wasPausedBeforeScrubbing) {
            [TGTelegraphInstance.musicPlayer controlPause];
        } else {
            [TGTelegraphInstance.musicPlayer controlSeekToPosition:position];
            [TGTelegraphInstance.musicPlayer controlPlay];
        }
    }
    _wasPausedBeforeScrubbing = false;
}

- (void)audioSliderViewDidCancelPositionAdjustment:(TGAudioSliderView *)__unused audioSliderView
{
    _wasPausedBeforeScrubbing = false;
    if (_status != nil) {
        [TGTelegraphInstance.musicPlayer controlPlay];
    }
}

- (int)gestureRecognizer:(TGDoubleTapGestureRecognizer *)recognizer shouldFailTap:(CGPoint)__unused point
{
    CGPoint convertedPoint = [recognizer locationInView:[_contentModel boundView]];
    if ([self _mediaActivationAreaContainsPoint:convertedPoint] || [self _transcribeButtonContainsPoint:convertedPoint] || (_replyHeaderModel && CGRectContainsPoint(_replyHeaderModel.frame, convertedPoint)) || (_forwardedHeaderModel && CGRectContainsPoint(_forwardedHeaderModel.frame, convertedPoint)) || (_viaUserModel && CGRectContainsPoint(_viaUserModel.frame, convertedPoint)))
        return 3;
    return 0;
}

- (bool)_mediaActivationAreaContainsPoint:(CGPoint)point
{
    CGPoint contentOrigin = _contentModel.frame.origin;
    return _iconModel != nil && CGRectContainsPoint(CGRectInset(CGRectOffset(_iconModel.frame, -contentOrigin.x, -contentOrigin.y), -4.0f, -4.0f), point);
}

- (void)messageDoubleTapGesture:(TGDoubleTapGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan)
    {
        if (recognizer.state == UIGestureRecognizerStateRecognized)
        {
            CGPoint point = [recognizer locationInView:[_contentModel boundView]];
            
            if (recognizer.longTapped)
                [_context.companionHandle requestAction:@"messageSelectionRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            else if (recognizer.doubleTapped)
                [_context.companionHandle requestAction:@"messageDoubleTapped" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            else if (_forwardedHeaderModel && CGRectContainsPoint(_forwardedHeaderModel.frame, point)) {
                if (_viaUser != nil && [_forwardedHeaderModel linkAtPoint:CGPointMake(point.x - _forwardedHeaderModel.frame.origin.x, point.y - _forwardedHeaderModel.frame.origin.y) regionData:NULL]) {
                    [_context.companionHandle requestAction:@"useContextBot" options:@{@"uid": @(_viaUser.uid), @"username": _viaUser.userName == nil ? @"" : _viaUser.userName}];
                } else {
                    if (TGPeerIdIsChannel(_forwardedPeerId)) {
                        [_context.companionHandle requestAction:@"peerAvatarTapped" options:@{@"peerId": @(_forwardedPeerId), @"messageId": @(_forwardedMessageId)}];
                    } else {
                        [_context.companionHandle requestAction:@"userAvatarTapped" options:@{@"uid": @(_forwardedPeerId)}];
                    }
                }
            }
            else if (_viaUserModel != nil && CGRectContainsPoint(_viaUserModel.frame, point)) {
                [_context.companionHandle requestAction:@"useContextBot" options:@{@"uid": @(_viaUser.uid), @"username": _viaUser.userName == nil ? @"" : _viaUser.userName}];
            }
            else if (_replyHeaderModel && CGRectContainsPoint(_replyHeaderModel.frame, point))
                [_context.companionHandle requestAction:@"navigateToMessage" options:@{@"mid": @(_replyMessageId), @"sourceMid": @(_mid)}];
            else if ([self _transcribeButtonContainsPoint:point])
                [_context.companionHandle requestAction:@"transcribeVoice" options:@{@"mid": @(_mid), @"peerId": @(_transcriptionPeerId)}];
            else if ([self _mediaActivationAreaContainsPoint:point])
                [self activateMedia];
        }
    }
}

- (void)updateWaveform {
    TGAudioWaveform *waveform = nil;
    if (_documentMedia != nil) {
        for (id attribute in _documentMedia.attributes) {
            if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]]) {
                waveform = ((TGDocumentAttributeAudio *)attribute).waveform;
                break;
            }
        }
    }
    if (waveform != nil) {
        _updatedWaveform = true;
        [_sliderModel setWaveformSignal:[SSignal single:waveform]];
    } else if (_mediaIsAvailable) {
        if (_audioMedia != nil) {
            _updatedWaveform = true;
            
            NSString *localFilePath = _audioMedia.localFilePath;
            [_sliderModel setWaveformSignal:[TGAudioWaveformSignal audioWaveformForFileAtPath:localFilePath duration:_duration]];
        } else if (_documentMedia != nil) {
            _updatedWaveform = true;
            
            NSString *localFilePath = nil;
            if (_documentMedia.documentId != 0) {
                localFilePath = [[TGPreparedLocalDocumentMessage localDocumentDirectoryForDocumentId:_documentMedia.documentId version:_documentMedia.version] stringByAppendingPathComponent:[_documentMedia safeFileName]];
            } else {
                localFilePath = [[TGPreparedLocalDocumentMessage localDocumentDirectoryForLocalDocumentId:_documentMedia.localDocumentId version:_documentMedia.version] stringByAppendingPathComponent:[_documentMedia safeFileName]];
            }
            [_sliderModel setWaveformSignal:[TGAudioWaveformSignal audioWaveformForFileAtPath:localFilePath duration:_duration]];
        }
    }
}

@end
