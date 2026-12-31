#import "TGSendAsSignals.h"
#import "TGOnegramCalculator.h"
#import "TGOnegramCurrencyRates.h"
#import "TGOnegramQuickReplies.h"
#import "TGDatabase.h"
#import "TGModernLetteredAvatarView.h"
#import "TGModernConversationInputTextPanel.h"
#import "TGEmojiSuggestions.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGAlphacode.h"
#import "TGCustomActionSheet.h"
#import "TGOnegramAI.h"
#import "TGOnegramTextPrompt.h"
#import "TGShareTargetController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import <QuartzCore/QuartzCore.h>
#import "../OnegramPlatform/OGPlatformUIKit.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "TGOnegramTranslator.h"
#import "TGOnegramSettings.h"
#import "TGCustomAlertView.h"

#import "TGStickerKeyboardView.h"
#import "TGCustomEmojiSignals.h"
#import "TGRichMessageInlineImageStore.h"
#import "TGStickersSignals.h"

#import "../submodules/MtProtoKit/MTProtoKit/MTTime.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGTimerTarget.h"

#import "../submodules/LegacyComponents/LegacyComponents/HPGrowingTextView.h"
#import "../submodules/LegacyComponents/LegacyComponents/HPTextViewInternal.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernConversationInputMicButton.h"
#import "TGModernConversationInputAttachButton.h"

#import "TGGroupManagementSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernConversationAssociatedInputPanel.h"
#import "TGStickerAssociatedInputPanel.h"
#import "TGCommandKeyboardView.h"
#import "TGModernConversationDimWindow.h"

#import "TGModenConcersationReplyAssociatedPanel.h"
#import "TGModernConversationCommandsAssociatedPanel.h"
#import "TGModernConversationMediaContextResultsAssociatedPanel.h"
#import "TGModernConversationGenericContextResultsAssociatedPanel.h"
#import "TGInlineBotsInputPanel.h"

#import "TGPresentationAssets.h"

#import "TGAppDelegate.h"
#import "TGLegacyComponentsContext.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGInputTextTag.h"

#import "../submodules/MtProtoKit/MTProtoKit/MTProtoKit.h"

#import "TGPresentation.h"
#import "TGMessagesStyle.h"
#import "TGMessagesActionMenu.h"
#import "TGMessagesRecordingView.h"
#import "TGGlossyMessagesStyle.h"
#import "TGCurrentStyle.h"
#import "TGMaterialDesign.h"
#import "../OnegramUI/Current/OGCurrentGlassView.h"
#import "../OnegramUI/Current/OGCurrentEdgeEffectView.h"
#import "../OnegramUI/Core/OGConversationAppearance.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "TGMessageEffects.h"
#import "TGMessageEffectPickerView.h"
#import "TGMessageSendOptions.h"
#import "TGMessageSendMenuView.h"
#import "TGScheduledMessages.h"
#import "TGScheduledMessagesAssets.h"
#import "TGScheduleMessagePickerView.h"
#import "TGScheduledMessagesConversationCompanion.h"

static const CGFloat TGModernConversationInputDefaultFontSize = 17.0f;
static const NSTimeInterval TGModernConversationInputMenuPressDuration = 0.255;
static const NSTimeInterval TGModernConversationInputAudioHintFadeDuration = 0.5;
static const NSTimeInterval TGModernConversationInputAudioHintDuration = 1.5;
static const CGFloat TGModernConversationInputMicPeakScale = 4000.0f;
static const CGFloat TGModernConversationInputDefaultFieldHeight = 36.0f;
static const CGFloat TGModernConversationInputTextVerticalInset = 8.0f;
static const CGFloat TGModernConversationInputTextHorizontalInset = 5.0f;
static const CGFloat TGModernConversationInputPlaceholderMargin = 1.0f;
static const CGFloat TGModernConversationInputModeButtonHeight = 33.0f;

static const CGFloat TGModernConversationInputGlassButtonSide = 40.0f;
static const CGFloat TGModernConversationInputMaterialButtonSide = 52.0f;
static const CGFloat TGModernConversationInputMaterialCompactButtonSide = 46.0f;
static const CGFloat TGModernConversationInputMaterialCompactScreenHeight = 568.0f;
static const CGFloat TGModernConversationInputMaterialCornerShare = 0.36f;
static const CGFloat TGModernConversationInputEmbeddedButtonInset = 4.0f;
static const CGFloat TGModernConversationInputCurrentEdgeInset = 8.0f;
static const CGFloat TGModernConversationInputCurrentSpacing = 6.0f;
static const CGFloat TGModernConversationInputCurrentVerticalInset = 6.0f;
static const CGFloat TGModernConversationInputCurrentFieldVerticalPadding = 9.0f;

static const CGFloat TGModernConversationInputGlossyButtonHeight = 27.0f;
static const CGFloat TGModernConversationInputGlossyButtonSideInset = 6.0f;
static const CGFloat TGModernConversationInputGlossyFieldInset = 2.0f;

static const CGFloat TGModernConversationInputMessagesSenderDiameter = 28.0f;
static const CGFloat TGModernConversationInputMessagesSenderFieldSpacing = 8.0f;
static const CGFloat TGModernConversationInputMessagesSenderMicrophoneSpacing = 10.0f;
static const CGFloat TGModernConversationInputMessagesSenderTitleSpacing = 8.0f;

static const CGFloat TGModernConversationInputTelegramFieldLeft = 39.0f;
static const CGFloat TGModernConversationInputTelegramFieldRight = 71.0f;
static const CGFloat TGModernConversationInputTelegramFieldHeight = 28.0f;
static const CGFloat TGModernConversationInputTelegramSendWidth = 62.0f;
static const CGFloat TGModernConversationInputTelegramSendHeight = 29.0f;

static bool TGModernConversationInputTelegramStyle(void)
{
    return [TGPresentation classicTelegramStyle];
}

static bool TGModernConversationInputFlatMessagesStyle(void)
{
    return [TGPresentation messagesStyle] && ![TGPresentation glossyMessagesStyle];
}

static bool TGModernConversationInputCurrentStyle(void)
{
    return [TGPresentation floatingStyle];
}

static CGFloat TGModernConversationInputFloatingButtonSide(void)
{
    if (![TGPresentation materialStyle])
        return TGModernConversationInputGlassButtonSide;
    CGSize screenSize = TGScreenSize();
    bool compact = MAX(screenSize.width, screenSize.height) <= TGModernConversationInputMaterialCompactScreenHeight;
    return compact ? TGModernConversationInputMaterialCompactButtonSide : TGModernConversationInputMaterialButtonSide;
}

static CGFloat TGModernConversationInputFloatingFieldGrowth(void)
{
    return TGModernConversationInputFloatingButtonSide() - TGModernConversationInputGlassButtonSide;
}

static CGFloat TGModernConversationInputCurrentFieldTextHeight(CGFloat fontSize)
{
    CGFloat height = fontSize >= 26.0f ? 42.0f : (fontSize >= 23.0f ? 38.0f : (fontSize >= 19.0f ? 33.0f : 31.0f));
    return MAX(TGModernConversationInputFloatingButtonSide() - TGModernConversationInputCurrentFieldVerticalPadding, OGInterfaceMetric(height));
}

static void removeViewAnimation(UIView *view, NSString *animationPrefix)
{
    for (NSString *key in view.layer.animationKeys)
    {
        if ([key hasPrefix:animationPrefix])
            [view.layer removeAnimationForKey:key];
    }
}

static void TGModernConversationInputStopButtonAnimations(UIButton *button)
{
    [button.layer removeAllAnimations];
    button.transform = CGAffineTransformIdentity;
}

static void OGCompatCommitPresentedTransform(UIView *view)
{
    CALayer *shown = view.layer.presentationLayer;
    if (shown != nil)
        view.layer.transform = shown.transform;
    removeViewAnimation(view, @"transform");
}

static void OGCompatCommitPresentedOpacity(UIView *view)
{
    CALayer *shown = view.layer.presentationLayer;
    if (shown != nil)
        view.layer.opacity = shown.opacity;
    removeViewAnimation(view, @"opacity");
}

static void setViewFrame(UIView *view, CGRect frame)
{
    CGAffineTransform transform = view.transform;
    view.transform = CGAffineTransformIdentity;
    if (!CGRectEqualToRect(view.frame, frame))
        view.frame = frame;
    view.transform = transform;
}

static CGRect viewFrame(UIView *view)
{
    CGPoint center = view.center;
    CGSize size = view.bounds.size;
    
    return CGRectMake(center.x - size.width / 2, center.y - size.height / 2, size.width, size.height);
}

static NSString *const TGOnegramBackgroundColorAttributeName = @"NSBackgroundColor";

@implementation TGMessageEditingContext

+ (NSString *)og_formatForEntity:(id)entity {
    if ([entity isKindOfClass:[TGMessageEntityStrikethrough class]])
        return @"strike";
    if ([entity isKindOfClass:[TGMessageEntityUnderline class]])
        return @"underline";
    if ([entity isKindOfClass:[TGMessageEntitySpoiler class]])
        return @"spoiler";
    if ([entity isKindOfClass:[TGMessageEntityCode class]])
        return @"code";
    if ([entity isKindOfClass:[TGMessageEntityPre class]])
        return [@"pre:" stringByAppendingString:((TGMessageEntityPre *)entity).language ?: @""];
    if ([entity isKindOfClass:[TGMessageEntityTextUrl class]] && ((TGMessageEntityTextUrl *)entity).url.length != 0)
        return [@"url:" stringByAppendingString:((TGMessageEntityTextUrl *)entity).url];
    if ([entity isKindOfClass:[TGMessageEntityFormattedDate class]])
        return [self og_formatForDate:((TGMessageEntityFormattedDate *)entity).date flags:((TGMessageEntityFormattedDate *)entity).formatFlags];
    return nil;
}

+ (NSString *)og_formatForDate:(int32_t)date flags:(int32_t)flags {
    return [[NSString alloc] initWithFormat:@"date:%d:%d", date, flags];
}

+ (NSDictionary *)og_quoteAttributes {
    return @{TGOnegramInputQuoteAttributeName: @true, TGOnegramBackgroundColorAttributeName: [[TGPresentation current].pallete.accentColor colorWithAlphaComponent:0.12f]};
}

+ (NSDictionary *)og_attributesForFormat:(NSString *)format font:(UIFont *)font {
    NSMutableDictionary *attributes = [[NSMutableDictionary alloc] initWithDictionary:@{TGOnegramInputFormatAttributeName: format}];
    if ([format isEqualToString:@"strike"])
        attributes[NSStrikethroughStyleAttributeName] = @1;
    else if ([format isEqualToString:@"underline"])
        attributes[NSUnderlineStyleAttributeName] = @1;
    else if ([format isEqualToString:@"spoiler"])
        attributes[TGOnegramBackgroundColorAttributeName] = [UIColor colorWithWhite:0.5f alpha:0.35f];
    else if ([format isEqualToString:@"code"] || [format hasPrefix:@"pre:"])
        attributes[NSFontAttributeName] = [UIFont fontWithName:@"Courier" size:font.pointSize] ?: font;
    else if ([format hasPrefix:@"url:"] || [format hasPrefix:@"date:"])
        attributes[NSUnderlineStyleAttributeName] = @1;
    return attributes;
}

+ (NSAttributedString *)attributedString:(NSAttributedString *)attributedString byApplyingFormat:(NSString *)format range:(NSRange)range font:(UIFont *)font {
    NSMutableAttributedString *updated = [[NSMutableAttributedString alloc] initWithAttributedString:attributedString];
    [updated removeAttribute:TGOnegramInputFormatAttributeName range:range];
    [updated removeAttribute:NSStrikethroughStyleAttributeName range:range];
    [updated removeAttribute:NSUnderlineStyleAttributeName range:range];
    [updated removeAttribute:TGOnegramBackgroundColorAttributeName range:range];
    [updated addAttribute:NSFontAttributeName value:font range:range];
    if ([format isEqualToString:@"clear"])
    {
        [updated removeAttribute:TGMentionUidAttributeName range:range];
        [updated removeAttribute:TGOnegramInputQuoteAttributeName range:range];
    }
    else
        [updated addAttributes:[TGMessageEditingContext og_attributesForFormat:format font:font] range:range];
    return updated;
}

+ (NSAttributedString *)attributedStringForText:(NSString *)text entities:(NSArray *)entities font:(UIFont *)font {
    if (text == nil) {
        return nil;
    }
    NSMutableAttributedString *attributedString = [[NSMutableAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: font}];
    for (id entity in entities) {
        if ([entity isKindOfClass:[TGMessageEntityMentionName class]]) {
            TGMessageEntityMentionName *mentionEntity = entity;
            static int64_t nextId = 1000000;
            int64_t uniqueId = nextId;
            nextId++;
            @try {
                [attributedString addAttributes:@{TGMentionUidAttributeName: [[TGInputTextTag alloc] initWithUniqueId:uniqueId left:true attachment:@(mentionEntity.userId)]} range:mentionEntity.range];
            } @catch(NSException *e) {
                TGLog(@"attributedStringForText exception %@", e);
            }
        }
        else if (iosMajorVersion() >= 7) {
            if ([entity isKindOfClass:[TGMessageEntityBold class]]) {
                TGMessageEntityBold *boldEntity = entity;
                @try {
                    [attributedString addAttributes:@{NSFontAttributeName: TGBoldSystemFontOfSize(font.pointSize)} range:boldEntity.range];
                } @catch(NSException *e) {
                    TGLog(@"attributedStringForText exception %@", e);
                }
            } else if ([entity isKindOfClass:[TGMessageEntityItalic class]]) {
                TGMessageEntityItalic *italicEntity = entity;
                @try {
                    [attributedString addAttributes:@{NSFontAttributeName: TGItalicSystemFontOfSize(font.pointSize)} range:italicEntity.range];
                } @catch(NSException *e) {
                    TGLog(@"attributedStringForText exception %@", e);
                }
            } else if ([entity isKindOfClass:[TGMessageEntityBlockquote class]]) {
                NSRange range = ((TGMessageEntity *)entity).range;
                if (range.location + range.length <= attributedString.length)
                    [attributedString addAttributes:[TGMessageEditingContext og_quoteAttributes] range:range];
            } else {
                NSString *format = [TGMessageEditingContext og_formatForEntity:entity];
                NSRange range = ((TGMessageEntity *)entity).range;
                if (format != nil && range.location + range.length <= attributedString.length) {
                    [attributedString addAttributes:[TGMessageEditingContext og_attributesForFormat:format font:font] range:range];
                }
            }
        }
    }
    return attributedString;
}

- (instancetype)initWithText:(NSString *)text entities:(NSArray *)entities isCaption:(bool)isCaption hasMedia:(bool)hasMedia cid:(int64_t)cid messageId:(int32_t)messageId {
    self = [super init];
    if (self != nil) {
        _text = text;
        _entities = entities;
        _isCaption = isCaption;
        _hasMedia = hasMedia;
        _cid = cid;
        _messageId = messageId;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder {
    NSData *entitiesData = [aDecoder decodeObjectForKey:@"entities"];
    NSArray *entities = [[[PSKeyValueDecoder alloc] initWithData:entitiesData] decodeArrayForCKey:"_"];
    return [self initWithText:[aDecoder decodeObjectForKey:@"text"] entities:entities isCaption:[aDecoder decodeBoolForKey:@"isCaption"] hasMedia:[aDecoder decodeBoolForKey:@"hasMedia"] cid:[aDecoder decodeInt64ForKey:@"cid"] messageId:[aDecoder decodeInt32ForKey:@"messageId"]];
}

- (void)encodeWithCoder:(NSCoder *)aCoder {
    [aCoder encodeObject:_text forKey:@"text"];
    PSKeyValueEncoder *coder = [[PSKeyValueEncoder alloc] init];
    [coder encodeArray:_entities forCKey:"_"];
    [aCoder encodeObject:[coder data] forKey:@"entities"];
    [aCoder encodeBool:_isCaption forKey:@"isCaption"];
    [aCoder encodeBool:_hasMedia forKey:@"hasMedia"];
    [aCoder encodeInt64:_cid forKey:@"cid"];
    [aCoder encodeInt32:_messageId forKey:@"messageId"];
}

- (BOOL)isEqual:(id)object {
    if ([object isKindOfClass:[TGMessageEditingContext class]] && TGStringCompare(((TGMessageEditingContext *)object)->_text, _text) && ((TGMessageEditingContext *)object)->_isCaption == _isCaption && ((TGMessageEditingContext *)object)->_hasMedia == _hasMedia && ((TGMessageEditingContext *)object)->_cid == _cid && ((TGMessageEditingContext *)object)->_messageId == _messageId && TGObjectCompare(_entities, ((TGMessageEditingContext *)object)->_entities)) {
        return true;
    }
    return false;
}

@end

@interface TGModernConversationInputTextPanel () <HPGrowingTextViewDelegate, TGModernConversationInputAttachButtonDelegate, TGModernConversationInputMicButtonDelegate>
{
    id<SDisposable> _stickerPacksDisposable;
    bool _og_alphacodeWordMode;
    NSString *_emojiHintWord;
    bool _emojiHintWordMatches;
    
    UIView *_stripeView;
    UIView *_backgroundView;
    OGCurrentGlassView *_currentFieldGlass;
    OGCurrentGlassView *_currentAttachGlass;
    OGCurrentGlassView *_currentMiniAppGlass;
    OGCurrentGlassView *_currentMicGlass;
    OGCurrentEdgeEffectView *_currentEdgeView;
    bool _currentSendInField;
    CAGradientLayer *_compatBackdropGradient;
    UIImageView *_compatBackdropImageView;
    UIImageView *_brandedBackgroundImageView;
    UIImageView *_glossyBackgroundImageView;
    UIView *_glossyFieldView;
    UIImageView *_glossyCoverImageView;
    UIButton *_glossyIdleSendButton;
    UIImageView *_brandedFieldImageView;
    UIView *_telegramFieldView;
    UIImageView *_telegramPanelImageView;
    UIImageView *_telegramShadowImageView;
    CGSize _brandedBackgroundSize;
    CGFloat _brandedBackgroundTopOutset;
    
    UIButton *_senderButton;
    TGModernLetteredAvatarView *_senderAvatar;
    TGSendAsPeer *_senderPeer;
    bool _sendTitleVisible;
    NSUInteger _ogPreviousInputLength;
    CGFloat _sendButtonWidth;
    UIButton *_effectBadgeButton;
    UIButton *_sendOptionsBadgeButton;
    TGModernButton *_scheduledModeButton;
    NSUInteger _scheduledMessagesCount;
    
    CGSize _messageAreaSize;
    CGFloat _keyboardHeight;
    CGFloat _contentAreaHeight;
    UIEdgeInsets _safeAreaInset;
    
#if TG_ENABLE_AUDIO_NOTES
    TGModernConversationInputMicButton *_micButton;
    UIImageView *_micButtonIconView;
    bool _pressingMicButton;
#endif
    
    UIButton *_miniAppButton;
    void (^_miniAppAction)(void);
    UIView *_audioRecordingContainer;
    TGMessagesActionMenu *_messagesRecordingMenu;
    TGMessagesRecordingView *_messagesRecordingView;
    UILabel *_messagesAudioHintLabel;
    bool _messagesRecordingViewOnce;
    NSUInteger _audioRecordingDurationSeconds;
    NSUInteger _audioRecordingDurationMilliseconds;
    NSTimer *_audioRecordingTimer;
    UIImageView *_recordIndicatorView;
    UILabel *_recordDurationLabel;
    
    UIImageView *_slideToCancelArrow;
    UILabel *_slideToCancelLabel;
    
    TGModernButton *_cancelButton;
    
    CFAbsoluteTime _recordingInterfaceShowTime;
    
    bool _keepAssociatedPanelVisible;
    TGModernConversationAssociatedInputPanel *_associatedPanel;
    TGModernConversationAssociatedInputPanel *_disappearingAssociatedPanel;
    
    TGModernConversationAssociatedInputPanel *_firstExtendedPanel;
    TGModernConversationAssociatedInputPanel *_secondExtendedPanel;
    
    TGModernConversationAssociatedInputPanel *_currentExtendedPanel;
    
    UIView *_customKeyboardWrapperView;
    CGFloat _customKeyboardHeight;
    UIView<TGModernConversationKeyboardView> *_customKeyboardView;
    NSInteger _customKeyboardVersion;
    bool _animatingCustomKeyboard;
    TGModernConversationDimWindow *_dimWindow;
    UIView *_keyboardSnapshotView;
    bool _willRestoreFocus;
    
    TGModernButton *_keyboardModeButton;
    TGModernButton *_stickerModeButton;
    TGModernButton *_commandModeButton;
    TGModernButton *_slashModeButton;
    TGModernButton *_broadcastButton;
    TGModernButton *_progressButton;
    TGModernButton *_clearButton;
    TGModernButton *_atButton;
    TGActivityIndicatorView *_progressButtonIndicator;
    
    TGModernButton *_stickersArrowButton;
    
    NSArray *_modeButtons;
    NSArray *_allModeButtons;
    
    TGStickerKeyboardView *_stickerKeyboardView;
    bool _shouldShowKeyboardAutomatically;
    
    UIView *_overlayDisabledView;
    
    CGSize _parentSize;
    bool _associatedPanelVisible;
    
    bool _removeGifTabTextOnDeactivation;
    
    UILabel *_contextPlaceholderLabel;
    bool _recording;
    
    TGMessageEditingContext *_messageEditingContext;
    bool _messageEditingContextInvalidated;
    bool _hasEditingButton;
    
    TGInlineBotsInputPanel *_inlineBotsPanel;
    
    UIImpactFeedbackGenerator *_feedbackGenerator;
    
    bool _inputMediaAllowed;
    
    SSignal *_channelInfoSignal;
    
    id _inputTypeObserver;
    SMetaDisposable *_inputTypeKeyboardUpdateDisposable;
    SMetaDisposable *_linkParsingDisposable;
    SMetaDisposable *_outgoingTranslationDisposable;
    
    bool _collapsed;
}

@end

@implementation TGModernConversationInputTextPanel

- (bool)og_alphacodeWordMode
{
    return _og_alphacodeWordMode;
}

- (instancetype)initWithFrame:(CGRect)frame accessoryView:(UIView *)panelAccessoryView
{
    self = [super initWithFrame:frame];
    if (self)
    {
        _sendButtonWidth = [self sendButtonAreaWidth];
        _panelAccessoryView = panelAccessoryView;
        
        _backgroundView = [[UIView alloc] init];
        [self addSubview:_backgroundView];
        
        _stripeView = [[UIView alloc] init];
        [self addSubview:_stripeView];
        
        _fieldBackground = [[UIImageView alloc] init];
        setViewFrame(_fieldBackground, CGRectMake(45, 6, self.frame.size.width - 45 - _sendButtonWidth - 1, 33));
        _fieldBackground.userInteractionEnabled = true;
        [_fieldBackground addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(fieldBackgroundTapGesture:)]];
        [self addSubview:_fieldBackground];
        
        CGRect fieldBackgroundFrame = viewFrame(_fieldBackground);
        setViewFrame(_panelAccessoryView, CGRectMake(CGRectGetMaxX(fieldBackgroundFrame) - _panelAccessoryView.frame.size.width, fieldBackgroundFrame.origin.y - 1.0f, _panelAccessoryView.frame.size.width, _panelAccessoryView.frame.size.height));
        [self addSubview:_panelAccessoryView];
        
        CGPoint placeholderOffset = [self inputFieldPlaceholderOffset];
        _inputFieldPlaceholder = [[UIImageView alloc] init];
        [self _updatePlaceholderImage];
        setViewFrame(_inputFieldPlaceholder, CGRectOffset(_inputFieldPlaceholder.bounds, placeholderOffset.x, placeholderOffset.y));
        [_fieldBackground addSubview:_inputFieldPlaceholder];
        
        CGFloat modeWidth = 29.0f;
        _stickerModeButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, modeWidth, TGModernConversationInputModeButtonHeight)];
        [_stickerModeButton addTarget:self action:@selector(stickerModeButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        _stickerModeButton.adjustsImageWhenHighlighted = false;
        _stickerModeButton.alpha = 0.0f;
        _stickerModeButton.userInteractionEnabled = false;
        
        _commandModeButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, modeWidth, TGModernConversationInputModeButtonHeight)];
        [_commandModeButton addTarget:self action:@selector(commandModeButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        _commandModeButton.adjustsImageWhenHighlighted = false;
        _commandModeButton.alpha = 0.0f;
        _commandModeButton.userInteractionEnabled = false;
        
        _slashModeButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, modeWidth, TGModernConversationInputModeButtonHeight)];
        [_slashModeButton addTarget:self action:@selector(slashModeButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        _slashModeButton.adjustsImageWhenHighlighted = false;
        _slashModeButton.alpha = 0.0f;
        _slashModeButton.userInteractionEnabled = false;
        
        _broadcastButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, modeWidth, TGModernConversationInputModeButtonHeight)];
        [_broadcastButton setContentEdgeInsets:UIEdgeInsetsMake(0.0f, -2.0f, 0.0f, -2.0f)];
        [_broadcastButton addTarget:self action:@selector(broadcastButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        _broadcastButton.adjustsImageWhenHighlighted = false;
        _broadcastButton.alpha = 0.0f;
        _broadcastButton.userInteractionEnabled = false;
        
        _progressButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 33.0f, 33.0f)];
        [_progressButton addTarget:self action:@selector(clearButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        _clearButton.extendedEdgeInsets = UIEdgeInsetsMake(4.0f, 4.0f, 4.0f, 4.0f);
        _progressButton.alpha = 0.0f;
        _progressButton.userInteractionEnabled = false;
        
        _clearButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 33.0f, 33.0f)];
        [_clearButton setContentEdgeInsets:UIEdgeInsetsMake(0.0f, 0.0f, 0.0f, 0.0f)];
        _clearButton.layer.sublayerTransform = CATransform3DMakeTranslation(7.0f - 1.0f / TGScreenScaling(), 0.0f, 0.0f);
        [_clearButton addTarget:self action:@selector(clearButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        _clearButton.adjustsImageWhenHighlighted = false;
        _clearButton.extendedEdgeInsets = UIEdgeInsetsMake(4.0f, 4.0f, 4.0f, 4.0f);
        _clearButton.alpha = 0.0f;
        _clearButton.userInteractionEnabled = false;
        
        _keyboardModeButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, modeWidth, TGModernConversationInputModeButtonHeight)];
        [_keyboardModeButton addTarget:self action:@selector(keyboardModeButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        _keyboardModeButton.adjustsImageWhenHighlighted = false;
        _keyboardModeButton.alpha = 0.0f;
        _keyboardModeButton.userInteractionEnabled = false;
        
        _scheduledModeButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, modeWidth, TGModernConversationInputModeButtonHeight)];
        [_scheduledModeButton addTarget:self action:@selector(scheduledModeButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        _scheduledModeButton.adjustsImageWhenHighlighted = false;
        _scheduledModeButton.accessibilityLabel = TGLocalized(@"ScheduledMessages.Title");
        _scheduledModeButton.alpha = 0.0f;
        _scheduledModeButton.userInteractionEnabled = false;
        
        _allModeButtons = @[ _stickerModeButton, _keyboardModeButton, _commandModeButton, _slashModeButton, _broadcastButton, _scheduledModeButton, _progressButton, _clearButton ];
        
        TGModernButton *sendButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, [self baseButtonWidth], [self baseHeight])];
        _sendButton = sendButton;
        _sendButton.adjustsImageWhenHighlighted = false;
        _sendButton.contentMode = UIViewContentModeCenter;
        [_sendButton addTarget:self action:@selector(sendButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_sendButton addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(sendButtonLongPressGesture:)]];
        [self addSubview:_sendButton];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(messageEffectStateChanged:) name:TGMessageEffectsPendingDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(messageEffectStateChanged:) name:TGMessageEffectsCatalogDidUpdateNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(sendOptionsStateChanged:) name:TGMessageSendOptionsPendingDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(scheduledMessagesChanged:) name:TGScheduledMessagesDidChangeNotification object:nil];
        if ([TGOnegramSettings boolForKey:TGOnegramSettingInputCalculator])
            [TGOnegramCurrencyRates refreshIfNeeded];
        
        __weak TGModernConversationInputTextPanel *weakSelf = self;
        _attachButton = [[TGModernConversationInputAttachButton alloc] initWithFrame:CGRectMake(9, 11, 30.0f, 30.0f)];
        ((TGModernConversationInputAttachButton *)_attachButton).delegate = self;
        ((TGModernConversationInputAttachButton *)_attachButton).extendedEdgeInsets = UIEdgeInsetsMake(0, 9, 0, 9);
        [_attachButton addTarget:self action:@selector(attachButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_attachButton];
        
        _micButton = [[TGModernConversationInputMicButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, [self baseButtonWidth], [self baseHeight])];
        _micButton.delegate = self;
        _micButtonIconView = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 30.0f, 30.0f)];
        _micButtonIconView.contentMode = UIViewContentModeCenter;
        _micButton.iconView = _micButtonIconView;
        [_micButton addSubview:_micButtonIconView];
        [self addSubview:_micButton];
        
        if (!TGIsPad())
        {
            _stickersArrowButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, [self baseButtonWidth], [self baseHeight])];
            _stickersArrowButton.adjustsImageWhenHighlighted = false;
        }
        [_stickersArrowButton addTarget:self action:@selector(toggleCustomKeyboardExpanded) forControlEvents:UIControlEventTouchUpInside];
        _stickersArrowButton.contentMode = UIViewContentModeCenter;
        
        [self addSubview:_stickersArrowButton];
        
        [self updateSendButtonVisibility];
        [self updateModeButtonVisibility];
        
        _stickerPacksDisposable = [[[[[SSignal complete] delay:1.5 onQueue:[SQueue mainQueue]] then:[[TGStickersSignals stickerPacks] startOn:[SQueue concurrentDefaultQueue]]] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused NSDictionary *stickerPacks)
        {
            __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
                [strongSelf updateModeButtonVisibility];
            }
        }];
        
        if (iosMajorVersion() >= 10)
            _feedbackGenerator = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        
        [self updateButtonIcon];
        
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        if (iosMajorVersion() >= 11)
        {
            _inputTypeKeyboardUpdateDisposable = [[SMetaDisposable alloc] init];
            _inputTypeObserver = [[NSNotificationCenter defaultCenter] addObserverForName:UITextInputCurrentInputModeDidChangeNotification object:nil queue:nil usingBlock:^(__unused NSNotification *note)
            {
                __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
                if (strongSelf == nil)
                    return;

                NSString *inputMethod = [[UITextInputMode currentInputMode] primaryLanguage];
                CGFloat keyboardHeight = [strongSelf currentKeyboardHeight];
                if (([inputMethod isEqualToString:@"emoji"] || [inputMethod isEqualToString:@"dictation"]) && (strongSelf->_keyboardHeight > FLT_EPSILON))
                {
                    [strongSelf->_inputTypeKeyboardUpdateDisposable setDisposable:[[[SSignal complete] delay:0.1 onQueue:[SQueue mainQueue]] startWithNext:nil completed:^
                    {
                        __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
                        if (strongSelf == nil)
                            return;
                        
                        CGFloat newKeyboardHeight = [strongSelf currentKeyboardHeight];
                        if (fabs(keyboardHeight - newKeyboardHeight) > FLT_EPSILON)
                        {
                            CGSize screenSize = [[TGLegacyComponentsContext shared] fullscreenBounds].size;
                            
                            NSMutableDictionary *userInfo = [[NSMutableDictionary alloc] init];
                            userInfo[UIKeyboardAnimationDurationUserInfoKey] = @0.0;
                            userInfo[UIKeyboardFrameEndUserInfoKey] = [NSValue valueWithCGRect:CGRectMake(0.0f, screenSize.height - newKeyboardHeight, screenSize.width, newKeyboardHeight)];
                            
                            NSString *notificationName = iosMajorVersion() >= 5 ? UIKeyboardWillChangeFrameNotification : UIKeyboardWillShowNotification;
                            [[NSNotificationCenter defaultCenter] postNotificationName:notificationName object:nil userInfo:userInfo];
                        }
                    }]];
                }
            }];
        }
#endif
    }
    return self;
}

- (void)dealloc
{
    [_outgoingTranslationDisposable dispose];
    [[NSNotificationCenter defaultCenter] removeObserver:_inputTypeObserver];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGMessageEffectsPendingDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGMessageEffectsCatalogDidUpdateNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGMessageSendOptionsPendingDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGScheduledMessagesDidChangeNotification object:nil];
    [_stickerPacksDisposable dispose];
    [_linkParsingDisposable dispose];
    
    [self stopAudioRecordingTimer];
}

- (void)applyKeyboardAppearance:(UIKeyboardAppearance)appearance
{
    HPTextViewInternal *textView = _inputField.internalTextView;
    if (textView == nil || textView.keyboardAppearance == appearance)
        return;

    [UIView performWithoutAnimation:^
    {
        bool reattachKeyboard = iosMajorVersion() >= 7 && textView.isFirstResponder;
        if (reattachKeyboard)
            [textView resignFirstResponder];
        textView.keyboardAppearance = appearance;
        if (reattachKeyboard)
            [textView becomeFirstResponder];
    }];
}

- (void)og_compat_hideBackdrop
{
    _compatBackdropGradient.hidden = true;
    _compatBackdropImageView.hidden = true;
}

- (void)installTelegramPanelWithPresentation:(TGPresentation *)presentation
{
    if (_compatBackdropImageView == nil)
    {
        _compatBackdropImageView = [[UIImageView alloc] init];
        _compatBackdropImageView.userInteractionEnabled = false;
        [_backgroundView insertSubview:_compatBackdropImageView atIndex:0];
    }
    if (_telegramPanelImageView == nil)
    {
        _telegramFieldView = [[UIView alloc] init];
        _telegramFieldView.userInteractionEnabled = false;
        [_backgroundView insertSubview:_telegramFieldView aboveSubview:_compatBackdropImageView];
        
        _telegramPanelImageView = [[UIImageView alloc] init];
        _telegramPanelImageView.userInteractionEnabled = false;
        [_backgroundView insertSubview:_telegramPanelImageView aboveSubview:_telegramFieldView];
        
        _telegramShadowImageView = [[UIImageView alloc] init];
        _telegramShadowImageView.userInteractionEnabled = false;
        [_backgroundView addSubview:_telegramShadowImageView];
    }
    _compatBackdropImageView.image = presentation.images.classicInputPanelBackgroundImage;
    _compatBackdropImageView.hidden = false;
    _compatBackdropGradient.hidden = true;
    _telegramPanelImageView.image = presentation.images.classicInputPanelImage;
    _telegramShadowImageView.image = presentation.images.classicInputPanelShadowImage;
    _telegramFieldView.backgroundColor = presentation.pallete.chatInputBackgroundColor;
    _backgroundView.backgroundColor = [TGPresentation classicTelegramArtworkStyle] ? UIColorRGB(0xdfe3e8) : presentation.pallete.barBackgroundColor;
}

- (void)layoutTelegramPanel
{
    CGSize size = CGSizeMake(_backgroundView.bounds.size.width, self.frame.size.height);
    CGFloat extendedPanelHeight = [self extendedPanelHeight];
    CGRect fieldFrame = [self convertRect:_fieldBackground.frame toView:_backgroundView];
    _compatBackdropImageView.frame = CGRectMake(0.0f, 0.0f, size.width, size.height);
    _telegramShadowImageView.frame = CGRectMake(0.0f, -_telegramShadowImageView.image.size.height, size.width, _telegramShadowImageView.image.size.height);
    _telegramFieldView.frame = fieldFrame;
    _telegramPanelImageView.frame = CGRectMake(fieldFrame.origin.x - TGModernConversationInputTelegramFieldLeft, extendedPanelHeight, fieldFrame.size.width + TGModernConversationInputTelegramFieldLeft + TGModernConversationInputTelegramFieldRight, MAX(0.0f, size.height - extendedPanelHeight));
}

- (CGRect)telegramSendButtonFrame
{
    CGRect fieldFrame = _fieldBackground.frame;
    return CGRectMake(self.frame.size.width - _safeAreaInset.right - TGModernConversationInputTelegramSendWidth - 5.0f, CGRectGetMaxY(fieldFrame) - TGModernConversationInputTelegramFieldHeight, TGModernConversationInputTelegramSendWidth, TGModernConversationInputTelegramSendHeight);
}

- (void)configureTelegramSendButton
{
    TGPresentation *presentation = self.presentation;
    _sendButton.titleLabel.font = [TGPresentation classicTelegramBoldFontOfSize:14.5f];
    _sendButton.titleLabel.shadowOffset = CGSizeMake(0.0f, -1.0f);
    _sendButton.titleLabel.adjustsFontSizeToFitWidth = true;
    _sendButton.titleEdgeInsets = UIEdgeInsetsMake(1.5f, 4.0f, 2.0f, 4.0f);
    [_sendButton setImage:nil forState:UIControlStateNormal];
    [_sendButton setTitle:_hasEditingButton ? TGLocalized(@"Common.Done") : [TGMessagesStyle sendTitle] forState:UIControlStateNormal];
    [_sendButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [_sendButton setTitleColor:[TGPresentation classicTelegramArtworkStyle] ? UIColorRGB([TGViewController isWidescreen] ? 0xceffb0 : 0xbbffb2) : [UIColor colorWithWhite:1.0f alpha:0.6f] forState:UIControlStateDisabled];
    [_sendButton setTitleShadowColor:[TGPresentation classicTelegramArtworkStyle] ? UIColorRGBA(0x0cb8e3, 0.3f) : [UIColor colorWithWhite:0.0f alpha:0.2f] forState:UIControlStateNormal];
    [_sendButton setBackgroundImage:presentation.images.classicInputSendImage forState:UIControlStateNormal];
    [_sendButton setBackgroundImage:presentation.images.classicInputSendHighlightedImage forState:UIControlStateHighlighted];
    [_sendButton setBackgroundImage:presentation.images.classicInputSendImage forState:UIControlStateDisabled];
}

- (void)updateAttachButtonContent
{
    [_attachButton setImage:[self attachmentIconForPresentation:self.presentation] forState:UIControlStateNormal];
    [_attachButton setImage:TGModernConversationInputTelegramStyle() ? self.presentation.images.classicInputAttachHighlightedImage : nil forState:UIControlStateHighlighted];
}

- (UIImage *)micButtonIcon
{
    TGPresentationImages *images = self.presentation.images;
    if (TGModernConversationInputTelegramStyle())
        return self.isVideoMessage ? images.classicInputVideoMessageImage : images.classicInputMicrophoneImage;
    return [self recordButtonIcon:self.isVideoMessage ? images.chatInputVideoMessageButtonIcon : images.chatInputMicrophoneButtonIcon];
}

- (void)og_compat_installBackdropWithPresentation:(TGPresentation *)presentation
{
    bool adapted = [TGPresentation classicIOS6UsesPaletteAdaptedAssets];
    UIImage *toolbarImage = OGPlatformBundledArtwork(@"toolbarbg", @"png", @"ClassicIOS6", OGPlatformArtworkDensity());
    if (toolbarImage != nil)
    {
        if (_compatBackdropImageView == nil)
        {
            _compatBackdropImageView = [[UIImageView alloc] init];
            _compatBackdropImageView.userInteractionEnabled = false;
            [_backgroundView insertSubview:_compatBackdropImageView atIndex:0];
        }
        toolbarImage = [TGPresentation classicIOS6ThemedImage:toolbarImage tintColor:presentation.pallete.barBackgroundColor alpha:0.85f];
        _compatBackdropImageView.image = [toolbarImage stretchableImageWithLeftCapWidth:1 topCapHeight:20];
        _compatBackdropImageView.hidden = false;
        _compatBackdropGradient.hidden = true;
    }
    else
    {
        if (_compatBackdropGradient == nil)
        {
            _compatBackdropGradient = [CAGradientLayer layer];
            _compatBackdropGradient.locations = @[@0.0f, @1.0f];
            [_backgroundView.layer insertSublayer:_compatBackdropGradient atIndex:0];
        }
        UIColor *barColor = presentation.pallete.barBackgroundColor;
        BOOL dark = presentation.pallete.isDark;
        UIColor *topColor = adapted ? [barColor colorWithHueMultiplier:1.0f saturationMultiplier:1.0f brightnessMultiplier:(dark ? 1.12f : 1.03f)] : UIColorRGB(0xf5f7f9);
        UIColor *bottomColor = adapted ? [barColor colorWithHueMultiplier:1.0f saturationMultiplier:1.0f brightnessMultiplier:(dark ? 0.82f : 0.84f)] : UIColorRGB(0xaeb8c2);
        _compatBackdropGradient.colors = @[(id)topColor.CGColor, (id)bottomColor.CGColor];
        _compatBackdropGradient.hidden = false;
    }
    _backgroundView.backgroundColor = [UIColor clearColor];
    _stripeView.backgroundColor = adapted ? presentation.pallete.barSeparatorColor : UIColorRGB(0x6d7884);
}

- (void)installGlossyEntryWithPresentation:(TGPresentation *)presentation
{
    if (_glossyBackgroundImageView == nil)
    {
        _glossyBackgroundImageView = [[UIImageView alloc] initWithImage:[TGGlossyMessagesStyle entryBackgroundImage]];
        _glossyBackgroundImageView.userInteractionEnabled = false;
        [_backgroundView insertSubview:_glossyBackgroundImageView atIndex:0];
        
        _glossyFieldView = [[UIView alloc] init];
        _glossyFieldView.userInteractionEnabled = false;
        [_fieldBackground insertSubview:_glossyFieldView atIndex:0];
        
        _glossyCoverImageView = [[UIImageView alloc] initWithImage:[TGGlossyMessagesStyle entryCoverImage]];
        _glossyCoverImageView.userInteractionEnabled = false;
        [self insertSubview:_glossyCoverImageView aboveSubview:_fieldBackground];
    }
    _glossyFieldView.backgroundColor = presentation.pallete.chatInputBackgroundColor;
    [self og_compat_hideBackdrop];
    _backgroundView.backgroundColor = [TGGlossyMessagesStyle entryExtensionColor];
    _stripeView.backgroundColor = presentation.pallete.barSeparatorColor;
}

- (void)layoutGlossyEntryWithVerticalOffset:(CGFloat)verticalOffset
{
    CGFloat extendedPanelHeight = [self extendedPanelHeight];
    CGFloat entryHeight = MAX(0.0f, self.frame.size.height - extendedPanelHeight);
    _stripeView.hidden = _currentExtendedPanel == nil;
    _glossyBackgroundImageView.frame = CGRectMake(0.0f, extendedPanelHeight, _backgroundView.bounds.size.width, entryHeight);
    
    CGRect fieldFrame = viewFrame(_fieldBackground);
    CGFloat fieldWidth = MAX(0.0f, fieldFrame.size.width - TGModernConversationInputGlossyFieldInset);
    _glossyFieldView.frame = CGRectMake(TGModernConversationInputGlossyFieldInset, verticalOffset + extendedPanelHeight - fieldFrame.origin.y, fieldWidth, entryHeight);
    setViewFrame(_glossyCoverImageView, CGRectMake(fieldFrame.origin.x + TGModernConversationInputGlossyFieldInset, verticalOffset + extendedPanelHeight, fieldWidth, entryHeight));
    
    NSUInteger fieldIndex = [self.subviews indexOfObject:_fieldBackground];
    if (_inputFieldClippingContainer != nil && [self.subviews indexOfObject:_inputFieldClippingContainer] != fieldIndex + 1)
    {
        [self insertSubview:_inputFieldClippingContainer aboveSubview:_fieldBackground];
        [self insertSubview:_glossyCoverImageView aboveSubview:_inputFieldClippingContainer];
    }
}

- (CGRect)glossySendButtonFrameWithVerticalOffset:(CGFloat)verticalOffset
{
    CGFloat width = [self baseButtonWidth] - TGModernConversationInputGlossyButtonSideInset + 1.0f;
    CGFloat bottomInset = [TGMessagesStyle inputFieldInsets].bottom;
    return CGRectMake(self.frame.size.width - _safeAreaInset.right - TGModernConversationInputGlossyButtonSideInset - width, verticalOffset + self.frame.size.height - bottomInset - TGModernConversationInputGlossyButtonHeight, width, TGModernConversationInputGlossyButtonHeight);
}

- (void)configureGlossySendButton:(UIButton *)button
{
    button.titleLabel.font = [TGMessagesStyle sendFont];
    button.titleLabel.shadowOffset = CGSizeMake(0.0f, -1.0f);
    [button setTitle:[TGMessagesStyle sendTitle] forState:UIControlStateNormal];
    [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [button setTitleColor:[UIColor colorWithWhite:1.0f alpha:0.5f] forState:UIControlStateDisabled];
    [button setTitleShadowColor:[UIColor colorWithWhite:0.0f alpha:0.25f] forState:UIControlStateNormal];
    [button setTitleShadowColor:[UIColor colorWithWhite:0.0f alpha:0.1f] forState:UIControlStateDisabled];
    [button setImage:nil forState:UIControlStateNormal];
    [button setBackgroundImage:[TGGlossyMessagesStyle sendButtonImageForState:TGGlossyMessagesSendButtonNormal] forState:UIControlStateNormal];
    [button setBackgroundImage:[TGGlossyMessagesStyle sendButtonImageForState:TGGlossyMessagesSendButtonHighlighted] forState:UIControlStateHighlighted];
    [button setBackgroundImage:[TGGlossyMessagesStyle sendButtonImageForState:TGGlossyMessagesSendButtonDisabled] forState:UIControlStateDisabled];
}

- (void)updateMicButtonIconView
{
    bool glossy = [TGPresentation glossyMessagesStyle];
    if (glossy && _glossyIdleSendButton == nil)
    {
        _glossyIdleSendButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _glossyIdleSendButton.frame = _micButtonIconView.bounds;
        _glossyIdleSendButton.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _glossyIdleSendButton.userInteractionEnabled = false;
        _glossyIdleSendButton.enabled = false;
        [_micButtonIconView addSubview:_glossyIdleSendButton];
    }
    _glossyIdleSendButton.hidden = !glossy;
    if (glossy)
    {
        [self configureGlossySendButton:_glossyIdleSendButton];
        _micButtonIconView.image = nil;
        return;
    }
    _micButtonIconView.image = [self micButtonIcon];
}

- (UIColor *)currentPanelControlColor
{
    return [TGMaterialDesign controlColorForPallete:self.presentation.pallete];
}

- (UIImage *)attachmentIconForPresentation:(TGPresentation *)presentation
{
    if (!TGModernConversationInputCurrentStyle())
        return _messageEditingContext.hasMedia && !TGModernConversationInputTelegramStyle() ? presentation.images.chatInputAttachEditIcon : presentation.images.chatInputAttachIcon;
    return [TGPresentationAssets inputPanelAttachIcon:[self currentPanelControlColor] accentColor:_messageEditingContext.hasMedia ? presentation.pallete.chatInputSendButtonColor : nil];
}

- (UIImage *)panelButtonIcon:(UIImage *)image
{
    if (!TGModernConversationInputCurrentStyle() || image == nil)
        return image;
    return TGTintedImage(image, [self currentPanelControlColor]);
}

- (UIImage *)recordButtonIcon:(UIImage *)image
{
    if (![TGPresentation materialStyle] || image == nil)
        return [self panelButtonIcon:image];
    return TGTintedImage(image, self.presentation.pallete.chatInputSendButtonIconColor);
}

- (bool)embedsRecordButton
{
    return [TGMaterialDesign personalChatEnabled];
}

- (OGCurrentGlassView *)currentGlassViewInView:(UIView *)view existing:(OGCurrentGlassView *)existing
{
    if (existing == nil)
    {
        existing = [[OGCurrentGlassView alloc] init];
        existing.userInteractionEnabled = false;
    }
    if (existing.superview != view)
        [view insertSubview:existing atIndex:0];
    [TGCurrentStyle configureGlassView:existing pallete:self.presentation.pallete];
    if (existing.solidColor != nil)
        return existing;
    UIColor *surface = self.presentation.pallete.collectionMenuCellBackgroundColor;
    if (surface != nil)
    {
        existing.tint = OGCurrentGlassTintCustom;
        existing.customTintColor = [surface colorWithAlphaComponent:existing.level == OGCurrentGlassLevelLive ? 0.85f : 0.94f];
    }
    else
        existing.tint = OGCurrentGlassTintPanel;
    return existing;
}

- (void)updateCurrentStyleDecorationWithPresentation:(TGPresentation *)presentation
{
    bool current = TGModernConversationInputCurrentStyle();
    _currentFieldGlass.hidden = !current;
    _currentAttachGlass.hidden = !current;
    _currentMicGlass.hidden = !current;
    _currentEdgeView.hidden = !current;
    if (!current)
        return;

    if (_currentEdgeView == nil)
    {
        _currentEdgeView = [[OGCurrentEdgeEffectView alloc] initWithFrame:_backgroundView.bounds];
        _currentEdgeView.edge = OGCurrentEdgeBottom;
        [_backgroundView insertSubview:_currentEdgeView atIndex:0];
    }
    UIColor *edgeColor = [TGPresentation materialStyle] ? [TGMaterialDesign pageColorForPallete:presentation.pallete] : presentation.pallete.backgroundColor;
    _currentEdgeView.color = edgeColor != nil ? edgeColor : (presentation.pallete.isDark ? [UIColor blackColor] : [UIColor whiteColor]);

    [self og_compat_hideBackdrop];
    _backgroundView.backgroundColor = [UIColor clearColor];
    _stripeView.hidden = true;
    _fieldBackground.image = nil;
    _currentFieldGlass = [self currentGlassViewInView:self existing:_currentFieldGlass];
    if (_fieldBackground.superview == self)
        [self insertSubview:_currentFieldGlass belowSubview:_fieldBackground];
    _currentAttachGlass = [self currentGlassViewInView:_attachButton existing:_currentAttachGlass];
    _currentMicGlass = [self currentGlassViewInView:_micButton existing:_currentMicGlass];
    _currentFieldGlass.dark = presentation.pallete.isDark;
    if ([TGPresentation materialStyle])
    {
        _currentMicGlass.solidColor = presentation.pallete.chatInputSendButtonColor;
        if ([self embedsRecordButton])
            _currentAttachGlass.solidColor = presentation.pallete.secondaryContainerColor;
    }
}

- (void)layoutCurrentStyleDecoration
{
    if (!TGModernConversationInputCurrentStyle())
        return;

    CGFloat fieldMinHeight = TGModernConversationInputCurrentFieldTextHeight([self fontSize]) + TGModernConversationInputCurrentFieldVerticalPadding;
    CGRect fieldFrame = viewFrame(_fieldBackground);
    CGRect glassFrame = fieldFrame;
    if (_currentExtendedPanel != nil && _currentExtendedPanel.superview == self)
    {
        if (_currentFieldGlass.superview == self)
            [self insertSubview:_currentFieldGlass belowSubview:_currentExtendedPanel];
        CGRect panelFrame = _currentExtendedPanel.frame;
        panelFrame.origin.x = fieldFrame.origin.x;
        panelFrame.size.width = fieldFrame.size.width;
        if (!CGRectEqualToRect(_currentExtendedPanel.frame, panelFrame))
            _currentExtendedPanel.frame = panelFrame;
        if (panelFrame.size.height > FLT_EPSILON)
            glassFrame = CGRectUnion(glassFrame, panelFrame);
    }
    _currentFieldGlass.frame = glassFrame;
    _currentFieldGlass.cornerRadius = CGFloor(MIN(fieldMinHeight, glassFrame.size.height) / 2.0f);

    CGFloat side = TGModernConversationInputFloatingButtonSide();
    CGFloat circleTop = [self baseHeight] - TGModernConversationInputCurrentVerticalInset - CGFloor((fieldMinHeight + side) / 2.0f);
    CGSize attachSize = _attachButton.bounds.size;
    _currentAttachGlass.frame = CGRectMake(CGFloor((attachSize.width - side) / 2.0f), attachSize.height - [self baseHeight] + circleTop, side, side);
    if (_currentAttachGlass != nil && _attachButton.imageView.superview == _attachButton && [_attachButton.subviews objectAtIndex:0] != _currentAttachGlass)
        [_attachButton sendSubviewToBack:_currentAttachGlass];
    CGFloat buttonRadius = [TGPresentation materialStyle] ? CGFloor(side * TGModernConversationInputMaterialCornerShare) : side / 2.0f;
    _currentAttachGlass.cornerRadius = buttonRadius;
    _currentMiniAppGlass.frame = CGRectMake(CGFloor((_miniAppButton.bounds.size.width - side) / 2.0f), _miniAppButton.bounds.size.height - [self baseHeight] + circleTop, side, side);
    _currentMiniAppGlass.cornerRadius = buttonRadius;
    CGSize micSize = _micButton.bounds.size;
    _currentMicGlass.frame = CGRectMake(CGFloor((micSize.width - side) / 2.0f), micSize.height - [self baseHeight] + circleTop, side, side);
    _currentMicGlass.cornerRadius = buttonRadius;
    if ([self embedsRecordButton])
    {
        _currentMicGlass.frame = CGRectInset(_currentMicGlass.frame, TGModernConversationInputEmbeddedButtonInset, TGModernConversationInputEmbeddedButtonInset);
        _currentMicGlass.cornerRadius = _currentMicGlass.frame.size.width / 2.0f;
    }
}

- (void)setMiniAppTitle:(NSString *)title action:(void (^)(void))action
{
    _miniAppAction = [action copy];
    if (_miniAppAction != nil && _miniAppButton == nil)
    {
        _miniAppButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [_miniAppButton addTarget:self action:@selector(miniAppPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_miniAppButton];
    }
    _miniAppButton.accessibilityLabel = title;
    [self updateMiniAppAppearance];
    [self setNeedsLayout];
}

- (void)miniAppPressed
{
    if (_miniAppAction != nil)
        _miniAppAction();
}

- (void)updateMiniAppAppearance
{
    if (_miniAppButton == nil || self.presentation == nil)
        return;
    bool current = TGModernConversationInputCurrentStyle();
    if (current)
        _currentMiniAppGlass = [self currentGlassViewInView:_miniAppButton existing:_currentMiniAppGlass];
    _currentMiniAppGlass.hidden = !current;
    UIColor *color = self.presentation.pallete.chatInputFieldButtonColor;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(26.0f, 26.0f), false, 0.0f);
    if (!current)
    {
        [[color colorWithAlphaComponent:0.14f] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 26, 26) cornerRadius:8] fill];
    }
    [color setFill];
    [color setStroke];
    for (NSInteger row = 0; row < 2; row++)
    {
        for (NSInteger column = 0; column < 2; column++)
        {
            if (current)
            {
                UIBezierPath *tile = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(4 + 11 * column, 4 + 11 * row, 7, 7) cornerRadius:2];
                tile.lineWidth = 2;
                [tile stroke];
            }
            else
                [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(6 + 8 * column, 6 + 8 * row, 6, 6) cornerRadius:1.5f] fill];
        }
    }
    [_miniAppButton setImage:UIGraphicsGetImageFromCurrentImageContext() forState:UIControlStateNormal];
    UIGraphicsEndImageContext();
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _sendButtonWidth = [self sendButtonAreaWidth];
    [self updateMiniAppAppearance];
    
    [self updateSenderAvatar];
    _micButton.pallete = presentation.micButtonPallete;
    
    [self updateAttachButtonContent];
    [self updateSendButtonContent];
    bool branded = [TGPresentation brandedIOS6Style];
    bool glossy = [TGPresentation glossyMessagesStyle];
    bool telegramStyle = TGModernConversationInputTelegramStyle();
    _fieldBackground.image = branded || glossy || telegramStyle ? nil : presentation.images.chatInputFieldImage;
    _telegramFieldView.hidden = !telegramStyle;
    _telegramPanelImageView.hidden = !telegramStyle;
    _telegramShadowImageView.hidden = !telegramStyle;
    _brandedBackgroundImageView.hidden = !branded;
    _brandedFieldImageView.hidden = !branded;
    _glossyBackgroundImageView.hidden = !glossy;
    _glossyFieldView.hidden = !glossy;
    _glossyCoverImageView.hidden = !glossy;
    _stripeView.hidden = branded || telegramStyle || (glossy && _currentExtendedPanel == nil);
    if (branded)
    {
        if (_brandedBackgroundImageView == nil)
        {
            _brandedBackgroundImageView = [[UIImageView alloc] init];
            _brandedBackgroundImageView.userInteractionEnabled = false;
            [_backgroundView insertSubview:_brandedBackgroundImageView atIndex:0];
        }
        if (_brandedFieldImageView == nil)
        {
            _brandedFieldImageView = [[UIImageView alloc] init];
            _brandedFieldImageView.userInteractionEnabled = false;
            _brandedFieldImageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [_fieldBackground insertSubview:_brandedFieldImageView atIndex:0];
        }
        UIEdgeInsets fieldOutsets = UIEdgeInsetsZero;
        _brandedFieldImageView.image = [TGPresentation brandedIOS6InputFieldImageWithOutsets:&fieldOutsets];
        _brandedFieldImageView.frame = CGRectMake(-fieldOutsets.left, -fieldOutsets.top, _fieldBackground.bounds.size.width + fieldOutsets.left + fieldOutsets.right, _fieldBackground.bounds.size.height + fieldOutsets.top + fieldOutsets.bottom);
        _brandedBackgroundSize = CGSizeZero;
        [self og_compat_hideBackdrop];
        _backgroundView.backgroundColor = [TGPresentation brandedIOS6ConversationAppearance].inputPanelExtensionColor;
    }
    else if (telegramStyle)
        [self installTelegramPanelWithPresentation:presentation];
    else if ([TGPresentation classicThemeStyle])
        [self og_compat_installBackdropWithPresentation:presentation];
    else if (glossy)
        [self installGlossyEntryWithPresentation:presentation];
    else
    {
        [self og_compat_hideBackdrop];
        _backgroundView.backgroundColor = presentation.pallete.barBackgroundColor;
        _stripeView.backgroundColor = presentation.pallete.barSeparatorColor;
    }
    [self updateCurrentStyleDecorationWithPresentation:presentation];
    _currentExtendedPanel.pallete = presentation.associatedInputPanelPallete;
    _associatedPanel.pallete = presentation.associatedInputPanelPallete;
    
    _recordDurationLabel.textColor = presentation.pallete.textColor;
    _slideToCancelLabel.textColor = presentation.pallete.secondaryTextColor;
    
    [self updateMicButtonIconView];
    
    UIColor *controlColor = TGModernConversationInputCurrentStyle() ? [[self currentPanelControlColor] colorWithAlphaComponent:0.8f] : nil;
    [_stickerModeButton setImage:(controlColor != nil ? [TGPresentationAssets inputPanelStickersIcon:controlColor] : presentation.images.chatInputStickersIcon) forState:UIControlStateNormal];
    [_commandModeButton setImage:(controlColor != nil ? [TGPresentationAssets inputPanelBotKeyboardIcon:controlColor] : presentation.images.chatInputBotKeyboardIcon) forState:UIControlStateNormal];
    [_slashModeButton setImage:(controlColor != nil ? [TGPresentationAssets inputPanelCommandsIcon:controlColor] : presentation.images.chatInputCommandsIcon) forState:UIControlStateNormal];
    [_broadcastButton setImage:_isBroadcasting ? presentation.images.chatInputBroadcastActiveIcon : presentation.images.chatInputBroadcastIcon  forState:UIControlStateNormal];
    [_keyboardModeButton setImage:(controlColor != nil ? [TGPresentationAssets inputPanelKeyboardIcon:controlColor] : presentation.images.chatInputKeyboardIcon) forState:UIControlStateNormal];
    [_scheduledModeButton setImage:[TGScheduledMessagesAssets inputPanelScheduledIconWithColor:presentation.pallete.chatInputFieldButtonColor] forState:UIControlStateNormal];
    [self updateSendOptionsBadge];
    [_clearButton setImage:presentation.images.chatInputClearIcon forState:UIControlStateNormal];
    
    if ([_panelAccessoryView respondsToSelector:@selector(setPresentation:)])
        [_panelAccessoryView performSelector:@selector(setPresentation:) withObject:presentation];
    
    UIImage *arrowImage = presentation.images.chatInputArrowIcon;
    UIImage *flippedArrowImage = [UIImage imageWithCGImage:arrowImage.CGImage scale:arrowImage.scale orientation:UIImageOrientationDown];
    [_stickersArrowButton setImage:flippedArrowImage forState:UIControlStateNormal];
    [_stickersArrowButton setImage:arrowImage forState:UIControlStateSelected];
    [_stickersArrowButton setImage:arrowImage forState:UIControlStateSelected | UIControlStateHighlighted];
    
    _inputField.textColor = presentation.pallete.chatInputTextColor;
    _inputField.accentColor = presentation.pallete.accentColor;
    
    [self applyKeyboardAppearance:presentation.pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault];
    _progressButtonIndicator.color = presentation.pallete.chatInputFieldButtonColor;
    
    _customKeyboardWrapperView.backgroundColor = presentation.pallete.barBackgroundColor;
    _customKeyboardView.presentation = presentation;
    
    [self _updatePlaceholderImage];
    if (_inputField != nil)
        [self updateInputFieldLayout];
    [self setNeedsLayout];
}

- (CGFloat)currentKeyboardHeight
{
    UIWindow *kbWindow = [[[UIApplication sharedApplication] windows] lastObject];
    NSString *className = NSStringFromClass([kbWindow class]);
    if ([className rangeOfString:@"Keyboard"].location == NSNotFound)
        return _keyboardHeight;
    
    UIView *kbView = [[[[kbWindow subviews] firstObject] subviews] firstObject];
    if (kbView != nil)
        return kbView.frame.size.height;
    
    return 0.0f;
}

- (void)setVideoMessageAvailable:(bool)videoMessageAvailable
{
    _videoMessageAvailable = videoMessageAvailable;
    [self updateButtonIcon];
}

- (void)setVideoMessage:(bool)videoMessage
{
    _videoMessage = videoMessage;
    [self updateButtonIcon];
}

- (void)_updatePlaceholderImage {
    if (self.presentation == nil)
        return;
    [self _updatePlaceholderImage:false];
}

- (void)_updatePlaceholderImage:(bool)animated {
    static int localizationVersion = 0;
    static UIColor *color = nil;
    static UIFont *font = nil;
    static bool usesMessagesStyle = false;
    static UIImage *placeholderImage = nil;
    static UIImage *placeholderCaptionImage = nil;
    static UIImage *placeholderBroadcastImage = nil;
    static UIImage *placeholderSilentBroadcastImage = nil;
    
    UIColor *placeholderColor = TGModernConversationInputCurrentStyle() ? [[self currentPanelControlColor] colorWithAlphaComponent:0.63f] : self.presentation.pallete.chatInputPlaceholderColor;
    CGFloat placeholderFontSize = [self fontSize];
    UIFont *basePlaceholderFont = [self inputFieldFontOfSize:placeholderFontSize];
    
    bool messagesStyle = [TGPresentation messagesStyle];
    if (placeholderImage == nil || usesMessagesStyle != messagesStyle || localizationVersion != TGLocalizedStaticVersion || ![color isEqual:placeholderColor] || ![font isEqual:basePlaceholderFont])
    {
        CGFloat inputPanelWidth = TGScreenSize().width;
        if (TGIsPad())
            inputPanelWidth = 448.0f;
        
        CGFloat maxPlaceholderWidth = inputPanelWidth - [self baseButtonWidth] * 2 - [self inputFieldInternalEdgeInsets].left - 70.0f;
        {
            NSString *placeholderText = messagesStyle ? TGLocalized(@"MessagesStyle.InputPlaceholder") : TGLocalized(@"Conversation.InputTextPlaceholder");
            UIFont *placeholderFont = basePlaceholderFont;
            CGSize placeholderSize = [placeholderText sizeWithFont:placeholderFont];
            placeholderSize.width += 2.0f;
            placeholderSize.height += 2.0f;
            
            UIGraphicsBeginImageContextWithOptions(placeholderSize, false, 0.0f);
            CGContextRef context = UIGraphicsGetCurrentContext();
            CGContextSetFillColorWithColor(context, placeholderColor.CGColor);
            [placeholderText drawAtPoint:CGPointMake(1.0f, 1.0f) withFont:placeholderFont];
            placeholderImage = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
        }
        
        {
            NSString *placeholderText = TGLocalized(@"Conversation.InputTextCaptionPlaceholder");
            UIFont *placeholderFont = basePlaceholderFont;
            CGSize placeholderSize = [placeholderText sizeWithFont:placeholderFont];
            placeholderSize.width += 2.0f;
            placeholderSize.height += 2.0f;
            
            UIGraphicsBeginImageContextWithOptions(placeholderSize, false, 0.0f);
            CGContextRef context = UIGraphicsGetCurrentContext();
            CGContextSetFillColorWithColor(context, placeholderColor.CGColor);
            [placeholderText drawAtPoint:CGPointMake(1.0f, 1.0f) withFont:placeholderFont];
            placeholderCaptionImage = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
        }
        
        {
            CGFloat currentFontSize = placeholderFontSize;
            NSString *placeholderBroadcastText = TGLocalized(@"Conversation.InputTextBroadcastPlaceholder");
            UIFont *placeholderFont = basePlaceholderFont;
            CGSize placeholderSize = [placeholderBroadcastText sizeWithFont:placeholderFont];
            while (placeholderSize.width > maxPlaceholderWidth) {
                currentFontSize -= 1.0f;
                placeholderFont = [self inputFieldFontOfSize:currentFontSize];
                placeholderSize = [placeholderBroadcastText sizeWithFont:placeholderFont];
            }
            placeholderSize.width += 2.0f;
            placeholderSize.height += 2.0f;
            
            UIGraphicsBeginImageContextWithOptions(placeholderSize, false, 0.0f);
            CGContextRef context = UIGraphicsGetCurrentContext();
            CGContextSetFillColorWithColor(context, placeholderColor.CGColor);
            [placeholderBroadcastText drawAtPoint:CGPointMake(1.0f, 1.0f) withFont:placeholderFont];
            placeholderBroadcastImage = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
        }
        
        {
            CGFloat currentFontSize = placeholderFontSize;
            NSString *placeholderSilentBroadcastText = TGLocalized(@"Conversation.InputTextSilentBroadcastPlaceholder");
            UIFont *placeholderFont = basePlaceholderFont;
            CGSize placeholderSize = [placeholderSilentBroadcastText sizeWithFont:placeholderFont];
            while (placeholderSize.width > maxPlaceholderWidth) {
                currentFontSize -= 1.0f;
                placeholderFont = [self inputFieldFontOfSize:currentFontSize];
                placeholderSize = [placeholderSilentBroadcastText sizeWithFont:placeholderFont];
            }
            placeholderSize.width += 2.0f;
            placeholderSize.height += 2.0f;
            
            UIGraphicsBeginImageContextWithOptions(placeholderSize, false, 0.0f);
            CGContextRef context = UIGraphicsGetCurrentContext();
            CGContextSetFillColorWithColor(context, placeholderColor.CGColor);
            [placeholderSilentBroadcastText drawAtPoint:CGPointMake(1.0f, 1.0f) withFont:placeholderFont];
            placeholderSilentBroadcastImage = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
        }
        
        localizationVersion = TGLocalizedStaticVersion;
        color = placeholderColor;
        font = basePlaceholderFont;
        usesMessagesStyle = messagesStyle;
    }
    
    if (animated) {
        UIImageView *previousPlaceholder = [[UIImageView alloc] initWithImage:_inputFieldPlaceholder.image];
        previousPlaceholder.frame = _inputFieldPlaceholder.frame;
        previousPlaceholder.alpha = _inputFieldPlaceholder.alpha;
        previousPlaceholder.hidden = _inputFieldPlaceholder.hidden;
        [_inputFieldPlaceholder.superview insertSubview:previousPlaceholder aboveSubview:_inputFieldPlaceholder];
        [UIView animateWithDuration:0.25 animations:^{
            previousPlaceholder.alpha = 0.0f;
        } completion:^(__unused BOOL finished) {
            [previousPlaceholder removeFromSuperview];
        }];
    }
    if (_inputDisabled) {
        _inputFieldPlaceholder.image = placeholderImage;
    } else if (_messageEditingContext != nil) {
        if (_messageEditingContext.isCaption)
            _inputFieldPlaceholder.image = placeholderCaptionImage;
        else
            _inputFieldPlaceholder.image = placeholderImage;
    } else if (_paidMessageStars > 0) {
        CGFloat paidInputPanelWidth = TGIsPad() ? 448.0f : TGScreenSize().width;
        _inputFieldPlaceholder.image = [self _paidPlaceholderImageWithColor:placeholderColor fontSize:placeholderFontSize maxWidth:paidInputPanelWidth - [self baseButtonWidth] * 2 - [self inputFieldInternalEdgeInsets].left - 70.0f];
    } else if (_canBroadcast || _isAlwaysBroadcasting) {
        _inputFieldPlaceholder.image = _isBroadcasting ? placeholderBroadcastImage : placeholderSilentBroadcastImage;
    } else if (_isChannel) {
        _inputFieldPlaceholder.image = placeholderImage;
    } else {
        _inputFieldPlaceholder.image = placeholderImage;
    }
    [_inputFieldPlaceholder sizeToFit];
    setViewFrame(_inputFieldPlaceholder, CGRectMake([self inputFieldPlaceholderOrigin].x, [self inputFieldPlaceholderOrigin].y, _inputFieldPlaceholder.frame.size.width, _inputFieldPlaceholder.frame.size.height));
    if (animated) {
        _inputFieldPlaceholder.alpha = 0.0;
        [UIView animateWithDuration:0.25 animations:^{
            _inputFieldPlaceholder.alpha = 1.0f;
        }];
    }
}

- (CGFloat)fontSize
{
    CGFloat fontSize = MAX(TGPresentation.fontSize, TGModernConversationInputDefaultFontSize);
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6ConversationAppearance].inputFieldFont.pointSize + fontSize - TGModernConversationInputDefaultFontSize;
    if ([TGPresentation glossyMessagesStyle] || TGModernConversationInputTelegramStyle())
        return fontSize - 1.0f;
    return fontSize;
}

- (UIFont *)inputFieldFont
{
    return [self inputFieldFontOfSize:[self fontSize]];
}

- (UIFont *)inputFieldFontOfSize:(CGFloat)size
{
    if ([TGPresentation brandedIOS6Style])
        return [[TGPresentation brandedIOS6ConversationAppearance].inputFieldFont fontWithSize:size];
    return TGSystemFontOfSize(size);
}

- (HPGrowingTextView *)maybeInputField
{
    return _inputField;
}

- (HPGrowingTextView *)inputField
{
    if (_inputField == nil)
    {
        CGRect inputFieldClippingFrame = _fieldBackground.frame;
        inputFieldClippingFrame.size.width -= _panelAccessoryView.frame.size.width;
        _inputFieldClippingContainer = [[UIView alloc] initWithFrame:inputFieldClippingFrame];
        _inputFieldClippingContainer.clipsToBounds = true;
        [self addSubview:_inputFieldClippingContainer];
        
        UIEdgeInsets inputFieldInternalEdgeInsets = [self inputFieldInternalEdgeInsets];
        
        _inputField = [[HPGrowingTextView alloc] initWithKeyCommandController:TGAppDelegateInstance.keyCommandController];
        _inputField.frame = CGRectMake(inputFieldInternalEdgeInsets.left, inputFieldInternalEdgeInsets.top, MAX(1.0f, _inputFieldClippingContainer.frame.size.width - inputFieldInternalEdgeInsets.left), _inputFieldClippingContainer.frame.size.height);
        _inputField.placeholderView = _inputFieldPlaceholder;
        _inputField.font = [self inputFieldFont];
        _inputField.clipsToBounds = true;
        _inputField.backgroundColor = nil;
        _inputField.opaque = false;
        _inputField.internalTextView.backgroundColor = nil;
        _inputField.internalTextView.opaque = false;
        _inputField.internalTextView.contentMode = UIViewContentModeLeft;
        _inputField.textColor = self.presentation.pallete.chatInputTextColor;
        _inputField.accentColor = self.presentation.pallete.accentColor;
        _inputField.maxNumberOfLines = [self _maxNumberOfLinesForSize:_parentSize];
        _inputField.delegate = self;
        _inputField.showPlaceholderWhenFocussed = true;
        _inputField.internalTextView.returnKeyType = [TGOnegramSettings boolForKey:TGOnegramSettingInputSendWithReturn] ? UIReturnKeySend : UIReturnKeyDefault;
        _inputField.internalTextView.keyboardAppearance = self.presentation.pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
        
        if (TGAppDelegateInstance.keyCommandController == nil)
            _inputField.receiveKeyCommands = true;
        
        _inputField.internalTextView.scrollIndicatorInsets = UIEdgeInsetsMake(-inputFieldInternalEdgeInsets.top + 9.0f, 0, 11 - TGRetinaPixel, 5.0);
        
        [_inputFieldClippingContainer addSubview:_inputField];
        
        [self updateInputFieldLayout];
    }
    
    return _inputField;
}

- (BOOL)growingTextViewEnabled:(HPGrowingTextView *)__unused growingTextView
{
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(isInputPanelTextEnabled:)])
        return [delegate isInputPanelTextEnabled:self];
    
    return true;
}

- (BOOL)growingTextViewShouldBeginEditing:(HPGrowingTextView *)__unused growingTextView
{
    if (self.isCustomKeyboardExpanded)
        [self setCustomKeyboardExpanded:false animated:true];
    [self setCustomKeyboard:nil animated:false force:false];
    return true;
}

- (void)growingTextViewDidBeginEditing:(HPGrowingTextView *)__unused growingTextView
{
    [self updateAssociatedPanelVisibility:true];
    
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelFocused:)])
        [delegate inputPanelFocused:self];
    
    [self updateModeButtonVisibility:true reset:false];
}

- (void)replaceMention:(NSString *)mention username:(bool)username userId:(int64_t)userId {
    [TGModernConversationInputTextPanel replaceMention:mention inputField:_inputField username:username userId:userId];
}

+ (void)replaceMention:(NSString *)mention inputField:(HPGrowingTextView *)inputField {
    [self replaceMention:mention inputField:inputField username:true userId:0];
}

+ (void)replaceMention:(NSString *)mention inputField:(HPGrowingTextView *)inputField username:(bool)username userId:(int64_t)userId
{
    [HPGrowingTextView replaceMention:mention inputField:inputField username:username userId:userId];
}

- (void)replaceHashtag:(NSString *)hashtag
{
    [TGModernConversationInputTextPanel replaceHashtag:hashtag inputField:_inputField];
}

+ (void)replaceHashtag:(NSString *)hashtag inputField:(HPGrowingTextView *)inputField
{
    [HPGrowingTextView replaceHashtag:hashtag inputField:inputField];
}

- (NSString *)_inputTextForText:(NSString *)text byAddingString:(NSString *)string
{
    NSString *newText = nil;
    if (text.length > 0 && [[text substringFromIndex:text.length - 1] hasNonWhitespaceCharacters])
        newText = [NSString stringWithFormat:@"%@ %@", text, string];
    else
        newText = [NSString stringWithFormat:@"%@%@", text, string];
    
    return newText;
}

- (void)startMention
{
    self.inputField.text = [self _inputTextForText:self.inputField.text byAddingString:@"@"];
    
    self.inputField.internalTextView.enableFirstResponder = true;
    [self.inputField becomeFirstResponder];
}

- (void)startHashtag
{
    self.inputField.text = [self _inputTextForText:self.inputField.text byAddingString:@"#"];
    
    self.inputField.internalTextView.enableFirstResponder = true;
    [self.inputField becomeFirstResponder];
}

- (void)startCommand
{
    if (self.inputField.text.length > 0 && [self.inputField.text hasNonWhitespaceCharacters])
        return;
    
    self.inputField.text = @"/";
    self.inputField.internalTextView.enableFirstResponder = true;
    [self.inputField becomeFirstResponder];
}

+ (NSString *)linkCandidateInText:(NSString *)text
{
    if (text == nil) {
        return nil;
    }
    if ([text rangeOfString:@"http://" options:NSCaseInsensitiveSearch].location == NSNotFound && [text rangeOfString:@"https://" options:NSCaseInsensitiveSearch].location == NSNotFound)
    {
        return nil;
    }
    
    static NSDataDetector *dataDetector = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
                  {
                      dataDetector = [NSDataDetector dataDetectorWithTypes:(int)(NSTextCheckingTypeLink) error:NULL];
                  });
    
    __block NSString *linkCandidate = nil;
    [dataDetector enumerateMatchesInString:text options:0 range:NSMakeRange(0, text.length) usingBlock:^(NSTextCheckingResult *result, __unused NSMatchingFlags flags, BOOL *stop)
     {
         NSString *lowercaseScheme = [[result URL].scheme lowercaseString];
         if ([lowercaseScheme isEqualToString:@"http"] || [lowercaseScheme isEqualToString:@"https"])
         {
             linkCandidate = [[result URL] absoluteString];
             if (stop)
                *stop = true;
         }
     }];
    
    return linkCandidate;
}

- (void)updateInputQueries:(HPGrowingTextView *)growingTextView
{
    id delegate = self.delegate;
    NSString *text = growingTextView.text;
    int textLength = (int)text.length;

    NSInteger idx = (NSInteger)growingTextView.internalTextView.selectedRange.location;
    idx = growingTextView.internalTextView.selectedRange.length == 0 ? idx - 1 : -1;
    
    NSString *candidateMention = nil;
    bool candidateMentionStartOfLine = false;
    NSString *candidateMentionText = nil;
    NSString *candidateHashtag = nil;
    NSString *candidateCommand = nil;
    NSString *candidateAlphacode = nil;
    
    static NSCharacterSet *characterSet = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
                  {
                      characterSet = [NSCharacterSet alphanumericCharacterSet];
                  });
    
    if (idx >= 0 && idx < textLength)
    {
        for (NSInteger i = idx; i >= 0; i--)
        {
            unichar c = [text characterAtIndex:i];
            unichar previousC = 0;
            if (i > 0)
                previousC = [text characterAtIndex:i - 1];
            if (c == '@' && (previousC == 0 || ![HPGrowingTextView isMentionCharacter:previousC]))
            {
                if (i == idx) {
                    candidateMention = @"";
                    candidateMentionStartOfLine = i == 0;
                }
                else
                {
                    @try {
                        candidateMention = [text substringWithRange:NSMakeRange(i + 1, idx - i)];
                        candidateMentionStartOfLine = i == 0;
                    } @catch(NSException *e) { }
                }
                break;
            }
            
            if (![HPGrowingTextView isMentionCharacter:c])
                break;
        }
    }
    
    if (candidateMention == nil)
    {
        if (textLength != 0 && idx >= 0 && idx < textLength) {
            unichar c = [text characterAtIndex:0];
            if (c == '@') {
                for (NSInteger i = 1; i <= idx; i++) {
                    c = [text characterAtIndex:i];
                    if (![characterSet characterIsMember:c] && c != '_') {
                        if (c == ' ') {
                            @try {
                                NSInteger limit = textLength;
                                for (NSInteger j = i + 1; j < textLength; j++) {
                                    unichar c = [text characterAtIndex:j];
                                    if (c == '\n') {
                                        limit = j;
                                        break;
                                    }
                                }
                                candidateMention = [text substringWithRange:NSMakeRange(1, i - 1)];
                                candidateMentionText = [text substringWithRange:NSMakeRange(i + 1, limit - i - 1)];
                            } @catch(NSException *e) {
                            }
                        }
                        
                        break;
                    }
                }
            }
        }
        
        if (candidateMention == nil || candidateMentionText == nil) {
            if (idx >= 0 && idx < textLength)
            {
                for (NSInteger i = idx; i >= 0; i--)
                {
                    unichar c = [text characterAtIndex:i];
                    if (c == '#')
                    {
                        if (i == idx)
                            candidateHashtag = @"";
                        else
                        {
                            @try {
                                candidateHashtag = [text substringWithRange:NSMakeRange(i + 1, idx - i)];
                            } @catch(NSException *e) { }
                        }
                        
                        break;
                    }
                    
                    if (c == ' ' || (![characterSet characterIsMember:c] && c != '_'))
                        break;
                }
            }
            
            if (candidateHashtag == nil)
            {
                if (idx >= 0 && idx < textLength)
                {
                    for (NSInteger i = idx; i >= 0; i--)
                    {
                        unichar c = [text characterAtIndex:i];
                        if (c == '/' && i == 0)
                        {
                            if (i == idx)
                                candidateCommand = @"";
                            else
                            {
                                @try {
                                    candidateCommand = [text substringWithRange:NSMakeRange(i + 1, idx - i)];
                                } @catch(NSException *e) { }
                            }
                            
                            break;
                        }
                        
                        if (c == ' ' || (![characterSet characterIsMember:c] && c != '_'))
                            break;
                    }
                }
            }
            
            if (candidateCommand == nil)
            {
                if (idx >= 0 && idx < textLength)
                {
                    for (NSInteger i = idx; i >= 0; i--)
                    {
                        unichar c = [text characterAtIndex:i];
                        unichar previousC = 0;
                        if (i > 0)
                            previousC = [text characterAtIndex:i - 1];
                        if (c == ':' && (previousC == 0 || ![characterSet characterIsMember:previousC]))
                        {
                            if (i == idx) {
                                candidateAlphacode = nil;
                            }
                            else
                            {
                                @try {
                                    candidateAlphacode = [text substringWithRange:NSMakeRange(i + 1, idx - i)];
                                } @catch(NSException *e) { }
                            }
                            break;
                        }
                        
                        if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'))
                            break;
                    }
                }
            }
        }
    }
    
    _og_alphacodeWordMode = false;
    if (candidateAlphacode == nil && candidateMention == nil && candidateHashtag == nil && candidateCommand == nil && idx >= 0 && idx < textLength && [TGOnegramSettings boolForKey:TGOnegramSettingMessagesEmojiHints])
    {
        NSInteger start = idx;
        while (start >= 0)
        {
            unichar c = [text characterAtIndex:start];
            if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')))
                break;
            start--;
        }
        NSInteger length = idx - start;
        if (length >= 3 && length <= 24)
        {
            NSString *word = [[text substringWithRange:NSMakeRange(start + 1, length)] lowercaseString];
            if (![word isEqualToString:_emojiHintWord])
            {
                _emojiHintWord = word;
                _emojiHintWordMatches = false;
                NSCharacterSet *codeDelimiters = [NSCharacterSet characterSetWithCharactersInString:@":"];
                for (TGAlphacodeEntry *entry in [TGEmojiSuggestions suggestionsForQuery:word])
                {
                    NSString *code = [[entry.code stringByTrimmingCharactersInSet:codeDelimiters] lowercaseString];
                    if ([code isEqualToString:word])
                    {
                        _emojiHintWordMatches = true;
                        break;
                    }
                }
            }
            if (_emojiHintWordMatches)
            {
                candidateAlphacode = word;
                _og_alphacodeWordMode = true;
            }
        }
    }
    
    if (candidateMention.length != 0 && [candidateMention hasSuffix:@"bot"] && candidateMentionText == nil && _contextBotMode != nil) {
        candidateMentionText = @"";
    }
    
    if (candidateMentionText == nil) {
        if ([delegate respondsToSelector:@selector(inputPanelMentionEntered:mention:startOfLine:)])
            [delegate inputPanelMentionEntered:self mention:candidateMentionText == nil ? candidateMention : nil startOfLine:candidateMentionStartOfLine];
        
        if ([delegate respondsToSelector:@selector(inputPanelMentionTextEntered:mention:text:)]) {
            [delegate inputPanelMentionTextEntered:self mention:candidateMention text:candidateMentionText];
        }
    } else {
        if ([delegate respondsToSelector:@selector(inputPanelMentionTextEntered:mention:text:)])
            [delegate inputPanelMentionTextEntered:self mention:candidateMention text:candidateMentionText];
        
        if ([delegate respondsToSelector:@selector(inputPanelMentionEntered:mention:startOfLine:)])
            [delegate inputPanelMentionEntered:self mention:candidateMentionText == nil ? candidateMention : nil startOfLine:candidateMentionStartOfLine];
    }
    
    if ([delegate respondsToSelector:@selector(inputPanelHashtagEntered:hashtag:)])
        [delegate inputPanelHashtagEntered:self hashtag:candidateHashtag];
    
    if ([delegate respondsToSelector:@selector(inputPanelCommandEntered:command:)])
        [delegate inputPanelCommandEntered:self command:candidateCommand];
    
    if ([delegate respondsToSelector:@selector(inputPanelAlphacodeEntered:alphacode:)])
        [delegate inputPanelAlphacodeEntered:self alphacode:candidateAlphacode];
    
}

- (void)growingTextViewDidChangeSelection:(HPGrowingTextView *)growingTextView
{
    [self updateInputQueries:growingTextView];
}

- (void)growingTextViewDidChange:(HPGrowingTextView *)growingTextView afterSetText:(bool)afterSetText afterPastingText:(bool)afterPastingText
{
    NSString *currentText = growingTextView.text;
    NSUInteger previousLength = _ogPreviousInputLength;
    _ogPreviousInputLength = currentText.length;
    if (!afterSetText && !afterPastingText && currentText.length == previousLength + 1 && [currentText hasSuffix:@"="] && [TGOnegramSettings boolForKey:TGOnegramSettingInputCalculator] && growingTextView.internalTextView.selectedRange.location == currentText.length)
    {
        NSString *result = [TGOnegramCalculator completionForText:currentText];
        if (result.length != 0)
        {
            NSString *completedText = [currentText stringByAppendingString:result];
            _ogPreviousInputLength = completedText.length;
            [growingTextView setText:completedText];
            growingTextView.internalTextView.selectedRange = NSMakeRange(completedText.length, 0);
            return;
        }
    }
    if (!afterSetText && ![growingTextView.text isEqualToString:@"@gif "]) {
        _removeGifTabTextOnDeactivation = false;
    }
    
    id delegate = self.delegate;
    
    NSString *text = growingTextView.text;
    bool hasNonWhitespace = [text hasNonWhitespaceCharacters];
    
    [self updateInputQueries:growingTextView];

    if (_linkParsingDisposable == nil)
        _linkParsingDisposable = [[SMetaDisposable alloc] init];
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    SSignal *linkSignal = [[[[[SSignal complete] delay:0.15 onQueue:[SQueue concurrentDefaultQueue]] then:[SSignal single:text ?: @""]] map:^id(NSString *value) {
        return [TGModernConversationInputTextPanel linkCandidateInText:value] ?: @"";
    }] deliverOn:[SQueue mainQueue]];
    [_linkParsingDisposable setDisposable:[linkSignal startWithNext:^(NSString *link) {
        TGModernConversationInputTextPanel *panel = weakSelf;
        id<TGModernConversationInputTextPanelDelegate> currentDelegate = (id<TGModernConversationInputTextPanelDelegate>)panel.delegate;
        if (panel != nil && [currentDelegate respondsToSelector:@selector(inputPanelLinkParsed:link:probablyComplete:)])
            [currentDelegate inputPanelLinkParsed:panel link:link.length == 0 ? nil : link probablyComplete:afterPastingText];
    }]];
    
    bool sendButtonEnabled = hasNonWhitespace;
    if ([delegate respondsToSelector:@selector(inputPanelSendShouldBeAlwaysEnabled:)])
    {
        if ([delegate inputPanelSendShouldBeAlwaysEnabled:self])
            sendButtonEnabled = true;
    }
    
    _sendButton.enabled = sendButtonEnabled;
    
    if ([delegate respondsToSelector:@selector(inputPanelTextChanged:text:)])
        [delegate inputPanelTextChanged:self text:text];
    
    bool animated = !afterSetText;
    [self updateSendButtonVisibility:animated];
    [self updateModeButtonVisibility:animated reset:false];
    
    if (!afterSetText)
    {
        if (hasNonWhitespace)
        {
            id delegate = self.delegate;
            if ([delegate respondsToSelector:@selector(inputTextPanelHasIndicatedTypingActivity:)])
                [delegate inputTextPanelHasIndicatedTypingActivity:self];
        }
    }
    
    if (!hasNonWhitespace)
    {
        id delegate = self.delegate;
        if ([delegate respondsToSelector:@selector(inputTextPanelHasCancelledTypingActivity:)])
            [delegate inputTextPanelHasCancelledTypingActivity:self];
    }
    
    if (_contextPlaceholderLabel.superview != nil) {
        [self setNeedsLayout];
    }
}

- (void)updateAttachButtonVisibility
{
    bool hidden = (_messageEditingContext != nil && !_messageEditingContext.hasMedia);
    [UIView animateWithDuration:0.15 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState animations:^
    {
        _attachButton.alpha = hidden ? 0.25f : 1.0f;
    } completion:^(BOOL finished) {
        if (finished)
            _attachButton.userInteractionEnabled = !hidden;
    }];
    
}

- (void)updateModeButtonVisibility
{
    [self updateModeButtonVisibility:false reset:false];
}

- (void)og_compat_swapModeButtons
{
    bool keyboardUp = _customKeyboardView != nil;
    TGModernButton *vanishing = keyboardUp ? _stickerModeButton : _keyboardModeButton;
    TGModernButton *appearing = keyboardUp ? _keyboardModeButton : _stickerModeButton;

    for (NSString *keyPath in @[@"transform", @"opacity"])
        removeViewAnimation(vanishing, keyPath);
    vanishing.alpha = 0.0f;
    vanishing.userInteractionEnabled = false;
    vanishing.hidden = true;
    appearing.hidden = false;
}

- (void)updateModeButtonVisibility:(bool)animated reset:(bool)reset
{
    [self og_compat_swapModeButtons];

    NSMutableArray *commands = [[NSMutableArray alloc] init];
    if ([self currentlyDisplayingContextResult]) {
        if (_displayProgress) {
            [commands addObject:_progressButton];
        } else {
            [commands addObject:_clearButton];
        }
    } else {
        if (_messageEditingContext == nil) {
            if (_customKeyboardView != nil) {
                [commands addObject:_keyboardModeButton];
                
                if (_canBroadcast && !_isAlwaysBroadcasting) {
                    [commands addObject:_broadcastButton];
                }
                
                if (_scheduledMessagesCount != 0 && _inputField.text.length == 0) {
                    [commands addObject:_scheduledModeButton];
                }
            } else
            {
                if (reset || _inputField.text.length == 0)
                {
                    [commands addObject:_stickerModeButton];
                    if ([self currentReplyMarkup] != nil)
                        [commands addObject:_commandModeButton];
                    else if (_hasBots)
                        [commands addObject:_slashModeButton];
                    
                    if (_canBroadcast && !_isAlwaysBroadcasting)
                        [commands addObject:_broadcastButton];
                    
                    if (_scheduledMessagesCount != 0)
                        [commands addObject:_scheduledModeButton];
                }
                
                if (_displayProgress) {
                    [commands addObject:_progressButton];
                }
            }
        }
    }
    [self setModeButtons:commands forceLayout:reset animated:animated];
}

- (void)resetSendButtonArtwork
{
    static const UIControlState artworkStates[] = { UIControlStateNormal, UIControlStateHighlighted, UIControlStateDisabled };
    for (size_t i = 0; i < sizeof(artworkStates) / sizeof(artworkStates[0]); i++)
    {
        [_sendButton setBackgroundImage:nil forState:artworkStates[i]];
        [_sendButton setTitleShadowColor:nil forState:artworkStates[i]];
    }
    _sendButton.titleLabel.adjustsFontSizeToFitWidth = false;
    _sendButton.titleEdgeInsets = UIEdgeInsetsZero;
}

- (void)showSendButtonTitle:(NSString *)title icon:(UIImage *)icon
{
    [_sendButton setTitle:title forState:UIControlStateNormal];
    [_sendButton setImage:icon forState:UIControlStateNormal];
}

- (void)updateSendButtonContent
{
    TGPresentation *presentation = self.presentation;
    if ([TGPresentation glossyMessagesStyle])
    {
        [self configureGlossySendButton:_sendButton];
        return;
    }
    if (TGModernConversationInputTelegramStyle())
    {
        [self configureTelegramSendButton];
        return;
    }
    
    [self resetSendButtonArtwork];
    if ([TGPresentation messagesStyle] && !_hasEditingButton)
    {
        _sendButton.titleLabel.font = [TGMessagesStyle sendFont];
        [_sendButton setTitleColor:presentation.pallete.chatInputSendButtonColor forState:UIControlStateNormal];
        [_sendButton setTitleColor:[TGMessagesStyle captionColor] forState:UIControlStateDisabled];
        [self showSendButtonTitle:[TGMessagesStyle sendTitle] icon:nil];
        return;
    }
    
    TGPresentationImages *images = presentation.images;
    [self showSendButtonTitle:nil icon:_hasEditingButton ? images.chatInputConfirmIcon : images.chatInputSendIcon];
}

- (void)updateSendButtonVisibility
{
    [self updateSendButtonVisibility:false];
}

- (void)updateCurrentSendInField:(bool)sendInField animated:(bool)animated
{
    if (!TGModernConversationInputCurrentStyle() || _currentSendInField == sendInField)
        return;
    _currentSendInField = sendInField;
    [self updateInputFieldLayout];
    if (animated && iosMajorVersion() >= 7)
    {
        [UIView animateWithDuration:0.4 delay:0.0 usingSpringWithDamping:1.5 initialSpringVelocity:0.0 options:UIViewAnimationOptionBeginFromCurrentState animations:^
        {
            [self setNeedsLayout];
            [self layoutIfNeeded];
        } completion:nil];
    }
    else
        [self setNeedsLayout];
}

- (void)setSendTitleVisible:(bool)sendTitleVisible
{
    if (_sendTitleVisible == sendTitleVisible)
        return;
    _sendTitleVisible = sendTitleVisible;
    if (!TGModernConversationInputFlatMessagesStyle() || [self senderAreaWidth] < FLT_EPSILON || _inputField == nil || _parentSize.width < FLT_EPSILON)
        return;
    
    CGFloat previousHeight = _inputField.frame.size.height;
    [self updateInputFieldLayout];
    if (ABS(_inputField.frame.size.height - previousHeight) > FLT_EPSILON)
        [_inputField notifyHeight];
    [self setNeedsLayout];
}

- (void)updateSendButtonVisibility:(bool)animated
{
    if (_recording)
    {
        [self updateCurrentSendInField:false animated:false];
        TGModernConversationInputStopButtonAnimations(_sendButton);
        _sendButton.userInteractionEnabled = false;
        _sendButton.alpha = 0.0f;
        _sendButton.hidden = true;
        TGModernConversationInputStopButtonAnimations(_stickersArrowButton);
        _stickersArrowButton.userInteractionEnabled = false;
        _stickersArrowButton.alpha = 0.0f;
        _stickersArrowButton.hidden = true;
        _micButton.hidden = false;
        _micButton.userInteractionEnabled = true;
        _micButton.alpha = 1.0f;
        return;
    }

    if ([self currentlyDisplayingContextResult]) {
        _sendButton.userInteractionEnabled = false;
        _sendButton.alpha = 0.0f;
        
        _micButton.userInteractionEnabled = false;
        _micButton.alpha = 0.0f;
        
        _stickersArrowButton.userInteractionEnabled = false;
        _stickersArrowButton.alpha = 0.0f;
        if (iosMajorVersion() < 7)
        {
            _sendButton.hidden = true;
            _micButton.hidden = true;
            _stickersArrowButton.hidden = true;
        }
        return;
    }
    
    bool hidden = _inputField == nil || _inputField.text.length == 0;
    
    if (!hidden)
    {
        NSString *text = _inputField.text;
        NSUInteger length = text.length;
        bool foundNonWhitespace = false;
        for (NSUInteger i = 0; i < length; i++)
        {
            unichar c = [text characterAtIndex:i];
            if (c != ' ' && c != '\n')
            {
                foundNonWhitespace = true;
                break;
            }
        }
        
        if (!foundNonWhitespace)
            hidden = true;
    }
    
    if (_messageEditingContext != nil) {
        if (!_hasEditingButton)
        {
            _hasEditingButton = true;
            [self updateSendButtonContent];
        }
        
        if (_messageEditingContext.isCaption) {
            _sendButton.enabled = true;
        } else {
            _sendButton.enabled = !hidden;
        }
        hidden = false;
    } else {
        if (_hasEditingButton)
        {
            _hasEditingButton = false;
            [self updateSendButtonContent];
        }
        
        _sendButton.enabled = true;
        id delegate = self.delegate;
        if ([delegate respondsToSelector:@selector(inputPanelSendShouldBeAlwaysEnabled:)])
        {
            if ([delegate inputPanelSendShouldBeAlwaysEnabled:self])
                hidden = false;
        }
    }
    
    if (iosMajorVersion() < 7 || [TGPresentation glossyMessagesStyle])
        animated = false;
    
    UIButton *appearingButton;
    NSArray *disappearingButtons;
    if (!TGIsPad() && [_customKeyboardView isKindOfClass:[TGStickerKeyboardView class]] && !_stickerKeyboardView.isGif)
    {
        appearingButton = _stickersArrowButton;
        disappearingButtons = @[_micButton, _sendButton];
    }
    else
    {
        if (hidden)
        {
            appearingButton = _micButton;
            disappearingButtons = TGIsPad() ? @[_sendButton] : @[_sendButton, _stickersArrowButton];
        }
        else
        {
            appearingButton = _sendButton;
            disappearingButtons = TGIsPad() ? @[_micButton] : @[_micButton, _stickersArrowButton];
        }
    }
    
    appearingButton.userInteractionEnabled = true;
    
    for (UIButton *button in disappearingButtons)
        button.userInteractionEnabled = false;

    [self updateCurrentSendInField:appearingButton == _sendButton animated:animated];
    [self setSendTitleVisible:appearingButton == _sendButton];
    
    if (iosMajorVersion() < 7)
    {
        NSArray *buttons = TGIsPad() ? @[_sendButton, _micButton] : @[_sendButton, _micButton, _stickersArrowButton];
        for (UIButton *button in buttons)
        {
            removeViewAnimation(button, @"transform");
            removeViewAnimation(button, @"opacity");
            [button.layer removeAllAnimations];
            button.transform = CGAffineTransformIdentity;
            bool active = button == appearingButton;
            button.userInteractionEnabled = active;
            button.alpha = active ? 1.0f : 0.0f;
            button.hidden = !active;
        }
        return;
    }

    _sendButton.hidden = false;
    _micButton.hidden = false;
    _stickersArrowButton.hidden = false;
    
    if (animated)
    {
        OGCompatCommitPresentedTransform(appearingButton);
        
        OGCompatCommitPresentedOpacity(appearingButton);
        
        for (UIButton *button in disappearingButtons)
        {
            OGCompatCommitPresentedTransform(button);
        }
        
        for (UIButton *button in disappearingButtons)
        {
            OGCompatCommitPresentedOpacity(button);
        }
        
        if ((appearingButton.transform.a < 0.3f || appearingButton.transform.a > 1.0f) || appearingButton.alpha < FLT_EPSILON)
            appearingButton.transform = CGAffineTransformMakeScale(0.3f, 0.3f);
        
        [UIView animateWithDuration:0.4 delay:0.0 usingSpringWithDamping:1.5 initialSpringVelocity:0.0 options:UIViewAnimationOptionBeginFromCurrentState animations:^
         {
             appearingButton.transform = CGAffineTransformIdentity;
             for (UIButton *button in disappearingButtons)
             {
                 button.transform = CGAffineTransformMakeScale(0.001f, 0.001f);
             }
         } completion:nil];
        
        [UIView animateWithDuration:0.15 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState animations:^
         {
             appearingButton.alpha = 1.0f;
             
             for (UIButton *button in disappearingButtons)
             {
                 button.alpha = 0.0f;
             }
         } completion:nil];
    }
    else
    {
        TGModernConversationInputStopButtonAnimations(_sendButton);
        TGModernConversationInputStopButtonAnimations(_micButton);
        TGModernConversationInputStopButtonAnimations(_stickersArrowButton);
        
        appearingButton.alpha = 1.0f;
        
        for (UIButton *button in disappearingButtons)
        {
            button.alpha = 0.0f;
        }
    }
}

- (void)fieldBackgroundTapGesture:(UILongPressGestureRecognizer *)__unused recognizer
{
    if (self.maybeInputField.isFirstResponder && _customKeyboardView != nil)
    {
        [self keyboardModeButtonPressed];
    }
    else
    {
        [self inputField].internalTextView.enableFirstResponder = true;
        [[self inputField].internalTextView becomeFirstResponder];
    }
}

- (void)setMessageEffectPeerId:(int64_t)messageEffectPeerId
{
    _messageEffectPeerId = messageEffectPeerId;
    [self updateMessageEffectBadge];
}

- (void)messageEffectStateChanged:(NSNotification *)__unused notification
{
    [self updateMessageEffectBadge];
}

- (void)updateMessageEffectBadge
{
    TGMessageEffect *effect = _messageEffectPeerId != 0 ? [TGMessageEffects effectWithId:[TGMessageEffects pendingEffectIdForPeerId:_messageEffectPeerId]] : nil;
    if (effect == nil)
    {
        _effectBadgeButton.hidden = true;
        return;
    }
    if (_effectBadgeButton == nil)
    {
        _effectBadgeButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _effectBadgeButton.titleLabel.font = TGSystemFontOfSize(13.0f);
        _effectBadgeButton.accessibilityLabel = TGLocalized(@"MessageEffects.Remove");
        [_effectBadgeButton addTarget:self action:@selector(effectBadgePressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_effectBadgeButton];
    }
    [_effectBadgeButton setTitle:effect.emoticon forState:UIControlStateNormal];
    _effectBadgeButton.hidden = false;
    [self setNeedsLayout];
}

- (void)effectBadgePressed
{
    [TGMessageEffects setPendingEffectId:0 forPeerId:_messageEffectPeerId];
}

- (void)setScheduledMessagesPeerId:(int64_t)scheduledMessagesPeerId
{
    _scheduledMessagesPeerId = scheduledMessagesPeerId;
    [self updateSendOptionsBadge];
    [self updateScheduledMessagesCount];
    if (scheduledMessagesPeerId != 0)
        [TGScheduledMessages refreshPeerId:scheduledMessagesPeerId force:false];
    if ([self og_quickRepliesAvailable])
    {
        static CFAbsoluteTime lastRefresh = 0.0;
        if (lastRefresh == 0.0 || CFAbsoluteTimeGetCurrent() - lastRefresh > 600.0)
        {
            lastRefresh = CFAbsoluteTimeGetCurrent();
            [[TGOnegramQuickReplies quickReplies] startWithNext:nil error:^(id error)
            {
                TGLog(@"[Onegram] quick replies request failed: %@", error);
            } completed:nil];
        }
    }
}

- (bool)og_quickRepliesAvailable
{
    if (_scheduledMessagesPeerId <= 0 || [TGScheduledMessages peerIsReminderTarget:_scheduledMessagesPeerId])
        return false;
    TGUser *user = [TGDatabaseInstance() loadUser:_scheduledMessagesPeerId];
    return user != nil && !user.isBot;
}

- (void)og_sendQuickReply:(TGOnegramQuickReply *)quickReply
{
    int64_t peerId = _scheduledMessagesPeerId;
    if (quickReply == nil || peerId <= 0)
        return;
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    [[[TGOnegramQuickReplies sendQuickReply:quickReply toPeerId:peerId] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
    {
        __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
        if (strongSelf != nil && [[strongSelf->_inputField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] caseInsensitiveCompare:[@"/" stringByAppendingString:quickReply.shortcut]] == NSOrderedSame)
            [strongSelf->_inputField setText:@"" animated:true];
    } error:^(id error)
    {
        TGLog(@"[Onegram] quick reply send failed: %@", error);
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramQuickReplies.Failed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil];
}

- (TGMessageSendMenuItem *)og_quickRepliesMenuItemInView:(UIView *)hostView
{
    if (![self og_quickRepliesAvailable] || [TGOnegramQuickReplies cachedQuickReplies].count == 0)
        return nil;
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    __weak UIView *weakHostView = hostView;
    return [TGMessageSendMenuItem itemWithTitle:TGLocalized(@"OnegramQuickReplies.Title") action:^
    {
        __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
        __strong UIView *strongHostView = weakHostView;
        if (strongSelf == nil || strongHostView == nil)
            return;
        NSArray *quickReplies = [TGOnegramQuickReplies cachedQuickReplies];
        NSMutableArray *actions = [[NSMutableArray alloc] init];
        for (NSUInteger index = 0; index < quickReplies.count; index++)
        {
            TGOnegramQuickReply *quickReply = quickReplies[index];
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[[NSString alloc] initWithFormat:@"/%@ (%d)", quickReply.shortcut, (int)quickReply.count] action:[[NSString alloc] initWithFormat:@"%d", (int)index]]];
        }
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
        [[[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"OnegramQuickReplies.Title") actions:actions actionBlock:^(__unused id target, NSString *action)
        {
            if ([action isEqualToString:@"cancel"])
                return;
            NSInteger index = [action integerValue];
            if (index >= 0 && index < (NSInteger)quickReplies.count)
                [weakSelf og_sendQuickReply:quickReplies[index]];
        } target:strongSelf] showInView:strongHostView];
    }];
}

- (void)sendOptionsStateChanged:(NSNotification *)notification
{
    if (_scheduledMessagesPeerId != 0 && [notification.userInfo[@"peerId"] longLongValue] == _scheduledMessagesPeerId)
        [self updateSendOptionsBadge];
}

- (void)scheduledMessagesChanged:(NSNotification *)notification
{
    if (_scheduledMessagesPeerId != 0 && [notification.userInfo[@"peerId"] longLongValue] == _scheduledMessagesPeerId)
        [self updateScheduledMessagesCount];
}

- (void)updateScheduledMessagesCount
{
    NSUInteger count = _scheduledMessagesPeerId != 0 ? [TGScheduledMessages countForPeerId:_scheduledMessagesPeerId] : 0;
    if (count == _scheduledMessagesCount)
        return;
    _scheduledMessagesCount = count;
    [self updateModeButtonVisibility:true reset:false];
}

- (void)scheduledModeButtonPressed
{
    if (_scheduledMessagesPeerId != 0)
        [TGScheduledMessagesConversationCompanion presentForPeerId:_scheduledMessagesPeerId];
}

- (void)updateSendOptionsBadge
{
    TGMessageSendOptions *sendOptions = _scheduledMessagesPeerId != 0 ? [TGMessageSendOptions pendingOptionsForPeerId:_scheduledMessagesPeerId] : nil;
    if (sendOptions == nil)
    {
        _sendOptionsBadgeButton.hidden = true;
        return;
    }
    if (_sendOptionsBadgeButton == nil)
    {
        _sendOptionsBadgeButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _sendOptionsBadgeButton.accessibilityLabel = TGLocalized(@"Conversation.SendMessage.ResetOptions");
        [_sendOptionsBadgeButton addTarget:self action:@selector(sendOptionsBadgePressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_sendOptionsBadgeButton];
    }
    TGPresentationPallete *pallete = self.presentation.pallete;
    [_sendOptionsBadgeButton setImage:[TGScheduledMessagesAssets sendOptionsBadgeWithColor:pallete.accentColor glyphColor:pallete.accentContrastColor scheduled:[sendOptions isScheduled]] forState:UIControlStateNormal];
    _sendOptionsBadgeButton.hidden = false;
    [self setNeedsLayout];
}

- (void)sendOptionsBadgePressed
{
    [TGMessageSendOptions setPendingOptions:nil forPeerId:_scheduledMessagesPeerId];
}

- (void)sendMessageWithSilent:(bool)silent scheduleDate:(int32_t)scheduleDate
{
    if (_scheduledMessagesPeerId == 0)
        return;
    TGMessageSendOptions *pendingOptions = [TGMessageSendOptions pendingOptionsForPeerId:_scheduledMessagesPeerId];
    TGMessageSendOptions *sendOptions = [[TGMessageSendOptions alloc] initWithSilent:silent || pendingOptions.silent scheduleDate:scheduleDate != 0 ? scheduleDate : pendingOptions.scheduleDate];
    [TGMessageSendOptions setPendingOptions:sendOptions forPeerId:_scheduledMessagesPeerId];
    [self sendButtonPressed];
}

- (void)presentMessageEffectPickerInView:(UIView *)hostView sourceRect:(CGRect)sourceRect
{
    [TGMessageEffects refreshIfNeeded];
    [TGMessageEffectPickerView presentInView:hostView sourceRect:sourceRect peerId:_messageEffectPeerId];
}

- (TGMessageSendMenuItem *)outgoingTranslationMenuItem
{
    NSString *text = [_inputField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0)
        return nil;
    NSString *language = [TGOnegramSettings stringForKey:TGOnegramSettingTranslatorOutgoingLanguage];
    if (language.length == 0)
        language = @"en";
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    return [TGMessageSendMenuItem itemWithTitle:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramTranslator.TranslateInput"), [TGOnegramTranslator displayNameForLanguage:language]] action:^
    {
        [weakSelf translateInputToLanguage:language];
    }];
}

- (void)growingTextViewRequestsFormatting:(HPGrowingTextView *)growingTextView
{
    NSRange range = growingTextView.internalTextView.selectedRange;
    if (range.length == 0 || iosMajorVersion() < 6)
        return;
    id<TGModernConversationInputTextPanelDelegate> delegate = (id<TGModernConversationInputTextPanelDelegate>)self.delegate;
    UIView *hostView = [delegate inputPanelParentViewController:self].view;
    if (hostView == nil)
        return;
    bool supportsCloudFormatting = _scheduledMessagesPeerId != 0;
    NSMutableArray *formats = [[NSMutableArray alloc] initWithArray:@[@"quote", @"spoiler", @"code", @"url:", @"date:", @"strike", @"underline", @"pre:", @"mention:", @"clear"]];
    NSMutableArray *titles = [[NSMutableArray alloc] initWithArray:@[TGLocalized(@"TextFormat.Quote"), TGLocalized(@"OnegramFormat.Spoiler"), TGLocalized(@"OnegramFormat.Monospace"), TGLocalized(@"OnegramFormat.Link"), TGLocalized(@"TextFormat.Date"), TGLocalized(@"OnegramFormat.Strikethrough"), TGLocalized(@"OnegramFormat.Underline"), TGLocalized(@"OnegramFormat.CodeBlock"), TGLocalized(@"OnegramFormat.Mention"), TGLocalized(@"OnegramFormat.Clear")]];
    if (!supportsCloudFormatting)
    {
        for (NSString *format in @[@"quote", @"spoiler", @"date:"])
        {
            NSUInteger index = [formats indexOfObject:format];
            [formats removeObjectAtIndex:index];
            [titles removeObjectAtIndex:index];
        }
    }
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < formats.count; index++)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:titles[index] action:formats[index] type:index == formats.count - 1 ? TGActionSheetActionTypeDestructive : TGActionSheetActionTypeGeneric]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
        if (strongSelf == nil || [action isEqualToString:@"cancel"])
            return;
        if ([action isEqualToString:@"mention:"])
        {
            [strongSelf og_requestMentionForRange:range];
            return;
        }
        if ([action isEqualToString:@"pre:"] || [action isEqualToString:@"url:"])
        {
            [strongSelf og_requestFormatValueForLink:[action isEqualToString:@"url:"] range:range];
            return;
        }
        if ([action isEqualToString:@"quote"])
        {
            [strongSelf og_toggleQuoteInRange:range];
            return;
        }
        if ([action isEqualToString:@"date:"])
        {
            [strongSelf og_requestDateForRange:range];
            return;
        }
        [strongSelf og_applyFormat:action range:range];
    } target:self] showInView:hostView];
}

- (void)og_toggleQuoteInRange:(NSRange)range
{
    NSAttributedString *current = _inputField.attributedText;
    if (current == nil || range.location + range.length > current.length)
        return;
    NSRange quoteRange = [current.string paragraphRangeForRange:range];
    while (quoteRange.length != 0 && [[NSCharacterSet newlineCharacterSet] characterIsMember:[current.string characterAtIndex:NSMaxRange(quoteRange) - 1]])
        quoteRange.length--;
    if (quoteRange.length == 0)
        return;
    NSMutableAttributedString *updated = [[NSMutableAttributedString alloc] initWithAttributedString:current];
    NSRange existingRange = NSMakeRange(0, 0);
    if ([current attribute:TGOnegramInputQuoteAttributeName atIndex:quoteRange.location longestEffectiveRange:&existingRange inRange:NSMakeRange(0, current.length)] != nil)
    {
        [updated removeAttribute:TGOnegramInputQuoteAttributeName range:existingRange];
        [updated removeAttribute:TGOnegramBackgroundColorAttributeName range:existingRange];
    }
    else
        [updated addAttributes:[TGMessageEditingContext og_quoteAttributes] range:quoteRange];
    [_inputField setAttributedText:updated keepFormatting:true animated:false];
    [_inputField selectRange:NSMakeRange(range.location + range.length, 0) force:true];
}

- (void)og_requestDateForRange:(NSRange)range
{
    id<TGModernConversationInputTextPanelDelegate> delegate = (id<TGModernConversationInputTextPanelDelegate>)self.delegate;
    UIView *hostView = [delegate inputPanelParentViewController:self].view;
    NSAttributedString *current = _inputField.attributedText;
    if (hostView == nil || range.location + range.length > current.length)
        return;
    NSRange formattedRange = range;
    int32_t currentDate = 0;
    NSRange effectiveRange = NSMakeRange(0, 0);
    NSString *currentFormat = [current attribute:TGOnegramInputFormatAttributeName atIndex:range.location longestEffectiveRange:&effectiveRange inRange:NSMakeRange(0, current.length)];
    if ([currentFormat hasPrefix:@"date:"])
    {
        formattedRange = effectiveRange;
        currentDate = [[currentFormat substringFromIndex:5] intValue];
    }
    NSString *formattedText = [current.string substringWithRange:formattedRange];
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    [TGScheduleMessagePickerView presentDateFormatInView:hostView currentDate:currentDate completion:^(int32_t date)
    {
        __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSString *text = strongSelf->_inputField.text;
        if (NSMaxRange(formattedRange) > text.length || ![[text substringWithRange:formattedRange] isEqualToString:formattedText])
            return;
        [strongSelf og_applyFormat:date == 0 ? @"clear" : [TGMessageEditingContext og_formatForDate:date flags:0] range:formattedRange];
    }];
}

- (void)og_requestFormatValueForLink:(bool)link range:(NSRange)range
{
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    [TGOnegramTextPrompt presentWithTitle:TGLocalized(link ? @"OnegramFormat.LinkPrompt" : @"OnegramFormat.LanguagePrompt") placeholder:link ? @"https://" : @"swift" text:link ? [[UIPasteboard generalPasteboard] string] : nil completion:^(NSString *value)
    {
        __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
        if (strongSelf == nil || value == nil)
            return;
        NSString *trimmed = [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (link)
        {
            if (trimmed.length == 0)
                return;
            if ([trimmed rangeOfString:@"://"].location == NSNotFound && ![trimmed hasPrefix:@"mailto:"] && ![trimmed hasPrefix:@"tg:"])
                trimmed = [@"https://" stringByAppendingString:trimmed];
            [strongSelf og_applyFormat:[@"url:" stringByAppendingString:trimmed] range:range];
        }
        else
            [strongSelf og_applyFormat:[@"pre:" stringByAppendingString:trimmed] range:range];
    }];
}

- (void)og_requestMentionForRange:(NSRange)range
{
    id<TGModernConversationInputTextPanelDelegate> delegate = (id<TGModernConversationInputTextPanelDelegate>)self.delegate;
    UIViewController *parentController = [delegate inputPanelParentViewController:self];
    UINavigationController *navigationController = parentController.navigationController;
    if (navigationController == nil)
        return;
    NSString *mentionText = [_inputField.text substringWithRange:range];
    TGShareTargetController *picker = [[TGShareTargetController alloc] init];
    picker.presentation = [TGPresentation current];
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    __weak UIViewController *weakParentController = parentController;
    picker.completionBlock = ^(NSArray *selectedPeerIds)
    {
        __strong UIViewController *strongParentController = weakParentController;
        if (strongParentController != nil)
            [strongParentController.navigationController popToViewController:strongParentController animated:true];
        if (selectedPeerIds.count != 1 || !TGPeerIdIsUser([[selectedPeerIds objectAtIndex:0] longLongValue]))
        {
            [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramFormat.MentionSelectOne") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
            return;
        }
        __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSAttributedString *current = strongSelf->_inputField.attributedText;
        if (current == nil || range.location + range.length > current.length || ![[current.string substringWithRange:range] isEqualToString:mentionText])
            return;
        int64_t userId = [[selectedPeerIds objectAtIndex:0] longLongValue];
        NSMutableAttributedString *updated = [[NSMutableAttributedString alloc] initWithAttributedString:current];
        int64_t uniqueId = (int64_t)([[NSDate date] timeIntervalSince1970] * 1000.0);
        [updated removeAttribute:TGMentionUidAttributeName range:range];
        [updated addAttribute:TGMentionUidAttributeName value:[[TGInputTextTag alloc] initWithUniqueId:uniqueId left:true attachment:@(userId)] range:range];
        [strongSelf->_inputField setAttributedText:updated keepFormatting:true animated:false];
        [strongSelf->_inputField selectRange:NSMakeRange(range.location + range.length, 0) force:true];
    };
    [navigationController pushViewController:picker animated:true];
}

- (void)og_applyFormat:(NSString *)format range:(NSRange)range
{
    NSAttributedString *current = _inputField.attributedText;
    if (current == nil || range.location + range.length > current.length)
        return;
    NSAttributedString *updated = [TGMessageEditingContext attributedString:current byApplyingFormat:format range:range font:[self inputFieldFont]];
    [_inputField setAttributedText:updated keepFormatting:true animated:false];
    [_inputField selectRange:NSMakeRange(range.location + range.length, 0) force:true];
}

- (TGMessageSendMenuItem *)aiEditMenuItemInView:(UIView *)hostView
{
    NSString *text = [_inputField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0 || ![TGOnegramAI isAvailable])
        return nil;
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    __weak UIView *weakHostView = hostView;
    return [TGMessageSendMenuItem itemWithTitle:TGLocalized(@"OnegramAI.EditDraft") action:^
    {
        __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
        __strong UIView *strongHostView = weakHostView;
        if (strongSelf == nil || strongHostView == nil)
            return;
        NSMutableArray *actions = [[NSMutableArray alloc] init];
        NSArray *titles = [TGOnegramAI rewriteModeTitles];
        for (NSUInteger index = 0; index < titles.count; index++)
            [actions addObject:[[TGActionSheetAction alloc] initWithTitle:titles[index] action:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)index]]];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
        [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
        {
            if ([action isEqualToString:@"cancel"])
                return;
            [weakSelf rewriteInputWithMode:(TGOnegramAIRewriteMode)[action integerValue]];
        } target:strongSelf] showInView:strongHostView];
    }];
}

- (void)rewriteInputWithMode:(TGOnegramAIRewriteMode)mode
{
    NSString *sourceText = _inputField.text;
    if (sourceText.length == 0)
        return;
    if (_outgoingTranslationDisposable == nil)
        _outgoingTranslationDisposable = [[SMetaDisposable alloc] init];
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    [_outgoingTranslationDisposable setDisposable:[[TGOnegramAI rewriteText:sourceText mode:mode] startWithNext:^(NSString *result)
    {
        __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
        if (strongSelf == nil || ![strongSelf->_inputField.text isEqualToString:sourceText])
            return;
        [strongSelf->_inputField setText:result animated:true];
    } error:^(NSError *error)
    {
        NSString *message = [error isKindOfClass:[NSError class]] ? error.localizedDescription : nil;
        [TGCustomAlertView presentAlertWithTitle:nil message:message.length != 0 ? message : TGLocalized(@"Translator.Error.Generic") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (void)translateInputToLanguage:(NSString *)language
{
    NSString *sourceText = _inputField.text;
    if (sourceText.length == 0)
        return;
    __autoreleasing NSArray *sourceEntities = nil;
    NSString *entityText = [_inputField textWithEntities:&sourceEntities];
    bool useEntities = sourceEntities.count != 0 && [TGOnegramTranslator providerPreservesFormatting];
    if (_outgoingTranslationDisposable == nil)
        _outgoingTranslationDisposable = [[SMetaDisposable alloc] init];
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    [_outgoingTranslationDisposable setDisposable:[[[TGOnegramTranslator translateText:useEntities ? entityText : sourceText entities:useEntities ? sourceEntities : nil targetLanguage:language] deliverOn:[SQueue mainQueue]] startWithNext:^(TGOnegramTranslation *translation)
    {
        __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
        if (strongSelf == nil || ![strongSelf->_inputField.text isEqualToString:sourceText])
            return;
        if (translation.entities.count != 0)
            [strongSelf->_inputField setAttributedText:[TGMessageEditingContext attributedStringForText:translation.text entities:translation.entities font:[strongSelf inputFieldFont]] keepFormatting:true animated:true];
        else
            [strongSelf->_inputField setText:translation.text animated:true];
    } error:^(NSError *error)
    {
        NSString *message = [error isKindOfClass:[NSError class]] ? error.localizedDescription : nil;
        [TGCustomAlertView presentAlertWithTitle:nil message:message.length != 0 ? message : TGLocalized(@"Translator.Error.Generic") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (void)sendButtonLongPressGesture:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan || _messageEditingContext != nil || (_messageEffectPeerId == 0 && _scheduledMessagesPeerId == 0))
        return;
    id<TGModernConversationInputTextPanelDelegate> delegate = (id<TGModernConversationInputTextPanelDelegate>)self.delegate;
    UIView *hostView = [delegate inputPanelParentViewController:self].view;
    if (hostView == nil)
        return;
    CGRect sourceRect = [_sendButton convertRect:_sendButton.bounds toView:hostView];
    TGMessageSendMenuItem *translateItem = [self outgoingTranslationMenuItem];
    TGMessageSendMenuItem *aiItem = [self aiEditMenuItemInView:hostView];
    TGMessageSendMenuItem *quickRepliesItem = [self og_quickRepliesMenuItemInView:hostView];
    if (_scheduledMessagesPeerId == 0)
    {
        if (translateItem == nil && aiItem == nil)
        {
            [self presentMessageEffectPickerInView:hostView sourceRect:sourceRect];
            return;
        }
        NSMutableArray *menuItems = [[NSMutableArray alloc] init];
        if (translateItem != nil)
            [menuItems addObject:translateItem];
        if (aiItem != nil)
            [menuItems addObject:aiItem];
        __weak TGModernConversationInputTextPanel *weakEffectSelf = self;
        __weak UIView *weakEffectHostView = hostView;
        [menuItems addObject:[TGMessageSendMenuItem itemWithTitle:TGLocalized(@"MessageEffects.Title") action:^
        {
            __strong TGModernConversationInputTextPanel *strongSelf = weakEffectSelf;
            __strong UIView *strongHostView = weakEffectHostView;
            if (strongSelf != nil && strongHostView != nil)
                [strongSelf presentMessageEffectPickerInView:strongHostView sourceRect:[strongSelf->_sendButton convertRect:strongSelf->_sendButton.bounds toView:strongHostView]];
        }]];
        [TGMessageSendMenuView presentInView:hostView sourceRect:sourceRect items:menuItems];
        return;
    }
    
    bool reminder = [TGScheduledMessages peerIsReminderTarget:_scheduledMessagesPeerId];
    bool whenOnline = [TGScheduledMessages peerSupportsSendingWhenOnline:_scheduledMessagesPeerId];
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    __weak UIView *weakHostView = hostView;
    NSMutableArray *items = [[NSMutableArray alloc] init];
    if (!reminder)
    {
        [items addObject:[TGMessageSendMenuItem itemWithTitle:TGLocalized(@"Conversation.SendMessage.SendSilently") action:^
        {
            __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
            [strongSelf sendMessageWithSilent:true scheduleDate:0];
        }]];
    }
    if (whenOnline)
    {
        [items addObject:[TGMessageSendMenuItem itemWithTitle:TGLocalized(@"Conversation.SendMessage.SendWhenOnline") action:^
        {
            __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
            [strongSelf sendMessageWithSilent:false scheduleDate:TGMessageSendOptionsWhenOnlineDate];
        }]];
    }
    [items addObject:[TGMessageSendMenuItem itemWithTitle:TGLocalized(reminder ? @"Conversation.SendMessage.SetReminder" : @"Conversation.SendMessage.ScheduleMessage") action:^
    {
        [TGScheduleMessagePickerView presentInView:weakHostView reminder:reminder allowsWhenOnline:whenOnline currentDate:0 completion:^(int32_t date)
        {
            __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
            [strongSelf sendMessageWithSilent:false scheduleDate:date];
        }];
    }]];
    if (translateItem != nil)
        [items addObject:translateItem];
    if (aiItem != nil)
        [items addObject:aiItem];
    if (quickRepliesItem != nil)
        [items addObject:quickRepliesItem];
    if (_messageEffectPeerId != 0)
    {
        [items addObject:[TGMessageSendMenuItem itemWithTitle:TGLocalized(@"MessageEffects.Title") action:^
        {
            __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
            __strong UIView *strongHostView = weakHostView;
            if (strongSelf != nil && strongHostView != nil)
                [strongSelf presentMessageEffectPickerInView:strongHostView sourceRect:[strongSelf->_sendButton convertRect:strongSelf->_sendButton.bounds toView:strongHostView]];
        }]];
    }
    [TGMessageSendMenuView presentInView:hostView sourceRect:sourceRect items:items];
}

- (void)sendButtonPressed
{
    if (_inputField.internalTextView.isFirstResponder)
        [TGHacks applyCurrentKeyboardAutocorrectionVariant];
    
    NSMutableString *text = [[NSMutableString alloc] initWithString:_inputField.text == nil ? @"" : _inputField.text];
    int textLength = (int)text.length;
    for (int i = 0; i < textLength; i++)
    {
        unichar c = [text characterAtIndex:i];
        
        if (c == ' ' || c == '\t' || c == '\n')
        {
            [text deleteCharactersInRange:NSMakeRange(i, 1)];
            i--;
            textLength--;
        }
        else
            break;
    }
    
    for (int i = textLength - 1; i >= 0; i--)
    {
        unichar c = [text characterAtIndex:i];
        
        if (c == ' ' || c == '\t' || c == '\n')
        {
            [text deleteCharactersInRange:NSMakeRange(i, 1)];
            textLength--;
        }
        else
            break;
    }
    
    bool enableSend = text.length != 0;
    
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelSendShouldBeAlwaysEnabled:)])
    {
        if ([delegate inputPanelSendShouldBeAlwaysEnabled:self])
            enableSend = true;
    }
    
    if (_messageEditingContext != nil && _messageEditingContext.isCaption) {
        enableSend = true;
    }
    
    if (enableSend && _messageEditingContext == nil && [text hasPrefix:@"/"] && [self og_quickRepliesAvailable])
    {
        TGOnegramQuickReply *quickReply = [TGOnegramQuickReplies cachedQuickReplyForShortcut:text];
        if (quickReply != nil)
        {
            [self og_sendQuickReply:quickReply];
            return;
        }
    }

    if (enableSend)
    {
        id delegate = self.delegate;
        if ([delegate respondsToSelector:@selector(inputPanelRequestedSendMessage:text:entities:media:preparedMessage:)]) {
            __autoreleasing NSArray *entities = nil;
            NSString *text = [_inputField textWithEntities:&entities];
            [delegate inputPanelRequestedSendMessage:self text:text entities:entities media:nil preparedMessage:nil];
        } else if ([delegate respondsToSelector:@selector(inputPanelRequestedSendMessage:text:)]) {
            [delegate inputPanelRequestedSendMessage:self text:[_inputField text]];
        }
    }
}

- (void)attachButtonPressed
{
    if (self.isCustomKeyboardExpanded)
        [self setCustomKeyboardExpanded:false animated:true];
    
    dispatch_async(dispatch_get_main_queue(), ^{
        [self updateSendButtonVisibility:true];
        [self updateModeButtonVisibility:true reset:false];
        
    });
    
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelRequestedAttachmentsMenu:)])
        [delegate inputPanelRequestedAttachmentsMenu:self];
}

- (void)attachButtonInteractionBegan
{
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelRequestedFastCamera:)])
        [delegate inputPanelRequestedFastCamera:self];
}

- (void)attachButtonInteractionUpdate:(CGPoint)location
{
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelPannedFastCamera:location:)])
        [delegate inputPanelPannedFastCamera:self location:location];
}

- (void)attachButtonInteractionCompleted:(CGPoint)location
{
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelReleasedFastCamera:location:)])
        [delegate inputPanelReleasedFastCamera:self location:location];
}

- (void)updateButtonIcon
{
    bool videoMessage = self.isVideoMessage;
    
    UIColor *overlayColor = self.presentation.pallete.chatInputSendButtonIconColor;
    _micButton.icon = videoMessage ? TGTintedImage(self.presentation.images.chatInputVideoMessageIcon, overlayColor) : TGTintedImage(self.presentation.images.chatInputMicrophoneIcon, overlayColor);
    [self updateMicButtonIconView];
}

- (bool)isVideoMessage
{
    return _videoMessageAvailable && _videoMessage;
}

- (bool)usesMessagesRecordingMenu
{
    return [TGPresentation messagesStyle] && ![TGPresentation glossyMessagesStyle] && !self.isVideoMessage;
}

- (NSArray *)messagesRecordingItemsWithViewOnce:(bool)displaysViewOnce
{
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    UIColor *color = self.presentation.pallete.accentColor;
    NSMutableArray *items = [[NSMutableArray alloc] init];
    if (displaysViewOnce)
    {
        [items addObject:[TGMessagesActionMenuItem viewOnceItemWithColor:color selected:_messagesRecordingViewOnce action:^
        {
            [weakSelf toggleMessagesRecordingViewOnce];
        }]];
    }
    [items addObject:[TGMessagesActionMenuItem sendItemWithColor:color action:^
    {
        [weakSelf finishMessagesRecordingWithPreview:false];
    }]];
    [items addObject:[TGMessagesActionMenuItem recordingItemWithAction:^
    {
        [weakSelf finishMessagesRecordingWithPreview:true];
    }]];
    return items;
}

- (void)finishMessagesRecordingWithPreview:(bool)preview
{
    if (!_recording)
        return;
    if (preview)
        [self micButtonInteractionStopped];
    else
        [self micButtonInteractionCompleted:CGPointZero];
}

- (void)toggleMessagesRecordingViewOnce
{
    _messagesRecordingViewOnce = !_messagesRecordingViewOnce;
    [self micButtonViewOnceChanged:_messagesRecordingViewOnce];
    [self displayMessagesRecordingViewOnceItem];
}

- (void)displayMessagesRecordingViewOnceItem
{
    if (![self micButtonViewOnceAvailable])
        return;
    NSArray *items = [self messagesRecordingItemsWithViewOnce:true];
    [_messagesRecordingMenu setItems:items defaultIndex:items.count - 1 animated:true];
}

- (void)layoutMessagesRecordingView
{
    if (_messagesRecordingView == nil)
        return;
    if (_messagesRecordingMenu != nil && self.window != nil)
        [_messagesRecordingMenu moveToPoint:_micButton.center inView:self];
    CGRect fieldFrame = viewFrame(_fieldBackground);
    CGFloat right = _messagesRecordingMenu != nil ? CGRectGetMinX([_messagesRecordingMenu frameInView:self]) : CGRectGetMaxX(fieldFrame);
    CGFloat height = [TGMessagesRecordingView height];
    _messagesRecordingView.frame = CGRectMake(fieldFrame.origin.x, TGScreenPixelFloor(CGRectGetMidY(fieldFrame) - height / 2.0f), right - fieldFrame.origin.x, height);
}

- (void)setMessagesEntryAlpha:(CGFloat)alpha
{
    _inputFieldClippingContainer.alpha = alpha;
    _fieldBackground.alpha = alpha;
    _inputFieldPlaceholder.alpha = alpha;
    _panelAccessoryView.alpha = alpha;
    _attachButton.alpha = alpha;
    for (UIButton *button in _allModeButtons)
    {
        if (button.userInteractionEnabled)
            button.alpha = alpha;
    }
}

- (void)setShowMessagesRecordingInterface:(bool)show
{
    if (show == (_messagesRecordingView != nil))
        return;
    [_messagesAudioHintLabel removeFromSuperview];
    _messagesAudioHintLabel = nil;
    
    if (show)
    {
        _recordingInterfaceShowTime = CFAbsoluteTimeGetCurrent();
        _messagesRecordingViewOnce = false;
        
        _messagesRecordingMenu = [[TGMessagesActionMenu alloc] initWithItems:[self messagesRecordingItemsWithViewOnce:false] defaultIndex:1];
        __weak TGModernConversationInputTextPanel *weakSelf = self;
        _messagesRecordingMenu.released = ^
        {
            [weakSelf displayMessagesRecordingViewOnceItem];
        };
        _messagesRecordingMenu.dismissed = ^
        {
            [weakSelf cancelMessagesRecording];
        };
        _micButton.tracker = _messagesRecordingMenu;
        [_messagesRecordingMenu presentFromPoint:_micButton.center inView:self];
        
        _messagesRecordingView = [[TGMessagesRecordingView alloc] initForRecording];
        _messagesRecordingView.alpha = 0.0f;
        [self addSubview:_messagesRecordingView];
        [self layoutMessagesRecordingView];
        
        [UIView animateWithDuration:0.25 animations:^
        {
            [self setMessagesEntryAlpha:0.0f];
            _messagesRecordingView.alpha = 1.0f;
        }];
        return;
    }
    
    _micButton.tracker = nil;
    [_messagesRecordingMenu dismissAnimated:true];
    _messagesRecordingMenu = nil;
    [_micButton animateOut];
    [self updateMicButtonIconView];
    
    TGMessagesRecordingView *recordingView = _messagesRecordingView;
    _messagesRecordingView = nil;
    [UIView animateWithDuration:0.25 animations:^
    {
        [self setMessagesEntryAlpha:1.0f];
        recordingView.alpha = 0.0f;
    } completion:^(__unused BOOL finished)
    {
        [recordingView removeFromSuperview];
    }];
}

- (void)cancelMessagesRecording
{
    [_messagesRecordingMenu dismissAnimated:true];
    _messagesRecordingMenu = nil;
    if (_recording)
        [self micButtonInteractionCancelled:CGPointZero];
}

- (TGMessagesActionMenu *)takeRecordingMenu
{
    TGMessagesActionMenu *menu = _messagesRecordingMenu;
    _messagesRecordingMenu = nil;
    return menu;
}

- (void)willMoveToWindow:(UIWindow *)newWindow
{
    [super willMoveToWindow:newWindow];
    if (newWindow == nil && _messagesRecordingMenu != nil)
        [self cancelMessagesRecording];
}

- (void)showMessagesAudioHint
{
    if (_messagesAudioHintLabel != nil || _recording)
        return;
    CGRect fieldFrame = viewFrame(_fieldBackground);
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(10.0f, fieldFrame.origin.y, CGRectGetMinX(_micButton.frame) - 10.0f, fieldFrame.size.height)];
    label.backgroundColor = [UIColor clearColor];
    label.textColor = [TGMessagesStyle captionColor];
    label.font = TGSystemFontOfSize(13.0f);
    label.textAlignment = NSTextAlignmentCenter;
    label.adjustsFontSizeToFitWidth = true;
    label.text = TGLocalized(@"MessagesStyle.AudioHint");
    label.alpha = 0.0f;
    [self addSubview:label];
    _messagesAudioHintLabel = label;
    
    [UIView animateWithDuration:TGModernConversationInputAudioHintFadeDuration animations:^
    {
        [self setMessagesEntryAlpha:0.0f];
        label.alpha = 1.0f;
    }];
    
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    TGDispatchAfter(TGModernConversationInputAudioHintFadeDuration + TGModernConversationInputAudioHintDuration, dispatch_get_main_queue(), ^
    {
        [weakSelf hideMessagesAudioHint:label];
    });
}

- (void)hideMessagesAudioHint:(UILabel *)label
{
    if (_messagesAudioHintLabel != label)
        return;
    _messagesAudioHintLabel = nil;
    [UIView animateWithDuration:TGModernConversationInputAudioHintFadeDuration animations:^
    {
        [self setMessagesEntryAlpha:1.0f];
        label.alpha = 0.0f;
    } completion:^(__unused BOOL finished)
    {
        [label removeFromSuperview];
    }];
}

- (void)decideMicButtonAction
{
    id delegate = self.delegate;
    
    bool videoMessageAvailable = _videoMessageAvailable;
    if (videoMessageAvailable && !_pressingMicButton)
    {
        _videoMessage = !_videoMessage;
        
        if ([TGPresentation glossyMessagesStyle])
        {
            [self updateButtonIcon];
            _micButtonIconView.alpha = 1.0f;
            if ([delegate respondsToSelector:@selector(inputPanelRecordingModeChanged:video:)])
                [delegate inputPanelRecordingModeChanged:self video:self.isVideoMessage];
            [_feedbackGenerator prepare];
            if (TGOnegramHapticsEnabled())
                [_feedbackGenerator impactOccurred];
            return;
        }
        
        UIView *snapshotView = [_micButtonIconView snapshotViewAfterScreenUpdates:false];
        snapshotView.frame = _micButtonIconView.frame;
        [_micButtonIconView.superview insertSubview:snapshotView aboveSubview:_micButtonIconView];
        
        [self updateButtonIcon];
        _micButtonIconView.transform = CGAffineTransformMakeScale(0.3f, 0.3f);
        _micButtonIconView.alpha = 0.0f;
        [UIView animateWithDuration:0.3 delay:0.0 options:7 << 16 animations:^
         {
             _micButtonIconView.transform = CGAffineTransformIdentity;
             snapshotView.transform = CGAffineTransformMakeScale(0.001f, 0.001f);
         } completion:^(__unused BOOL finished) {
             [snapshotView removeFromSuperview];
         }];
        
        [UIView animateWithDuration:0.2 animations:^
         {
             snapshotView.alpha = 0.0f;
             _micButtonIconView.alpha = 1.0f;
         }];
        
        id delegate = self.delegate;
        if ([delegate respondsToSelector:@selector(inputPanelRecordingModeChanged:video:)])
            [delegate inputPanelRecordingModeChanged:self video:self.isVideoMessage];
        
        [_feedbackGenerator prepare];
        if (TGOnegramHapticsEnabled())
            [_feedbackGenerator impactOccurred];
    }
    else
    {
        _micButtonIconView.alpha = 1.0f;
        _recording = true;
        
        if (self.isVideoMessage)
        {
            __weak TGModernConversationInputTextPanel *weakSelf = self;
            [delegate inputPanelAudioRecordingStart:self video:true completion:^{
                TGModernConversationInputTextPanel *strongSelf = weakSelf;
                if (strongSelf != nil) {
                    [strongSelf setShowRecordingInterface:true video:true velocity:0.0f];
                    
                    [strongSelf->_feedbackGenerator prepare];
                    if (TGOnegramHapticsEnabled())
                        [strongSelf->_feedbackGenerator impactOccurred];
                }
            }];
        }
        else
        {
            [_feedbackGenerator prepare];
            if (TGOnegramHapticsEnabled())
                [_feedbackGenerator impactOccurred];
            
            [self setShowRecordingInterface:true video:false velocity:0.0f];
            
            __weak TGModernConversationInputTextPanel *weakSelf = self;
            [delegate inputPanelAudioRecordingStart:self video:false completion:^{
                TGModernConversationInputTextPanel *strongSelf = weakSelf;
            }];
        }
    }
}

- (void)micButtonInteractionBegan
{
    id delegate = self.delegate;
    _inputMediaAllowed = true;
    if ([delegate respondsToSelector:@selector(inputPanelAudioRecordingEnabled:)])
    {
        if (![delegate inputPanelAudioRecordingEnabled:self]) {
            _inputMediaAllowed = false;
            return;
        }
    }
    
    if ([delegate respondsToSelector:@selector(inputPanelAudioRecordingStart:video:completion:)]) {
        bool usesMessagesRecordingMenu = [self usesMessagesRecordingMenu];
        if (usesMessagesRecordingMenu)
            _ignoreNextMicButtonEvent = false;
        if ([self videoMessageAvailable] || usesMessagesRecordingMenu)
        {
            _pressingMicButton = true;
            _micButtonIconView.alpha = 0.4f;
            
            [_feedbackGenerator prepare];
            
            [NSObject cancelPreviousPerformRequestsWithTarget:self];
            [self performSelector:@selector(decideMicButtonAction) withObject:nil afterDelay:usesMessagesRecordingMenu ? TGModernConversationInputMenuPressDuration : (iosMajorVersion() < 7 ? 0.3 : 0.17)];
        }
        else
        {
            __weak TGModernConversationInputTextPanel *weakSelf = self;
            [delegate inputPanelAudioRecordingStart:self video:false completion:^{
                TGModernConversationInputTextPanel *strongSelf = weakSelf;
                if (strongSelf != nil) {
                    strongSelf->_recording = true;
                    [strongSelf setShowRecordingInterface:true video:false velocity:0.0f];
                }
            }];
        }
    }
}

- (void)micButtonInteractionCancelled:(CGPoint)velocity
{
    if (!_inputMediaAllowed) {
        return;
    }
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    _pressingMicButton = false;
    
    if (_recording) {
        _recording = false;
        [self setShowRecordingInterface:false video:self.isVideoMessage velocity:velocity.x];
    }
    
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelAudioRecordingCancel:)])
        [delegate inputPanelAudioRecordingCancel:self];
}

- (void)micButtonInteractionCompleted:(CGPoint)velocity
{
    if (!_inputMediaAllowed) {
        return;
    }

    _pressingMicButton = false;
    
    if (_ignoreNextMicButtonEvent)
    {
        _ignoreNextMicButtonEvent = false;
        return;
    }
    
    if (_recording) {
        _recording = false;
        [self setShowRecordingInterface:false video:self.isVideoMessage velocity:velocity.x];
    } else if ([self videoMessageAvailable]) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self];
        [self decideMicButtonAction];
    } else if ([self usesMessagesRecordingMenu]) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self];
        _micButtonIconView.alpha = 1.0f;
        [self showMessagesAudioHint];
        return;
    }
    
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelAudioRecordingComplete:)])
        [delegate inputPanelAudioRecordingComplete:self];
}

- (void)micButtonInteractionUpdate:(CGPoint)value
{
    if (!_inputMediaAllowed) {
        return;
    }
    
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelAudioButtonInteractionUpdate:value:)] && self.isVideoMessage)
        [delegate inputPanelAudioButtonInteractionUpdate:self value:value];
    
    CGFloat offsetX = MAX(0.0f, value.x * 300.0f - 5.0f);
    if (value.x <= 0.2f)
        offsetX = value.x / 0.5f * offsetX;
    else
        offsetX -= 0.11f * 300.0f;
    
    
    CGFloat offsetY = MAX(0.0f, value.y * 300.0f - 5.0f);
    if (value.y <= 0.2f)
        offsetY = value.y / 0.5f * offsetY;
    else
        offsetY -= 0.11f * 300.0f;
    
    if (fabs(offsetX) > fabs(offsetY))
        offsetY = 0.0f;
    else
        offsetX = 0.0f;
    
    _slideToCancelArrow.transform = CGAffineTransformMakeTranslation(-offsetX, 0.0f);
    
    CGAffineTransform labelTransform = CGAffineTransformIdentity;
    labelTransform = CGAffineTransformTranslate(labelTransform, -offsetX, 0.0f);
    _slideToCancelLabel.transform = labelTransform;
    
    CGAffineTransform indicatorTransform = CGAffineTransformIdentity;
    CGAffineTransform durationTransform = CGAffineTransformIdentity;
    
    static CGFloat slideToCancelLabelWidth = 0.0f;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
                  {
                      slideToCancelLabelWidth = [TGLocalized(@"Conversation.SlideToCancel") sizeWithFont:TGSystemFontOfSize(14.0f)].width;
                  });
    CGFloat panelWidth = TGIsPad() ? self.frame.size.width : TGScreenSize().width;
    CGFloat arrowOrigin = CGFloor((panelWidth - slideToCancelLabelWidth) / 2.0f) - 9.0f - 6.0f;
    CGFloat timerWidth = 90.0f;
    CGFloat freeOffsetLimit = MAX(0.0f, arrowOrigin - timerWidth);
    
    if (offsetX > freeOffsetLimit)
    {
        indicatorTransform = CGAffineTransformMakeTranslation(freeOffsetLimit - offsetX, 0.0f);
        durationTransform = CGAffineTransformMakeTranslation(freeOffsetLimit - offsetX, 0.0f);
    }
    
    if (!CGAffineTransformEqualToTransform(indicatorTransform, _recordIndicatorView.transform))
        _recordIndicatorView.transform = indicatorTransform;
    
    if (!CGAffineTransformEqualToTransform(durationTransform, _recordDurationLabel.transform))
        _recordDurationLabel.transform = durationTransform;
}

- (void)setLocked
{
    [_micButton _commitLocked];
}

- (void)forceRecordingLock
{
    [self setLockImmediately:false];
    [self setLocked];
}

- (void)micButtonInteractionLocked
{
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelRecordingLocked:video:)])
        [delegate inputPanelRecordingLocked:self video:self.isVideoMessage];
    
    if (!self.isVideoMessage)
    {
        CGAffineTransform transform = CGAffineTransformMakeTranslation(0.0f, 22.0f);
        transform = CGAffineTransformScale(transform, 0.25f, 0.25f);
        _cancelButton.alpha = 0.0f;
        _cancelButton.transform = transform;
        _cancelButton.userInteractionEnabled = true;
        
        [UIView animateWithDuration:0.3 delay:0.0 options:7 << 16 animations:^
         {
             _cancelButton.transform = CGAffineTransformIdentity;
             
             CGAffineTransform transform = CGAffineTransformMakeTranslation(0.0f, -22.0f);
             transform = CGAffineTransformScale(transform, 0.25f, 0.25f);
             _slideToCancelLabel.transform = transform;
         } completion:^(__unused BOOL finished)
         {
             _slideToCancelLabel.transform = CGAffineTransformIdentity;
         }];
        
        [UIView animateWithDuration:0.25 animations:^
         {
             _slideToCancelArrow.alpha = 0.0f;
             _slideToCancelLabel.alpha = 0.0f;
             _cancelButton.alpha = 1.0f;
         }];
    }
}

- (void)micButtonInteractionRequestedLockedAction
{
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelRecordingRequestedLockedAction:)])
        [delegate inputPanelRecordingRequestedLockedAction:self];
}

- (void)micButtonInteractionStopped
{
    [self recordingStopped];
    
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelRecordingStopped:)])
        [delegate inputPanelRecordingStopped:self];
}

- (bool)micButtonShouldLock
{
    return !self.lockImmediately;
}

- (bool)micButtonViewOnceAvailable
{
    id delegate = self.delegate;
    return [delegate respondsToSelector:@selector(inputPanelRecordingViewOnceAvailable:)] && [delegate inputPanelRecordingViewOnceAvailable:self];
}

- (void)micButtonViewOnceChanged:(bool)viewOnce
{
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanel:recordingViewOnceChanged:)])
        [delegate inputPanel:self recordingViewOnceChanged:viewOnce];
}

- (void)setInputLineLimit:(int32_t)inputLineLimit
{
    if (_inputLineLimit == inputLineLimit)
        return;
    _inputLineLimit = inputLineLimit;
    if (_inputField == nil)
        return;
    [_inputField setMaxNumberOfLines:[self _maxNumberOfLinesForSize:_parentSize]];
    [_inputField refreshHeight:false];
}

- (int)_maxNumberOfLinesForSize:(CGSize)size
{
    if (_inputLineLimit > 0)
        return _inputLineLimit;
    if (size.height <= 320.0f - FLT_EPSILON) {
        return 3;
    } else if (size.height <= 480.0f - FLT_EPSILON) {
        return 5;
    } else {
        return 15;
    }
}

- (void)adjustForSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight duration:(NSTimeInterval)duration animationCurve:(int)animationCurve contentAreaHeight:(CGFloat)contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    [self adjustForSize:size keyboardHeight:keyboardHeight duration:duration animationCurve:animationCurve contentAreaHeight:contentAreaHeight safeAreaInset:safeAreaInset dismissOffset:0.0f];
}

- (void)adjustForSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight duration:(NSTimeInterval)duration animationCurve:(int)animationCurve contentAreaHeight:(CGFloat)contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset dismissOffset:(CGFloat)dismissOffset
{
    CGSize previousSize = _parentSize;
    _parentSize = size;
    if (ABS(previousSize.width - size.width) > FLT_EPSILON) {
        [self changeToSize:size keyboardHeight:keyboardHeight duration:0.0 contentAreaHeight:contentAreaHeight safeAreaInset:safeAreaInset];
    }
    
    [self _adjustForSize:size keyboardHeight:keyboardHeight inputFieldHeight:_inputField == nil ? TGModernConversationInputDefaultFieldHeight : _inputField.frame.size.height duration:duration animationCurve:animationCurve contentAreaHeight:contentAreaHeight safeAreaInset:safeAreaInset dismissOffset:dismissOffset];
}

- (CGFloat)sendButtonAreaWidth
{
    if (TGModernConversationInputCurrentStyle())
        return TGModernConversationInputFloatingButtonSide() + TGModernConversationInputCurrentEdgeInset + TGModernConversationInputCurrentSpacing;
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6ConversationAppearance].inputFieldInsets.right;
    if ([TGPresentation messagesStyle])
        return [TGMessagesStyle inputFieldInsets].right;
    if (TGModernConversationInputTelegramStyle())
        return TGModernConversationInputTelegramFieldRight;
    return 45.0f;
}

- (CGFloat)baseButtonWidth
{
    if (TGModernConversationInputCurrentStyle())
        return (TGModernConversationInputFloatingButtonSide() / 2.0f + TGModernConversationInputCurrentEdgeInset) * 2.0f;
    if ([TGPresentation brandedIOS6Style])
    {
        OGConversationAppearance *appearance = [TGPresentation brandedIOS6ConversationAppearance];
        return appearance.inputPanelPadding.left + appearance.inputButtonSize + appearance.inputPanelPadding.right;
    }
    if ([TGPresentation messagesStyle])
        return [TGMessagesStyle inputFieldInsets].right;
    if (TGModernConversationInputTelegramStyle())
        return TGModernConversationInputTelegramFieldRight;
     CGFloat value = 45.0f;
    if (TGIsPad())
        value += 11.0f;
    return value;
}

- (CGFloat)telegramFieldHeight
{
    CGFloat lineHeight = CGCeil(OGPlatformFontLineHeight([self inputFieldFont]));
    return MAX(TGModernConversationInputTelegramFieldHeight, lineHeight + 8.0f);
}

- (CGFloat)baseHeight
{
    if (TGModernConversationInputCurrentStyle())
        return TGModernConversationInputCurrentFieldTextHeight([self fontSize]) + TGModernConversationInputCurrentFieldVerticalPadding + TGModernConversationInputCurrentVerticalInset * 2.0f;
    if ([TGPresentation brandedIOS6Style])
        return [TGPresentation brandedIOS6ConversationAppearance].inputPanelHeight;
    if ([TGPresentation messagesStyle])
    {
        UIEdgeInsets fieldInsets = [TGMessagesStyle inputFieldInsets];
        return CGCeil(fieldInsets.top + [TGMessagesStyle inputFieldHeightForFontSize:[self fontSize]] + fieldInsets.bottom);
    }
    if (TGModernConversationInputTelegramStyle())
        return CGCeil([self telegramFieldHeight] + [self baseInputFieldInsets].top + [self baseInputFieldInsets].bottom);
    CGFloat value = 45.0f;
    switch ((int)[self fontSize])
    {
        case 19:
            value = 47.0f;
            break;
            
        case 23:
            value = 52.0f;
            break;
            
        case 26:
            value = 56.0f;
            break;
            
        default:
            value = 45.0f;
            break;
    }
    if (TGIsPad())
        value += 11.0f;
    return OGInterfaceMetric(value);
}

- (bool)shouldDisplayPanels
{
    return [TGViewController hasLargeScreen] || _messageAreaSize.width <= _messageAreaSize.height || _keyboardHeight < FLT_EPSILON;
}

- (CGFloat)extendedPanelHeight
{
    return [self shouldDisplayPanels] ? [_currentExtendedPanel preferredHeight] : 0.0f;
}

- (bool)showsMiniAppButton
{
    return _miniAppAction != nil && !_recording && !_inputDisabled && _messageEditingContext == nil;
}

- (UIEdgeInsets)inputFieldInsets
{
    UIEdgeInsets insets = [self baseInputFieldInsets];
    if ([self showsMiniAppButton])
        insets.left += 44.0f;
    return insets;
}

- (UIEdgeInsets)baseInputFieldInsets
{
    if (TGModernConversationInputCurrentStyle())
        return UIEdgeInsetsMake(TGModernConversationInputCurrentVerticalInset, TGModernConversationInputFloatingButtonSide() + TGModernConversationInputCurrentEdgeInset + TGModernConversationInputCurrentSpacing, TGModernConversationInputCurrentVerticalInset, 0.0f);
    if ([TGPresentation brandedIOS6Style])
    {
        UIEdgeInsets brandedInsets = [TGPresentation brandedIOS6ConversationAppearance].inputFieldInsets;
        return UIEdgeInsetsMake(brandedInsets.top, brandedInsets.left, brandedInsets.bottom, 0.0f);
    }
    if ([TGPresentation messagesStyle])
    {
        UIEdgeInsets fieldInsets = [TGMessagesStyle inputFieldInsets];
        return UIEdgeInsetsMake(fieldInsets.top, fieldInsets.left, fieldInsets.bottom, 0.0f);
    }
    if (TGModernConversationInputTelegramStyle())
        return UIEdgeInsetsMake(7.5f, TGModernConversationInputTelegramFieldLeft, 7.5f, 0.0f);
    static UIEdgeInsets insets;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if (!TGIsPad())
            insets = UIEdgeInsetsMake(6.0f, 45.0f, 6.0f, 0.0f);
        else
            insets = UIEdgeInsetsMake(11.0f, 54.0f, 11.0f, 10.0f);
    });
    
    return insets;
}

- (UIEdgeInsets)inputFieldInternalEdgeInsets
{
    if (TGModernConversationInputCurrentStyle())
        return UIEdgeInsetsMake(2.0f + TGModernConversationInputFloatingFieldGrowth() / 2.0f, 7.0f + [self currentSenderInset], 0.0f, 0.0f);
    if ([TGPresentation brandedIOS6Style])
    {
        UIEdgeInsets textInsets = [TGPresentation brandedIOS6ConversationAppearance].inputFieldTextInsets;
        return UIEdgeInsetsMake(textInsets.top - TGModernConversationInputTextVerticalInset, textInsets.left - TGModernConversationInputTextHorizontalInset, 0.0f, 0.0f);
    }
    if ([TGPresentation messagesStyle])
        return UIEdgeInsetsMake(-4.0f, [TGMessagesStyle inputFieldTextInset] - TGModernConversationInputTextHorizontalInset, 0.0f, 0.0f);
    if (TGModernConversationInputTelegramStyle())
        return UIEdgeInsetsMake(-4.0f, 5.0f, 0.0f, 0.0f);
    static UIEdgeInsets insets;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        insets = UIEdgeInsetsMake(-2.0f, 8.0f, 0.0f, 0.0f);
    });
    
    return insets;
}

- (CGPoint)inputFieldPlaceholderOffset
{
    if (TGModernConversationInputCurrentStyle())
    {
        CGFloat fieldHeight = [self baseHeight] - TGModernConversationInputCurrentVerticalInset * 2;
        return CGPointMake(11.0f + [self currentSenderInset], CGFloor((fieldHeight - _inputFieldPlaceholder.image.size.height) / 2.0f));
    }
    if ([TGPresentation brandedIOS6Style])
    {
        UIEdgeInsets textInsets = [TGPresentation brandedIOS6ConversationAppearance].inputFieldTextInsets;
        return CGPointMake(textInsets.left - TGModernConversationInputPlaceholderMargin, textInsets.top - TGModernConversationInputPlaceholderMargin);
    }
    if ([TGPresentation messagesStyle])
        return CGPointMake([TGMessagesStyle inputFieldTextInset] - TGModernConversationInputPlaceholderMargin, TGScreenPixelFloor(([TGMessagesStyle inputFieldHeightForFontSize:[self fontSize]] - _inputFieldPlaceholder.image.size.height) / 2.0f));
    if (TGModernConversationInputTelegramStyle())
        return CGPointMake(10.0f - TGModernConversationInputPlaceholderMargin, TGScreenPixelFloor(([self telegramFieldHeight] - _inputFieldPlaceholder.image.size.height) / 2.0f));
    static CGPoint offset;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if (!TGIsPad())
            offset = CGPointMake(12.0f, 5.0f);
        else
            offset = CGPointMake(12.0f, 5.0f);
    });
    
    return offset;
}

- (CGPoint)inputFieldPlaceholderOrigin
{
    CGPoint origin = [self inputFieldPlaceholderOffset];
    UITextView *textView = _inputField.internalTextView;
    if (textView == nil || _fieldBackground == nil || textView.text.length != 0)
        return origin;
    CGRect caretRect = OGPlatformTextViewStartCaretRect(textView);
    if (CGRectIsNull(caretRect) || caretRect.size.height <= FLT_EPSILON || isinf(caretRect.origin.x) || isnan(caretRect.origin.x))
        return origin;
    caretRect = [textView convertRect:caretRect toView:_fieldBackground];
    origin.x = CGRectGetMaxX(caretRect) - TGModernConversationInputPlaceholderMargin;
    return origin;
}

- (CGFloat)inputFieldHeightCompensation
{
    if (TGModernConversationInputCurrentStyle())
        return -4.0f - TGModernConversationInputFloatingFieldGrowth();
    if ([TGPresentation brandedIOS6Style])
    {
        UIEdgeInsets textInsets = [TGPresentation brandedIOS6ConversationAppearance].inputFieldTextInsets;
        return TGModernConversationInputTextVerticalInset * 2.0f - textInsets.top - textInsets.bottom;
    }
    if ([TGPresentation glossyMessagesStyle])
        return TGIsPad() ? 10.0f : 9.0f;
    if ([TGPresentation messagesStyle])
        return TGIsPad() ? 9.5f : 8.5f;
    if (TGModernConversationInputTelegramStyle())
        return TGIsPad() ? 9.0f : 8.0f;
    return 4.0f;
}

- (CGFloat)heightForInputFieldHeight:(CGFloat)inputFieldHeight
{
    if (_collapsed)
        return 0.0;
    
    if (TGIsPad())
        inputFieldHeight += 1;
    
    UIEdgeInsets inputFieldInsets = [self inputFieldInsets];
    CGFloat height = MAX([self baseHeight], inputFieldHeight - [self inputFieldHeightCompensation] + inputFieldInsets.top + inputFieldInsets.bottom);
    
    return height + [self extendedPanelHeight];
}

- (void)_adjustForSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight inputFieldHeight:(CGFloat)inputFieldHeight duration:(NSTimeInterval)duration animationCurve:(int)animationCurve contentAreaHeight:(CGFloat)contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset dismissOffset:(CGFloat)dismissOffset
{
    [_inputTypeKeyboardUpdateDisposable setDisposable:nil];
    
    dispatch_block_t block = ^
    {
        CGSize messageAreaSize = size;
        
        _messageAreaSize = messageAreaSize;
        _keyboardHeight = keyboardHeight;
        _contentAreaHeight = contentAreaHeight;
        _safeAreaInset = safeAreaInset;
    
        [UIView performWithoutAnimation:^
        {
            _customKeyboardView.safeAreaInset = safeAreaInset;
        }];
        
        CGFloat inputContainerHeight = [self heightForInputFieldHeight:inputFieldHeight];
        CGFloat customKeyboardHeight = [self customKeyboardHeight];
        CGFloat actualKeyboardHeight = MAX(keyboardHeight, customKeyboardHeight);
        CGFloat safeAreaHeight = actualKeyboardHeight > FLT_EPSILON ? 0.0f : safeAreaInset.bottom;
        CGFloat finalDismissOffset = MAX(0.0f, MIN(dismissOffset, actualKeyboardHeight - safeAreaInset.bottom));
        
        if (safeAreaInset.bottom > FLT_EPSILON && _customKeyboardView == _stickerKeyboardView && duration < FLT_EPSILON)
        {
            if (finalDismissOffset > actualKeyboardHeight - safeAreaInset.bottom - 20.0f)
                [_stickerKeyboardView setVisible:false animated:true];
            else
                [_stickerKeyboardView setVisible:true animated:true];
        }
        
        bool dontRelayout = fabs(self.frame.size.width - messageAreaSize.width) < FLT_EPSILON && fabs(self.frame.size.height - inputContainerHeight) < FLT_EPSILON;
        
        self.frame = CGRectMake(0, messageAreaSize.height - actualKeyboardHeight - inputContainerHeight - safeAreaHeight + finalDismissOffset, messageAreaSize.width, inputContainerHeight);
        
        if (!dontRelayout)
            [self layoutSubviews];
    };
    
    if (duration > DBL_EPSILON)
        [UIView animateWithDuration:duration delay:0 options:(animationCurve << 16) | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:block completion:nil];
    else
        block();
}

- (UIButton *)senderButton
{
    return _senderButton;
}

- (CGFloat)senderAreaWidth
{
    if (_senderPeer == nil || _collapsed || _recording || _messageEditingContext != nil || _inputDisabled || [self currentlyDisplayingContextResult])
        return 0.0f;
    if (TGModernConversationInputFlatMessagesStyle())
        return [self messagesSenderAreaWidth];
    return [TGPresentation brandedIOS6Style] ? 32.0f : 36.0f;
}

- (CGFloat)messagesSenderAreaWidth
{
    CGFloat trailingContentWidth = _sendTitleVisible ? [TGMessagesStyle sendTitleWidth] : self.presentation.images.chatInputMicrophoneButtonIcon.size.width;
    CGFloat trailingSpacing = _sendTitleVisible ? TGModernConversationInputMessagesSenderTitleSpacing : TGModernConversationInputMessagesSenderMicrophoneSpacing;
    CGFloat trailingInset = ([self baseButtonWidth] - trailingContentWidth) / 2.0f;
    return TGScreenPixelFloor(TGModernConversationInputMessagesSenderFieldSpacing + TGModernConversationInputMessagesSenderDiameter + trailingSpacing - trailingInset);
}

- (CGFloat)currentSenderInset
{
    return TGModernConversationInputCurrentStyle() && [self senderAreaWidth] > 0 ? TGModernConversationInputFloatingButtonSide() - 8.0f : 0;
}

- (CGFloat)currentFieldTrailingContentInset
{
    return TGModernConversationInputCurrentStyle() && (_currentSendInField || [self embedsRecordButton]) ? TGModernConversationInputFloatingButtonSide() : 0.0f;
}

- (CGFloat)inputSendAreaInset
{
    if ([self currentlyDisplayingContextResult])
        return 6.0f;
    if (TGModernConversationInputCurrentStyle() && (_currentSendInField || [self embedsRecordButton]))
        return TGModernConversationInputCurrentEdgeInset;

    CGFloat senderWidth = TGModernConversationInputCurrentStyle() ? 0 : [self senderAreaWidth];
    CGFloat buttonWidth = _sendButtonWidth;
    if (senderWidth > 0.0f && [TGPresentation brandedIOS6Style])
        buttonWidth = MAX(buttonWidth, [self sendButtonAreaWidth]);
    return buttonWidth + senderWidth;
}

- (void)senderPressed
{
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelRequestedSenderMenu:)])
        [delegate inputPanelRequestedSenderMenu:self];
}

- (void)setSenderPeer:(TGSendAsPeer *)peer
{
    _senderPeer = peer;
    if (peer != nil && _senderButton == nil)
    {
        _senderButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [_senderButton addTarget:self action:@selector(senderPressed) forControlEvents:UIControlEventTouchUpInside];
        _senderAvatar = [[TGModernLetteredAvatarView alloc] initWithFrame:CGRectMake(4.0f, 8.0f, 28.0f, 28.0f)];
        _senderAvatar.userInteractionEnabled = false;
        _senderAvatar.clipsToBounds = true;
        [_senderAvatar setSingleFontSize:14.0f doubleFontSize:12.0f useBoldFont:false];
        [_senderButton addSubview:_senderAvatar];
        [self addSubview:_senderButton];
    }
    [self updateSenderAvatar];
    [self updateInputFieldLayout];
    [self setNeedsLayout];
    [self layoutIfNeeded];
}

- (void)updateSenderAvatar
{
    TGSendAsPeer *peer = _senderPeer;
    if (peer == nil || _senderAvatar == nil)
        return;

    bool branded = [TGPresentation brandedIOS6Style];
    CGFloat diameter = TGModernConversationInputCurrentStyle() ? TGModernConversationInputFloatingButtonSide() - 6.0f : 28.0f;
    _senderAvatar.bounds = CGRectMake(0, 0, diameter, diameter);
    [_senderAvatar setBrandedConversationStyle:branded defaultCornerRadius:diameter / 2.0f];
    UIImage *placeholder = [self.presentation.images avatarPlaceholderWithDiameter:diameter];
    if (TGPeerIdIsUser(peer.peerId))
        [_senderAvatar setFirstName:peer.firstName lastName:peer.lastName uid:peer.peerId placeholder:placeholder];
    else
        [_senderAvatar setTitle:peer.title groupId:peer.peerId placeholder:placeholder];
    if (peer.avatarUrl.length != 0)
        [_senderAvatar setAvatarUri:peer.avatarUrl filter:branded ? @"scale:28x28" : [NSString stringWithFormat:@"circle:%.0fx%.0f", diameter, diameter] placeholder:[_senderAvatar currentImage] ?: placeholder];

    _senderButton.accessibilityLabel = [NSString stringWithFormat:@"%@: %@", TGLocalized(@"Conversation.SendAs"), peer.title ?: @""];
}

- (void)updateInputFieldLayout {
    NSRange range = _inputField.internalTextView.selectedRange;
    
    _inputField.delegate = nil;
    
    UIEdgeInsets inputFieldInsets = [self inputFieldInsets];
    UIEdgeInsets inputFieldInternalEdgeInsets = [self inputFieldInternalEdgeInsets];
    
    CGFloat sendAreaInset = [self inputSendAreaInset] + ([self currentlyDisplayingContextResult] ? 0.0f : 1.0f);
    
    CGRect inputFieldClippingFrame = CGRectMake(inputFieldInsets.left, inputFieldInsets.top, _parentSize.width - inputFieldInsets.left - inputFieldInsets.right - sendAreaInset - _panelAccessoryView.frame.size.width - [self currentFieldTrailingContentInset] - _safeAreaInset.left - _safeAreaInset.right, 0.0f);
    
    CGRect inputFieldFrame = CGRectMake(inputFieldInternalEdgeInsets.left, inputFieldInternalEdgeInsets.top, MAX(1.0f, inputFieldClippingFrame.size.width - inputFieldInternalEdgeInsets.left), _inputField.frame.size.height);
    
    setViewFrame(_inputField, inputFieldFrame);
    [_inputField setMaxNumberOfLines:[self _maxNumberOfLinesForSize:_parentSize]];
    [_inputField refreshHeight:false];
    
    _inputField.internalTextView.selectedRange = range;
    
    _inputField.delegate = self;
}

- (void)setContentAreaHeight:(CGFloat)contentAreaHeight {
    _contentAreaHeight = contentAreaHeight;
    [self setNeedsLayout];
}

- (void)changeToSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight duration:(NSTimeInterval)duration contentAreaHeight:(CGFloat)contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _parentSize = size;
    
    CGSize messageAreaSize = size;
    _messageAreaSize = messageAreaSize;
    _keyboardHeight = keyboardHeight;
    _contentAreaHeight = contentAreaHeight;
    _safeAreaInset = safeAreaInset;
    
    UIView *inputFieldSnapshotView = nil;
    if (duration > DBL_EPSILON)
    {
        inputFieldSnapshotView = [_inputField.internalTextView snapshotViewAfterScreenUpdates:false];
        inputFieldSnapshotView.frame = CGRectOffset(_inputField.frame, _inputFieldClippingContainer.frame.origin.x, _inputFieldClippingContainer.frame.origin.y);
        [self addSubview:inputFieldSnapshotView];
    }
    
    [UIView performWithoutAnimation:^
     {
         [self updateInputFieldLayout];
     }];
    
    CGFloat inputContainerHeight = [self heightForInputFieldHeight:_inputField.frame.size.height];
    CGFloat actualKeyboardHeight = MAX(keyboardHeight, [self customKeyboardHeight]);
    CGFloat safeAreaHeight = actualKeyboardHeight > FLT_EPSILON ? 0.0f : safeAreaInset.bottom;

    CGRect newInputContainerFrame = CGRectMake(0, messageAreaSize.height - actualKeyboardHeight - inputContainerHeight - safeAreaHeight, messageAreaSize.width, inputContainerHeight);
    
    if (duration > DBL_EPSILON)
    {
        if (inputFieldSnapshotView != nil)
            _inputField.alpha = 0.0f;
        
        [UIView animateWithDuration:duration animations:^
         {
             self.frame = newInputContainerFrame;
             [self layoutSubviews];
             
             if (inputFieldSnapshotView != nil)
             {
                 _inputField.alpha = 1.0f;
                 inputFieldSnapshotView.frame = CGRectOffset(_inputField.frame, _inputFieldClippingContainer.frame.origin.x, _inputFieldClippingContainer.frame.origin.y);
                 inputFieldSnapshotView.alpha = 0.0f;
             }
         } completion:^(__unused BOOL finished)
         {
             [inputFieldSnapshotView removeFromSuperview];
         }];
    }
    else
    {
        self.frame = newInputContainerFrame;
    }
}

- (void)growingTextView:(HPGrowingTextView *)__unused growingTextView willChangeHeight:(CGFloat)height duration:(NSTimeInterval)duration animationCurve:(int)animationCurve
{
    UIEdgeInsets inputFieldInsets = [self inputFieldInsets];
    CGFloat inputContainerHeight = MAX([self baseHeight], height - [self inputFieldHeightCompensation] + inputFieldInsets.top + inputFieldInsets.bottom) + [self extendedPanelHeight];
    CGFloat customKeyboardHeight = [self customKeyboardHeight];
    
    [self updateCustomKeyboardFrame:inputContainerHeight];
    
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelWillChangeHeight:height:duration:animationCurve:)])
    {
        [delegate inputPanelWillChangeHeight:self height:inputContainerHeight + customKeyboardHeight duration:duration animationCurve:animationCurve];
    }
}

- (void)updateHeight {
    [_inputField refreshHeight:false];
    [_inputField notifyHeight];
}

- (CGFloat)modeButtonOffset
{
    if (TGModernConversationInputCurrentStyle())
    {
        CGFloat fieldMinHeight = TGModernConversationInputCurrentFieldTextHeight([self fontSize]) + TGModernConversationInputCurrentFieldVerticalPadding;
        return [self baseHeight] - TGModernConversationInputCurrentVerticalInset - (fieldMinHeight + TGModernConversationInputModeButtonHeight) / 2.0f;
    }
    if ([TGPresentation brandedIOS6Style])
    {
        OGConversationAppearance *appearance = [TGPresentation brandedIOS6ConversationAppearance];
        return [self baseHeight] - appearance.inputFieldInsets.bottom - (appearance.inputFieldHeight + TGModernConversationInputModeButtonHeight) / 2.0f;
    }
    if ([TGPresentation messagesStyle])
        return [self baseHeight] - [TGMessagesStyle inputFieldInsets].bottom - ([TGMessagesStyle inputFieldHeightForFontSize:[self fontSize]] + TGModernConversationInputModeButtonHeight) / 2.0f;
    if (TGModernConversationInputTelegramStyle())
        return [self baseHeight] - [self baseInputFieldInsets].bottom - ([self telegramFieldHeight] + TGModernConversationInputModeButtonHeight) / 2.0f;
    CGFloat value = 0.0f;
    switch ((int)[self fontSize])
    {
        case 19:
            value = 7.0f;
            break;
            
        case 23:
            value = 10.0f - TGScreenPixel;
            break;
            
        case 26:
            value = 12.0f - TGScreenPixel;
            break;
            
        default:
            value = 6.0f;
            break;
    }
    
    if (TGIsPad())
        value += 5.0f + TGScreenPixel;
    
    return value;
}

- (void)layoutBrandedBackgroundForSize:(CGSize)size
{
    if (!CGSizeEqualToSize(_brandedBackgroundSize, size))
    {
        CGFloat topOutset = 0.0f;
        _brandedBackgroundImageView.image = [TGPresentation brandedIOS6InputPanelBackgroundImageForSize:size topOutset:&topOutset];
        _brandedBackgroundTopOutset = topOutset;
        _brandedBackgroundSize = size;
    }
    _brandedBackgroundImageView.frame = CGRectMake(0.0f, -_brandedBackgroundTopOutset, size.width, size.height + _brandedBackgroundTopOutset);
}

- (void)updateMainLayout:(CGFloat)globalVerticalOffset
{
    CGRect frame = self.frame;
    
    _stripeView.frame = CGRectMake(-3.0f, globalVerticalOffset -TGScreenPixel, frame.size.width + 6.0f, TGScreenPixel);
    _stripeView.alpha = fabs(globalVerticalOffset) > FLT_EPSILON ? 0.0f : 1.0f;
    _backgroundView.frame = CGRectMake(-3.0f, globalVerticalOffset, frame.size.width + 6.0f, frame.size.height + MAX(16.0f, _safeAreaInset.bottom));
    _compatBackdropGradient.frame = _backgroundView.bounds;
    _compatBackdropImageView.frame = _backgroundView.bounds;
    if (_currentEdgeView != nil)
    {
        const CGFloat edgeOverflow = 16.0f;
        CGRect edgeFrame = CGRectMake(0.0f, -edgeOverflow, _backgroundView.bounds.size.width, _backgroundView.bounds.size.height + edgeOverflow);
        _currentEdgeView.frame = edgeFrame;
        _currentEdgeView.edgeSize = MIN(edgeFrame.size.height, frame.size.height + edgeOverflow);
    }
    if (_brandedBackgroundImageView != nil && !_brandedBackgroundImageView.hidden)
        [self layoutBrandedBackgroundForSize:CGSizeMake(_backgroundView.bounds.size.width, frame.size.height)];
    
    bool displayPanels = [self shouldDisplayPanels];
    
    if (_currentExtendedPanel != nil)
    {
        _currentExtendedPanel.frame = CGRectMake(0.0f, globalVerticalOffset + 0.0f, frame.size.width, displayPanels ? [_currentExtendedPanel preferredHeight] : 0.0f);
        _currentExtendedPanel.safeAreaInset = _safeAreaInset;
    }
    
    UIEdgeInsets inputFieldInsets = [self inputFieldInsets];
    inputFieldInsets.left += _safeAreaInset.left;
    inputFieldInsets.right += _safeAreaInset.right;
    CGFloat sendAreaInset = [self inputSendAreaInset];
    
    _senderButton.hidden = [self senderAreaWidth] < FLT_EPSILON;
    CGFloat senderWidth = [self senderAreaWidth];
    CGFloat modeButtonVerticalOffset = -[self baseHeight] + [self modeButtonOffset];
    setViewFrame(_fieldBackground, CGRectMake(inputFieldInsets.left, globalVerticalOffset + inputFieldInsets.top + [self extendedPanelHeight], frame.size.width - inputFieldInsets.left - inputFieldInsets.right - sendAreaInset, frame.size.height - inputFieldInsets.top - inputFieldInsets.bottom - [self extendedPanelHeight]));
    if (TGModernConversationInputCurrentStyle())
    {
        CGFloat side = TGModernConversationInputFloatingButtonSide();
        _senderButton.frame = CGRectMake(CGRectGetMinX(_fieldBackground.frame), CGRectGetMaxY(_fieldBackground.frame) - side, side, side);
        _senderAvatar.center = CGPointMake(side / 2, side / 2);
        if (!_senderButton.hidden && _senderButton != nil)
            [self bringSubviewToFront:_senderButton];
    }
    else
    {
        CGFloat senderRightInset = [TGPresentation brandedIOS6Style] ? [self sendButtonAreaWidth] : [self baseButtonWidth];
        _senderButton.frame = CGRectMake(frame.size.width - senderRightInset - _safeAreaInset.right - senderWidth, globalVerticalOffset + frame.size.height - [self baseHeight], senderWidth, [self baseHeight]);
        _senderAvatar.center = CGPointMake(senderWidth / 2.0f, [self baseHeight] / 2.0f);
        if (TGModernConversationInputFlatMessagesStyle() && senderWidth > FLT_EPSILON)
        {
            CGRect senderFrame = _senderButton.frame;
            senderFrame.size.width = TGModernConversationInputMessagesSenderFieldSpacing + TGModernConversationInputMessagesSenderDiameter;
            _senderButton.frame = senderFrame;
            _senderAvatar.center = CGPointMake(senderFrame.size.width - TGModernConversationInputMessagesSenderDiameter / 2.0f, senderFrame.size.height / 2.0f);
            [self bringSubviewToFront:_senderButton];
        }
    }
    if (_panelAccessoryView != nil)
    {
        setViewFrame(_panelAccessoryView, CGRectMake(CGRectGetMaxX(_fieldBackground.frame) - _panelAccessoryView.frame.size.width - TGScreenPixel, globalVerticalOffset + frame.size.height + modeButtonVerticalOffset + 1.0f, _panelAccessoryView.frame.size.width, _panelAccessoryView.frame.size.height));
    }
    
    CGFloat accessoryViewInset = [self currentFieldTrailingContentInset];
    if (_panelAccessoryView != nil)
        accessoryViewInset += _panelAccessoryView.frame.size.width + 7.0f;
    accessoryViewInset += 5.0f;
    if ([TGPresentation glossyMessagesStyle])
        accessoryViewInset += TGModernConversationInputGlossyButtonSideInset;
    CGFloat modeButtonRightEdge = CGRectGetMaxX(_fieldBackground.frame) - accessoryViewInset - 1.0f;
    CGFloat modeButtonSpacing = 3.0f;
    for (UIButton *button in _allModeButtons)
    {
        if (button.superview == nil)
            continue;
        
        CGRect buttonFrame = viewFrame(button);
        CGFloat x = button.userInteractionEnabled ? modeButtonRightEdge - buttonFrame.size.width : buttonFrame.origin.x;
        CGRect newButtonFrame = CGRectMake(x, frame.size.height + modeButtonVerticalOffset, buttonFrame.size.width, buttonFrame.size.height);
        button.center = CGPointMake(CGRectGetMidX(newButtonFrame), globalVerticalOffset + CGRectGetMidY(newButtonFrame));
        if (button.userInteractionEnabled)
            modeButtonRightEdge -= modeButtonSpacing + buttonFrame.size.width;
    }
    
    CGRect inputFieldClippingFrame = _fieldBackground.frame;
    inputFieldClippingFrame.size.width -= _panelAccessoryView.frame.size.width + [self currentFieldTrailingContentInset];
    setViewFrame(_inputFieldClippingContainer, inputFieldClippingFrame);
    if ([TGPresentation glossyMessagesStyle] && _glossyCoverImageView != nil)
        [self layoutGlossyEntryWithVerticalOffset:globalVerticalOffset];
    if (TGModernConversationInputTelegramStyle() && _telegramPanelImageView != nil)
        [self layoutTelegramPanel];
    CGPoint placeholderOrigin = [self inputFieldPlaceholderOrigin];
    CGSize placeholderSize = _inputFieldPlaceholder.image.size;
    if (TGModernConversationInputCurrentStyle() && placeholderSize.width > 0)
    {
        CGFloat available = MAX(0.0f, modeButtonRightEdge - CGRectGetMinX(_fieldBackground.frame) - placeholderOrigin.x);
        CGFloat factor = MIN(1.0f, available / placeholderSize.width);
        placeholderOrigin.y += CGFloor(placeholderSize.height * (1.0f - factor) / 2.0f);
        placeholderSize = CGSizeMake(placeholderSize.width * factor, placeholderSize.height * factor);
    }
    setViewFrame(_inputFieldPlaceholder, CGRectMake(placeholderOrigin.x, placeholderOrigin.y, placeholderSize.width, placeholderSize.height));

    if (TGModernConversationInputCurrentStyle())
    {
        CGRect fieldFrame = _fieldBackground.frame;
        CGFloat side = TGModernConversationInputFloatingButtonSide();
        CGFloat sendX = _currentSendInField ? CGRectGetMaxX(fieldFrame) - side : frame.size.width - [self baseButtonWidth] / 2.0f - side / 2.0f - _safeAreaInset.right;
        setViewFrame(_sendButton, CGRectMake(sendX, CGRectGetMaxY(fieldFrame) - CGFloor((TGModernConversationInputCurrentFieldTextHeight([self fontSize]) + TGModernConversationInputCurrentFieldVerticalPadding + side) / 2.0f), side, side));
    }
    else if ([TGPresentation glossyMessagesStyle])
        setViewFrame(_sendButton, [self glossySendButtonFrameWithVerticalOffset:globalVerticalOffset]);
    else if (TGModernConversationInputTelegramStyle())
        setViewFrame(_sendButton, [self telegramSendButtonFrame]);
    else
        setViewFrame(_sendButton, CGRectMake(frame.size.width - [self baseButtonWidth] - _safeAreaInset.right, globalVerticalOffset + frame.size.height - [self baseHeight], [self baseButtonWidth], [self baseHeight]));
    setViewFrame(_effectBadgeButton, CGRectMake(frame.size.width - 24.0f - _safeAreaInset.right, globalVerticalOffset + frame.size.height - [self baseHeight], 24.0f, 24.0f));
    setViewFrame(_sendOptionsBadgeButton, CGRectMake(frame.size.width - [self baseButtonWidth] - _safeAreaInset.right - 2.0f, globalVerticalOffset + frame.size.height - [self baseHeight], 24.0f, 24.0f));
    
    CGFloat attachButtonWidth = [TGPresentation messagesStyle] ? [TGMessagesStyle inputFieldInsets].left : [self baseButtonWidth];
    if ([TGPresentation glossyMessagesStyle])
    {
        CGSize photoButtonSize = [TGMessagesStyle photoButtonSize];
        setViewFrame(_attachButton, CGRectMake(_safeAreaInset.left + TGModernConversationInputGlossyButtonSideInset, globalVerticalOffset + frame.size.height - [TGMessagesStyle inputFieldInsets].bottom - photoButtonSize.height, photoButtonSize.width, photoButtonSize.height));
    }
    else if (TGModernConversationInputTelegramStyle())
        setViewFrame(_attachButton, CGRectMake(_safeAreaInset.left + 1.0f, globalVerticalOffset + frame.size.height - [self baseHeight] + 1.0f, TGModernConversationInputTelegramFieldLeft, [self baseHeight]));
    else
        setViewFrame(_attachButton, CGRectMake(TGIsPad() ? 1.0f : 0.0f + _safeAreaInset.left, globalVerticalOffset + frame.size.height - [self baseHeight], attachButtonWidth, [self baseHeight]));
    
    _miniAppButton.hidden = ![self showsMiniAppButton];
    setViewFrame(_miniAppButton, CGRectMake(_safeAreaInset.left + [self baseInputFieldInsets].left, globalVerticalOffset + frame.size.height - [self baseHeight], 44.0f, [self baseHeight]));

    CGRect newArrowButtonFrame = CGRectMake(frame.size.width - [self baseButtonWidth] - _safeAreaInset.right, frame.size.height - [self baseHeight], [self baseButtonWidth], [self baseHeight]);
    _stickersArrowButton.center = CGPointMake(CGRectGetMidX(newArrowButtonFrame), globalVerticalOffset + CGRectGetMidY(newArrowButtonFrame));
    
    CGRect newMicButtonFrame = CGRectMake(frame.size.width - [self baseButtonWidth] - _safeAreaInset.right, frame.size.height - [self baseHeight], [self baseButtonWidth], [self baseHeight]);
    _micButton.center = CGPointMake(CGRectGetMidX(newMicButtonFrame), globalVerticalOffset + CGRectGetMidY(newMicButtonFrame));
    
    CGRect micButtonFrame = viewFrame(_micButton);
    bool glossyMessagesStyle = [TGPresentation glossyMessagesStyle];
    bool micReplacesSendButton = glossyMessagesStyle || TGModernConversationInputTelegramStyle();
    CGRect replacedSendButtonFrame = CGRectZero;
    if (micReplacesSendButton)
        replacedSendButtonFrame = glossyMessagesStyle ? [self glossySendButtonFrameWithVerticalOffset:globalVerticalOffset] : [self telegramSendButtonFrame];
    CGRect micButtonIconBounds = CGRectMake(0.0f, 0.0f, micReplacesSendButton ? replacedSendButtonFrame.size.width : 30.0f, micReplacesSendButton ? replacedSendButtonFrame.size.height : 30.0f);
    if (!CGRectEqualToRect(_micButtonIconView.bounds, micButtonIconBounds))
        _micButtonIconView.bounds = micButtonIconBounds;
    CGRect newMicButtonIconViewFrame =  CGRectMake(CGFloor((micButtonFrame.size.width - _micButtonIconView.frame.size.width) / 2.0f), CGFloor((micButtonFrame.size.height - _micButtonIconView.frame.size.height) / 2.0f) + ([TGPresentation brandedIOS6Style] ? 0.0f : TGScreenPixel), _micButtonIconView.frame.size.width, _micButtonIconView.frame.size.height);
    if (micReplacesSendButton)
        newMicButtonIconViewFrame = CGRectOffset(replacedSendButtonFrame, -micButtonFrame.origin.x, -micButtonFrame.origin.y);
    _micButtonIconView.center = CGPointMake(CGRectGetMidX(newMicButtonIconViewFrame), CGRectGetMidY(newMicButtonIconViewFrame));;
    
    if (_slideToCancelLabel != nil)
    {
        CGRect slideToCancelLabelFrame = viewFrame(_slideToCancelLabel);
        setViewFrame(_slideToCancelLabel, CGRectMake(CGFloor((self.frame.size.width - slideToCancelLabelFrame.size.width) / 2.0f), _currentExtendedPanel.frame.size.height + CGFloor((self.frame.size.height - _currentExtendedPanel.frame.size.height - slideToCancelLabelFrame.size.height) / 2.0f), slideToCancelLabelFrame.size.width, slideToCancelLabelFrame.size.height));
        
        CGRect slideToCancelArrowFrame = viewFrame(_slideToCancelArrow);
        setViewFrame(_slideToCancelArrow, CGRectMake(CGFloor((self.frame.size.width - slideToCancelLabelFrame.size.width) / 2.0f) - slideToCancelArrowFrame.size.width - 7.0f, _currentExtendedPanel.frame.size.height + CGFloor((self.frame.size.height - _currentExtendedPanel.frame.size.height - slideToCancelLabelFrame.size.height) / 2.0f), slideToCancelArrowFrame.size.width, slideToCancelArrowFrame.size.height));
    }
    
    CGRect cancelFrame = viewFrame(_cancelButton);
    setViewFrame(_cancelButton, CGRectMake(CGFloor((self.frame.size.width - cancelFrame.size.width) / 2.0f), _currentExtendedPanel.frame.size.height + CGFloor((self.frame.size.height - _currentExtendedPanel.frame.size.height - cancelFrame.size.height) / 2.0f), cancelFrame.size.width, cancelFrame.size.height));
    
    if (_contextPlaceholderLabel.superview != nil) {
        NSString *text = _inputField.internalTextView.text;
        CGFloat textWidth = CGCeil([text sizeWithFont:_inputField.internalTextView.font].width);
        
        CGFloat maxWidth = modeButtonRightEdge - _fieldBackground.frame.origin.x - textWidth;
        if (maxWidth > 24.0f) {
            CGSize labelSize = [_contextPlaceholderLabel.text sizeWithFont:_contextPlaceholderLabel.font];
            labelSize.width = CGCeil(labelSize.width);
            labelSize.height = CGCeil(labelSize.height);
            CGFloat contextPlaceholderX = textWidth + ([TGPresentation messagesStyle] ? [TGMessagesStyle inputFieldTextInset] : 12.0f);
            CGFloat contextPlaceholderY = [TGPresentation messagesStyle] ? 4.0f : (TGIsPad() ? 6.0f : 5.0f + TGRetinaPixel);
            _contextPlaceholderLabel.frame = CGRectMake(contextPlaceholderX, contextPlaceholderY, MIN(labelSize.width, maxWidth), labelSize.height);
        } else {
            _contextPlaceholderLabel.frame = CGRectZero;
        }
    }
    
    setViewFrame(_audioRecordingContainer, self.bounds);
    [self layoutMessagesRecordingView];
    [self layoutCurrentStyleDecoration];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGRect frame = self.frame;
    
    if (_overlayDisabledView != nil) {
        _overlayDisabledView.frame = self.bounds;
    }
    
    bool displayPanels = [self shouldDisplayPanels];
    
    if (_associatedPanel != nil)
    {
        CGRect associatedPanelFrame = CGRectZero;
        if ([_associatedPanel fillsAvailableSpace]) {
            associatedPanelFrame = CGRectMake(0.0f, -_contentAreaHeight + frame.size.height, frame.size.width, _contentAreaHeight - frame.size.height);
        } else {
            associatedPanelFrame = CGRectMake(0.0f, -[_associatedPanel preferredHeight] + _currentExtendedPanel.frame.size.height, frame.size.width, displayPanels ? [_associatedPanel preferredHeight] : 0.0f);
        }
        _associatedPanel.safeAreaInset = _safeAreaInset;
        if (!CGRectEqualToRect(associatedPanelFrame, _associatedPanel.frame)) {
            _associatedPanel.frame = associatedPanelFrame;
        }
    }
    
    if (_disappearingAssociatedPanel != nil) {
        CGRect associatedPanelFrame = CGRectZero;
        if ([_disappearingAssociatedPanel fillsAvailableSpace]) {
            associatedPanelFrame = CGRectMake(0.0f, -_contentAreaHeight + frame.size.height, frame.size.width, _contentAreaHeight - frame.size.height);
        } else {
            associatedPanelFrame = CGRectMake(0.0f, -[_disappearingAssociatedPanel preferredHeight] + _currentExtendedPanel.frame.size.height, frame.size.width, displayPanels ? [_disappearingAssociatedPanel preferredHeight] : 0.0f);
        }
        if (!CGRectEqualToRect(associatedPanelFrame, _disappearingAssociatedPanel.frame)) {
            _disappearingAssociatedPanel.frame = associatedPanelFrame;
            [_disappearingAssociatedPanel layoutSubviews];
        }
    }
    
    if (_inlineBotsPanel != nil) {
        _inlineBotsPanel.frame = CGRectMake(0.0f, -_inlineBotsPanel.frame.size.height + _currentExtendedPanel.frame.size.height, frame.size.width, _inlineBotsPanel.frame.size.height);
    }
    
    CGFloat inputContainerHeight = [self heightForInputFieldHeight:_inputField.frame.size.height];
    [self updateCustomKeyboardFrame:inputContainerHeight];
    
    if (!_customKeyboardView.isInteracting)
    {
        CGFloat customKeyboardHeight = [self customKeyboardHeight];
        CGFloat verticalOffset = _customKeyboardView.isExpanded ? (customKeyboardHeight - _contentAreaHeight + inputContainerHeight) : 0.0f;
        [self updateMainLayout:verticalOffset];
    }
}

- (void)addRecordingDotAnimation {
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    animation.values = @[@1.0f, @1.0f, @0.0f];
    animation.keyTimes = @[@.0, @0.4546, @0.9091, @1];
    animation.duration = 0.5;
    animation.duration = 0.5;
    animation.autoreverses = true;
    animation.repeatCount = INFINITY;
    
    [_recordIndicatorView.layer addAnimation:animation forKey:@"opacity-dot"];
}

- (void)removeDotAnimation {
    [_recordIndicatorView.layer removeAnimationForKey:@"opacity-dot"];
}

- (bool)isLocked
{
    return _micButton.locked;
}

- (void)setShowRecordingInterface:(bool)show video:(bool)video velocity:(CGFloat)velocity
{
    _senderButton.hidden = show || [self senderAreaWidth] < FLT_EPSILON;
    [self updateInputFieldLayout];
    [self setNeedsLayout];
#if TG_ENABLE_AUDIO_NOTES
    [self updateSendButtonVisibility:false];
    if (show ? !video && [self usesMessagesRecordingMenu] : _messagesRecordingView != nil)
    {
        [self setShowMessagesRecordingInterface:show];
        return;
    }
    CGFloat avoidOffset = 400.0f;
    CGFloat hideOffset = 60.0f;
    
    if (show)
    {
        _micButton.blocking = !video;
        [_micButton animateIn];
        _recordingInterfaceShowTime = CFAbsoluteTimeGetCurrent();
        
        _micButtonIconView.image = TGTintedImage(self.presentation.images.chatInputVideoMessageIcon, self.presentation.pallete.chatInputSendButtonIconColor);
        
        if (_audioRecordingContainer == nil)
        {
            _audioRecordingContainer = [[UIView alloc] initWithFrame:self.bounds];
            _audioRecordingContainer.clipsToBounds = true;
            [self insertSubview:_audioRecordingContainer aboveSubview:_backgroundView];
        }
        
        if (_recordIndicatorView == nil)
            _recordIndicatorView = [[UIImageView alloc] initWithImage:TGCircleImage(9.0f, self.presentation.pallete.chatInputRecordingColor)];
        
        setViewFrame(_recordIndicatorView, CGRectMake(11.0f + _safeAreaInset.left, _currentExtendedPanel.frame.size.height + CGFloor(([self baseHeight] - 9.0f) / 2.0f) + (TGIsPad() ? 1.0f : 0.0f), 9.0f, 9.0f));
        _recordIndicatorView.alpha = 0.0f;
        _recordIndicatorView.transform = CGAffineTransformMakeTranslation(-80.0f, 0.0f);
        
        if (_recordDurationLabel == nil)
        {
            _recordDurationLabel = [[UILabel alloc] init];
            _recordDurationLabel.backgroundColor = [UIColor clearColor];
            _recordDurationLabel.textColor = self.presentation.pallete.textColor;
            _recordDurationLabel.font = TGSystemFontOfSize(15.0f);
            _recordDurationLabel.text = @"0:00,00 ";
            [_recordDurationLabel sizeToFit];
            _recordDurationLabel.alpha = 0.0f;
            _recordDurationLabel.layer.anchorPoint = CGPointMake((26.0f - _recordDurationLabel.frame.size.width) / (2 * 26.0f), 0.5f);
            _recordDurationLabel.textAlignment = NSTextAlignmentLeft;
        }
        
        setViewFrame(_recordDurationLabel, CGRectMake(26.0f + _safeAreaInset.left, _currentExtendedPanel.frame.size.height + CGFloor(([self baseHeight] - _recordDurationLabel.frame.size.height) / 2.0f), _recordDurationLabel.frame.size.width, _recordDurationLabel.frame.size.height));
        
        _recordDurationLabel.transform = CGAffineTransformMakeTranslation(-80.0f, 0.0f);
        
        if (_slideToCancelLabel == nil)
        {
            _slideToCancelLabel = [[UILabel alloc] init];
            _slideToCancelLabel.backgroundColor = [UIColor clearColor];
            _slideToCancelLabel.textColor = self.presentation.pallete.secondaryTextColor;
            _slideToCancelLabel.font = TGSystemFontOfSize(15.0f);
            _slideToCancelLabel.text = TGLocalized(@"Conversation.SlideToCancel");
            _slideToCancelLabel.clipsToBounds = false;
            [_slideToCancelLabel sizeToFit];
            setViewFrame(_slideToCancelLabel, CGRectMake(CGFloor((self.frame.size.width - _slideToCancelLabel.frame.size.width) / 2.0f), CGFloor((self.frame.size.height - _slideToCancelLabel.frame.size.height) / 2.0f), _slideToCancelLabel.frame.size.width, _slideToCancelLabel.frame.size.height));
            _slideToCancelLabel.alpha = 0.0f;
            
            _slideToCancelArrow = [[UIImageView alloc] initWithImage:TGTintedImage(TGComponentsImageNamed(@"ModernConversationAudioSlideToCancel.png"), self.presentation.pallete.secondaryTextColor)];
            CGRect slideToCancelArrowFrame = viewFrame(_slideToCancelArrow);
            setViewFrame(_slideToCancelArrow, CGRectMake(CGFloor((self.frame.size.width - _slideToCancelLabel.frame.size.width) / 2.0f) - slideToCancelArrowFrame.size.width - 7.0f, CGFloor((self.frame.size.height - _slideToCancelLabel.frame.size.height) / 2.0f), slideToCancelArrowFrame.size.width, slideToCancelArrowFrame.size.height));
            _slideToCancelArrow.alpha = 0.0f;
            [self addSubview:_slideToCancelArrow];
            
            _slideToCancelArrow.transform = CGAffineTransformMakeTranslation(avoidOffset, 0.0f);
            _slideToCancelLabel.transform = CGAffineTransformMakeTranslation(avoidOffset, 0.0f);
            
            _cancelButton = [[TGModernButton alloc] init];
            _cancelButton.tag = 4242;
            _cancelButton.titleLabel.font = TGSystemFontOfSize(17.0f);
            [_cancelButton setTitle:TGLocalized(@"Common.Cancel") forState:UIControlStateNormal];
            [_cancelButton setTitleColor:self.presentation.pallete.accentColor];
            [_cancelButton addTarget:self action:@selector(cancelPressed) forControlEvents:UIControlEventTouchUpInside];
            [_cancelButton sizeToFit];
            [self addSubview:_cancelButton];
            
            setViewFrame(_cancelButton, CGRectMake(CGFloor((self.frame.size.width - _cancelButton.frame.size.width) / 2.0f), CGFloor((self.frame.size.height - _cancelButton.frame.size.height) / 2.0f) - 1.0f, _cancelButton.frame.size.width, _cancelButton.frame.size.height));
        }
        
        if (!_micButton.locked || self.isVideoMessage)
        {
            _cancelButton.alpha = 0.0f;
            _cancelButton.userInteractionEnabled = false;
        }
        
        _recordDurationLabel.text = @"0:00,00";
        
        _slideToCancelArrow.transform = CGAffineTransformMakeTranslation(300.0f, 0.0f);
        _slideToCancelLabel.transform = CGAffineTransformMakeTranslation(300.0f, 0.0f);
        
        [UIView animateWithDuration:0.16 delay:0.0 options:0 animations:^
         {
             _inputFieldClippingContainer.alpha = 0.0f;
             _fieldBackground.alpha = 0.0f;
             _telegramFieldView.alpha = 0.0f;
             _telegramPanelImageView.alpha = 0.0f;
             _fieldBackground.transform = CGAffineTransformMakeTranslation(0.0f, hideOffset);
             _glossyCoverImageView.alpha = 0.0f;
             _glossyCoverImageView.transform = CGAffineTransformMakeTranslation(0.0f, hideOffset);
             _panelAccessoryView.transform = CGAffineTransformMakeTranslation(0.0f, hideOffset);
             _attachButton.transform = CGAffineTransformMakeTranslation(-avoidOffset, 0.0f);
             for (UIButton *button in _allModeButtons)
             {
                 button.transform = CGAffineTransformMakeTranslation(0.0f, hideOffset);
                 if (button.userInteractionEnabled)
                     button.alpha = 0.0f;
             }
             _panelAccessoryView.alpha = 0.0f;
             _inputFieldPlaceholder.alpha = 0.0f;
         } completion:^(__unused BOOL finished)
         {
             if (self.lockImmediately) {
                 self.lockImmediately = false;
                 
                 [self setLocked];
             }
         }];
        
        int animationCurveOption = iosMajorVersion() >= 7 ? (7 << 16) : 0;
        
        if (!video)
        {
            if (_recordIndicatorView.superview == nil)
                [_audioRecordingContainer addSubview:_recordIndicatorView];
            [_recordIndicatorView.layer removeAllAnimations];
            
            if (_recordDurationLabel.superview == nil)
                [_audioRecordingContainer addSubview:_recordDurationLabel];
            [_recordDurationLabel.layer removeAllAnimations];
            
            [UIView animateWithDuration:0.25 delay:0.04 options:animationCurveOption animations:^
             {
                 _recordIndicatorView.transform = CGAffineTransformIdentity;
             } completion:^(BOOL finished)
             {
                 if (finished)
                     [self addRecordingDotAnimation];
             }];
            
            [UIView animateWithDuration:0.25 delay:0.0 options:animationCurveOption animations:^
             {
                 _recordDurationLabel.alpha = 1.0f;
                 _recordDurationLabel.transform = CGAffineTransformIdentity;
             } completion:nil];
            
            if (!_micButton.locked)
            {
                if (_slideToCancelLabel.superview == nil)
                    [_audioRecordingContainer addSubview:_slideToCancelLabel];
                
                [UIView animateWithDuration:0.18 delay:0.0 options:animationCurveOption animations:^
                 {
                     _slideToCancelArrow.alpha = 1.0f;
                     _slideToCancelArrow.transform = CGAffineTransformIdentity;
                     
                     _slideToCancelLabel.alpha = 1.0f;
                     _slideToCancelLabel.transform = CGAffineTransformIdentity;
                 } completion:nil];
            }
        }
    }
    else
    {
        [_micButton animateOut];
        [self removeDotAnimation];
        NSTimeInterval durationFactor = MIN(0.4, MAX(1.0, velocity / 1000.0));
        
        [self updateMicButtonIconView];
        
        int options = 0;
        
        if (ABS(CFAbsoluteTimeGetCurrent() - _recordingInterfaceShowTime) < 0.2)
        {
            options = UIViewAnimationOptionBeginFromCurrentState;
        }
        else
        {
            _attachButton.transform = CGAffineTransformMakeTranslation(0.0f, hideOffset);
            _fieldBackground.transform = CGAffineTransformMakeTranslation(0.0f, hideOffset);
            _glossyCoverImageView.transform = CGAffineTransformMakeTranslation(0.0f, hideOffset);
            
            for (UIButton *button in _allModeButtons)
            {
                button.transform = CGAffineTransformMakeTranslation(0.0f, hideOffset);
            }
        }
        
        [UIView animateWithDuration:0.22 delay:0.0 options:options animations:^
         {
             _inputFieldClippingContainer.alpha = 1.0f;
             _fieldBackground.alpha = 1.0f;
             _telegramFieldView.alpha = 1.0f;
             _telegramPanelImageView.alpha = 1.0f;
             _fieldBackground.transform = CGAffineTransformIdentity;
             _glossyCoverImageView.alpha = 1.0f;
             _glossyCoverImageView.transform = CGAffineTransformIdentity;
             _inputFieldPlaceholder.alpha = 1.0f;
             _panelAccessoryView.alpha = 1.0f;
             _panelAccessoryView.transform = CGAffineTransformIdentity;
             _attachButton.transform = CGAffineTransformIdentity;
             for (UIButton *button in _allModeButtons)
             {
                 button.transform = CGAffineTransformIdentity;
                 if (button.userInteractionEnabled)
                     button.alpha = 1.0f;
             }
         } completion:nil];
        
        int animationCurveOption = iosMajorVersion() >= 7 ? (7 << 16) : 0;
        [UIView animateWithDuration:0.25 * durationFactor delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | animationCurveOption animations:^
         {
             _recordIndicatorView.transform = CGAffineTransformMakeTranslation(-90.0f, 0.0f);
         } completion:^(BOOL finished)
         {
             if (finished)
                 [_recordIndicatorView removeFromSuperview];
         }];
        
        [UIView animateWithDuration:0.25 * durationFactor delay:0.05 * durationFactor options:UIViewAnimationOptionBeginFromCurrentState | animationCurveOption animations:^
         {
             _recordDurationLabel.alpha = 0.0f;
             _recordDurationLabel.transform = CGAffineTransformMakeTranslation(-90.0f, 0.0f);
         } completion:^(BOOL finished)
         {
             if (finished)
                 [_recordDurationLabel removeFromSuperview];
         }];
        
        [UIView animateWithDuration:0.2 * durationFactor delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | animationCurveOption animations:^
         {
             _slideToCancelArrow.alpha = 0.0f;
             _slideToCancelArrow.transform = CGAffineTransformMakeTranslation(-avoidOffset, 0.0f);
             
             _slideToCancelLabel.alpha = 0.0f;
             _slideToCancelLabel.transform = CGAffineTransformMakeTranslation(-avoidOffset, 0.0f);
             
             CGAffineTransform transform = CGAffineTransformMakeTranslation(0.0f, -22.0f);
             transform = CGAffineTransformScale(transform, 0.25f, 0.25f);
             _cancelButton.transform = transform;
             _cancelButton.alpha = 0.0f;
         } completion:nil];
    }
#endif
}

- (void)cancelPressed
{
    _pressingMicButton = false;
    dispatch_async(dispatch_get_main_queue(), ^
                   {
                       [self micButtonInteractionCancelled:CGPointZero];
                   });
}

- (void)startAudioRecordingTimer
{
    _recordDurationLabel.text = @"0:00,00";
    
    _audioRecordingDurationSeconds = 0;
    _audioRecordingDurationMilliseconds = 0.0;
    _audioRecordingTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(audioTimerEvent) interval:2.0 / 60.0 repeat:false];
}

- (void)audioTimerEvent
{
    if (_audioRecordingTimer != nil)
    {
        [_audioRecordingTimer invalidate];
        _audioRecordingTimer = nil;
    }
    
    NSTimeInterval recordingDuration = 0.0;
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelAudioRecordingDuration:)])
        recordingDuration = [delegate inputPanelAudioRecordingDuration:self];
    
    CFAbsoluteTime currentTime = MTAbsoluteSystemTime();
    NSUInteger currentAudioDurationSeconds = (NSUInteger)recordingDuration;
    NSUInteger currentAudioDurationMilliseconds = (int)(recordingDuration * 100.0f) % 100;
    if (currentAudioDurationSeconds == _audioRecordingDurationSeconds && currentAudioDurationMilliseconds == _audioRecordingDurationMilliseconds)
    {
        _audioRecordingTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(audioTimerEvent) interval:MAX(0.01, _audioRecordingDurationSeconds + 2.0 / 60.0 - currentTime) repeat:false];
    }
    else
    {
        _audioRecordingDurationSeconds = currentAudioDurationSeconds;
        _audioRecordingDurationMilliseconds = currentAudioDurationMilliseconds;
        [_messagesRecordingView setDuration:recordingDuration];
        _recordDurationLabel.text = [[NSString alloc] initWithFormat:@"%d:%02d,%02d", (int)_audioRecordingDurationSeconds / 60, (int)_audioRecordingDurationSeconds % 60, (int)_audioRecordingDurationMilliseconds];
        _audioRecordingTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(audioTimerEvent) interval:2.0 / 60.0 repeat:false];
    }
}

- (void)stopAudioRecordingTimer
{
    if (_audioRecordingTimer != nil)
    {
        [_audioRecordingTimer invalidate];
        _audioRecordingTimer = nil;
    }
}

- (void)audioRecordingStarted
{
    [self startAudioRecordingTimer];
}

- (void)audioRecordingFinished
{
    [self stopAudioRecordingTimer];
}

- (void)setFrame:(CGRect)frame
{
    [super setFrame:frame];
    
    [_micButton updateOverlay];
}

- (void)recordingFinished
{
    _recording = false;
    _ignoreNextMicButtonEvent = true;
    [self setShowRecordingInterface:false video:true velocity:0.0f];
    
    _micButton.hidden = false;
}

- (void)recordingStopped
{
    _recording = false;
    [self updateSendButtonVisibility:false];
    [_micButton animateOut];
    [self updateMicButtonIconView];
    
    if ([self isVideoMessage])
        _micButton.hidden = true;
}

- (void)shakeControls
{
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:@"transform"];
    NSMutableArray *values = [[NSMutableArray alloc] init];
    for (NSUInteger i = 0; i < 8; i++)
    {
        [values addObject:[NSValue valueWithCATransform3D:CATransform3DMakeTranslation(i % 2 == 0 ? -3.0f : 3.0f, 0.0f, 0.0f)]];
    }
    [values addObject:[NSValue valueWithCATransform3D:CATransform3DMakeTranslation(0.0f, 0.0f, 0.0f)]];
    animation.values = values;
    NSMutableArray *keyTimes = [[NSMutableArray alloc] init];
    for (NSUInteger i = 0; i < animation.values.count; i++)
        [keyTimes addObject:@((NSTimeInterval)i / (animation.values.count - 1.0))];
    animation.keyTimes = keyTimes;
    animation.duration = 0.5;
    [self.layer addAnimation:animation forKey:@"transform"];
    _micButton.userInteractionEnabled = false;
    TGDispatchAfter(0.5, dispatch_get_main_queue(), ^
    {
        _micButton.userInteractionEnabled = true;
    });
}

- (CGRect)attachmentButtonFrame
{
    return _attachButton.frame;
}

- (CGRect)micButtonFrame {
    return _micButton.frame;
}

- (CGRect)stickerButtonFrame {
    if (_stickerModeButton.superview != nil) {
        return _stickerModeButton.frame;
    } else {
        return CGRectZero;
    }
}

- (UIView *)stickerButton {
    if (_stickerModeButton.superview != nil) {
        return _stickerModeButton;
    }
    return nil;
}

- (CGRect)broadcastModeButtonFrame {
    if (_broadcastButton.superview != nil) {
        return _broadcastButton.frame;
    } else {
        return CGRectZero;
    }
}

- (UIView *)keyboardSnapshotView
{
    if (_keyboardSnapshotView != nil)
        return _keyboardSnapshotView;
    
    if (![self.maybeInputField.internalTextView isFirstResponder])
        return nil;
    
    _keyboardSnapshotView = [[TGHacks applicationKeyboardView] snapshotViewAfterScreenUpdates:false];;
    return _keyboardSnapshotView;
}

- (bool)willRestoreFocus
{
    return _willRestoreFocus;
}

- (void)prepareForResultPreviewAppearance:(bool)keepAssociatedPanel
{
    _customKeyboardVersion++;
    
    _willRestoreFocus = false;
    _keepAssociatedPanelVisible = keepAssociatedPanel;
    if ([self.maybeInputField.internalTextView isFirstResponder])
    {
        [self customKeyboardWrapperView].hidden = false;
        CGFloat inputContainerHeight = [self heightForInputFieldHeight:_inputField.frame.size.height];

        _customKeyboardWrapperView.autoresizingMask = UIViewAutoresizingFlexibleTopMargin;
        _customKeyboardWrapperView.frame = CGRectMake(0.0f, inputContainerHeight - 6.0f, self.bounds.size.width, _keyboardHeight + 6.0f);
        _customKeyboardHeight = _keyboardHeight;
        _keyboardSnapshotView = [self keyboardSnapshotView];
        
        if (_keyboardSnapshotView != nil)
        {
            _keyboardSnapshotView.frame = CGRectMake(self.frame.size.width - _keyboardSnapshotView.frame.size.width - (TGIsPad() ? 1.0f : 0.0), 6.0f, _keyboardSnapshotView.frame.size.width, _keyboardSnapshotView.frame.size.height);
            [_customKeyboardWrapperView addSubview:_keyboardSnapshotView];
        }
        
        [UIView performWithoutAnimation:^
        {
            [self.maybeInputField.internalTextView resignFirstResponder];
        }];
    }
}

- (void)prepareForResultPreviewDismissal:(bool)restoreFocus
{
    _keepAssociatedPanelVisible = false;
    if (_customKeyboardHeight < FLT_EPSILON && (!_willRestoreFocus || restoreFocus))
        return;

    _customKeyboardHeight = 0.0f;
    _willRestoreFocus = restoreFocus;
    NSInteger version = ++_customKeyboardVersion;
    TGDispatchAfter(0.45, dispatch_get_main_queue(), ^
    {
        if (version != _customKeyboardVersion)
            return;
        [_keyboardSnapshotView removeFromSuperview];
        _keyboardSnapshotView = nil;
        _customKeyboardWrapperView.hidden = _customKeyboardView == nil;
        if (restoreFocus && _keyboardHeight < FLT_EPSILON && _customKeyboardView == nil)
            [self.delegate inputPanelWillChangeHeight:self height:[self currentHeight] duration:0.0 animationCurve:0];
    });

    if (restoreFocus)
    {
        TGDispatchAfter(0.2, dispatch_get_main_queue(), ^
        {
            if (version != _customKeyboardVersion || !_willRestoreFocus)
                return;
            _willRestoreFocus = false;
            if (self.window != nil && _customKeyboardView == nil)
            {
                [UIView performWithoutAnimation:^{
                    [self.maybeInputField.internalTextView becomeFirstResponder];
                }];
            }
        });
    }
    else
        [self.delegate inputPanelWillChangeHeight:self height:[self currentHeight] duration:0.2 animationCurve:7];
}

- (TGModernConversationAssociatedInputPanel *)associatedPanel
{
    return _associatedPanel;
}

- (void)setAssociatedPanel:(TGModernConversationAssociatedInputPanel *)associatedPanel animated:(bool)animated
{
    if (_associatedPanel != associatedPanel)
    {
        bool wasDisplayingContextResult = [self currentlyDisplayingContextResult];
        
        __weak TGModernConversationInputTextPanel *weakSelf = self;
        TGModernConversationAssociatedInputPanel *currentPanel = _associatedPanel;
        if (currentPanel != nil)
        {
            if (animated)
            {
                _disappearingAssociatedPanel = currentPanel;
                [currentPanel animateOut:^{
                    __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
                    if (strongSelf->_disappearingAssociatedPanel == currentPanel) {
                        strongSelf->_disappearingAssociatedPanel = nil;
                    }
                    [currentPanel removeFromSuperview];
                }];
            }
            else
                [currentPanel removeFromSuperview];
        }
        
        _associatedPanel = associatedPanel;
        _associatedPanel.pallete = self.presentation.associatedInputPanelPallete;
        _associatedPanel.safeAreaInset = _safeAreaInset;
        _associatedPanel.resultPreviewAppeared = ^{
            __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
            if (strongSelf != nil) {
                if (!TGIsPad() || [strongSelf->_associatedPanel isKindOfClass:[TGStickerAssociatedInputPanel class]])
                    [strongSelf prepareForResultPreviewAppearance:true];
            }
        };
        _associatedPanel.resultPreviewDisappeared = ^(bool restoreFocus) {
            __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
            if (strongSelf != nil) {
                [strongSelf prepareForResultPreviewDismissal:restoreFocus];
            }
        };
        if (_associatedPanel != nil)
        {
            [self updateAssociatedPanelInset:false];
            
            if ([_associatedPanel fillsAvailableSpace]) {
                _associatedPanel.frame = CGRectMake(0.0f, -_contentAreaHeight + self.frame.size.height, self.frame.size.width, _contentAreaHeight - self.frame.size.height);
            } else {
                __weak TGModernConversationInputTextPanel *weakSelf = self;
                _associatedPanel.preferredHeightUpdated = ^
                {
                    __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
                    if (strongSelf != nil)
                    {
                        strongSelf->_associatedPanel.frame = CGRectMake(0.0f, -[strongSelf->_associatedPanel preferredHeight] + strongSelf->_currentExtendedPanel.frame.size.height, strongSelf.frame.size.width, [strongSelf shouldDisplayPanels] ? [strongSelf->_associatedPanel preferredHeight] : 0.0f);
                    }
                };
                _associatedPanel.frame = CGRectMake(0.0f, -[_associatedPanel preferredHeight] + _currentExtendedPanel.frame.size.height, self.frame.size.width, [self shouldDisplayPanels] ? [_associatedPanel preferredHeight] : 0.0f);
            }
            if (_inlineBotsPanel != nil) {
                [self insertSubview:_associatedPanel belowSubview:_inlineBotsPanel];
            } else {
                [self addSubview:_associatedPanel];
            }
            _associatedPanel.alpha = 0.0f;
            [self updateAssociatedPanelVisibility:false];
        }
        
        if ([self currentlyDisplayingContextResult] != wasDisplayingContextResult) {
            [UIView performWithoutAnimation:^{
                [self updateInputFieldLayout];
                [self updateSendButtonVisibility];
                [self updateModeButtonVisibility];
                [self layoutSubviews];
            }];
            [self updateHeight];
        }
        
        [self updateInlineBotPanelOffset];
    }
}

- (void)updateInlineBotPanelOffset {
    if (_associatedPanel == nil) {
        [_inlineBotsPanel setBarOffset:0.0f];
    } else {
        [_inlineBotsPanel setBarOffset:_associatedPanel.overlayBarOffset];
        __weak TGModernConversationInputTextPanel *weakSelf = self;
        __weak TGModernConversationAssociatedInputPanel *panel = _associatedPanel;
        _associatedPanel.updateOverlayBarOffset = ^(CGFloat offset) {
            __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_associatedPanel == panel) {
                [strongSelf->_inlineBotsPanel setBarOffset:offset];
            }
        };
    }
}

- (void)updateAssociatedPanelInset:(bool)animated {
    [_associatedPanel setBarInset:_inlineBotsPanel.frame.size.height animated:animated];
}

- (void)updateAssociatedPanelVisibility:(bool)animated {
    CGFloat targetAlpha = 1.0f;
    if ([_associatedPanel displayForTextEntryOnly]) {
        if (!_keepAssociatedPanelVisible && (![_inputField.internalTextView isFirstResponder] || _customKeyboardView != nil)) {
            targetAlpha = 0.0f;
        }
    }
    _associatedPanelVisible = targetAlpha > FLT_EPSILON;
    if (ABS(_associatedPanel.alpha - targetAlpha) > FLT_EPSILON) {
        if (animated) {
            _associatedPanel.alpha = 0.0f;
            [UIView animateWithDuration:0.18 animations:^ {
                _associatedPanel.alpha = targetAlpha;
            }];
        } else {
            _associatedPanel.alpha = targetAlpha;
        }
    }
}

- (bool)associatedPanelVisible
{
    return _associatedPanelVisible;
}

- (TGBotReplyMarkup *)currentReplyMarkup
{
    if ([_firstExtendedPanel isKindOfClass:[TGModenConcersationReplyAssociatedPanel class]])
    {
        TGMessage *message = ((TGModenConcersationReplyAssociatedPanel *)_firstExtendedPanel).message;
        if (message.replyMarkup != nil && !message.replyMarkup.isInline) {
            return message.replyMarkup;
        }
    }
    return _replyMarkup;
}

- (bool)currentlyDisplayingContextResult {
    if (_contextBotMode) {
        return true;
    }
    
    return _associatedPanel != nil && ([_associatedPanel isKindOfClass:[TGModernConversationMediaContextResultsAssociatedPanel class]] || [_associatedPanel isKindOfClass:[TGModernConversationGenericContextResultsAssociatedPanel class]]);
}

- (bool)shouldDisableAutocorrection
{
    if ([_firstExtendedPanel isKindOfClass:[TGModernConversationCommandsAssociatedPanel class]])
        return true;
    return false;
}

- (void)setPrimaryExtendedPanel:(TGModernConversationAssociatedInputPanel *)extendedPanel animated:(bool)animated
{
    [self setPrimaryExtendedPanel:extendedPanel animated:animated skipHeightAnimation:false];
}

- (void)setPrimaryExtendedPanel:(TGModernConversationAssociatedInputPanel *)extendedPanel animated:(bool)animated skipHeightAnimation:(bool)skipHeightAnimation
{
    TGBotReplyMarkup *previousReplyMarkup = [self currentReplyMarkup];
    
    _firstExtendedPanel = extendedPanel;
    if (_secondExtendedPanel == nil)
    {
        [self _setCurrentExtendedPanel:extendedPanel animated:animated skipHeightAnimation:skipHeightAnimation];
    }
    
    if (!TGObjectCompare(previousReplyMarkup, [self currentReplyMarkup]))
        [self setCurrentReplyMarkup:[self currentReplyMarkup]];
}

- (void)setSecondaryExtendedPanel:(TGModernConversationAssociatedInputPanel *)extendedPanel animated:(bool)animated
{
    [self setSecondaryExtendedPanel:extendedPanel animated:animated skipHeightAnimation:false];
}

- (void)setSecondaryExtendedPanel:(TGModernConversationAssociatedInputPanel *)extendedPanel animated:(bool)animated skipHeightAnimation:(bool)skipHeightAnimation
{
    _secondExtendedPanel = extendedPanel;
    if (_secondExtendedPanel == nil)
    {
        if (_firstExtendedPanel != nil)
        {
            [self _setCurrentExtendedPanel:_firstExtendedPanel animated:animated skipHeightAnimation:skipHeightAnimation];
        }
        else
        {
            [self _setCurrentExtendedPanel:nil animated:animated skipHeightAnimation:skipHeightAnimation];
        }
    }
    else
        [self _setCurrentExtendedPanel:extendedPanel animated:animated skipHeightAnimation:skipHeightAnimation];
}

- (void)_setCurrentExtendedPanel:(TGModernConversationAssociatedInputPanel *)currentExtendedPanel animated:(bool)animated skipHeightAnimation:(bool)skipHeightAnimation
{
    if (_currentExtendedPanel != currentExtendedPanel)
    {
        bool displayPanels = [self shouldDisplayPanels];
        
        if (animated)
        {
            UIView *previousExtendedPanel = _currentExtendedPanel;
            _currentExtendedPanel = currentExtendedPanel;
            
            if (_currentExtendedPanel != nil)
            {
                [_currentExtendedPanel setSendAreaWidth:_sendButtonWidth attachmentAreaWidth:[self inputFieldInsets].left];
                _currentExtendedPanel.pallete = self.presentation.associatedInputPanelPallete;
                _currentExtendedPanel.safeAreaInset = _safeAreaInset;
                _currentExtendedPanel.frame = CGRectMake(0.0f, 0.0f, self.frame.size.width, displayPanels ? [_currentExtendedPanel preferredHeight] : 0.0f);
                
                if (previousExtendedPanel != nil)
                    [self insertSubview:_currentExtendedPanel aboveSubview:previousExtendedPanel];
                else {
                    if (_inlineBotsPanel != nil) {
                        [self insertSubview:_currentExtendedPanel belowSubview:_inlineBotsPanel];
                    } else {
                        [self insertSubview:_currentExtendedPanel aboveSubview:_backgroundView];
                    }
                }
            }
            
            _currentExtendedPanel.alpha = 0.0f;
            [UIView animateWithDuration:0.2 delay:0 options:0 animations:^
             {
                 previousExtendedPanel.alpha = 0.0f;
                 _currentExtendedPanel.alpha = 1.0f;
             } completion:^(__unused BOOL finished)
             {
                 [previousExtendedPanel removeFromSuperview];
             }];
            
            if (!skipHeightAnimation)
            {
                CGFloat inputContainerHeight = [self heightForInputFieldHeight:_inputField.frame.size.height];
                CGFloat customKeyboardHeight = [self customKeyboardHeight];
                
                id delegate = self.delegate;
                if ([delegate respondsToSelector:@selector(inputPanelWillChangeHeight:height:duration:animationCurve:)])
                {
                    [delegate inputPanelWillChangeHeight:self height:inputContainerHeight + customKeyboardHeight duration:0.2 animationCurve:0];
                }
            }
        }
        else
        {
            UIView *previousPrimaryExtendedPanel = _currentExtendedPanel;
            _currentExtendedPanel = currentExtendedPanel;
            
            if (_currentExtendedPanel != nil)
            {
                [_currentExtendedPanel setSendAreaWidth:_sendButtonWidth attachmentAreaWidth:[self inputFieldInsets].left];
                _currentExtendedPanel.frame = CGRectMake(0.0f, 0.0f, self.frame.size.width, displayPanels ? [_currentExtendedPanel preferredHeight] : 0.0f);
                _currentExtendedPanel.pallete = self.presentation.associatedInputPanelPallete;
                _currentExtendedPanel.safeAreaInset = _safeAreaInset;
                if (previousPrimaryExtendedPanel != nil)
                    [self insertSubview:_currentExtendedPanel aboveSubview:previousPrimaryExtendedPanel];
                else
                    [self insertSubview:_currentExtendedPanel aboveSubview:_backgroundView];
            }
            
            [previousPrimaryExtendedPanel removeFromSuperview];
            
            if (!skipHeightAnimation)
            {
                CGFloat inputContainerHeight = [self heightForInputFieldHeight:_inputField.frame.size.height];
                CGFloat customKeyboardHeight = [self customKeyboardHeight];
                
                id delegate = self.delegate;
                if ([delegate respondsToSelector:@selector(inputPanelWillChangeHeight:height:duration:animationCurve:)])
                {
                    [delegate inputPanelWillChangeHeight:self height:inputContainerHeight + customKeyboardHeight duration:0.0 animationCurve:0];
                }
            }
        }
    }
    
    id delegate = self.delegate;
    bool sendButtonEnabled = [_inputField.internalTextView.text hasNonWhitespaceCharacters];
    if ([delegate respondsToSelector:@selector(inputPanelSendShouldBeAlwaysEnabled:)])
    {
        if ([delegate inputPanelSendShouldBeAlwaysEnabled:self])
            sendButtonEnabled = true;
    }
    
    _sendButton.enabled = sendButtonEnabled;
    
    [self updateSendButtonVisibility:animated];
}

- (TGModernConversationAssociatedInputPanel *)primaryExtendedPanel
{
    return _firstExtendedPanel;
}

- (TGModernConversationAssociatedInputPanel *)secondaryExtendedPanel
{
    return _secondExtendedPanel;
}

- (void)setAssociatedStickerList:(NSDictionary *)dictionary stickerSelected:(void (^)(TGDocumentMediaAttachment *))stickerSelected
{
    NSArray *documents = dictionary[@"documents"];
    if (documents.count != 0)
    {
        if ([_associatedPanel isKindOfClass:[TGStickerAssociatedInputPanel class]])
            [((TGStickerAssociatedInputPanel *)_associatedPanel) setDocumentList:dictionary];
        else
        {
            TGStickerAssociatedInputPanel *stickerPanel = [[TGStickerAssociatedInputPanel alloc] init];
            id delegate = self.delegate;
            stickerPanel.controller = [delegate inputPanelParentViewController:self];
            stickerPanel.documentSelected = stickerSelected;
            [stickerPanel setDocumentList:dictionary];
            [stickerPanel setTargetOffset:136.0f];
            [self setAssociatedPanel:stickerPanel animated:true];
        }
    }
    else
    {
        [self setAssociatedPanel:nil animated:true];
    }
}

- (void)growingTextView:(HPGrowingTextView *)__unused growingTextView didPasteImages:(NSArray *)images andText:(NSString *)text
{
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelRequestedSendImages:images:)])
        [delegate inputPanelRequestedSendImages:self images:images];
    if (text.length != 0) {
        if ([delegate respondsToSelector:@selector(inputPanelRequestedSendMessage:text:)]) {
            [delegate inputPanelRequestedSendMessage:self text:text];
        }
    }
}

- (void)growingTextView:(HPGrowingTextView *)__unused growingTextView didPasteData:(NSData *)data
{
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelRequestedSendData:data:)])
        [delegate inputPanelRequestedSendData:self data:data];
}

- (void)growingTextView:(HPGrowingTextView *)__unused growingTextView receivedReturnKeyCommandWithModifierFlags:(UIKeyModifierFlags)flags
{
    if (flags & UIKeyModifierAlternate)
        [self addNewLine];
    else
        [self sendButtonPressed];
}

- (BOOL)growingTextViewShouldReturn:(HPGrowingTextView *)growingTextView
{
    if (![TGOnegramSettings boolForKey:TGOnegramSettingInputSendWithReturn])
    {
        if (growingTextView.internalTextView.returnKeyType != UIReturnKeyDefault)
        {
            growingTextView.internalTextView.returnKeyType = UIReturnKeyDefault;
            if ([growingTextView.internalTextView respondsToSelector:@selector(reloadInputViews)])
                [growingTextView.internalTextView performSelector:@selector(reloadInputViews)];
        }
        return true;
    }
    if (growingTextView.internalTextView.returnKeyType != UIReturnKeySend)
    {
        growingTextView.internalTextView.returnKeyType = UIReturnKeySend;
        if ([growingTextView.internalTextView respondsToSelector:@selector(reloadInputViews)])
            [growingTextView.internalTextView performSelector:@selector(reloadInputViews)];
    }
    if ([[growingTextView.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] length] != 0)
        [self sendButtonPressed];
    return false;
}

- (void)addNewLine
{
    self.inputField.text = [NSString stringWithFormat:@"%@\n", self.inputField.text];
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)__unused event
{
    CGRect extendedRect = CGRectMake(0.0f, 0.0f, self.frame.size.width, self.frame.size.height + _safeAreaInset.bottom);
    return CGRectContainsPoint(extendedRect, point);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    if (_inputDisabled) {
        return nil;
    }
    
    if (_customKeyboardView.isInteracting)
        return _stripeView;
    
    for (UIButton *button in _modeButtons)
    {
        if (!button.hidden && CGRectContainsPoint(button.frame, point))
        {
            if (self.isCustomKeyboardExpanded)
            {
                if (button == _keyboardModeButton)
                    return button;
            }
            else
            {
                return button;
            }
        }
    }
    
    if (_inlineBotsPanel != nil && !_customKeyboardView.isExpanded) {
        UIView *result = [_inlineBotsPanel hitTest:[self convertPoint:point toView:_inlineBotsPanel] withEvent:event];
        if (result != nil)
            return result;
    }
    
    if (_associatedPanel != nil && !_customKeyboardView.isExpanded)
    {
        UIView *result = [_associatedPanel hitTest:[self convertPoint:point toView:_associatedPanel] withEvent:event];
        if (result != nil)
            return result;
    }
    
    if (_currentExtendedPanel != nil && !_customKeyboardView.isExpanded)
    {
        UIView *result = [_currentExtendedPanel hitTest:[self convertPoint:point toView:_currentExtendedPanel] withEvent:event];
        if (result != nil)
            return result;
    }
    
    if (_customKeyboardView != nil)
    {
        UIView *result = [_customKeyboardWrapperView hitTest:[self convertPoint:point toView:_customKeyboardWrapperView] withEvent:event];
        if (result != nil)
            return result;
    }
    
    if (_customKeyboardView.isExpanded)
    {
        UIView *result = [_stickersArrowButton hitTest:[self convertPoint:point toView:_stickersArrowButton] withEvent:event];
        if (result != nil)
            return result;
        
        result = [_attachButton hitTest:[self convertPoint:point toView:_attachButton] withEvent:event];
        if (result != nil)
            return result;
        
        if (_inputField != nil)
        {
            result = [_inputField hitTest:[self convertPoint:point toView:_inputField] withEvent:event];
            if (result != nil)
                return result;
        }
    }
    
    if (_panelAccessoryView != nil)
    {
        UIView *result = [_panelAccessoryView hitTest:[self convertPoint:point toView:_panelAccessoryView] withEvent:event];
        if (result != nil)
            return result;
    }
    
    if (CGRectContainsPoint(_fieldBackground.frame, point) && _customKeyboardView != nil)
    {
        return _fieldBackground;
    }
    
    return [super hitTest:point withEvent:event];
}

- (void)setModeButtons:(NSArray *)modeButtons
{
    [self setModeButtons:modeButtons forceLayout:false animated:false];
}

- (void)setModeButtons:(NSArray *)modeButtons forceLayout:(bool)forceLayout animated:(bool)animated
{
    if ([_modeButtons isEqualToArray:modeButtons])
        return;
    
    if (iosMajorVersion() < 7)
        animated = false;
    
    if (animated)
    {
        for (UIButton *button in _modeButtons)
        {
            if ([modeButtons containsObject:button])
                continue;
            
            button.userInteractionEnabled = false;
            
            OGCompatCommitPresentedTransform(button);
            
            OGCompatCommitPresentedOpacity(button);
            
            [UIView animateWithDuration:0.2 animations:^
             {
                 button.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(button.transform.tx, 0.0f), 0.001f, 0.001f);
             } completion:nil];
            
            [UIView animateWithDuration:0.15 animations:^
             {
                 button.alpha = 0.0f;
             }];
        }
    }
    else
    {
        for (UIButton *button in _modeButtons)
        {
            removeViewAnimation(button, @"transform");
            removeViewAnimation(button, @"opacity");
            
            button.alpha = 0.0f;
            button.userInteractionEnabled = false;
            button.transform = CGAffineTransformMakeTranslation(button.transform.tx, 0.0f);
        }
    }
    
    _modeButtons = modeButtons;
    
    CGFloat inset = 4.0f;
    for (UIButton *button in _modeButtons)
    {
        if (button.superview == nil)
        {
            if (_overlayDisabledView.superview != nil)
            {
                [self insertSubview:button belowSubview:_overlayDisabledView];
            }
            else
            {
                if (_customKeyboardWrapperView != nil)
                    [self insertSubview:button belowSubview:_customKeyboardWrapperView];
                else
                    [self addSubview:button];
            }
        }
        
        button.userInteractionEnabled = true;
        
        if (animated)
        {
            OGCompatCommitPresentedTransform(button);
            
            OGCompatCommitPresentedOpacity(button);
            
            if ((button.transform.a < 0.3f || button.transform.a > 1.0f) || button.alpha < FLT_EPSILON)
            {
                button.alpha = 0.0f;
                button.transform = CGAffineTransformScale(CGAffineTransformMakeTranslation(button.transform.tx, 0.0f), 0.3f, 0.3f);
            }
            
            [UIView animateWithDuration:0.4 delay:0.0 usingSpringWithDamping:1.5 initialSpringVelocity:0.0 options:kNilOptions animations:^
             {
                 button.transform = CGAffineTransformMakeTranslation(button.transform.tx, 0.0f);
             } completion:nil];
            
            [UIView animateWithDuration:0.15 delay:0.0 options:kNilOptions animations:^
             {
                 if ([button isKindOfClass:[TGModernButton class]]) {
                     button.alpha = [(TGModernButton *)button stateAlpha];
                 } else {
                     button.alpha = 1.0f;
                 }
             } completion:nil];
        }
        else
        {
            removeViewAnimation(button, @"transform");
            removeViewAnimation(button, @"opacity");
            button.transform = CGAffineTransformMakeTranslation(button.transform.tx, 0.0f);
            if ([button isKindOfClass:[TGModernButton class]]) {
                button.alpha = [(TGModernButton *)button stateAlpha];
            } else {
                button.alpha = 1.0f;
            }
        }
        
        inset += button.frame.size.width + 5.0f;
    }
    
    if (forceLayout)
        [self layoutSubviews];
    
    if ([HPTextViewInternal textKitAvailable] && !forceLayout) {
        UIEdgeInsets insets = _inputField.internalTextView.textContainerInset;
        if (ABS(inset - insets.right) > FLT_EPSILON) {
            insets.right = inset;
            _inputField.internalTextView.textContainerInset = insets;
            [_inputField refreshHeight:false];
        }
    }
    
    if (!forceLayout)
        [self setNeedsLayout];
}

- (void)keyboardModeButtonPressed
{
    if (_customKeyboardView == nil)
        return;
    
    dispatch_async(dispatch_get_main_queue(), ^{
        _stickerKeyboardView.enableAnimation = false;
        
        if (self.isCustomKeyboardExpanded)
            [self setCustomKeyboardExpanded:false animated:true];
        
        [self setCustomKeyboard:nil animated:false force:false];
        self.inputField.internalTextView.enableFirstResponder = true;
        [self.inputField becomeFirstResponder];
        
        [self updateSendButtonVisibility:true];
        [self updateModeButtonVisibility:true reset:false];
        [self updateAssociatedPanelVisibility:true];
        
        if (_replyMarkup != nil) {
            id delegate = self.delegate;
            if ([delegate respondsToSelector:@selector(inputPanelRequestedToggleCommandKeyboard:showCommandKeyboard:)]) {
                [delegate inputPanelRequestedToggleCommandKeyboard:self showCommandKeyboard:false];
            }
        }
    });
}

- (void)stickerModeButtonPressed
{
    if ([_customKeyboardView isKindOfClass:[TGStickerKeyboardView class]])
        return;
    
    if (_canOpenStickersPanel != nil && !_canOpenStickersPanel()) {
        return;
    }
    OGDiagnosticsTimingBegin("stickers_open");
    
    dispatch_async(dispatch_get_main_queue(), ^{
        if (_stickerKeyboardView == nil)
        {
            _stickerKeyboardView = [[TGStickerKeyboardView alloc] init];
            _stickerKeyboardView.channelInfoSignal = _channelInfoSignal;
            id delegate = self.delegate;
            _stickerKeyboardView.parentViewController = [delegate inputPanelParentViewController:self];
            __weak TGModernConversationInputTextPanel *weakSelf = self;
            _stickerKeyboardView.stickerSelected = ^(TGDocumentMediaAttachment *sticker)
            {
                __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
                if (strongSelf != nil)
                {
                    id<TGModernConversationInputTextPanelDelegate> delegate = (id<TGModernConversationInputTextPanelDelegate>)strongSelf.delegate;
                    [delegate inputPanelRequestedSendSticker:strongSelf sticker:sticker];
                    
                    if (strongSelf.isCustomKeyboardExpanded)
                        [strongSelf setCustomKeyboardExpanded:false animated:true];
                }
            };
            _stickerKeyboardView.gifSelected = ^(TGDocumentMediaAttachment *sticker)
            {
                __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
                if (strongSelf != nil)
                {
                    id<TGModernConversationInputTextPanelDelegate> delegate = (id<TGModernConversationInputTextPanelDelegate>)strongSelf.delegate;
                    [delegate inputPanelRequestedSendGif:strongSelf document:sticker];
                    
                    if (strongSelf.isCustomKeyboardExpanded)
                        [strongSelf setCustomKeyboardExpanded:false animated:true];
                }
            };
            _stickerKeyboardView.customEmojiSelected = ^(TGCustomEmojiItem *item, UIImage *image)
            {
                __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
                if (strongSelf != nil && item != nil)
                    [strongSelf.inputField insertCustomEmojiWithDocumentId:item.documentId alt:item.alt image:image ?: [TGRichMessageInlineImageStore imageForKey:[TGCustomEmojiSignals imageKeyForItem:item]]];
            };
            _stickerKeyboardView.gifTabActive = ^(bool isActive) {
                __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
                if (strongSelf != nil) {
                    [strongSelf updateGifsTabActive:isActive];
                }
            };
            _stickerKeyboardView.requestedExpand = ^(bool expand) {
                __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
                if (strongSelf != nil) {
                    [strongSelf setCustomKeyboardExpanded:expand animated:true];
                }
            };
            _stickerKeyboardView.requestedCollapse = ^(bool collapse) {
                __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
                if (strongSelf != nil) {
                    [strongSelf setCollapsed:collapse];
                }
            };
            _stickerKeyboardView.expandInteraction = ^(CGFloat offset) {
                __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
                if (strongSelf != nil) {
                    [strongSelf customKeyboardInteraction:offset];
                }
            };
            [_stickerKeyboardView sizeToFitForWidth:self.frame.size.width];
        }
        else
        {
            _stickerKeyboardView.hidden = false;
            [_stickerKeyboardView updateIfNeeded];
        }
        
        _stickerKeyboardView.enableAnimation = true;
        [self setCustomKeyboard:_stickerKeyboardView animated:true force:false];
        OGDiagnosticsTimingAfterFrame("stickers_open", _stickerKeyboardView, false, false);
    });
}

- (void)setCollapsed:(bool)collapsed
{
    _collapsed = collapsed;
}

- (void)showStickersPanel
{
    [self stickerModeButtonPressed];
}

- (void)updateGifsTabActive:(bool)isActive {
    [self updateSendButtonVisibility:false];
    
    if (isActive) {
        if (_inputField.text.length == 0) {
            [_inputField setText:@"@gif " animated:true];
            _removeGifTabTextOnDeactivation = true;
        }
    } else {
        if ([_inputField.text isEqualToString:@"@gif "]) {
            [_inputField setText:@"" animated:true];
        }
    }
}

- (void)slashModeButtonPressed
{
    dispatch_async(dispatch_get_main_queue(), ^
    {
        if (self.maybeInputField.text.length == 0)
        {
            self.inputField.internalTextView.enableFirstResponder = true;
            self.inputField.text = @"/";
            [self.inputField becomeFirstResponder];
        }
    });
}

- (void)commandModeButtonPressed
{
    if ([_customKeyboardView isKindOfClass:[TGCommandKeyboardView class]])
        return;
    
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [self showCommandsKeyboard:true];
    });
}

- (void)showCommandsKeyboard:(bool)animated
{
    TGCommandKeyboardView *commandKeyboardView = [[TGCommandKeyboardView alloc] init];
    commandKeyboardView.matchDefaultHeight = [self currentReplyMarkup].matchDefaultHeight;
    [commandKeyboardView setReplyMarkup:[self currentReplyMarkup]];
    __weak TGModernConversationInputTextPanel *weakSelf = self;
    commandKeyboardView.commandActivated = ^(TGBotReplyMarkupButton *button, int64_t userId, int32_t messageId)
    {
        __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            if ([strongSelf currentReplyMarkup].hideKeyboardOnActivation)
                [strongSelf keyboardModeButtonPressed];
            
            id<TGModernConversationInputTextPanelDelegate> delegate = (id<TGModernConversationInputTextPanelDelegate>)strongSelf.delegate;
            if ([delegate respondsToSelector:@selector(inputPanelRequestedActivateCommand:button:userId:messageId:)])
                [delegate inputPanelRequestedActivateCommand:strongSelf button:button userId:userId messageId:messageId];
        }
    };
    CGSize size = [commandKeyboardView sizeThatFits:self.frame.size];
    commandKeyboardView.frame = CGRectMake(0.0f, 0.0f, size.width, size.height);
    
    [self setCustomKeyboard:commandKeyboardView animated:animated force:!animated];
    _stickerKeyboardView.enableAnimation = false;
    
    [self updateGifsTabActive:false];
    
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelRequestedToggleCommandKeyboard:showCommandKeyboard:)]) {
        [delegate inputPanelRequestedToggleCommandKeyboard:self showCommandKeyboard:true];
    }
}

- (void)growingTextViewDidEndEditing:(HPGrowingTextView *)__unused growingTextView
{
    if (self.maybeInputField != nil && ![self.maybeInputField.text hasNonWhitespaceCharacters])
        self.maybeInputField.text = nil;
    
    if (_removeGifTabTextOnDeactivation) {
        [self updateGifsTabActive:false];
    }
    
    [self updateAssociatedPanelVisibility:true];
}

- (void)setReplyMarkup:(TGBotReplyMarkup *)replyMarkup
{
    if (!TGObjectCompare(_replyMarkup, replyMarkup))
    {
        _replyMarkup = replyMarkup;
        
        [self setCurrentReplyMarkup:[self currentReplyMarkup]];
        
        bool hasButtons = replyMarkup.rows.count != 0 && !replyMarkup.isInline;
        bool wasUsedOnce = replyMarkup.alreadyActivated && replyMarkup.hideKeyboardOnActivation;
        bool keyboardWanted = hasButtons && !wasUsedOnce && !replyMarkup.manuallyHidden;
        if (keyboardWanted && ![_customKeyboardView isKindOfClass:[TGCommandKeyboardView class]])
        {
            _enableKeyboard = true;
            _canShowKeyboardAutomatically = true;
            [self showCommandsKeyboard:false];
        }
    }
}

- (void)setHasBots:(bool)hasBots
{
    if (_hasBots != hasBots)
    {
        _hasBots = hasBots;
        
        [self updateModeButtonVisibility];
    }
}

- (void)setCanBroadcast:(bool)canBroadcast {
    if (_canBroadcast != canBroadcast) {
        _canBroadcast = canBroadcast;
        
        [self updateModeButtonVisibility];
        [self _updatePlaceholderImage];
    }
}

- (void)setIsBroadcasting:(bool)isBroadcasting {
    if (_isBroadcasting != isBroadcasting) {
        _isBroadcasting = isBroadcasting;
        
        UIColor *modeIconColor = UIColorRGB(0xa0a7b0);
        UIImage *broadcastImage = TGTintedImage(_isBroadcasting ? TGImageNamed(@"ConversationInputFieldBroadcastIconActive.png") : TGImageNamed(@"ConversationInputFieldBroadcastIconInactive.png"), modeIconColor);
        [_broadcastButton setImage:broadcastImage forState:UIControlStateNormal];
        
        [self _updatePlaceholderImage:true];
        [self updateModeButtonVisibility];
    }
}

- (void)setIsAlwaysBroadcasting:(bool)isAlwaysBroadcasting {
    if (_isAlwaysBroadcasting != isAlwaysBroadcasting) {
        _isAlwaysBroadcasting = isAlwaysBroadcasting;
        
        [self updateModeButtonVisibility];
        [self _updatePlaceholderImage];
    }
}

- (void)setIsChannel:(bool)isChannel {
    if (_isChannel != isChannel) {
        _isChannel = isChannel;
        
        [self _updatePlaceholderImage];
    }
}

- (void)setPaidMessageStars:(int64_t)paidMessageStars {
    paidMessageStars = MAX(0, paidMessageStars);
    if (_paidMessageStars != paidMessageStars) {
        _paidMessageStars = paidMessageStars;
        [self _updatePlaceholderImage:true];
    }
}

- (UIImage *)_paidPlaceholderImageWithColor:(UIColor *)color fontSize:(CGFloat)fontSize maxWidth:(CGFloat)maxWidth {
    NSString *format = TGLocalized(@"PaidMessages.InputPlaceholder");
    NSRange starRange = [format rangeOfString:@"%@"];
    NSString *prefix = starRange.location == NSNotFound ? format : [format substringToIndex:starRange.location];
    NSString *suffix = starRange.location == NSNotFound ? @"" : [format substringFromIndex:starRange.location + starRange.length];
    NSString *count = [[NSString alloc] initWithFormat:@"%lld", _paidMessageStars];
    UIImage *starImage = TGImageNamed(@"PaidMessageStar");
    
    CGFloat currentFontSize = fontSize;
    UIFont *font = nil;
    CGSize prefixSize = CGSizeZero;
    CGSize countSize = CGSizeZero;
    CGSize suffixSize = CGSizeZero;
    CGSize starSize = CGSizeZero;
    CGFloat starSpacing = 0.0f;
    CGFloat totalWidth = 0.0f;
    while (true) {
        font = [self inputFieldFontOfSize:currentFontSize];
        prefixSize = [prefix sizeWithFont:font];
        countSize = [count sizeWithFont:font];
        suffixSize = [suffix sizeWithFont:font];
        CGFloat starSide = starImage == nil ? 0.0f : CGFloor((font.ascender - font.descender) * 0.86f);
        starSize = CGSizeMake(starSide, starSide);
        starSpacing = starImage == nil ? 0.0f : CGFloor(currentFontSize * 0.12f);
        totalWidth = prefixSize.width + starSize.width + starSpacing + countSize.width + suffixSize.width;
        if (totalWidth <= maxWidth || currentFontSize <= 10.0f)
            break;
        currentFontSize -= 1.0f;
    }
    
    CGFloat lineHeight = MAX(MAX(prefixSize.height, countSize.height), suffixSize.height);
    CGSize size = CGSizeMake(CGCeil(MIN(totalWidth, maxWidth)) + 2.0f, CGCeil(lineHeight) + 2.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGFloat x = 1.0f;
    [prefix drawAtPoint:CGPointMake(x, 1.0f) withFont:font];
    x += prefixSize.width;
    if (starImage != nil) {
        CGFloat capHeight = [font respondsToSelector:@selector(capHeight)] ? font.capHeight : font.ascender * 0.75f;
        CGFloat textCenterY = 1.0f + font.ascender - capHeight / 2.0f;
        [starImage drawInRect:CGRectMake(x, CGFloor(textCenterY - starSize.height / 2.0f), starSize.width, starSize.height)];
        x += starSize.width + starSpacing;
    }
    CGContextSetFillColorWithColor(context, color.CGColor);
    [count drawAtPoint:CGPointMake(x, 1.0f) withFont:font];
    x += countSize.width;
    if (suffix.length != 0)
        [suffix drawInRect:CGRectMake(x, 1.0f, MAX(0.0f, size.width - x - 1.0f), lineHeight) withFont:font lineBreakMode:NSLineBreakByTruncatingTail];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)setInputDisabled:(bool)inputDisabled {
    if (_inputDisabled != inputDisabled) {
        _inputDisabled = inputDisabled;
        
        if (inputDisabled) {
            if (_overlayDisabledView == nil) {
                _overlayDisabledView = [[UIView alloc] init];
                _overlayDisabledView.backgroundColor = [(self.presentation.pallete.barBackgroundColor ?: UIColorRGB(0xf7f7f7)) colorWithAlphaComponent:0.5f];
            }
            if (_overlayDisabledView.superview == nil) {
                [self addSubview:_overlayDisabledView];
            }
            self.userInteractionEnabled = false;
        } else {
            if (_overlayDisabledView.superview != nil) {
                [_overlayDisabledView removeFromSuperview];
            }
            self.userInteractionEnabled = true;
        }
        
        [self _updatePlaceholderImage];
        [self setNeedsLayout];
    }
}

- (void)setCurrentReplyMarkup:(TGBotReplyMarkup *)replyMarkup
{
    if ([_customKeyboardView isKindOfClass:[TGCommandKeyboardView class]])
    {
        if (replyMarkup == nil || replyMarkup.rows.count == 0)
            [self keyboardModeButtonPressed];
        else
        {
            TGCommandKeyboardView *commandKeyboardView = (TGCommandKeyboardView *)_customKeyboardView;
            commandKeyboardView.matchDefaultHeight = replyMarkup.matchDefaultHeight;
            [commandKeyboardView setReplyMarkup:replyMarkup];
            
            CGSize size = [commandKeyboardView sizeThatFits:self.frame.size];
            commandKeyboardView.frame = CGRectMake(0.0f, 0.0f, size.width, size.height);
            
            _stickerKeyboardView.enableAnimation = false;
            [self setCustomKeyboard:commandKeyboardView animated:true force:false];
            [self updateGifsTabActive:false];
        }
    }
    else if (self.maybeInputField.text.length == 0 && replyMarkup != nil && replyMarkup.rows.count != 0)
    {
        if (![_customKeyboardView isKindOfClass:[TGStickerKeyboardView class]])
        {
            if (_enableKeyboard)
                [self commandModeButtonPressed];
            else
                _shouldShowKeyboardAutomatically = true;
        }
    }
    
    [self updateModeButtonVisibility];
}

- (void)setEnableKeyboard:(bool)enableKeyboard
{
    if (!_enableKeyboard)
    {
        _enableKeyboard = enableKeyboard;
        if (_canShowKeyboardAutomatically && _shouldShowKeyboardAutomatically && [self currentReplyMarkup] != nil && (![self currentReplyMarkup].hideKeyboardOnActivation || ![self currentReplyMarkup].alreadyActivated) && ![self currentReplyMarkup].manuallyHidden)
        {
            [self showCommandsKeyboard:false];
        }
    }
    else
        _enableKeyboard = enableKeyboard;
    _shouldShowKeyboardAutomatically = false;
}

- (void)broadcastButtonPressed {
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelToggleBroadcastMode:)]) {
        [delegate inputPanelToggleBroadcastMode:self];
    }
}

- (void)setDisplayProgress:(bool)displayProgress {
    if (_displayProgress != displayProgress) {
        _displayProgress = displayProgress;
        TGActivityIndicatorView *progressIndicator = _progressButtonIndicator;
        if (_displayProgress) {
            if (progressIndicator == nil) {
                progressIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:(UIActivityIndicatorViewStyle)4];
                progressIndicator.color = self.presentation.pallete.chatInputFieldButtonColor;
                [_progressButton addSubview:progressIndicator];
                progressIndicator.center = CGPointMake(_progressButton.frame.size.width / 2.0f + 8.0f, _progressButton.frame.size.height / 2.0f + 0.5f);
                _progressButtonIndicator = progressIndicator;
            }
            [progressIndicator startAnimating];
        } else {
            [progressIndicator stopAnimating];
        }
        [self updateModeButtonVisibility];
    }
}

- (void)setContextPlaceholder:(NSString *)contextPlaceholder {
    if (!TGStringCompare(_contextPlaceholder, contextPlaceholder)) {
        _contextPlaceholder = contextPlaceholder;
        
        if (contextPlaceholder.length == 0) {
            [_contextPlaceholderLabel removeFromSuperview];
        } else {
            if (_contextPlaceholderLabel == nil) {
                _contextPlaceholderLabel = [[UILabel alloc] init];
                _contextPlaceholderLabel.textColor = self.presentation.pallete.chatInputPlaceholderColor ?: UIColorRGB(0xbebec0);
                _contextPlaceholderLabel.backgroundColor = [UIColor clearColor];
                _contextPlaceholderLabel.font = [self inputFieldFont];
            }
            
            if (_contextPlaceholderLabel.superview == nil) {
                [_fieldBackground insertSubview:_contextPlaceholderLabel aboveSubview:_inputFieldPlaceholder];
            }
            
            _contextPlaceholderLabel.text = contextPlaceholder;
            
            [self setNeedsLayout];
        }
    }
}

- (void)setContextBotMode:(TGUser *)contextBotMode {
    if (_contextBotMode.uid != contextBotMode.uid) {
        bool wasDisplayingContextResult = [self currentlyDisplayingContextResult];
        
        _contextBotMode = contextBotMode;
        
        if ([self currentlyDisplayingContextResult] != wasDisplayingContextResult) {
            [UIView performWithoutAnimation:^{
                [self updateInputFieldLayout];
                [self updateSendButtonVisibility];
                [self updateModeButtonVisibility];
                [self layoutSubviews];
            }];
            [self updateHeight];
        }
        
        [self updateContextBotInputMode];
        
        [self growingTextViewDidChange:_inputField afterSetText:false afterPastingText:false];
    }
}

- (void)setContextBotInputMode:(bool)contextBotInputMode {
    if (_contextBotInputMode != contextBotInputMode) {
        _contextBotInputMode = contextBotInputMode;
        
        [self updateContextBotInputMode];
    }
}

- (void)setMentionTextMode:(NSString *)mentionTextMode {
    if ((_mentionTextMode == nil) != (mentionTextMode == nil)) {
        _mentionTextMode = mentionTextMode;
        
        [self updateContextBotInputMode];
    }
}

- (void)updateContextBotInputMode {
}

- (void)animateRecordingIn {
    [_micButton animateIn];
}

- (void)addMicLevel:(CGFloat)level {
    [_micButton addMicLevel:level];
    [_messagesRecordingView addPowerLevel:level * TGModernConversationInputMicPeakScale * (CGFloat)M_SQRT1_2];
}

- (void)setMessageEditingContext:(TGMessageEditingContext *)messageEditingContext {
    [self setMessageEditingContext:messageEditingContext animated:false];
}

- (void)setMessageEditingContext:(TGMessageEditingContext *)messageEditingContext animated:(bool)animated {
    if (messageEditingContext != _messageEditingContext) {
        _messageEditingContext = messageEditingContext;
        _messageEditingContextInvalidated = false;
        
        _sendButtonWidth = [self sendButtonAreaWidth];
        
        [self updateAttachButtonContent];
        
        [self updateAttachButtonVisibility];
        [self updateModeButtonVisibility];
        [self updateSendButtonVisibility:true];
        [self _updatePlaceholderImage];
        
        [self updateInputFieldLayout];
        
        [self setNeedsLayout];
        [self layoutSubviews];
        
        [self.inputField setAttributedText:[TGMessageEditingContext attributedStringForText:messageEditingContext.text entities:messageEditingContext.entities font:[self inputFieldFont]] keepFormatting:true animated:animated];
        
        if (messageEditingContext != nil) {
            if (_customKeyboardView != nil) {
                [self keyboardModeButtonPressed];
            }
        }
    }
}

- (TGMessageEditingContext *)messageEditingContext {
    _messageEditingContextInvalidated = true;
    if (_messageEditingContextInvalidated) {
        if (_messageEditingContext != nil) {
            __autoreleasing NSArray *entities = nil;
            NSString *text = [_inputField textWithEntities:&entities];
            _messageEditingContext = [[TGMessageEditingContext alloc] initWithText:text entities:entities isCaption:_messageEditingContext.isCaption hasMedia:_messageEditingContext.hasMedia cid:_messageEditingContext.cid messageId:_messageEditingContext.messageId];
        }
        _messageEditingContextInvalidated = false;
    }
    return _messageEditingContext;
}

- (void)clearButtonPressed {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *text = _inputField.internalTextView.text;
        NSString *previousText = text;
        if (text.length != 0) {
            NSRange spaceRange = [text rangeOfString:@" "];
            if (spaceRange.location != NSNotFound) {
                text = [text substringToIndex:spaceRange.location + 1];
                if (![previousText isEqualToString:text]) {
                    [self.inputField setText:text animated:false];
                } else {
                    [self.inputField setText:@"" animated:false];
                }
            } else {
                [self.inputField setText:@"" animated:false];
            }
        }
    });
}

- (void)replaceInlineBot:(NSString *)username {
    NSString *text = _inputField.internalTextView.text;
    if ([text hasPrefix:@"@"] && ![text hasPrefix:[NSString stringWithFormat:@"@%@ ", username]]) {
        NSInteger endIndex = 1;
        while (endIndex < (NSInteger)text.length) {
            unichar c = [text characterAtIndex:endIndex];
            if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_')) {
                break;
            }
            endIndex++;
        }
        
        NSString *query = [text substringFromIndex:endIndex];
        if ([query hasPrefix:@" "]) {
            query = [query substringFromIndex:1];
        }
        
        id delegate = self.delegate;
        if ([delegate respondsToSelector:@selector(inputPanelMentionTextEntered:mention:text:)]) {
            [delegate inputPanelMentionTextEntered:self mention:@"" text:@""];
        }
        
        text = [NSString stringWithFormat:@"@%@ %@", username, query];
        
        [self.inputField setText:text animated:false];
    }
}

- (void)atButtonPressed {
    if (self.maybeInputField.text.length == 0)
    {
        self.inputField.internalTextView.enableFirstResponder = true;
        self.inputField.text = @"@";
        
        [self updateModeButtonVisibility];
    }
}

- (void)resign
{
    [UIView performWithoutAnimation:^
    {
        if ([self.maybeInputField.internalTextView isFirstResponder])
            [self.maybeInputField.internalTextView resignFirstResponder];
    }];
    
    if (_customKeyboardView != nil)
        [self setCustomKeyboard:nil animated:false force:false];
}

- (BOOL)endEditing:(BOOL)force
{
    bool result = [super endEditing:force];
    
    if (_customKeyboardView != nil)
    {
        if (_removeGifTabTextOnDeactivation) {
            [self updateGifsTabActive:false];
        }
        
        if (self.isCustomKeyboardExpanded)
            [self setCustomKeyboardExpanded:false animated:true];
        [self setCustomKeyboard:nil animated:true force:false];
    }
    return result;
}

- (UIView *)customKeyboardWrapperView
{
    if (_customKeyboardWrapperView == nil)
    {
        _customKeyboardWrapperView = [[UIView alloc] init];
        _customKeyboardWrapperView.backgroundColor = self.presentation.pallete.barBackgroundColor;
        [self addSubview:_customKeyboardWrapperView];
    }
    return _customKeyboardWrapperView;
}

- (void)setCustomKeyboard:(UIView<TGModernConversationKeyboardView> *)keyboardView animated:(bool)animated force:(bool)force
{
    UIView<TGModernConversationKeyboardView> *previousKeyboard = _customKeyboardView;
    _customKeyboardView = keyboardView;
    [self og_compat_swapModeButtons];
    _customKeyboardView.safeAreaInset = _safeAreaInset;
    _customKeyboardView.presentation = self.presentation;
    
    if (animated)
        _animatingCustomKeyboard = true;
    
    bool isLandscape = UIInterfaceOrientationIsLandscape([UIApplication sharedApplication].statusBarOrientation);
    CGFloat inputContainerHeight = [self heightForInputFieldHeight:_inputField.frame.size.height];
    CGFloat customKeyboardHeight = [keyboardView preferredHeight:isLandscape];
    
    if (keyboardView != nil)
        [self customKeyboardWrapperView].hidden = false;

    id delegate = self.delegate;
    if ((animated || force) && [delegate respondsToSelector:@selector(inputPanelWillChangeHeight:height:duration:animationCurve:)])
    {
        NSTimeInterval duration = animated ? 0.2 : 0.0;
        UIViewAnimationCurve curve = animated ? 7 : 0;
        
        [delegate inputPanelWillChangeHeight:self height:inputContainerHeight + customKeyboardHeight duration:duration animationCurve:curve];
    }
    
    dispatch_async(dispatch_get_main_queue(), ^
    {
        if (previousKeyboard == nil || keyboardView == nil)
            [self updateSendButtonVisibility:true];
        [self updateModeButtonVisibility:true reset:false];
        [self updateAssociatedPanelVisibility:true];
    });
    
    if (previousKeyboard != keyboardView)
    {
        _customKeyboardVersion++;
        _willRestoreFocus = false;
        _customKeyboardHeight = 0.0f;
        [_keyboardSnapshotView removeFromSuperview];
        _keyboardSnapshotView = nil;
    }
    
    if (keyboardView != nil)
        [keyboardView setVisible:true animated:true];
    else
        [previousKeyboard setVisible:false animated:true];
    
    if (previousKeyboard == _stickerKeyboardView && keyboardView == nil)
        [_stickerKeyboardView showTabPanel];
    
    if (keyboardView == nil)
    {
        NSInteger version = _customKeyboardVersion;
        
        TGDispatchAfter(0.55, dispatch_get_main_queue(), ^
        {
            if (previousKeyboard != _stickerKeyboardView)
                [previousKeyboard removeFromSuperview];
            else if (_customKeyboardView != _stickerKeyboardView)
                previousKeyboard.hidden = true;
            
            if (_customKeyboardVersion != version)
                return;
            
            _customKeyboardWrapperView.hidden = true;
        });
        return;
    }
    
    CGFloat bottomInset = inputContainerHeight < FLT_EPSILON ? 45.0f : 0.0f;
    CGFloat topInset = bottomInset > FLT_EPSILON ? _currentExtendedPanel.frame.size.height : 0.0f;
    _customKeyboardWrapperView.frame = CGRectMake(0.0f, inputContainerHeight - 6.0f + topInset, self.bounds.size.width, customKeyboardHeight + 6.0f + bottomInset);
    _customKeyboardView.frame = CGRectMake(0.0f, 6.0f, self.bounds.size.width, customKeyboardHeight + bottomInset);
    [_customKeyboardWrapperView addSubview:_customKeyboardView];
    
    if (self.maybeInputField.isFirstResponder)
        [self.inputField resignFirstResponder];
    self.inputField.internalTextView.enableFirstResponder = true;
}

- (TGModernConversationDimWindow *)dimWindow
{
    if (_dimWindow == nil)
    {
        __weak TGModernConversationInputTextPanel *weakSelf = self;
        _dimWindow = [[TGModernConversationDimWindow alloc] init];
        _dimWindow.dimTapped = ^
        {
            __strong TGModernConversationInputTextPanel *strongSelf = weakSelf;
            if (strongSelf != nil && !strongSelf->_customKeyboardView.isInteracting)
            {
                [strongSelf setCustomKeyboardExpanded:false animated:true];
            }
        };
    }
    return _dimWindow;
}

- (void)toggleCustomKeyboardExpanded
{
    if (_customKeyboardView == _stickerKeyboardView && _stickerKeyboardView.isGif)
        return;
    
    [self setCustomKeyboardExpanded:!_customKeyboardView.isExpanded animated:true];
}

- (void)setCustomKeyboardExpanded:(bool)expanded animated:(bool)animated
{
    [_customKeyboardWrapperView.superview bringSubviewToFront:_customKeyboardWrapperView];
    
    if (_dimWindow == nil && expanded)
    {
        CGRect absoluteFrame = [self convertRect:self.bounds toView:nil];
        [[self dimWindow] setDimFrame:CGRectMake(absoluteFrame.origin.x, 0.0f, absoluteFrame.size.width, [self convertPoint:self.bounds.origin toView:nil].y)];
    }
    
    void (^block)(void) = ^
    {
        CGFloat inputContainerHeight = [self heightForInputFieldHeight:_inputField.frame.size.height];
        CGFloat bottomInset = inputContainerHeight < FLT_EPSILON ? 45.0f : 0.0f;
        CGFloat topInset = bottomInset > FLT_EPSILON ? _currentExtendedPanel.frame.size.height : 0.0f;
        CGFloat customKeyboardHeight = [self customKeyboardHeight];
        CGRect absoluteFrame = [self convertRect:self.bounds toView:nil];
        if (expanded)
        {
            CGFloat edgeInset = TGIsPad() ? -6.0f : 6.0f;
            _customKeyboardWrapperView.frame = CGRectMake(_customKeyboardWrapperView.frame.origin.x, customKeyboardHeight - _contentAreaHeight + 2 * inputContainerHeight - edgeInset + topInset, _customKeyboardWrapperView.frame.size.width, _contentAreaHeight - inputContainerHeight + bottomInset);
            _customKeyboardView.frame = CGRectMake(_customKeyboardView.frame.origin.x, _customKeyboardView.frame.origin.y, _customKeyboardView.frame.size.width, _contentAreaHeight - inputContainerHeight + bottomInset);
            [[self dimWindow] setDimFrame:CGRectMake(absoluteFrame.origin.x, 0.0f, absoluteFrame.size.width, _messageAreaSize.height - _contentAreaHeight)];
            [[self dimWindow] setDimAlpha:1.0f];
        }
        else
        {
            _customKeyboardWrapperView.frame = CGRectMake(_customKeyboardWrapperView.frame.origin.x, inputContainerHeight - 6.0f, _customKeyboardWrapperView.frame.size.width, customKeyboardHeight + 6.0f + bottomInset);
            _customKeyboardView.frame = CGRectMake(_customKeyboardView.frame.origin.x, _customKeyboardView.frame.origin.y, _customKeyboardView.frame.size.width, customKeyboardHeight + bottomInset);
            [[self dimWindow] setDimFrame:CGRectMake(absoluteFrame.origin.x, 0.0f, absoluteFrame.size.width, _messageAreaSize.height - customKeyboardHeight - inputContainerHeight)];
            [[self dimWindow] setDimAlpha:0.0f];
        }
        
        CGFloat verticalOffset = _customKeyboardView.isExpanded ? (customKeyboardHeight - _contentAreaHeight + inputContainerHeight) : 0.0f;
        [self updateMainLayout:verticalOffset];
    };
    
    void (^completion)(BOOL) = ^(__unused BOOL finished)
    {
        if (!expanded)
            _dimWindow = nil;
    };
    
    [_customKeyboardView setExpanded:expanded];
    
    id delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputPanelExpandedKeyboard:expanded:)])
        [delegate inputPanelExpandedKeyboard:self expanded:expanded];
    
    if (animated)
    {
        [UIView animateWithDuration:0.2 delay:0.0 options:7 << 16 animations:block completion:completion];
    }
    else
    {
        block();
        completion(true);
    }
    
    _stickersArrowButton.selected = expanded;
}

- (void)customKeyboardInteraction:(CGFloat)offset
{
    CGFloat inputContainerHeight = [self heightForInputFieldHeight:_inputField.frame.size.height];
    CGFloat customKeyboardHeight = [self customKeyboardHeight];
    CGFloat bottomInset = inputContainerHeight < FLT_EPSILON ? 45.0f : 0.0f;
    CGFloat topInset = bottomInset > FLT_EPSILON ? _currentExtendedPanel.frame.size.height : 0.0f;
    
    bool isExpanded = [_customKeyboardView isExpanded];
    if (_dimWindow == nil)
    {
        [[self dimWindow] setDimAlpha:0.0f];
        [UIView animateWithDuration:0.2 animations:^
        {
            [[self dimWindow] setDimAlpha:1.0f];
        }];
        
        if (!isExpanded && _customKeyboardView == _stickerKeyboardView)
            [_stickerKeyboardView updateExpanded];
    }

    CGFloat wrapperOrigin = isExpanded ? customKeyboardHeight - _contentAreaHeight + 2 * inputContainerHeight - 6.0f: inputContainerHeight - 6.0f;
    CGFloat keyboardHeight = isExpanded ? _contentAreaHeight - inputContainerHeight : customKeyboardHeight;
    CGFloat fadeHeight = isExpanded ? _messageAreaSize.height - _contentAreaHeight : _messageAreaSize.height - customKeyboardHeight - inputContainerHeight;
    CGRect absoluteFrame = [self convertRect:self.bounds toView:nil];
    
    CGFloat maxTravel = fabsf(customKeyboardHeight - _contentAreaHeight + inputContainerHeight);
    CGFloat travel = fabsf(offset);
    CGFloat direction = offset / travel;
    if (travel > maxTravel)
        offset = direction * maxTravel;
    
    _customKeyboardWrapperView.frame = CGRectMake(_customKeyboardWrapperView.frame.origin.x, wrapperOrigin + offset + topInset, _customKeyboardWrapperView.frame.size.width, keyboardHeight + 6.0f - offset + bottomInset);
    _customKeyboardView.frame = CGRectMake(_customKeyboardView.frame.origin.x, _customKeyboardView.frame.origin.y, _customKeyboardView.frame.size.width, keyboardHeight - offset + bottomInset);
    [_dimWindow setDimFrame:CGRectMake(absoluteFrame.origin.x, 0.0f, absoluteFrame.size.width, fadeHeight + offset)];
    
    if (isExpanded)
        offset = -maxTravel + offset;
    
    [self updateMainLayout:offset];
}

- (void)updateCustomKeyboardFrame:(CGFloat)inputContainerHeight {
    if (_animatingCustomKeyboard)
    {
        _animatingCustomKeyboard = false;
        return;
    }
    
    if (_customKeyboardView != nil && !_customKeyboardView.isInteracting) {
        CGFloat customKeyboardHeight = [self customKeyboardHeight];
        CGFloat bottomInset = inputContainerHeight < FLT_EPSILON ? 45.0f : 0.0f;
        CGFloat topInset = bottomInset > FLT_EPSILON ? _currentExtendedPanel.frame.size.height : 0.0f;
        CGRect absoluteFrame = [self convertRect:self.bounds toView:nil];
        
        if (_customKeyboardView.isExpanded)
        {
            CGFloat edgeInset = TGIsPad() ? -6.0f : 6.0f;
            _customKeyboardWrapperView.frame = CGRectMake(_customKeyboardWrapperView.frame.origin.x, customKeyboardHeight - _contentAreaHeight + 2 * inputContainerHeight - edgeInset + topInset, self.frame.size.width, _contentAreaHeight + bottomInset);
            _customKeyboardView.frame = CGRectMake(0.0f, 6.0f, _customKeyboardWrapperView.frame.size.width, _contentAreaHeight - inputContainerHeight + bottomInset);
            
            if (_dimWindow != nil)
                [[self dimWindow] setDimFrame:CGRectMake(absoluteFrame.origin.x, 0.0f, absoluteFrame.size.width, _messageAreaSize.height - _contentAreaHeight)];
        }
        else
        {
            _customKeyboardWrapperView.frame = CGRectMake(_customKeyboardWrapperView.frame.origin.x, inputContainerHeight - 6.0f, self.frame.size.width, customKeyboardHeight + 6.0f + bottomInset);
            _customKeyboardView.frame = CGRectMake(0.0f, 6.0f, _customKeyboardWrapperView.frame.size.width, customKeyboardHeight + bottomInset);
            
            if (_dimWindow != nil)
                [[self dimWindow] setDimFrame:CGRectMake(absoluteFrame.origin.x, 0.0f, absoluteFrame.size.width, _messageAreaSize.height - customKeyboardHeight - inputContainerHeight)];
        }
    }
}

- (CGFloat)currentHeight
{
    CGFloat inputContainerHeight = self.frame.size.height;
    CGFloat customKeyboardHeight = [self customKeyboardHeight];
    
    return inputContainerHeight + customKeyboardHeight;
}

- (CGFloat)customKeyboardHeight
{
    bool isLandscape = UIInterfaceOrientationIsLandscape([UIApplication sharedApplication].statusBarOrientation);
    if (_customKeyboardView == nil && _customKeyboardHeight > FLT_EPSILON)
        return _customKeyboardHeight;
    else
        return [_customKeyboardView preferredHeight:isLandscape];
}

- (bool)isCustomKeyboardExpanded
{
    return _customKeyboardView.isExpanded;
}

- (void)willDisappear
{
    [self prepareForResultPreviewDismissal:false];
    _dimWindow = nil;
}

- (bool)isCustomKeyboardActive
{
    return _customKeyboardView != nil;
}

- (bool)isActive
{
    return self.maybeInputField.isFirstResponder || _customKeyboardView != nil;
}

- (NSInteger)textCaretPosition {
    NSInteger idx = (NSInteger)_inputField.internalTextView.selectedRange.location;
    return idx;
}

- (void)setChannelInfoSignal:(SSignal *)signal
{
    _channelInfoSignal = signal;
    if (_stickerKeyboardView != nil)
        _stickerKeyboardView.channelInfoSignal = signal;
}

@end
