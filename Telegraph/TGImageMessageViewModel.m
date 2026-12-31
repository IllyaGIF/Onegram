#import "TGOnegramSettings.h"
#import "TGTextMessageModernViewModel.h"
#import "TGMessageContextMenu.h"
#import "../OnegramPlatform/OGPlatformMedia.h"
#import "TGImageMessageViewModel.h"
#import "TGMessageGroupedLayout.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGModernConversationItem.h"

#import "TGModernView.h"

#import "TGTelegraphConversationMessageAssetsSource.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDoubleTapGestureRecognizer.h"

#import "TGModernViewContext.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"

#import "TGModernLetteredAvatarViewModel.h"
#import "TGMessageImageViewModel.h"
#import "TGModernImageViewModel.h"
#import "TGModernFlatteningViewModel.h"
#import "TGOnegramMessageHistory.h"
#import "TGOnegramMessageFilters.h"
#import "TGModernDateViewModel.h"
#import "TGModernClockProgressViewModel.h"
#import "TGModernButtonViewModel.h"
#import "TGModernCheckButtonViewModel.h"

#import "TGModernRemoteImageView.h"

#import "TGMessageImageView.h"
#import "TGMessageImageViewTimestampView.h"
#import "TGClassicMessageInfoModel.h"

#import "TGInstantPreviewTouchAreaModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGTimerTarget.h"

#import "TGContentBubbleViewModel.h"
#import "TGReplyHeaderModel.h"
#import "TGStoryMediaAttachment.h"

#import "TGReusableLabel.h"
#import "TGCustomEmojiTextAttributes.h"
#import "TGRichMessageInlineImageStore.h"

#import "TGTextMessageBackgroundViewModel.h"
#import "TGModernFlatteningViewModel.h"
#import "TGModernTextViewModel.h"

#import "TGContentBubbleViewModel.h"

#import "TGMessageViewsViewModel.h"
#import "TGModernButtonView.h"
#import "TGModernButtonViewModel.h"

#import "TGMessageReplyButtonsModel.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageViewCountContentProperty.h"

#import "TGAudioWebpageFooterModel.h"

#import "TGArticleWebpageFooterModel.h"
#import "TGStickerWebpageFooterModel.h"
#import "TGMusicWebpageFooterModel.h"
#import "TGDocumentWebpageFooterModel.h"
#import "TGRoundVideoWebpageFooterModel.h"

#import "TGPresentation.h"
#import "TGGlossyMessagesStyle.h"
#import "TGPresentationAssets.h"
#import "TGMessagesStyle.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageBlur.h"
#import "TGMessageReactionsLayout.h"
#import "TGMessageEffectBadgeModel.h"
#import "../OnegramUI/Core/OGConversationAppearance.h"

static const CGFloat TGImageMessageMinWidth = 170.0f;
static const CGFloat TGImageMessageMinHeight = 74.0f;
static const CGFloat TGImageMessageMaxHeightRatio = 380.0f / 300.0f;
static const CGFloat TGImageMessageCaptionHorizontalInset = 12.0f;
static NSString *const TGImageMessageViewModelSpoilersKey = @"spoilers";
static NSString *const TGImageMessageViewModelMediaSpoilerKey = @"mediaSpoiler";

static bool OGCompatImageMessageHasDiscussionFooter(TGMessage *message)
{
    id property = [message.contentProperties objectForKey:@"ios6Discussion"];
    return [property isKindOfClass:[TGMessageDiscussionContentProperty class]] && ((TGMessageDiscussionContentProperty *)property).comments;
}

@interface TGImageMessageViewModel () <UIGestureRecognizerDelegate, TGDoubleTapGestureRecognizerDelegate, TGMessageImageViewDelegate>
{
    TGModernViewContext *_context;
    CGFloat _ogWidePostWidth;
    
    bool _incoming;
    TGMessageDeliveryState _deliveryState;
    bool _read;
    int _date;
    int64_t _historyPeerId;
    bool _deletedMarked;
    bool _filterDimmed;
    bool _deletedMarkShown;
    int32_t _messageLifetime;
    
    NSString *_legacyThumbnailCacheUri;
    CGSize _originalImageSize;
    bool _animateNextLayout;
    
    CGSize _imageSize;
    TGMessageGroupPositionFlags _imagePosition;
    bool _imageInsideGroupBubble;
    bool _imageUsesCutout;
    
    bool _hasAvatar;
    bool _isBot;
    bool _byAdmin;
    bool _savedMessage;
    
    float _progress;
    bool _progressVisible;
    
    bool _displayCaption;
    NSString *_sourceCaption;
    NSArray *_sourceTextCheckingResults;
    NSArray *_sourceCustomEmojiEntities;
    NSArray *_customEmojiEntities;
    NSSet *_customEmojiImageKeys;
    bool _spoilersRevealed;
    bool _hasMediaSpoiler;
    bool _mediaSpoilerRevealed;
    
    bool _isMessageViewed;
    NSTimeInterval _messageViewDate;
    
    TGDoubleTapGestureRecognizer *_boundDoubleTapRecognizer;
    TGDoubleTapGestureRecognizer *_boundBackgroundDoubleTapRecognizer;
    
    NSArray *_currentLinkSelectionViews;
    
    TGModernFlatteningViewModel *_adminContentModel;
    TGModernDateViewModel *_dateModel;
    TGModernClockProgressViewModel *_progressModel;
    TGModernImageViewModel *_checkFirstModel;
    TGModernImageViewModel *_checkSecondModel;
    TGModernTextViewModel *_authorSignatureModel;
    NSString *_authorSignature;
    
    bool _checkFirstEmbeddedInContent;
    bool _checkSecondEmbeddedInContent;
    
    TGModernImageViewModel *_unsentButtonModel;
    UITapGestureRecognizer *_unsentButtonTapRecognizer;
    
    TGInstantPreviewTouchAreaModel *_instantPreviewTouchAreaModel;
    
    UIImageView *_temporaryHighlightView;
    UIView *_ogCompatGlossView;
    CAGradientLayer *_ogCompatGlossLayer;
    CALayer *_ogCompatGlossRimLayer;
    
    CGPoint _boundOffset;
    CGPoint _imageOrigin;
    
    NSTimer *_viewDateTimer;
    
    TGModernTextViewModel *_forwardedHeaderModel;
    TGModernTextViewModel *_authorNameModel;
    TGModernTextViewModel *_viaUserModel;
    TGUser *_viaUser;
    TGReplyHeaderModel *_replyHeaderModel;
    
    int32_t _replyMessageId;
    int64_t _forwardedPeerId;
    int32_t _forwardedMessageId;
    
    NSString *_caption;
    bool _captionAboveMedia;
    TGMessageViewCountContentProperty *_messageViews;
    TGMessageViewsViewModel *_messageViewsModel;
    TGModernLabelViewModel *_editedLabelModel;
    TGMessageEffectBadgeModel *_effectBadgeModel;
    
    TGModernButtonViewModel *_actionButtonModel;
    
    TGMessage *_replyHeader;
    id _replyAuthor;
    id _forwardPeer;
    bool _isChannel;
    id _forwardAuthor;
    NSArray *_textCheckingResults;
    UIColor *_authorNameColor;
    
    TGMessageReplyButtonsModel *_replyButtonsModel;
    TGBotReplyMarkup *_replyMarkup;
    SMetaDisposable *_callbackButtonInProgressDisposable;
    bool _callbackButtonInProgressSubscribed;
    
    bool _isEdited;
    
    TGWebpageFooterModel *_webPageFooterModel;
    bool _boundToContainer;
    TGWebPageMediaAttachment *_webPage;
    bool _skipContentModelAnimation;

    TGMessageReactionsModel *_reactionsModel;
    
    TGModernButtonViewModel *_groupCheckAreaModel;
    TGModernCheckButtonViewModel *_groupCheckButtonModel;
    
}

@end

@implementation TGImageMessageViewModel

- (bool)discussionCommentsFooterIntegratedInBubble
{
    return _positionFlags == TGMessageGroupPositionNone || [self hasMainPosition];
}

- (CGRect)discussionCommentsBubbleFrame
{
    if (_backgroundModel != nil)
        return _backgroundModel.frame;
    return _imageModel.frame;
}

- (bool)_mediaReactionsInBubble
{
    return _reactionsModel.buttons.count != 0 && (_positionFlags == TGMessageGroupPositionNone || [self hasMainPosition]);
}

- (bool)og_compat_needsBubbleBackground
{
    return ([self discussionCommentsFooterHeight] > FLT_EPSILON && [self discussionCommentsFooterIntegratedInBubble]) || [self _mediaReactionsInBubble];
}

- (bool)og_compat_groupHasBubbleFooter
{
    return _groupedLayout != nil && (_groupedLayout.discussion != nil || _groupedLayout.groupReactionText.length != 0);
}

- (bool)og_compat_showsCaption
{
    return _caption.length > 0 && (_positionFlags == TGMessageGroupPositionNone || [self hasMainPosition]);
}

- (bool)showsCaptionAboveMedia
{
    return _captionAboveMedia && _webPageFooterModel == nil && [self og_compat_showsCaption];
}

- (bool)showsCaptionBelowMedia
{
    return [self og_compat_showsCaption] && ![self showsCaptionAboveMedia];
}

- (bool)groupShowsCaptionBelowMedia
{
    return _groupedLayout.groupCaption.length != 0 && !_groupedLayout.captionAboveMedia;
}

- (void)og_compat_rebuildContentModelUnbindingWithoutContainer:(bool)unbindWithoutContainer
{
    TGModernViewStorage *storage = [[TGModernViewStorage alloc] init];
    UIView *container = _imageModel.boundView.superview;
    if (container != nil || unbindWithoutContainer)
        [self unbindView:storage];
    [self setupContentModel:storage];
    if (container != nil)
        [self bindViewToContainer:container viewStorage:storage];
}

- (bool)_groupHasBubble
{
    if (_groupedLayout == nil || _positionFlags == TGMessageGroupPositionNone || _positionFlags == TGMessageGroupPositionUnknown)
        return false;
    return _groupedLayout.groupCaption.length != 0 || [self og_compat_groupHasBubbleFooter] || [self hasHeader];
}

- (bool)_showsFeedAuthor
{
    return _authorPeer != nil && _context.isFeed && ![TGPresentation messagesStyle];
}

- (bool)usesMessagesMediaShape
{
    if (![TGPresentation messagesStyle])
        return false;
    bool joinsBubble = [TGPresentation glossyMessagesStyle];
    if (_positionFlags != TGMessageGroupPositionNone)
        return ![self hasHeader] && !(joinsBubble && [self _groupHasBubble]);
    if (joinsBubble && [self _requiresContentModel])
        return false;
    return _replyHeader == nil && ![self showsForwardHeader] && _viaUser == nil && _webPage == nil && _webPageFooterModel == nil;
}

- (TGMessage *)telegramInfoMessage
{
    return _groupedLayout.statusMessage ?: [super telegramInfoMessage];
}

- (bool)concealsTelegramInfo
{
    return [super concealsTelegramInfo] || (_positionFlags != TGMessageGroupPositionNone && ![self hasMainPosition]);
}

- (bool)hidesMessageInfo
{
    if (_telegramInfoModel != nil)
        return true;
    return [TGPresentation messagesStyle] && _messageViews == nil && _authorSignature.length == 0 && ![self isAuthoredByCurrentChannel] && ![self showsDeletedMark];
}

- (bool)updateMessageInfoVisibility
{
    bool hidden = [self hidesMessageInfo];
    bool changed = false;
    NSMutableArray *infoModels = [[NSMutableArray alloc] init];
    if (_dateModel != nil)
        [infoModels addObject:_dateModel];
    if (_editedLabelModel != nil)
        [infoModels addObject:_editedLabelModel];
    if (_checkFirstModel != nil)
        [infoModels addObject:_checkFirstModel];
    if (_checkSecondModel != nil)
        [infoModels addObject:_checkSecondModel];
    if (_progressModel != nil)
        [infoModels addObject:_progressModel];
    for (TGModernViewModel *model in infoModels)
    {
        if (model.hidden != hidden)
        {
            model.hidden = hidden;
            changed = true;
        }
    }
    return changed;
}

- (bool)og_compat_wantsGloss
{
    if (![TGPresentation classicThemeStyle])
        return false;
    
    if (_positionFlags != TGMessageGroupPositionNone)
        return false;
    bool hasHeader = [self showsForwardHeader] || _viaUser != nil || _replyHeader != nil;
    bool hasFooter = _webPageFooterModel != nil || _caption.length != 0;
    bool showsFeedAuthor = _context.isFeed && _authorPeer != nil;
    return !hasHeader && !hasFooter && !showsFeedAuthor;
}

- (void)og_compat_layoutGloss
{
    UIView *host = [_imageModel boundView];
    if (_ogCompatGlossView == nil || host == nil)
        return;
    
    if ([TGPresentation classicTelegramStyle])
    {
        _ogCompatGlossView.frame = CGRectMake(-2.0f, -1.5f, host.bounds.size.width + 4.0f, host.bounds.size.height + 3.5f);
        return;
    }

    CGSize photoSize = host.bounds.size;
    CGSize glossSize = CGSizeMake(MAX(0.0f, photoSize.width - 14.0f), MAX(14.0f, MIN(18.0f, photoSize.height * 0.07f)));
    _ogCompatGlossView.frame = (CGRect){CGPointMake(7.0f, 1.0f), glossSize};
    _ogCompatGlossLayer.frame = (CGRect){CGPointZero, glossSize};
    _ogCompatGlossRimLayer.frame = CGRectMake(5.0f, 0.5f, MAX(0.0f, glossSize.width - 10.0f), 1.5f);
}

- (void)og_compat_buildGloss
{
    if ([TGPresentation classicTelegramStyle])
    {
        _ogCompatGlossView = [[UIImageView alloc] initWithImage:_context.presentation.images.classicPhotoFrameImage];
        return;
    }
    
    UIView *gloss = [[UIView alloc] init];
    gloss.clipsToBounds = true;
    gloss.userInteractionEnabled = false;
    gloss.backgroundColor = [UIColor clearColor];

    const CGFloat stopAlphas[] = {0.95f, 0.68f, 0.26f, 0.0f};
    NSMutableArray *whiteStops = [[NSMutableArray alloc] init];
    for (size_t index = 0; index < sizeof(stopAlphas) / sizeof(stopAlphas[0]); index++)
        [whiteStops addObject:(__bridge id)[UIColor colorWithWhite:1.0f alpha:stopAlphas[index]].CGColor];

    CAGradientLayer *fade = [CAGradientLayer layer];
    fade.locations = @[@0.0f, @0.18f, @0.56f, @1.0f];
    fade.colors = whiteStops;
    [gloss.layer addSublayer:fade];

    CALayer *rim = [CALayer layer];
    rim.cornerRadius = 0.75f;
    rim.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.92f].CGColor;
    [gloss.layer addSublayer:rim];

    _ogCompatGlossView = gloss;
    _ogCompatGlossLayer = fade;
    _ogCompatGlossRimLayer = rim;
}

- (void)og_compat_installGloss
{
    if (![self og_compat_wantsGloss])
        return;

    TGMessageImageViewContainer *host = (TGMessageImageViewContainer *)[_imageModel boundView];
    if (host == nil || host.imageView == nil)
        return;

    if (_ogCompatGlossView == nil)
        [self og_compat_buildGloss];

    [host insertSubview:_ogCompatGlossView aboveSubview:host.imageView];
    [self og_compat_layoutGloss];
}

- (void)og_compat_removeGloss
{
    [_ogCompatGlossView removeFromSuperview];
    _ogCompatGlossView = nil;
    _ogCompatGlossLayer = nil;
    _ogCompatGlossRimLayer = nil;
}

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

- (instancetype)initWithMessage:(TGMessage *)message imageInfo:(TGImageInfo *)imageInfo authorPeer:(id)authorPeer context:(TGModernViewContext *)context forwardPeer:(id)forwardPeer forwardAuthor:(id)forwardAuthor forwardMessageId:(int32_t)forwardMessageId replyHeader:(TGMessage *)replyHeader replyAuthor:(id)replyAuthor viaUser:(TGUser *)viaUser
{
    return [self initWithMessage:message imageInfo:imageInfo authorPeer:authorPeer context:context forwardPeer:forwardPeer forwardAuthor:forwardAuthor forwardMessageId:forwardMessageId replyHeader:replyHeader replyAuthor:replyAuthor viaUser:viaUser caption:nil textCheckingResults:nil];
}

- (instancetype)initWithMessage:(TGMessage *)message imageInfo:(TGImageInfo *)imageInfo authorPeer:(id)authorPeer context:(TGModernViewContext *)context forwardPeer:(id)forwardPeer forwardAuthor:(id)forwardAuthor forwardMessageId:(int32_t)forwardMessageId replyHeader:(TGMessage *)replyHeader replyAuthor:(id)replyAuthor viaUser:(TGUser *)viaUser caption:(NSString *)caption textCheckingResults:(NSArray *)textCheckingResults
{
    return [self initWithMessage:message imageInfo:imageInfo authorPeer:authorPeer context:context forwardPeer:forwardPeer forwardAuthor:forwardAuthor forwardMessageId:forwardMessageId replyHeader:replyHeader replyAuthor:replyAuthor viaUser:viaUser caption:caption textCheckingResults:textCheckingResults webPage:nil];
}

- (instancetype)initWithMessage:(TGMessage *)message imageInfo:(TGImageInfo *)imageInfo authorPeer:(id)authorPeer context:(TGModernViewContext *)context forwardPeer:(id)forwardPeer forwardAuthor:(id)forwardAuthor forwardMessageId:(int32_t)forwardMessageId replyHeader:(TGMessage *)replyHeader replyAuthor:(id)replyAuthor viaUser:(TGUser *)viaUser caption:(NSString *)caption textCheckingResults:(NSArray *)textCheckingResults webPage:(TGWebPageMediaAttachment *)webPage {
    self = [super initWithAuthorPeer:authorPeer context:context];
    if (self != nil)
    {
        _callbackButtonInProgressDisposable = [[SMetaDisposable alloc] init];
        
        _previewEnabled = true;
        _canDownload = true;
        
        _context = context;
        
        _webPage = webPage;
        
        bool isChannel = [authorPeer isKindOfClass:[TGConversation class]];
        
        _authorPeerId = message.fromUid;
        _authorPeer = authorPeer;
        
        if (message.groupedId != 0)
            _positionFlags = TGMessageGroupPositionUnknown;
        
        if (message.isEdited && (_authorPeer == nil || ![_authorPeer isKindOfClass:[TGConversation class]] || !((TGConversation *)_authorPeer).isChannel || ((TGConversation *)_authorPeer).isChannelGroup)) {
            _isEdited = true;
        }
        
        TGForwardedMessageMediaAttachment *forwardAttachment = nil;
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            if (attachment.type == TGForwardedMessageMediaAttachmentType)
            {
                forwardAttachment = (TGForwardedMessageMediaAttachment *)attachment;
                break;
            }
        }
        _savedMessage = forwardAttachment != nil && context.isSavedMessages && forwardAttachment.forwardSourcePeerId != message.cid;
        bool hasForwardPostId = forwardAttachment.forwardPostId != 0 || forwardAttachment.forwardMid != 0;
        
        _incoming = !message.outgoing;
        _incomingAppearance = _incoming || isChannel || _savedMessage;
        _deliveryState = message.deliveryState;
        _read = ![_context isMessageUnread:message];
        _date = (int32_t)message.date;
        _historyPeerId = message.cid;
        _messageViews = message.viewCount;
        _message = message;
        [self updateEffectBadgeForMessage:message viewStorage:nil];
        _textCheckingResults = textCheckingResults;
        _byAdmin = [_context isByAdmin:_message];
        self.senderIsAdmin = _byAdmin;
        
        if ([authorPeer isKindOfClass:[TGUser class]]) {
            TGUser *author = authorPeer;
            _isBot = author.kind == TGUserKindBot || author.kind == TGUserKindSmartBot;
        }
        
        _replyHeader = replyHeader;
        _replyAuthor = replyAuthor;
        _forwardPeer = forwardPeer;
        _viaUser = viaUser;
        _isChannel = isChannel;
        NSString *factCheckedCaption = caption;
        NSArray *factCheckedResults = textCheckingResults;
        if (message.groupedId == 0)
            [TGTextMessageModernViewModel og_appendFactCheckOfMessage:message text:&factCheckedCaption results:&factCheckedResults];
        _sourceCaption = [factCheckedCaption copy];
        _sourceTextCheckingResults = [factCheckedResults copy];
        _sourceCustomEmojiEntities = TGCustomEmojiCaptionEntities(message, _sourceCaption);
        _customEmojiEntities = _sourceCustomEmojiEntities;
        _caption = _sourceCaption;
        _captionAboveMedia = message.captionAboveMedia;
        _forwardedMessageId = forwardMessageId;
        _forwardAuthor = forwardAuthor;
        
        _mid = message.mid;
        [self updateMediaSpoilerStateWithMessage:message];
        
        NSString *imageUri = [self updatedImageUriForInfo:imageInfo];
        
        if ([authorPeer isKindOfClass:[TGConversation class]])
            _hasAvatar = TGMessageViewModelShouldDisplayConversationAvatar((TGConversation *)authorPeer, context);
        else
            _hasAvatar = authorPeer != nil;
        
        _needsEditingCheckButton = true;
        
        _mid = message.mid;
        _groupedId = message.groupedId;
        _spoilersRevealed = [self storedCaptionSpoilersRevealed];
        _deliveryState = message.deliveryState;
        _date = (int32_t)message.date;
        _historyPeerId = message.cid;
        _messageLifetime = message.messageLifetime;
        _deletedMarked = [TGOnegramMessageHistory isDeletedMessageId:message.mid peerId:message.cid];
        _filterDimmed = [TGOnegramMessageFilters dimsMessage:message];
        _deletedMarkShown = _deletedMarked;
        
        CGSize imageSize = CGSizeZero;
        _imageModel = [[TGMessageImageViewModel alloc] init];
        [self updateImageUri:imageUri];
        _imageUsesCutout = [self usesMessagesMediaShape];
        [_imageModel setPresentation:_context.presentation];
        _imageModel.dustCornerRadius = 16.0f;
        [_imageModel setSpoilerCovered:[self isMediaCoveredBySpoiler] animated:false];
        
        CGSize imageOriginalSize = CGSizeMake(1, 1);
        [imageInfo imageUrlForLargestSize:&imageOriginalSize];
        imageSize = imageOriginalSize;
        
        _imageModel.skipDrawInContext = true;
        
        CGSize renderSize = CGSizeZero;
        [TGImageMessageViewModel calculateImageSizesForImageSize:imageSize thumbnailSize:&imageSize renderSize:&renderSize squareAspect:[message hasSelfDestructMedia] && message.layer >= 17 && !_ignoreMessageLifetime];
        
        _originalImageSize = imageSize;
        
        _imageModel.frame = CGRectMake(0, 0, imageSize.width, imageSize.height);
        
        _reactionsModel = [[TGMessageReactionsModel alloc] initWithContext:context style:_incomingAppearance ? TGMessageReactionsStyleIncoming : TGMessageReactionsStyleOutgoing];
        _reactionsModel.peerId = message.cid;
        if (message.groupedId == 0)
            [_reactionsModel updateWithMessage:message parent:nil viewStorage:nil container:nil];

        [self createTelegramInfoForMessage:message];
        [self setupContentModel:nil];
        
        [self addSubmodel:_imageModel];
        [self addTelegramInfoSubmodels];
        [self applyDeletedFade];
        [_reactionsModel moveToFrontInParent:self viewStorage:nil container:nil];
        
        if (_messageLifetime != 0 && message.layer >= 17)
        {
            _isMessageViewed = [context isSecretMessageViewed:_mid];
            _messageViewDate = [context secretMessageViewDate:_mid];
        }
        
        if (!_incoming)
        {
            if (_deliveryState == TGMessageDeliveryStateFailed)
            {
                [self addSubmodel:[self unsentButtonModel]];
            }
        }
        
        bool isBot = false;
        if ([authorPeer isKindOfClass:[TGUser class]]) {
            if (((TGUser *)authorPeer).kind == TGUserKindBot || ((TGUser *)authorPeer).kind ==  TGUserKindSmartBot) {
                isBot = true;
            }
        }
        
        bool forwardedFromChannel = false;
        
        if (_incomingAppearance && [forwardPeer isKindOfClass:[TGConversation class]]) {
            TGConversation *conversation = forwardPeer;
            if (conversation.isChannel && !conversation.isChannelGroup) {
                forwardedFromChannel = true;
            }
        }
        
        if (_incomingAppearance && ((_savedMessage && hasForwardPostId) || isChannel || _context.isBot || _context.isPublicGroup || isBot || forwardedFromChannel) && !_context.isAdminLog)
            [_backgroundModel setPartialMode:false];
        
        if (_incomingAppearance && ((_savedMessage && hasForwardPostId) || [self isAuthoredByCurrentChannel] || _context.isBot || isBot || forwardedFromChannel) && !_context.isAdminLog && (_savedMessage || (![TGPresentation brandedIOS6Style] && [TGMessagesStyle displaysMessageShareButton]))) {
            _actionButtonModel = [[TGModernButtonViewModel alloc] init];
            _actionButtonModel.image = _savedMessage ? context.presentation.images.chatActionGoToImage : context.presentation.images.chatActionShareImage;
            _actionButtonModel.modernHighlight = true;
            _actionButtonModel.frame = CGRectMake(0.0f, 0.0f, 29.0f, 29.0f);
            [self addSubmodel:_actionButtonModel];
        }
        
        TGBotReplyMarkup *replyMarkup = message.replyMarkup;
        if (replyMarkup != nil && replyMarkup.isInline) {
            _replyMarkup = replyMarkup;
            _replyButtonsModel = [[TGMessageReplyButtonsModel alloc] initWithContext:context];
            id companionHandle = _context.companionHandle;
            int32_t messageId = _mid;
            _replyButtonsModel.buttonActivated = ^(TGBotReplyMarkupButton *button, NSInteger index) {
                NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@{@"mid": @(messageId), @"command": button.text}];
                if (button.action != nil) {
                    dict[@"action"] = button.action;
                }
                dict[@"index"] = @(index);
                [companionHandle requestAction:@"activateCommand" options:dict];
            };
            [_replyButtonsModel setReplyMarkup:replyMarkup hasReceipt:false];
            [self addSubmodel:_replyButtonsModel];
        }
    }
    return self;
}

- (void)enableInstantPreview
{
    if (_instantPreviewTouchAreaModel == nil)
    {
        TGMessageViewModelReference *messageLifetimeReference1 = [self lifetimeReference];
        _instantPreviewTouchAreaModel = [[TGInstantPreviewTouchAreaModel alloc] init];
        _instantPreviewTouchAreaModel.touchesBeganAction = ^
        {
            [messageLifetimeReference1 withValue:^(void *value)
            {
                __strong TGImageMessageViewModel *strongSelf = (__bridge TGImageMessageViewModel *)value;
                if (strongSelf != nil)
                    [strongSelf activateMedia:true];
            }];
        };
        _instantPreviewTouchAreaModel.touchesCompletedAction = ^
        {
            [messageLifetimeReference1 withValue:^(void *value)
            {
                __strong TGImageMessageViewModel *strongSelf = (__bridge TGImageMessageViewModel *)value;
                if (strongSelf != nil)
                    [strongSelf deactivateMedia:true];
            }];
        };
        
        _instantPreviewTouchAreaModel.viewUserInteractionDisabled = !_mediaIsAvailable || _progressVisible;
        
        [self addSubmodel:_instantPreviewTouchAreaModel];
    }
}

- (NSString *)stringForLifetime:(int32_t)remainingSeconds
{
    return [TGStringUtils stringForShortMessageTimerSeconds:remainingSeconds];
}

- (NSString *)defaultAdditionalDataString
{
    if (self.isSecret && !TGMessageLifetimeIsViewOnce(_messageLifetime))
    {
        if (_isMessageViewed)
        {
            if (ABS(_messageViewDate - DBL_EPSILON) > 0.0)
            {
                NSTimeInterval endTime = _messageViewDate + _messageLifetime;
                int remainingSeconds = MAX(0, (int)(endTime - CFAbsoluteTimeGetCurrent()));
                return [self stringForLifetime:remainingSeconds];
            }
            return [self stringForLifetime:0];
        }
        else
            return [self stringForLifetime:_messageLifetime];
    }
    
    return nil;
}

- (void)setIsSecret:(bool)isSecret
{
    _isSecret = isSecret;
    
    [self updateImageOverlay:false];
}

- (CGSize)mediaSourceSize
{
    return CGSizeZero;
}

- (bool)_usesSecretMediaAspect
{
    return TGMessageLifetimeIsSelfDestructMedia(_messageLifetime) && _message.layer >= 17 && !_ignoreMessageLifetime;
}

- (CGSize)_captionFittedMediaSize:(CGSize)defaultSize
{
    CGSize sourceSize = [self mediaSourceSize];
    CGFloat boundingWidth = 0.0f;
    bool hasCaption = _caption.length != 0 && _textModel != nil;
    bool hasBubbleFooter = [self _mediaReactionsInBubble] || OGCompatImageMessageHasDiscussionFooter(_message);
    if (_ogWidePostWidth > [TGImageMessageViewModel maximumMediaSizeLarger:false].width && _webPageFooterModel == nil && _positionFlags == TGMessageGroupPositionNone && ![self _usesSecretMediaAspect] && sourceSize.width >= 1.0f && sourceSize.height >= 1.0f)
        boundingWidth = _ogWidePostWidth;
    else if ((hasCaption || hasBubbleFooter) && _webPageFooterModel == nil && _positionFlags == TGMessageGroupPositionNone && ![self _usesSecretMediaAspect] && sourceSize.width >= 1.0f && sourceSize.height >= 1.0f)
    {
        CGFloat maxWidth = [TGImageMessageViewModel maximumMediaSizeLarger:false].width;
        if (maxWidth > defaultSize.width + 1.0f)
            boundingWidth = maxWidth;
    }
    
    if (ABS(boundingWidth - _mediaBoundingWidth) > FLT_EPSILON)
    {
        _mediaBoundingWidth = boundingWidth;
        [self updateImageUri:[self updatedImageUri]];
    }
    
    if (_mediaBoundingWidth < FLT_EPSILON)
        return defaultSize;
    
    CGSize fittedSize = CGSizeZero;
    [TGImageMessageViewModel calculateImageSizesForImageSize:sourceSize boundingWidth:_mediaBoundingWidth thumbnailSize:&fittedSize renderSize:NULL squareAspect:false larger:false];
    return fittedSize;
}

- (NSString *)updatedImageUri
{
    return [self updatedImageUriForMessage:_message];
}

- (NSString *)updatedImageUriForMessage:(TGMessage *)message
{
    return [self updatedImageUriForMessage:message outImageInfo:NULL];
}

- (NSString *)updatedImageUriForMessage:(TGMessage *)__unused message outImageInfo:(TGImageInfo **)__unused outImageInfo
{
    return nil;
}

- (NSString *)updatedImageUriForInfo:(TGImageInfo *)imageInfo
{    
    NSString *imageUri = [imageInfo imageUrlForLargestSize:NULL];
    if (imageUri != nil && [self isMediaCoveredBySpoiler])
        imageUri = [imageUri stringByAppendingString:@"&secret=1"];
    if (imageUri != nil && [self usesMessagesMediaShape])
        return [imageUri stringByAppendingFormat:@"&flat=1&position=%d", (int)TGMessageGroupPositionInside | (int)TGAttachmentSquareInnerCorners];
    
    bool classicLook = [TGPresentation classicThemeStyle];
    bool classicInGroup = classicLook && _positionFlags != TGMessageGroupPositionNone && _positionFlags != TGMessageGroupPositionUnknown;
    if (classicLook || (_positionFlags == TGMessageGroupPositionNone && ([self _showsFeedAuthor] || _replyHeader != nil || _caption.length != 0 || [self showsForwardHeader] || _viaUser != nil || _webPage != nil || OGCompatImageMessageHasDiscussionFooter(_message) || [self og_compat_needsBubbleBackground])) || (_positionFlags != TGMessageGroupPositionNone && (_backgroundModel != nil || [self hasHeader])) || [self _groupHasBubble])
        imageUri = [imageUri stringByAppendingString:@"&flat=1"];
    
    int positionFlags = [self visiblePositionFlags];
    if (classicInGroup)
        positionFlags |= TGAttachmentSquareInnerCorners;
    if (positionFlags != 0)
        imageUri = [imageUri stringByAppendingFormat:@"&position=%d", positionFlags];
    
    return imageUri;
}

- (void)updateImageUri:(NSString *)imageUri
{
    if (OGPlatformMediaDownloadsRequireUserAction() && [imageUri hasPrefix:@"web-search-gallery://?"] && [imageUri rangeOfString:@"&cacheOnly=1"].location == NSNotFound)
        imageUri = [imageUri stringByAppendingString:@"&cacheOnly=1"];

    NSString *thumbnailCacheUri = nil;
    if (imageUri == nil)
        imageUri = @"photo-thumbnail://?";
    else
    {
        for (NSString *scheme in @[@"photo-thumbnail://?", @"video-thumbnail://?", @"animation-thumbnail://?"])
        {
            if ([imageUri hasPrefix:scheme])
            {
                NSDictionary *arguments = [TGStringUtils argumentDictionaryInUrlString:[imageUri substringFromIndex:scheme.length]];
                thumbnailCacheUri = arguments[@"legacy-thumbnail-cache-url"];
                break;
            }
        }
    }
    _legacyThumbnailCacheUri = thumbnailCacheUri;
    
    [_imageModel setUri:imageUri];
}

- (void)setAuthorNameColor:(UIColor *)authorNameColor
{
    _authorNameModel.textColor = authorNameColor;
    _authorNameColor = authorNameColor;
}

- (void)setAuthorSignature:(NSString *)authorSignature {
    if ([self showsCaptionBelowMedia]) {
        _authorSignatureModel.text = authorSignature;
    }
    _authorSignature = authorSignature;
    
    [_imageModel setTimestampString:[self timestampString] signatureString:[self signatureString] displayCheckmarks:!_incoming && !(_incomingAppearance && _context.isSavedMessages) && _deliveryState != TGMessageDeliveryStateFailed checkmarkValue:(_incoming ? 0 : ((_deliveryState == TGMessageDeliveryStateDelivered ? 1 : 0) + (_read ? 1 : 0))) displayViews:_messageViews != nil viewsValue:_messageViews.viewCount animated:false];
}

- (NSString *)signatureString
{
    return _authorSignature.length > 0 ? _authorSignature : (_isEdited && _positionFlags == TGMessageGroupPositionNone ? TGOnegramEditedLabel() : nil);
}

+ (void)calculateImageSizesForImageSize:(in CGSize)imageSize thumbnailSize:(out CGSize *)thumbnailSize renderSize:(out CGSize *)renderSize squareAspect:(bool)squareAspect
{
    [self calculateImageSizesForImageSize:imageSize thumbnailSize:thumbnailSize renderSize:renderSize squareAspect:squareAspect larger:false];
}

+ (void)calculateImageSizesForImageSize:(in CGSize)imageSize thumbnailSize:(out CGSize *)thumbnailSize renderSize:(out CGSize *)renderSize squareAspect:(bool)squareAspect larger:(bool)larger
{
    [self calculateImageSizesForImageSize:imageSize boundingWidth:0.0f thumbnailSize:thumbnailSize renderSize:renderSize squareAspect:squareAspect larger:larger];
}

+ (CGSize)maximumMediaSizeLarger:(bool)larger
{
    if ([TGPresentation messagesStyle])
    {
        CGFloat mediaWidth = [TGMessagesStyle mediaWidth];
        return CGSizeMake(mediaWidth, CGCeil(mediaWidth / 0.75f));
    }
    
    CGFloat maxSide = 228.0f;
    static bool hasTallScreen = true;
    static bool hasLargeScreen = true;
    static bool hasVeryLargeScreen = true;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        hasTallScreen = [TGViewController hasTallScreen];
        hasLargeScreen = [TGViewController hasLargeScreen];
        hasVeryLargeScreen = [TGViewController hasVeryLargeScreen];
    });
    if (hasVeryLargeScreen && !hasTallScreen) {
        maxSide += 71.0f;
    }
    else if (hasLargeScreen) {
        maxSide += 51.0f;
    }
    
    if (larger) {
        maxSide += 25.0f;
    }
    
    return CGSizeMake(maxSide, CGFloor(maxSide * TGImageMessageMaxHeightRatio));
}

static CGSize TGImageMessageAspectFitted(CGSize size, CGSize boundingSize)
{
    CGFloat scale = MIN(boundingSize.width / size.width, boundingSize.height / size.height);
    return CGSizeMake(CGFloor(size.width * scale), CGFloor(size.height * scale));
}

static CGSize TGImageMessageAspectFilled(CGSize size, CGSize boundingSize)
{
    CGFloat scale = MAX(boundingSize.width / size.width, boundingSize.height / size.height);
    return CGSizeMake(CGFloor(size.width * scale), CGFloor(size.height * scale));
}

+ (void)calculateImageSizesForImageSize:(in CGSize)imageSize boundingWidth:(CGFloat)boundingWidth thumbnailSize:(out CGSize *)thumbnailSize renderSize:(out CGSize *)renderSize squareAspect:(bool)squareAspect larger:(bool)larger
{
    if (imageSize.width < 1.0f || imageSize.height < 1.0f)
        imageSize = CGSizeMake(1.0f, 1.0f);
    if (squareAspect)
    {
        CGFloat squareSide = 180.0f;
        
        if (imageSize.width > imageSize.height)
        {
            if (renderSize)
               *renderSize = CGSizeMake(imageSize.width * squareSide / imageSize.height, squareSide);
        }
        else
        {
            if (renderSize)
               *renderSize = CGSizeMake(squareSide, imageSize.height * squareSide / imageSize.width);
        }
        
        if (thumbnailSize)
           *thumbnailSize = CGSizeMake(squareSide, squareSide);
        
        return;
    }
    
    if ([TGPresentation messagesStyle])
    {
        CGSize mediaSize = boundingWidth > FLT_EPSILON ? [TGMessagesStyle mediaSizeForImageSize:imageSize fillingWidth:MAX([TGMessagesStyle mediaWidth], CGFloor(boundingWidth))] : [TGMessagesStyle mediaSizeForImageSize:imageSize width:[TGMessagesStyle mediaWidth]];
        if (renderSize != NULL)
        {
            CGSize filledSize = TGImageMessageAspectFilled(imageSize, mediaSize);
            *renderSize = CGSizeMake(MAX(filledSize.width, mediaSize.width), MAX(filledSize.height, mediaSize.height));
        }
        if (thumbnailSize != NULL)
            *thumbnailSize = mediaSize;
        return;
    }
    
    CGSize maxSize = [self maximumMediaSizeLarger:larger];
    CGSize minSize = CGSizeMake(MIN(TGImageMessageMinWidth, maxSize.width), TGImageMessageMinHeight);
    
    if (imageSize.width < 1.0f || imageSize.height < 1.0f)
        imageSize = CGSizeMake(minSize.width, minSize.width);
    
    CGSize nativeSize = TGImageMessageAspectFitted(imageSize, CGSizeMake(maxSize.width, maxSize.width));
    CGSize maxFittedSize = TGImageMessageAspectFitted(nativeSize, maxSize);
    CGFloat width = MAX(minSize.width, MIN(nativeSize.width, MIN(maxFittedSize.width, maxSize.width)));
    CGFloat maxHeight = maxSize.height;
    if (boundingWidth > maxSize.width)
    {
        width = CGFloor(boundingWidth);
        maxHeight = CGFloor(width * TGImageMessageMaxHeightRatio);
    }
    else if (boundingWidth > width)
        width = CGFloor(MIN(boundingWidth, maxSize.width));
    
    CGSize fittedSize = nativeSize.width > width ? CGSizeMake(width, CGFloor(nativeSize.height * width / nativeSize.width)) : nativeSize;
    CGFloat filledHeight = fittedSize.width < width ? CGFloor(fittedSize.height * width / fittedSize.width) : fittedSize.height;
    CGSize resultSize = CGSizeMake(width, MAX(minSize.height, MIN(filledHeight, maxHeight)));
    
    if (renderSize != NULL)
        *renderSize = TGImageMessageAspectFilled(nativeSize, resultSize);
    if (thumbnailSize != NULL)
       *thumbnailSize = resultSize;
}

- (UIColor *)dateColor
{
    return [UIColor whiteColor];
}

- (int)clockProgressType
{
    return TGModernClockProgressTypeOutgoingMediaClock;
}

- (CGPoint)dateOffset
{
    return CGPointZero;
}

- (bool)instantPreviewGesture
{
    return false;
}

- (bool)_isSecondaryGroupedModel
{
    return _groupedLayout != nil && _positionFlags != TGMessageGroupPositionNone && _positionFlags != TGMessageGroupPositionUnknown && ![self hasMainPosition];
}

- (bool)_ownHeaderHidesTopCorners
{
    return (_authorPeer != nil && ![TGPresentation messagesStyle] && [self _requiresContentModel]) || _replyHeader != nil || [self showsForwardHeader] || _viaUser != nil || [self showsCaptionAboveMedia];
}

- (bool)groupedHeaderVisible
{
    return [self hasHeader];
}

- (bool)groupedTopCornersHidden
{
    if ([self _isSecondaryGroupedModel])
        return _groupedLayout.topCornersHidden;
    return [self _ownHeaderHidesTopCorners];
}

- (TGMessageGroupPositionFlags)visiblePositionFlags
{
    bool hasTopCorners = true;
    bool hasBottomCorners = true;
    
    bool hasCaption = _positionFlags == TGMessageGroupPositionNone && [self showsCaptionBelowMedia];
    if (hasCaption || (_positionFlags == TGMessageGroupPositionNone && [self og_compat_needsBubbleBackground]))
        hasBottomCorners = false;
    
    if ([self _isSecondaryGroupedModel] ? _groupedLayout.topCornersHidden : [self _ownHeaderHidesTopCorners])
        hasTopCorners = false;
    
    if (_positionFlags != TGMessageGroupPositionNone && _positionFlags != TGMessageGroupPositionUnknown)
    {
        TGMessageGroupPositionFlags position = _positionFlags;
        if (!hasTopCorners)
            position &= ~TGMessageGroupPositionTop;
        if ([self og_compat_groupHasBubbleFooter] || [self groupShowsCaptionBelowMedia])
            position &= ~TGMessageGroupPositionBottom;
        if (position == TGMessageGroupPositionNone)
            position = TGMessageGroupPositionInside;
        return position;
    }
    
    TGMessageGroupPositionFlags position = TGMessageGroupPositionNone;
    if (!hasTopCorners && !hasBottomCorners)
    {
        position = TGMessageGroupPositionInside;
    }
    else
    {
        position = TGMessageGroupPositionLeft | TGMessageGroupPositionRight;
        if (hasTopCorners)
            position |= TGMessageGroupPositionTop;
        if (hasBottomCorners)
            position |= TGMessageGroupPositionBottom;
    }
    
    return position;
}

- (void)setTemporaryHighlighted:(bool)temporaryHighlighted viewStorage:(TGModernViewStorage *)__unused viewStorage
{
    if (_backgroundModel != nil && _positionFlags == TGMessageGroupPositionNone)
    {
        if (temporaryHighlighted)
            [_backgroundModel setHighlightedIfBound];
        else
            [_backgroundModel clearHighlight];
    }

    if ([_imageModel boundView] != nil)
    {
        if (temporaryHighlighted)
        {
            if (_temporaryHighlightView == nil && [self usesMessagesMediaShape])
            {
                TGMessageImageViewContainer *imageContainer = (TGMessageImageViewContainer *)[_imageModel boundView];
                _temporaryHighlightView = [[UIImageView alloc] initWithFrame:imageContainer.bounds];
                _temporaryHighlightView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                _temporaryHighlightView.backgroundColor = UIColorRGBA(0x000000, 0.25f);
                [imageContainer insertHighlightView:_temporaryHighlightView];
            }
            else if (_temporaryHighlightView == nil)
            {
                bool hasBackground = [self hasHeader] || _backgroundModel != nil;
                
                CGFloat inset = !hasBackground ? 1.0f : 0.0f;
                const int smallRadius = !hasBackground ? 3.0f : 3.0f;
                const int bigRadius = hasBackground ? 15.0f : 16.0f;
                
                int topLeftRadius = smallRadius;
                int topRightRadius = smallRadius;
                int bottomLeftRadius = smallRadius;
                int bottomRightRadius = smallRadius;
                
                int position = [self visiblePositionFlags];
                if (position == TGMessageGroupPositionNone)
                    topLeftRadius = topRightRadius = bottomLeftRadius = bottomRightRadius = bigRadius;
                else if (position == TGMessageGroupPositionInside)
                    topLeftRadius = topRightRadius = bottomLeftRadius = bottomRightRadius = smallRadius;
                
                if (position & TGMessageGroupPositionTop && position & TGMessageGroupPositionLeft)
                    topLeftRadius = bigRadius;
                if (position & TGMessageGroupPositionTop && position & TGMessageGroupPositionRight)
                    topRightRadius = bigRadius;
                if (position & TGMessageGroupPositionBottom && position & TGMessageGroupPositionLeft)
                    bottomLeftRadius = bigRadius;
                if (position & TGMessageGroupPositionBottom && position & TGMessageGroupPositionRight)
                    bottomRightRadius = bigRadius;
                
                CGFloat leftMax = MAX(topLeftRadius, bottomLeftRadius);
                CGFloat rightMax = MAX(topRightRadius, bottomRightRadius);
                CGFloat topMax = MAX(topLeftRadius, topRightRadius);
                CGFloat bottomMax = MAX(bottomLeftRadius, bottomRightRadius);
                CGRect rect = CGRectMake(0.0f, 0.0f, leftMax + rightMax, topMax + bottomMax);
                
                UIGraphicsBeginImageContextWithOptions(rect.size, false, 0.0f);
                CGContextRef context = UIGraphicsGetCurrentContext();
                CGContextSetFillColorWithColor(context, UIColorRGBA(0xffffff, 0.7f).CGColor);
                
                CGContextMoveToPoint(context, 0.0f, topLeftRadius);
                
                CGContextAddArcToPoint(context, 0.0f, 0.0f, topLeftRadius, 0.0f, topLeftRadius);
                CGContextAddLineToPoint(context, rect.size.width - topRightRadius, 0.0f);
                
                CGContextAddArcToPoint(context, rect.size.width, 0.0f, rect.size.width, topRightRadius, topRightRadius);
                CGContextAddLineToPoint(context, rect.size.width, rect.size.height - bottomRightRadius);
                
                CGContextAddArcToPoint(context, rect.size.width, rect.size.height, rect.size.width - bottomRightRadius, rect.size.height, bottomRightRadius);
                CGContextAddLineToPoint(context, bottomLeftRadius, rect.size.height);
                
                CGContextAddArcToPoint(context, 0.0f, rect.size.height, 0.0f, rect.size.height - bottomLeftRadius, bottomLeftRadius);
                CGContextAddLineToPoint(context, 0.0f, topLeftRadius);
                
                CGContextClosePath(context);
                CGContextFillPath(context);
                
                UIImage *highlightImage = UIGraphicsGetImageFromCurrentImageContext();
                UIEdgeInsets capInsets = UIEdgeInsetsMake(topMax, leftMax, bottomMax, rightMax);
                if ([highlightImage respondsToSelector:@selector(resizableImageWithCapInsets:resizingMode:)])
                    highlightImage = [highlightImage resizableImageWithCapInsets:capInsets resizingMode:UIImageResizingModeStretch];
                else
                    highlightImage = [highlightImage resizableImageWithCapInsets:capInsets];
                UIGraphicsEndImageContext();
                
                _temporaryHighlightView = [[UIImageView alloc] initWithImage:highlightImage];
                _temporaryHighlightView.frame = CGRectInset([_imageModel boundView].frame, inset, inset);
                [[_imageModel boundView].superview addSubview:_temporaryHighlightView];
            }
        }
        else if (_temporaryHighlightView != nil)
        {
            UIImageView *temporaryView = _temporaryHighlightView;
            [UIView animateWithDuration:0.4 delay:0.0 options:UIViewAnimationOptionAllowAnimatedContent animations:^
            {
                temporaryView.alpha = 0.0f;
            } completion:^(__unused BOOL finished)
            {
                [temporaryView removeFromSuperview];
                
                if (_temporaryHighlightView == temporaryView)
                    _temporaryHighlightView = nil;
            }];
        }
    }
}

- (TGModernImageViewModel *)unsentButtonModel
{
    if (_unsentButtonModel == nil)
    {
        UIImage *image = _context.presentation.images.chatUnsentIcon;
        _unsentButtonModel = [[TGModernImageViewModel alloc] initWithImage:image];
        _unsentButtonModel.frame = CGRectMake(0.0f, 0.0f, image.size.width, image.size.height);
        _unsentButtonModel.extendedEdges = UIEdgeInsetsMake(6, 6, 6, 6);
        
        _unsentButtonModel.hidden = !(_positionFlags == TGMessageGroupPositionNone || (_positionFlags & TGMessageGroupPositionTop && _positionFlags & TGMessageGroupPositionLeft));
    }
    
    return _unsentButtonModel;
}

- (void)updateMediaAvailability:(bool)mediaIsAvailable viewStorage:(TGModernViewStorage *)__unused viewStorage delayDisplay:(bool)delayDisplay
{
    if (mediaIsAvailable && !_mediaIsAvailable)
        [_imageModel reloadImage:false];

    _mediaIsAvailable = mediaIsAvailable;
    
    if (mediaIsAvailable || !delayDisplay) {
        [self updateImageOverlay:false];
    }
}

- (void)updateTimestampVisibility:(bool (^)(int32_t))visibilityTest alwaysAnimated:(bool)alwaysAnimated
{
    if (_positionFlags & TGMessageGroupPositionBottom && _positionFlags & TGMessageGroupPositionRight)
    {
        bool currentVisible = visibilityTest(_mid);
        
        int32_t previousMid = _message.mid - 1;
        TGMessageGroupPositionFlags previousFlags = [_groupedLayout positionForMessageId:previousMid];
        bool previousVisible = previousMid != 0 && (previousFlags & TGMessageGroupPositionBottom) ? visibilityTest(previousMid) : true;
        
        int32_t beforePreviousMid = _message.mid - 2;
        TGMessageGroupPositionFlags beforePreviousFlags = [_groupedLayout positionForMessageId:beforePreviousMid];
        bool beforePreviousVisible = beforePreviousMid != 0 && (beforePreviousFlags & TGMessageGroupPositionBottom) ? visibilityTest(beforePreviousMid) : true;
        
        bool timestampHidden = [TGPresentation brandedIOS6Style] || [self hidesMessageInfo] || !currentVisible || !previousVisible || !beforePreviousVisible;
        [_imageModel setTimestampHidden:timestampHidden animated:[TGPresentation brandedIOS6Style] ? false : (alwaysAnimated || !timestampHidden)];
    }
}

- (void)updateMediaVisibility
{
    _imageModel.mediaVisible = [_context isMediaVisibleInMessage:_mid peerId:_authorPeerId];
    
    [self updateTimestampVisibility:^bool(int32_t mid) {
        return [_context isMediaVisibleInMessage:mid peerId:_authorPeerId];
    } alwaysAnimated:false];
}

- (void)updateMessageFocus
{
    [self updateTimestampVisibility:^bool(int32_t mid) {
        return ![_context isFocusedOnMessage:mid peerId:_authorPeerId];
    } alwaysAnimated:false];
}

- (void)applyDeletedFade
{
    float alpha = _filterDimmed ? 0.3f : (_deletedMarked && [TGOnegramSettings boolForKey:TGOnegramSettingHistoryFadeDeleted] ? 0.55f : 1.0f);
    _imageModel.alpha = alpha;
    _contentModel.alpha = alpha;
}

- (void)refreshDeletedMark
{
    [self updateTelegramInfo];
    [_imageModel setTimestampString:[self timestampString] signatureString:[self signatureString] displayCheckmarks:!_incoming && !(_incomingAppearance && _context.isSavedMessages) && _deliveryState != TGMessageDeliveryStateFailed checkmarkValue:(_incoming ? 0 : ((_deliveryState == TGMessageDeliveryStateDelivered ? 1 : 0) + (_read ? 1 : 0))) displayViews:_messageViews != nil viewsValue:_messageViews.viewCount animated:false];
    if (_dateModel != nil && !debugShowMessageIds)
    {
        int daytimeVariant = 0;
        NSString *dateText = [TGDateUtils stringForShortTime:_date daytimeVariant:&daytimeVariant];
        if ([self showsDeletedMark])
            dateText = [[NSString alloc] initWithFormat:@"%@ %@", [TGOnegramMessageHistory deletedMarkText], dateText];
        [_dateModel setText:dateText daytimeVariant:daytimeVariant];
        [_contentModel setNeedsSubmodelContentsUpdate];
    }
}

- (bool)showsDeletedMark
{
    __block bool marked = _deletedMarked;
    if (!marked && _groupedLayout != nil)
    {
        int64_t peerId = _historyPeerId;
        [_groupedLayout enumerateMessageFrames:^(int32_t messageId, __unused CGRect frame)
        {
            if (!marked && [TGOnegramMessageHistory isDeletedMessageId:messageId peerId:peerId])
                marked = true;
        }];
    }
    return marked;
}

- (NSString *)timestampString {
    NSString *dateText = nil;
    if (debugShowMessageIds)
        dateText = [[NSString alloc] initWithFormat:@"%d", _mid];
    else
        dateText = [TGDateUtils stringForShortTime:_date];
    if ([self showsDeletedMark])
        dateText = [[NSString alloc] initWithFormat:@"%@ %@", [TGOnegramMessageHistory deletedMarkText], dateText];
    return dateText;
}

- (bool)updateEffectBadgeForMessage:(TGMessage *)message viewStorage:(TGModernViewStorage *)viewStorage
{
    if (_effectBadgeModel != nil)
    {
        [_effectBadgeModel updateMessage:message];
        return false;
    }
    _effectBadgeModel = [TGMessageEffectBadgeModel badgeForMessage:message context:_context incoming:_incomingAppearance overlay:true];
    if (_effectBadgeModel == nil)
        return false;
    [self addSubmodel:_effectBadgeModel];
    UIView *container = [_imageModel boundView].superview;
    if (container != nil)
        [_effectBadgeModel bindViewToContainer:container viewStorage:viewStorage];
    return true;
}

- (void)updateMessage:(TGMessage *)message viewStorage:(TGModernViewStorage *)viewStorage sizeUpdated:(bool *)sizeUpdated
{
    [super updateMessage:message viewStorage:viewStorage sizeUpdated:sizeUpdated];

    bool effectDelivered = _deliveryState == TGMessageDeliveryStatePending && message.deliveryState == TGMessageDeliveryStateDelivered;
    if ([self updateEffectBadgeForMessage:message viewStorage:viewStorage] && sizeUpdated != NULL)
        *sizeUpdated = true;
    if (effectDelivered)
        [_effectBadgeModel playForDelivery];

    bool deletedMarked = [TGOnegramMessageHistory isDeletedMessageId:message.mid peerId:message.cid];
    bool filterDimmed = [TGOnegramMessageFilters dimsMessage:message];
    bool deletedChanged = deletedMarked != _deletedMarked || filterDimmed != _filterDimmed;
    if (deletedChanged)
    {
        _deletedMarked = deletedMarked;
        _filterDimmed = filterDimmed;
        [self applyDeletedFade];
    }
    bool deletedMarkShown = [self showsDeletedMark];
    if (deletedMarkShown != _deletedMarkShown)
    {
        _deletedMarkShown = deletedMarkShown;
        deletedChanged = true;
    }
    if (deletedChanged && sizeUpdated != NULL)
        *sizeUpdated = true;

    NSString *messageReactionSummary = [TGMessageReactionsModel summaryForMessage:message];
    NSString *messageChosenReaction = [TGMessageReactionsModel chosenReactionForMessage:message];
    bool reactionsBelongElsewhere = _groupedLayout != nil ? _mid != _groupedLayout.leadMessageId : message.groupedId != 0;
    if (reactionsBelongElsewhere)
    {
        messageChosenReaction = nil;
        messageReactionSummary = nil;
    }
    else if (_groupedLayout != nil)
        [_groupedLayout applyReactionSummary:messageReactionSummary chosenReaction:messageChosenReaction forMessageId:_mid];
    _reactionsModel.messageId = _groupedLayout.leadMessageId != 0 ? _groupedLayout.leadMessageId : message.mid;
    if ([_reactionsModel updateWithSummary:messageReactionSummary chosenReaction:messageChosenReaction parent:self viewStorage:viewStorage container:[_imageModel boundView].superview])
    {
        if (sizeUpdated != NULL)
            *sizeUpdated = true;
    }

    NSString *previousCaption = _caption;
    NSString *incomingCaption = _nextCaption ? _nextCaption : message.caption;
    _nextCaption = nil;

    NSArray *incomingResults = message.textCheckingResults;
    if (message.groupedId == 0)
        [TGTextMessageModernViewModel og_appendFactCheckOfMessage:message text:&incomingCaption results:&incomingResults];
    _sourceTextCheckingResults = [incomingResults copy];
    _sourceCaption = [incomingCaption copy];
    _sourceCustomEmojiEntities = TGCustomEmojiCaptionEntities(message, _sourceCaption);

    bool groupHostsCaption = _groupedLayout != nil && [self hasMainPosition];
    NSString *currentCaption = _sourceCaption;
    NSArray *currentTextCheckingResults = _sourceTextCheckingResults;
    NSArray *currentCustomEmojiEntities = _sourceCustomEmojiEntities;
    if (_groupedLayout)
    {
        currentCaption = groupHostsCaption ? _groupedLayout.groupCaption : nil;
        currentTextCheckingResults = groupHostsCaption ? _groupedLayout.groupCaptionLinks : nil;
        currentCustomEmojiEntities = groupHostsCaption ? _groupedLayout.groupCaptionCustomEmoji : nil;
    }
    bool captionAboveMedia = _groupedLayout != nil ? _groupedLayout.captionAboveMedia : message.captionAboveMedia;
    bool captionMoved = captionAboveMedia != _captionAboveMedia;
    _captionAboveMedia = captionAboveMedia;

    bool spoilersRevealed = [self storedCaptionSpoilersRevealed];
    if (spoilersRevealed != _spoilersRevealed)
    {
        _spoilersRevealed = spoilersRevealed;
        [_contentModel setNeedsSubmodelContentsUpdate];
        if (sizeUpdated != NULL)
            *sizeUpdated = true;
    }

    bool wasCoveredBySpoiler = [self isMediaCoveredBySpoiler];
    [self updateMediaSpoilerStateWithMessage:message];
    if (wasCoveredBySpoiler != [self isMediaCoveredBySpoiler])
    {
        [_imageModel setSpoilerCovered:!wasCoveredBySpoiler animated:true];
        [self updateImageOverlay:true];
    }

    bool customEmojiChanged = !TGObjectCompare(_customEmojiEntities, currentCustomEmojiEntities);
    _customEmojiEntities = currentCustomEmojiEntities;
    
    bool previousEdited = _isEdited;
    if (message.isEdited && (_authorPeer == nil || ![_authorPeer isKindOfClass:[TGConversation class]] || !((TGConversation *)_authorPeer).isChannel || ((TGConversation *)_authorPeer).isChannelGroup)) {
        _isEdited = true;
    }
    
    if (!TGStringCompare(previousCaption, currentCaption) || !TGObjectCompare(_textCheckingResults, currentTextCheckingResults) || customEmojiChanged || captionMoved || previousEdited != _isEdited) {
        _caption = currentCaption;
        _textCheckingResults = currentTextCheckingResults;
        
        if (groupHostsCaption || _positionFlags == TGMessageGroupPositionNone)
        {
            bool rebind = false;
            
            if (previousCaption.length == 0 && currentCaption.length != 0) {
                rebind = true;
            } else if (previousCaption.length != 0 && currentCaption.length == 0) {
                rebind = true;
            } else if (captionMoved && currentCaption.length != 0) {
                rebind = true;
            } else {
                _textModel.text = _caption;
                _textModel.textCheckingResults = currentTextCheckingResults;
                [self updateCaptionCustomEmojiAttributes];
                [_contentModel setNeedsSubmodelContentsUpdate];
            }
            
           *sizeUpdated = true;
            
            if (rebind) {
                UIView *container = _imageModel.boundView.superview;
                [self unbindView:viewStorage];
                
                [self setupContentModel:viewStorage];
                
                [self bindViewToContainer:container viewStorage:viewStorage];
                
                [_contentModel setNeedsSubmodelContentsUpdate];
                [_contentModel updateSubmodelContentsIfNeeded];
            } else if (_isEdited != previousEdited) {
                if (!_ignoreEditing && _isEdited && _dateModel != nil) {
                    _editedLabelModel = [[TGModernLabelViewModel alloc] initWithText:TGOnegramEditedLabel() textColor:_dateModel.textColor font:[TGModernDateViewModel dateFont] maxWidth:CGFLOAT_MAX];
                    [_contentModel addSubmodel:_editedLabelModel];
                }
            }
        }
    }
    
    bool updated = false;
    TGImageInfo *updatedImageInfo;
    NSString *updatedImageUri = [self updatedImageUriForMessage:message outImageInfo:&updatedImageInfo];
    if (updatedImageUri != nil && ![updatedImageUri isEqualToString:_imageModel.uri])
    {
        [_contentModel setNeedsSubmodelContentsUpdate];
        [self updateImageUri:updatedImageUri];
        
        CGSize imageSize = CGSizeZero;
        CGSize imageOriginalSize = CGSizeMake(1, 1);
        [updatedImageInfo imageUrlForLargestSize:&imageOriginalSize];
        imageSize = imageOriginalSize;
        
        CGSize renderSize = CGSizeZero;
        [TGImageMessageViewModel calculateImageSizesForImageSize:imageSize thumbnailSize:&imageSize renderSize:&renderSize squareAspect:[message hasSelfDestructMedia] && message.layer >= 17 && !_ignoreMessageLifetime];
        
        if (!CGSizeEqualToSize(_originalImageSize, imageSize))
        {
            _animateNextLayout = true;
            _originalImageSize = imageSize;
           *sizeUpdated = true;
        }
        updated = true;
    }
    
    _mid = message.mid;
    _groupedId = message.groupedId;
    TGMessageViewCountContentProperty *viewCount = _message.viewCount;
    if (message.viewCount != nil) {
        viewCount = message.viewCount;
    }
    if (viewCount != message.viewCount) {
        _message = [message copy];
        _message.viewCount = viewCount;
    } else {
        _message = message;
    }
    
    bool byAdmin = [_context isByAdmin:message];
    if (_byAdmin != byAdmin)
    {
        _byAdmin = byAdmin;
        self.senderIsAdmin = byAdmin;
        
        if (_byAdmin)
        {
            CTFontRef adminFont = OGCompatCreateCTFont(TGSystemFontOfSize(12.0f));
            
            if (_contentModel != nil && ![TGPresentation messagesStyle])
            {
                _adminContentModel = [[TGModernFlatteningViewModel alloc] init];
                _adminContentModel.viewUserInteractionDisabled = true;
                [self insertSubmodel:_adminContentModel aboveSubmodel:_contentModel];
                [_adminContentModel bindViewToContainer:[_imageModel.boundView superview] viewStorage:viewStorage];
                
                _adminModel = [[TGModernTextViewModel alloc] initWithText:TGLocalized(@"Conversation.Admin") font:adminFont];
                _adminModel.textColor = _context.presentation.pallete.chatIncomingDateColor;
                [_adminContentModel addSubmodel:_adminModel];
            }
            if (adminFont != NULL)
                CFRelease(adminFont);
        }
        else
        {
            [self removeSubmodel:_adminContentModel viewStorage:viewStorage];
            [self removeSubmodel:_adminModel viewStorage:viewStorage];
        }
        
        if (sizeUpdated) {
           *sizeUpdated = true;
        }
    }
    
    bool messageUnread = [_context isMessageUnread:message];
    
    if (updated || deletedChanged || _deliveryState != _message.deliveryState || (!_incoming && _read != !messageUnread) || (_messageViews != nil && _messageViews.viewCount != _message.viewCount.viewCount))
    {
        _messageViews = _message.viewCount;
        TGMessageViewModelLayoutConstants const *layoutConstants = TGGetMessageViewModelLayoutConstants();
        
        TGMessageDeliveryState previousDeliveryState = _deliveryState;
        _deliveryState = message.deliveryState;
        
        if (_messageViewsModel != nil) {
            _messageViewsModel.count = _message.viewCount.viewCount;
            _messageViewsModel.forwardCount = _message.viewCount.forwardCount;
            _messageViewsModel.hidden = _deliveryState != TGMessageDeliveryStateDelivered;
        }
        
        bool previousRead = _read;
        _read = !messageUnread;
        
        bool hasCaption = [self showsCaptionBelowMedia];
        if (!hasCaption && _webPageFooterModel == nil)
        {
            [_imageModel setTimestampString:[self timestampString] signatureString:[self signatureString] displayCheckmarks:!_incoming && !(_incomingAppearance && _context.isSavedMessages) && _deliveryState != TGMessageDeliveryStateFailed checkmarkValue:(_incoming ? 0 : ((_deliveryState == TGMessageDeliveryStateDelivered ? 1 : 0) + (_read ? 1 : 0))) displayViews:_messageViews != nil viewsValue:_messageViews.viewCount animated:!updated];
            [_imageModel setDisplayTimestampProgress:_deliveryState == TGMessageDeliveryStatePending];
        }
        else
        {
            if ((_date != (int32_t)message.date || deletedChanged) && !debugShowMessageIds)
            {
                _date = (int32_t)message.date;
                _historyPeerId = message.cid;
                
                int daytimeVariant = 0;
                NSString *dateText = [TGDateUtils stringForShortTime:(int)message.date daytimeVariant:&daytimeVariant];
                if ([self showsDeletedMark])
                    dateText = [[NSString alloc] initWithFormat:@"%@ %@", [TGOnegramMessageHistory deletedMarkText], dateText];
                [_dateModel setText:dateText daytimeVariant:daytimeVariant];
            }
        }
        
        if (_deliveryState == TGMessageDeliveryStateDelivered)
        {
            if ([self showsCaptionBelowMedia] || _webPageFooterModel != nil)
            {
                if (_progressModel != nil)
                {
                    [self removeSubmodel:_progressModel viewStorage:viewStorage];
                    _progressModel = nil;
                }
                
                _checkFirstModel.alpha = 1.0f;
                
                if (previousDeliveryState == TGMessageDeliveryStatePending && [_checkFirstModel boundView] != nil)
                {
                    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
                    animation.fromValue = @(1.3f);
                    animation.toValue = @(1.0f);
                    animation.duration = 0.1;
                    animation.removedOnCompletion = true;
                    
                    [[_checkFirstModel boundView].layer addAnimation:animation forKey:@"transform.scale"];
                }
                
                if (_read)
                {
                    _checkSecondModel.alpha = 1.0f;
                    
                    if (!previousRead && [_checkSecondModel boundView] != nil)
                    {
                        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
                        animation.fromValue = @(1.3f);
                        animation.toValue = @(1.0f);
                        animation.duration = 0.1;
                        animation.removedOnCompletion = true;
                        
                        [[_checkSecondModel boundView].layer addAnimation:animation forKey:@"transform.scale"];
                    }
                }
            }
            
            if (_unsentButtonModel != nil)
            {
                [self removeSubmodel:_unsentButtonModel viewStorage:viewStorage];
                _unsentButtonModel = nil;
            }
        }
        else if (_deliveryState == TGMessageDeliveryStateFailed)
        {
            if ([self showsCaptionBelowMedia] || _webPageFooterModel != nil)
            {
                if (_progressModel != nil)
                {
                    [self removeSubmodel:_progressModel viewStorage:viewStorage];
                    _progressModel = nil;
                }
                
                if (_checkFirstModel != nil)
                {
                    if (_checkFirstEmbeddedInContent)
                    {
                        [_contentModel removeSubmodel:_checkFirstModel viewStorage:viewStorage];
                        [_contentModel setNeedsSubmodelContentsUpdate];
                    }
                    else
                        [self removeSubmodel:_checkFirstModel viewStorage:viewStorage];
                }
                
                if (_checkSecondModel != nil)
                {
                    if (_checkSecondEmbeddedInContent)
                    {
                        [_contentModel removeSubmodel:_checkSecondModel viewStorage:viewStorage];
                        [_contentModel setNeedsSubmodelContentsUpdate];
                    }
                    else
                        [self removeSubmodel:_checkSecondModel viewStorage:viewStorage];
                }
            }
            
            if (_unsentButtonModel == nil)
            {
                [self addSubmodel:[self unsentButtonModel]];
                if ([_imageModel boundView] != nil)
                    [_unsentButtonModel bindViewToContainer:[_imageModel boundView].superview viewStorage:viewStorage];
                _unsentButtonModel.frame = CGRectOffset(_unsentButtonModel.frame, self.frame.size.width + _unsentButtonModel.frame.size.width, self.frame.size.height - _unsentButtonModel.frame.size.height - ((_collapseFlags & TGModernConversationItemCollapseBottom) ? 5 : 6));
                
                _unsentButtonTapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(unsentButtonTapGesture:)];
                [[_unsentButtonModel boundView] addGestureRecognizer:_unsentButtonTapRecognizer];
            }
            
            if (self.frame.size.width > FLT_EPSILON)
            {
                if ([_imageModel boundView] != nil)
                {
                    [UIView animateWithDuration:0.2 animations:^
                    {
                        [self layoutForContainerSize:CGSizeMake(self.frame.size.width, 0.0f)];
                    }];
                }
                else
                    [self layoutForContainerSize:CGSizeMake(self.frame.size.width, 0.0f)];
            }
        }
        else if (_deliveryState == TGMessageDeliveryStatePending)
        {
            if ([self showsCaptionBelowMedia] || _webPageFooterModel != nil)
            {
                if (_progressModel == nil)
                {
                    CGFloat unsentOffset = 0.0f;
                    if (!_incoming && previousDeliveryState == TGMessageDeliveryStateFailed)
                        unsentOffset = TGMessageUnsentButtonOffset();
                    
                    _progressModel = [[TGModernClockProgressViewModel alloc] initWithType:_incomingAppearance ? TGModernClockProgressTypeIncomingClock : TGModernClockProgressTypeOutgoingClock];
                    _progressModel.presentation = _context.presentation;
                    _progressModel.frame = CGRectMake(self.frame.size.width - 28 - layoutConstants->rightInset - unsentOffset, _contentModel.frame.origin.y + _contentModel.frame.size.height - 17 + 1.0f, 15, 15);
                    [self addSubmodel:_progressModel];
                    
                    if ([_contentModel boundView] != nil)
                    {
                        [_progressModel bindViewToContainer:[_contentModel boundView].superview viewStorage:viewStorage];
                    }
                }
                
                [_contentModel removeSubmodel:_checkFirstModel viewStorage:viewStorage];
                [_contentModel removeSubmodel:_checkSecondModel viewStorage:viewStorage];
                _checkFirstEmbeddedInContent = false;
                _checkSecondEmbeddedInContent = false;
                
                if (![self containsSubmodel:_checkFirstModel] && !_incomingAppearance)
                {
                    [self addSubmodel:_checkFirstModel];
                    
                    if ([_contentModel boundView] != nil)
                        [_checkFirstModel bindViewToContainer:[_contentModel boundView].superview viewStorage:viewStorage];
                }
                if (![self containsSubmodel:_checkSecondModel] && !_incomingAppearance)
                {
                    [self addSubmodel:_checkSecondModel];
                    
                    if ([_contentModel boundView] != nil)
                        [_checkSecondModel bindViewToContainer:[_contentModel boundView].superview viewStorage:viewStorage];
                }
                
                _checkFirstModel.alpha = 0.0f;
                _checkSecondModel.alpha = 0.0f;
            }
            
            if (_unsentButtonModel != nil)
            {
                UIView<TGModernView> *unsentView = [_unsentButtonModel boundView];
                if (unsentView != nil)
                {
                    [unsentView removeGestureRecognizer:_unsentButtonTapRecognizer];
                    _unsentButtonTapRecognizer = nil;
                }
                
                if (unsentView != nil)
                {
                    [viewStorage allowResurrectionForOperations:^
                    {
                        [self removeSubmodel:_unsentButtonModel viewStorage:viewStorage];
                        
                        UIView *restoredView = [viewStorage dequeueViewWithIdentifier:[unsentView viewIdentifier] viewStateIdentifier:[unsentView viewStateIdentifier]];
                        
                        if (restoredView != nil)
                        {
                            [[_imageModel boundView].superview addSubview:restoredView];
                            
                            [UIView animateWithDuration:0.2 animations:^
                            {
                                restoredView.frame = CGRectOffset(restoredView.frame, restoredView.frame.size.width + 9, 0.0f);
                                restoredView.alpha = 0.0f;
                            } completion:^(__unused BOOL finished)
                            {
                                [viewStorage enqueueView:restoredView];
                            }];
                        }
                    }];
                }
                else
                    [self removeSubmodel:_unsentButtonModel viewStorage:viewStorage];
                
                _unsentButtonModel = nil;
            }
            
            if (self.frame.size.width > FLT_EPSILON)
            {
                if ([_imageModel boundView] != nil)
                {
                    [UIView animateWithDuration:0.2 animations:^
                    {
                        [self layoutForContainerSize:CGSizeMake(self.frame.size.width, 0.0f)];
                    }];
                }
                else
                    [self layoutForContainerSize:CGSizeMake(self.frame.size.width, 0.0f)];
            }
        }
        
        if ((previousCaption.length == 0) != (_caption.length == 0)) {
            [self updateImageUri:[self updatedImageUri]];
        }
    }
    
    bool isMainModel = [self hasMainPosition];
    _actionButtonModel.hidden = _message.local || (_positionFlags != TGMessageGroupPositionNone && !isMainModel);
    
    TGBotReplyMarkup *replyMarkup = message.replyMarkup != nil && message.replyMarkup.isInline ? message.replyMarkup : nil;
    if (!TGObjectCompare(_replyMarkup, replyMarkup)) {
        _replyMarkup = replyMarkup;
        
        if (_replyButtonsModel == nil) {
            _replyButtonsModel = [[TGMessageReplyButtonsModel alloc] initWithContext:_context];
            id companionHandle = _context.companionHandle;
            int32_t messageId = _mid;
            _replyButtonsModel.buttonActivated = ^(TGBotReplyMarkupButton *button, NSInteger index) {
                NSMutableDictionary *dict = [[NSMutableDictionary alloc] initWithDictionary:@{@"mid": @(messageId), @"command": button.text}];
                if (button.action != nil) {
                    dict[@"action"] = button.action;
                }
                dict[@"index"] = @(index);
                [companionHandle requestAction:@"activateCommand" options:dict];
            };
            
            [self addSubmodel:_replyButtonsModel];
        }
        if (_imageModel.boundView != nil) {
            [_replyButtonsModel unbindView:viewStorage];
            [_replyButtonsModel setReplyMarkup:replyMarkup hasReceipt:false];
            [_replyButtonsModel bindViewToContainer:_imageModel.boundView.superview viewStorage:viewStorage];
        } else {
            [_replyButtonsModel setReplyMarkup:replyMarkup hasReceipt:false];
        }
        if (sizeUpdated) {
           *sizeUpdated = true;
        }
    }

    [_reactionsModel moveToFrontInParent:self viewStorage:viewStorage container:[_imageModel boundView].superview];
}

- (void)updateMediaSpoilerStateWithMessage:(TGMessage *)message
{
    _hasMediaSpoiler = message.contentProperties[TGMessageMediaSpoilerContentPropertyKey] != nil && ![message hasSelfDestructMedia];
    _mediaSpoilerRevealed = [[_context richMessageExpandedKeysForMessageId:_mid peerId:_historyPeerId] containsObject:TGImageMessageViewModelMediaSpoilerKey];
}

- (bool)isMediaCoveredBySpoiler
{
    return _hasMediaSpoiler && !_mediaSpoilerRevealed;
}

- (void)revealMediaSpoiler
{
    [self storeExpandedKey:TGImageMessageViewModelMediaSpoilerKey];
}

- (void)storeExpandedKey:(NSString *)key
{
    NSMutableSet *keys = [[NSMutableSet alloc] initWithSet:[_context richMessageExpandedKeysForMessageId:_mid peerId:_historyPeerId]];
    [keys addObject:key];
    [_context setRichMessageExpandedKeys:keys forMessageId:_mid peerId:_historyPeerId];
    [_context.companionHandle requestAction:@"richMessageStateChanged" options:@{@"mid": @(_mid), @"peerId": @(_historyPeerId)}];
}

- (bool)storedCaptionSpoilersRevealed
{
    return [[_context richMessageExpandedKeysForMessageId:_mid peerId:_historyPeerId] containsObject:TGImageMessageViewModelSpoilersKey];
}

- (void)revealCaptionSpoilers
{
    [self storeExpandedKey:TGImageMessageViewModelSpoilersKey];
}

- (void)updateCaptionCustomEmojiAttributes
{
    if (_textModel == nil)
        return;
    NSMutableSet *imageKeys = [[NSMutableSet alloc] init];
    NSArray *attributes = TGCustomEmojiAdditionalAttributes(_caption, _customEmojiEntities, _textModel.font, imageKeys);
    if (attributes != nil || _textModel.additionalAttributes != nil)
    {
        _textModel.additionalAttributes = attributes;
        NSString *text = _textModel.text;
        _textModel.text = @"";
        _textModel.text = text;
    }
    bool observing = _customEmojiImageKeys != nil;
    _customEmojiImageKeys = imageKeys.count != 0 ? imageKeys : nil;
    if (_customEmojiImageKeys != nil && !observing)
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(captionCustomEmojiImageLoaded:) name:TGRichMessageInlineImageLoadedNotification object:nil];
    else if (_customEmojiImageKeys == nil && observing)
        [[NSNotificationCenter defaultCenter] removeObserver:self name:TGRichMessageInlineImageLoadedNotification object:nil];
}

- (void)captionCustomEmojiImageLoaded:(NSNotification *)notification
{
    NSString *key = notification.userInfo[@"key"];
    if (key == nil || ![_customEmojiImageKeys containsObject:key])
        return;
    [_contentModel setNeedsSubmodelContentsUpdate];
    [_contentModel updateSubmodelContentsIfNeeded];
}

- (void)dealloc {
    if (_customEmojiImageKeys != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:self name:TGRichMessageInlineImageLoadedNotification object:nil];
    _boundDoubleTapRecognizer.delegate = nil;
    [_boundDoubleTapRecognizer removeTarget:self action:@selector(messageDoubleTapGesture:)];
    _boundBackgroundDoubleTapRecognizer.delegate = nil;
    [_boundBackgroundDoubleTapRecognizer removeTarget:self action:@selector(backgroundDoubleTapGesture:)];
    id boundContainer = [_imageModel boundView];
    if ([boundContainer isKindOfClass:[TGMessageImageViewContainer class]])
        ((TGMessageImageViewContainer *)boundContainer).imageView.delegate = nil;
    [self invalidateLifetimeReference];
    [_callbackButtonInProgressDisposable dispose];
}

- (void)_maybeRestructureStateModels:(TGModernViewStorage *)viewStorage
{
    if (!_incoming && [_contentModel boundView] == nil && !_incomingAppearance)
    {
        if (_deliveryState == TGMessageDeliveryStateDelivered)
        {
            if (!_checkFirstEmbeddedInContent)
            {
                if ([self.submodels containsObject:_checkFirstModel])
                {
                    _checkFirstEmbeddedInContent = true;
                    
                    [self removeSubmodel:_checkFirstModel viewStorage:viewStorage];
                    _checkFirstModel.frame = CGRectOffset(_checkFirstModel.frame, -_contentModel.frame.origin.x, -_contentModel.frame.origin.y);
                    [_contentModel addSubmodel:_checkFirstModel];
                }
            }
            
            if (_read && !_checkSecondEmbeddedInContent)
            {
                if ([self.submodels containsObject:_checkSecondModel])
                {
                    _checkSecondEmbeddedInContent = true;
                    
                    [self removeSubmodel:_checkSecondModel viewStorage:viewStorage];
                    _checkSecondModel.frame = CGRectOffset(_checkSecondModel.frame, -_contentModel.frame.origin.x, -_contentModel.frame.origin.y);
                    [_contentModel addSubmodel:_checkSecondModel];
                }
            }
        }
    }
}

- (void)updateProgress:(bool)progressVisible progress:(float)progress viewStorage:(TGModernViewStorage *)__unused viewStorage animated:(bool)animated
{
    [super updateProgress:progressVisible progress:progress viewStorage:viewStorage animated:animated];
    
    bool progressWasVisible = _progressVisible;
    float previousProgress = _progress;
    
    _progress = progress;
    _progressVisible = progressVisible;
    
    bool finalAnimated = ((progressWasVisible && !_progressVisible) || (_progressVisible && ABS(_progress - previousProgress) > FLT_EPSILON)) && animated;
    if (_positionFlags != TGMessageGroupPositionNone && [_message local] && _progress >= 1.0f - FLT_EPSILON)
        finalAnimated = animated;
    
    [self updateImageOverlay:finalAnimated];
}

- (void)updateMessageAttributes
{
    [super updateMessageAttributes];
    
    bool previousRead = _read;
    _read = ![_context isMessageUnread:_message];
    if (previousRead != _read) {
        if (_checkSecondModel != nil) {
            _checkSecondModel.alpha = 1.0f;
            
            if (!previousRead && [_checkSecondModel boundView] != nil) {
                CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
                animation.fromValue = @(1.3f);
                animation.toValue = @(1.0f);
                animation.duration = 0.1;
                animation.removedOnCompletion = true;
                
                [[_checkSecondModel boundView].layer addAnimation:animation forKey:@"transform.scale"];
            }
        } else {
            [_imageModel setTimestampString:[self timestampString] signatureString:[self signatureString] displayCheckmarks:!_incoming && !(_incomingAppearance && _context.isSavedMessages) && _deliveryState != TGMessageDeliveryStateFailed checkmarkValue:(_incoming ? 0 : ((_deliveryState == TGMessageDeliveryStateDelivered ? 1 : 0) + (_read ? 1 : 0))) displayViews:_messageViews != nil viewsValue:_messageViews.viewCount animated:true];
        }
    }
    
    if (self.isSecret)
    {
        bool isMessageViewed = [_context isSecretMessageViewed:_mid];
        NSTimeInterval messageViewDate = [_context secretMessageViewDate:_mid];
        
        if (_isMessageViewed != isMessageViewed || ABS(_messageViewDate - messageViewDate) > DBL_EPSILON)
        {
            _isMessageViewed = isMessageViewed;
            _messageViewDate = messageViewDate;
            
            [self updateImageOverlay:false];
            
            if (_incoming && ABS(_messageViewDate) > DBL_EPSILON)
                [self _updateViewDateTimerIfVisible];
        }
    }
}

- (void)_updateViewDateTimerIfVisible
{
    [_viewDateTimer invalidate];
    _viewDateTimer = nil;
    
    if (_isMessageViewed && _incoming && !TGMessageLifetimeIsViewOnce(_messageLifetime) && ABS(_messageViewDate) > DBL_EPSILON && _imageModel.boundView != nil)
    {
        [_imageModel setAdditionalDataString:[self defaultAdditionalDataString]];
        [self updateImageOverlay:true];
        
        _viewDateTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(_updateViewDateTimerIfVisible) interval:0.5 repeat:false runLoopModes:NSRunLoopCommonModes];
    }
}

- (void)_invalidateViewDateTimer
{
    [_viewDateTimer invalidate];
    _viewDateTimer = nil;
}

- (void)updateImageOverlay:(bool)animated
{
    _instantPreviewTouchAreaModel.viewUserInteractionDisabled = !_mediaIsAvailable || _progressVisible;
    
    if ([self isStreamingDownload])
    {
        [_imageModel setOverlayType:[self visibleOverlayActionType] animated:animated];
    }
    else if (_progressVisible)
    {
        if (_positionFlags != TGMessageGroupPositionNone && [_message local] && _progress >= 1.0f - FLT_EPSILON)
        {
            [_imageModel setOverlayType:TGMessageImageViewOverlayCompleted animated:animated];
        }
        else
        {                
            [_imageModel setOverlayType:TGMessageImageViewOverlayProgress animated:false];
            [_imageModel setProgress:_progress animated:animated];
        }
    }
    else if (!_mediaIsAvailable)
    {
        if ([self isStreamable]) {
            [_imageModel setOverlayType:[self visibleOverlayActionType] animated:false];
        } else if (_canDownload) {
            [_imageModel setOverlayType:TGMessageImageViewOverlayDownload animated:false];
        } else {
            [_imageModel setOverlayType:TGMessageImageViewOverlayNone animated:false];
        }
        [_imageModel setProgress:0.0f animated:false];
    }
    else
    {
        if (self.isSecret && !TGMessageLifetimeIsViewOnce(_messageLifetime) && _isMessageViewed && _incoming && ABS(_messageViewDate) > DBL_EPSILON)
        {
            NSTimeInterval endTime = _messageViewDate + _messageLifetime;
            int remainingSeconds = MAX(0, (int)(endTime - CFAbsoluteTimeGetCurrent()));
            
            [_imageModel setSecretProgress:(CGFloat)remainingSeconds / (CGFloat)_messageLifetime completeDuration:_messageLifetime animated:animated];
            [_imageModel setOverlayType:TGMessageImageViewOverlaySecretProgress];
        }
        else
            [_imageModel setOverlayType:[self visibleOverlayActionType] animated:animated];
    }
}

- (void)imageDataInvalidated:(NSString *)imageUrl
{
    if ([_legacyThumbnailCacheUri isEqualToString:imageUrl])
        [_imageModel reloadImage:false];
}

- (void)bindSpecialViewsToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage atItemPosition:(CGPoint)itemPosition
{
    _boundOffset = itemPosition;
    
    [_backgroundModel bindViewToContainer:container viewStorage:viewStorage];
    [_backgroundModel boundView].frame = CGRectOffset([_backgroundModel boundView].frame, itemPosition.x, itemPosition.y);
    
    [super bindSpecialViewsToContainer:container viewStorage:viewStorage atItemPosition:itemPosition];
    
    [_imageModel bindViewToContainer:container viewStorage:viewStorage];
    [_imageModel boundView].frame = CGRectOffset([_imageModel boundView].frame, itemPosition.x, itemPosition.y);
    ((TGMessageImageViewContainer *)[_imageModel boundView]).imageView.delegate = self;

    [self og_compat_installGloss];
    [_reactionsModel bringToFrontInContainer:container];
    
    [_replyHeaderModel bindSpecialViewsToContainer:container viewStorage:viewStorage atItemPosition:CGPointMake(itemPosition.x + _contentModel.frame.origin.x + _replyHeaderModel.frame.origin.x, itemPosition.y + _contentModel.frame.origin.y + _replyHeaderModel.frame.origin.y)];
    
    [_replyButtonsModel bindSpecialViewsToContainer:container viewStorage:viewStorage atItemPosition:CGPointMake(itemPosition.x, itemPosition.y)];
    [self subscribeToCallbackButtonInProgress];
}

- (void)subscribeToCallbackButtonInProgress {
    if (_replyButtonsModel != nil && !_callbackButtonInProgressSubscribed) {
        _callbackButtonInProgressSubscribed = true;
        TGMessageReplyButtonsModel *replyButtonsModel = _replyButtonsModel;
        int32_t messageId = _mid;
        [_callbackButtonInProgressDisposable setDisposable:[[[_context callbackInProgress] deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *next) {
            if (next != nil) {
                if ([next[@"mid"] intValue] == messageId) {
                    [replyButtonsModel setButtonIndexInProgress:[next[@"buttonIndex"] intValue]];
                } else {
                    [replyButtonsModel setButtonIndexInProgress:NSNotFound];
                }
            } else {
                [replyButtonsModel setButtonIndexInProgress:NSNotFound];
            }
        }]];
    }
}

- (CGRect)messagesMediaContentFrame
{
    CGRect contentFrame = _imageModel.frame;
    if (_groupedLayout != nil)
    {
        CGRect memberFrame = [_groupedLayout frameForMessageId:_message.mid];
        CGSize groupSize = _groupedLayout.dimensions;
        contentFrame = CGRectMake(contentFrame.origin.x - memberFrame.origin.x, contentFrame.origin.y - memberFrame.origin.y, groupSize.width, groupSize.height);
    }
    return _backgroundModel == nil ? contentFrame : CGRectUnion(contentFrame, _backgroundModel.frame);
}

- (CGRect)effectiveContentFrame
{
    if (_positionFlags == TGMessageGroupPositionNone && [self usesMessagesMediaShape])
        return [self messagesMediaContentFrame];
    
    if (_backgroundModel != nil && _positionFlags == TGMessageGroupPositionNone)
        return _backgroundModel.frame;
    
    return _imageModel.frame;
}

- (CGRect)fullContentFrame
{
    if ([self usesMessagesMediaShape])
        return [self messagesMediaContentFrame];
    
    if (_backgroundModel != nil)
        return _backgroundModel.frame;
    
    return _imageModel.frame;
}

- (UIView *)referenceViewForImageTransition
{
    return [_imageModel boundView];
}

- (void)bindViewToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage
{
    _boundOffset = CGPointZero;
    
    _boundToContainer = true;
    
    [self _maybeRestructureStateModels:viewStorage];
    
    [self updateEditingState:nil viewStorage:nil animationDelay:-1.0];
    
    [super bindViewToContainer:container viewStorage:viewStorage];
    [self og_compat_installGloss];
    [_reactionsModel bringToFrontInContainer:container];
    
    [_replyHeaderModel bindSpecialViewsToContainer:_contentModel.boundView viewStorage:viewStorage atItemPosition:CGPointMake(_replyHeaderModel.frame.origin.x, _replyHeaderModel.frame.origin.y)];
    
    _boundDoubleTapRecognizer = [[TGDoubleTapGestureRecognizer alloc] initWithTarget:self action:@selector(messageDoubleTapGesture:)];
    _boundDoubleTapRecognizer.longPressDuration = [TGOnegramSettings boolForKey:TGOnegramSettingGeneralNewChats] ? 0.5 : 1.5;
    _boundDoubleTapRecognizer.delegate = self;
    _boundDoubleTapRecognizer.consumeSingleTap = [TGOnegramSettings boolForKey:TGOnegramSettingGeneralNewChats];
    [[_imageModel boundView] addGestureRecognizer:_boundDoubleTapRecognizer];
    
    if (_backgroundModel != nil)
    {
        _boundBackgroundDoubleTapRecognizer = [[TGDoubleTapGestureRecognizer alloc] initWithTarget:self action:@selector(backgroundDoubleTapGesture:)];
        _boundBackgroundDoubleTapRecognizer.longPressDuration = [TGOnegramSettings boolForKey:TGOnegramSettingGeneralNewChats] ? 0.5 : 1.5;
        _boundBackgroundDoubleTapRecognizer.delegate = self;
        [[_backgroundModel boundView] addGestureRecognizer:_boundBackgroundDoubleTapRecognizer];
    }
    
    if (_unsentButtonModel != nil)
    {
        _unsentButtonTapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(unsentButtonTapGesture:)];
        [[_unsentButtonModel boundView] addGestureRecognizer:_unsentButtonTapRecognizer];
    }
    
    _imageModel.mediaVisible = [_context isMediaVisibleInMessage:_mid peerId:_authorPeerId];
    [_imageModel setOverlayDiameter:_positionFlags != TGMessageGroupPositionNone ? 32.0f : 50.0f];
    
    ((TGMessageImageViewContainer *)[_imageModel boundView]).imageView.delegate = self;
    
    [self _updateViewDateTimerIfVisible];
    
    if (_actionButtonModel != nil) {
        [(TGModernButtonView *)_actionButtonModel.boundView addTarget:self action:@selector(actionPressed) forControlEvents:UIControlEventTouchUpInside];
    }
    
    [(UIButton *)[_groupCheckAreaModel boundView] addTarget:self action:@selector(groupCheckButtonPressed) forControlEvents:UIControlEventTouchUpInside];
    [(UIButton *)[_groupCheckButtonModel boundView] addTarget:self action:@selector(groupCheckButtonPressed) forControlEvents:UIControlEventTouchUpInside];
    
    [self subscribeToCallbackButtonInProgress];
}

- (void)unbindView:(TGModernViewStorage *)viewStorage
{
    [self clearLinkSelection];
    
    _boundToContainer = false;
    
    _boundOffset = CGPointZero;
    
    [[_imageModel boundView] removeGestureRecognizer:_boundDoubleTapRecognizer];
    _boundDoubleTapRecognizer.delegate = nil;
    [_boundDoubleTapRecognizer removeTarget:self action:@selector(messageDoubleTapGesture:)];
    _boundDoubleTapRecognizer = nil;
    
    ((TGMessageImageViewContainer *)[_imageModel boundView]).imageView.delegate = nil;
    
    if (_backgroundModel != nil)
    {
        [[_backgroundModel boundView] removeGestureRecognizer:_boundBackgroundDoubleTapRecognizer];
        _boundBackgroundDoubleTapRecognizer.delegate = nil;
        [_boundBackgroundDoubleTapRecognizer removeTarget:self action:@selector(backgroundDoubleTapGesture:)];
        _boundBackgroundDoubleTapRecognizer = nil;
    }
    
    if (_temporaryHighlightView != nil)
    {
        [_temporaryHighlightView removeFromSuperview];
        _temporaryHighlightView = nil;
    }

    if (_ogCompatGlossView != nil)
        [self og_compat_removeGloss];
    
    if (_unsentButtonModel != nil)
    {
        [[_unsentButtonModel boundView] removeGestureRecognizer:_unsentButtonTapRecognizer];
        _unsentButtonTapRecognizer = nil;
    }
    
    [self _invalidateViewDateTimer];
    
    if (_actionButtonModel != nil)
    {
        [(TGModernButtonView *)_actionButtonModel.boundView removeTarget:self action:@selector(actionPressed) forControlEvents:UIControlEventTouchUpInside];
    }
    
    [(UIButton *)[_groupCheckAreaModel boundView] removeTarget:self action:@selector(groupCheckButtonPressed) forControlEvents:UIControlEventTouchUpInside];
    [(UIButton *)[_groupCheckButtonModel boundView] removeTarget:self action:@selector(groupCheckButtonPressed) forControlEvents:UIControlEventTouchUpInside];
    
    
    [super unbindView:viewStorage];
    
    [_callbackButtonInProgressDisposable setDisposable:nil];
    _callbackButtonInProgressSubscribed = false;
}

- (void)messageDoubleTapGesture:(TGDoubleTapGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan)
    {
        [self clearLinkSelection];
    }
    
    if (recognizer.state == UIGestureRecognizerStateRecognized)
    {
        if ([self instantPreviewGesture])
        {
            [_context.companionHandle requestAction:@"closeMediaRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
        }
        else
        {
            if (recognizer.longTapped)
            {
                [_context.companionHandle requestAction:@"messageSelectionRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            }
            else if (recognizer.doubleTapped)
            {
                [_context.companionHandle requestAction:@"messageDoubleTapped" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            }
            else
            {
                if ([self isStreamingDownload] && [self isStreamingCancelAreaHit:recognizer])
                {
                    [self cancelMediaDownload];
                }
                else if ([self isMediaCoveredBySpoiler])
                {
                    [self revealMediaSpoiler];
                }
                else if (_mediaIsAvailable || [self isStreamable])
                {
                    [self activateMedia:[self isInstant]];
                }
                else
                    [_context.companionHandle requestAction:@"mediaDownloadRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
            }
        }
    }
    else if (recognizer.state == UIGestureRecognizerStateCancelled)
    {
        [_context.companionHandle requestAction:@"closeMediaRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
    }
}

- (void)backgroundDoubleTapGesture:(TGDoubleTapGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateBegan)
    {
        [self clearLinkSelection];
    }
    
    if (recognizer.state == UIGestureRecognizerStateRecognized)
    {
        CGPoint point = [recognizer locationInView:[_contentModel boundView]];
        NSString *linkCandidate = [_textModel linkAtPoint:CGPointMake(point.x - _textModel.frame.origin.x, point.y - _textModel.frame.origin.y) regionData:NULL];
        if ([linkCandidate isEqualToString:TGReusableLabelSpoilerLink])
        {
            if (!recognizer.longTapped && !recognizer.doubleTapped)
            {
                [self revealCaptionSpoilers];
                return;
            }
            linkCandidate = nil;
        }
        
        bool insideBackground = [self insideBackground:[recognizer locationInView:recognizer.view]];
        
        if (recognizer.longTapped)
        {
            if (linkCandidate != nil)
                [_context.companionHandle requestAction:@"openLinkWithOptionsRequested" options:@{@"url": linkCandidate}];
            else if (_positionFlags != TGMessageGroupPositionNone && insideBackground)
                [_context.companionHandle requestAction:@"messageSelectionRequested" options:@{@"mid": @(_mid), @"groupedId": @(_message.groupedId), @"peerId": @(_authorPeerId)}];
            else
                [_context.companionHandle requestAction:@"messageSelectionRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
        }
        else if (recognizer.doubleTapped)
        {
            if (_positionFlags != TGMessageGroupPositionNone && insideBackground)
                [_context.companionHandle requestAction:@"messageSelectionRequested" options:@{@"mid": @(_mid), @"groupedId": @(_message.groupedId), @"peerId": @(_authorPeerId)}];
            else
                [_context.companionHandle requestAction:@"messageSelectionRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
        }
        else if (linkCandidate != nil)
            [_context.companionHandle requestAction:@"openLinkRequested" options:@{@"url": linkCandidate, @"mid": @(_mid), @"peerId": @(_authorPeerId)}];
        else if (_replyHeaderModel && CGRectContainsPoint(_replyHeaderModel.frame, point))
            [_context.companionHandle requestAction:@"navigateToMessage" options:@{@"mid": @(_replyMessageId), @"sourceMid": @(_mid)}];
        else if (_viaUserModel != nil && CGRectContainsPoint(_viaUserModel.frame, point)) {
            [_context.companionHandle requestAction:@"useContextBot" options:@{@"uid": @(_viaUser.uid), @"username": _viaUser.userName == nil ? @"" : _viaUser.userName}];
        }
        else if (_forwardedHeaderModel && CGRectContainsPoint(_forwardedHeaderModel.frame, point)) {
            if (_viaUser != nil && [_forwardedHeaderModel linkAtPoint:CGPointMake(point.x - _forwardedHeaderModel.frame.origin.x, point.y - _forwardedHeaderModel.frame.origin.y) regionData:NULL]) {
                [_context.companionHandle requestAction:@"useContextBot" options:@{@"uid": @(_viaUser.uid), @"username": _viaUser.userName == nil ? @"" : _viaUser.userName}];
            } else if (_forwardedPeerId != 0) {
                if (TGPeerIdIsChannel(_forwardedPeerId)) {
                    [_context.companionHandle requestAction:@"peerAvatarTapped" options:@{@"peerId": @(_forwardedPeerId), @"messageId": @(_forwardedMessageId)}];
                } else {
                    [_context.companionHandle requestAction:@"userAvatarTapped" options:@{@"uid": @(_forwardedPeerId)}];
                }
            }
        }
    }
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
    if ([gestureRecognizer isKindOfClass:[UIPanGestureRecognizer class]])
        return [super gestureRecognizerShouldBegin:gestureRecognizer];
    
    UIView *imageView = ((TGMessageImageViewContainer *)[_imageModel boundView]).imageView;
    if (imageView != nil)
    {
        UIView *hitTestResult = [imageView hitTest:[gestureRecognizer locationInView:imageView] withEvent:nil];
        if ([hitTestResult isKindOfClass:[UIControl class]])
            return false;
        
        return true;
    }
    
    return false;
}

- (void)unsentButtonTapGesture:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateRecognized)
    {
        [_context.companionHandle requestAction:@"showUnsentMessageMenu" options:@{@"mid": @(_mid)}];
    }
}

- (void)messageImageViewActionButtonPressed:(TGMessageImageView *)messageImageView withAction:(TGMessageImageViewActionType)action
{
    if (messageImageView == ((TGMessageImageViewContainer *)[_imageModel boundView]).imageView)
    {
        if (action == TGMessageImageViewActionCancelDownload)
            [self cancelMediaDownload];
        else
            [self actionButtonPressed];
    }
}

- (void)actionButtonPressed
{
    if (_mediaIsAvailable || [self isStreamable])
    {
        if (![self instantPreviewGesture])
        {
            [self activateMedia:[self isInstant]];
        }
    }
    else
        [_context.companionHandle requestAction:@"mediaDownloadRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
}

- (void)activateMedia
{
    [self activateMedia:false];
}

- (void)activateMedia:(bool)instant
{
    if (_previewEnabled)
        [_context.companionHandle requestAction:@"openMediaRequested" options:@{@"mid": @(_mid), @"instant": @(instant), @"peerId": @(_authorPeerId)}];
}

- (void)deactivateMedia:(bool)instant
{
    [_context.companionHandle requestAction:@"closeMediaRequested" options:@{@"mid": @(_mid), @"instant": @(instant), @"peerId": @(_authorPeerId)}];
}

- (void)cancelMediaDownload
{
    [_context.companionHandle requestAction:@"mediaProgressCancelRequested" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
}

- (bool)gestureRecognizerShouldHandleLongTap:(TGDoubleTapGestureRecognizer *)recognizer
{
    if (recognizer == _boundDoubleTapRecognizer)
        return ![self instantPreviewGesture];
    
    return true;
}

- (void)gestureRecognizer:(TGDoubleTapGestureRecognizer *)recognizer didBeginAtPoint:(CGPoint)point
{
    if (recognizer == _boundBackgroundDoubleTapRecognizer)
        [self updateLinkSelection:point];
}

- (void)gestureRecognizerDidFail:(TGDoubleTapGestureRecognizer *)__unused recognizer
{
    [self clearLinkSelection];
}

- (int)gestureRecognizer:(TGDoubleTapGestureRecognizer *)recognizer shouldFailTap:(CGPoint)__unused point
{
    if (recognizer == _boundDoubleTapRecognizer)
        return [TGOnegramSettings boolForKey:TGOnegramSettingGeneralNewChats] ? 0 : 3;
    
    if (recognizer == _boundBackgroundDoubleTapRecognizer)
    {
        CGPoint convertedPoint = [recognizer locationInView:[_contentModel boundView]];
        if (([_textModel linkAtPoint:CGPointMake(convertedPoint.x - _textModel.frame.origin.x, convertedPoint.y - _textModel.frame.origin.y) regionData:NULL] != nil || (_replyHeaderModel && CGRectContainsPoint(_replyHeaderModel.frame, convertedPoint)) || (_forwardedHeaderModel && CGRectContainsPoint(_forwardedHeaderModel.frame, convertedPoint)) ||
             (_viaUserModel && CGRectContainsPoint(_viaUserModel.frame, convertedPoint))))
            return 3;
    }

    return 0;
}

- (void)doubleTapGestureRecognizerSingleTapped:(TGDoubleTapGestureRecognizer *)recognizer
{
    if (recognizer != _boundBackgroundDoubleTapRecognizer || ![TGOnegramSettings boolForKey:TGOnegramSettingGeneralNewChats] || [TGMessageContextMenu currentStyle] != TGMessageContextMenuStyleAndroid)
        return;
    CGPoint point = [recognizer locationInView:[_contentModel boundView]];
    if ([_textModel linkAtPoint:CGPointMake(point.x - _textModel.frame.origin.x, point.y - _textModel.frame.origin.y) regionData:NULL] != nil || (_replyHeaderModel && CGRectContainsPoint(_replyHeaderModel.frame, point)) || (_forwardedHeaderModel && CGRectContainsPoint(_forwardedHeaderModel.frame, point)) || (_viaUserModel && CGRectContainsPoint(_viaUserModel.frame, point)))
        return;
    if (_positionFlags != TGMessageGroupPositionNone && [self insideBackground:[recognizer locationInView:recognizer.view]])
        [_context.companionHandle requestAction:@"messageSingleTapped" options:@{@"mid": @(_mid), @"groupedId": @(_message.groupedId), @"peerId": @(_authorPeerId)}];
    else
        [_context.companionHandle requestAction:@"messageSingleTapped" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
}

- (bool)gestureRecognizerShouldLetScrollViewStealTouches:(TGDoubleTapGestureRecognizer *)__unused recognizer
{
    return true;
}

- (bool)gestureRecognizerShouldFailOnMove:(TGDoubleTapGestureRecognizer *)recognizer
{
    if (recognizer == _boundDoubleTapRecognizer)
        return ![self instantPreviewGesture];
        
    return true;
}

- (void)setCollapseFlags:(int)collapseFlags
{
    if (_collapseFlags != collapseFlags)
    {
        _collapseFlags = collapseFlags;
        if (!(collapseFlags & TGModernConversationItemCollapseBottom) && [_authorPeer isKindOfClass:[TGConversation class]]) {
            [_backgroundModel setPartialMode:false];
        } else {
            [_backgroundModel setPartialMode:collapseFlags & TGModernConversationItemCollapseBottom];
            [_backgroundModel setMergedTop:collapseFlags & TGModernConversationItemCollapseTop];
        }
    }
}

- (bool)hasMainPosition
{
    return (_positionFlags & TGMessageGroupPositionLeft && _positionFlags & TGMessageGroupPositionTop);
}

- (void)setPositionFlags:(int)positionFlags
{
    int previousFlags = _positionFlags;
    if (_positionFlags != positionFlags)
    {
        _positionFlags = positionFlags;
        
        bool trailingCorner = (positionFlags & TGMessageGroupPositionBottom && positionFlags & TGMessageGroupPositionRight);
        bool captionedGroup = [self groupShowsCaptionBelowMedia];
        _imageModel.timestampHidden = (positionFlags != TGMessageGroupPositionNone && !trailingCorner) || captionedGroup || _backgroundModel != nil || [self hidesMessageInfo];
        
        _editingCheckButtonGrowTransition = positionFlags != TGMessageGroupPositionNone;
        [_imageModel setTimestampUnlimitedWidth:(positionFlags & TGMessageGroupPositionBottom && positionFlags & TGMessageGroupPositionRight)];
        
        bool isMainModel = [self hasMainPosition];
        _avatarModel.hidden = (positionFlags != TGMessageGroupPositionNone && !isMainModel);
        _actionButtonModel.hidden = _message.local || (positionFlags != TGMessageGroupPositionNone && !isMainModel);
        _unsentButtonModel.hidden = !(_positionFlags == TGMessageGroupPositionNone || (_positionFlags & TGMessageGroupPositionTop && _positionFlags & TGMessageGroupPositionLeft));
        
        bool hadNoPosition = previousFlags == TGMessageGroupPositionNone || previousFlags == TGMessageGroupPositionUnknown;
        bool switchingToNoPosition = positionFlags == TGMessageGroupPositionNone;
        bool changingPosition = (previousFlags != TGMessageGroupPositionNone && positionFlags != TGMessageGroupPositionNone);
        if (hadNoPosition || switchingToNoPosition || changingPosition)
        {
            TGModernViewStorage *viewStorage = [[TGModernViewStorage alloc] init];
            UIView *container = _imageModel.boundView.superview;
            [self unbindView:viewStorage];
            
            bool hadContentModel = _contentModel;
            [self setupContentModel:viewStorage];
            if (_contentModel != nil)
            {
                [_contentModel setNeedsSubmodelContentsUpdate];
                if (!hadContentModel || (previousFlags != TGMessageGroupPositionNone && _positionFlags == TGMessageGroupPositionNone))
                    _skipContentModelAnimation = true;
            }
            if (container != nil)
                [self bindViewToContainer:container viewStorage:viewStorage];
        }
    }
    
    [_imageModel setOverlayDiameter:positionFlags != TGMessageGroupPositionNone ? 32.0f : 50.0f];
}

- (void)setGroupedLayout:(TGMessageGroupedLayout *)groupedLayout
{
    _groupedLayout = groupedLayout;
    
    TGMessageGroupPositionFlags position = [groupedLayout positionForMessageId:_message.mid];
    bool leadsGroup = groupedLayout == nil || ((position & TGMessageGroupPositionTop) && (position & TGMessageGroupPositionLeft));
    NSString *displayCaption = nil;
    NSArray *displayTextCheckingResults = nil;
    NSArray *displayCustomEmojiEntities = nil;
    NSString *groupReactionSummary = nil;
    NSString *groupChosenReaction = nil;
    if (groupedLayout == nil)
    {
        displayCaption = _sourceCaption;
        displayTextCheckingResults = _sourceTextCheckingResults;
        displayCustomEmojiEntities = _sourceCustomEmojiEntities;
        groupReactionSummary = [TGMessageReactionsModel summaryForMessage:_message];
        groupChosenReaction = [TGMessageReactionsModel chosenReactionForMessage:_message];
    }
    else if (leadsGroup)
    {
        displayCaption = groupedLayout.groupCaption;
        displayTextCheckingResults = groupedLayout.groupCaptionLinks;
        displayCustomEmojiEntities = groupedLayout.groupCaptionCustomEmoji;
        groupReactionSummary = groupedLayout.groupReactionText;
        groupChosenReaction = groupedLayout.groupChosenReaction;
    }
    bool textChanged = !TGObjectCompare(_textCheckingResults, displayTextCheckingResults) || !TGObjectCompare(_customEmojiEntities, displayCustomEmojiEntities);
    bool captionAboveMedia = groupedLayout != nil ? groupedLayout.captionAboveMedia : _message.captionAboveMedia;
    bool captionChanged = textChanged || !TGStringCompare(_caption, displayCaption) || captionAboveMedia != _captionAboveMedia;
    _captionAboveMedia = captionAboveMedia;
    _caption = [displayCaption copy];
    _textCheckingResults = [displayTextCheckingResults copy];
    _customEmojiEntities = [displayCustomEmojiEntities copy];
    _reactionsModel.messageId = groupedLayout.leadMessageId != 0 ? groupedLayout.leadMessageId : _mid;
    [_reactionsModel updateWithSummary:groupReactionSummary chosenReaction:groupChosenReaction parent:self viewStorage:nil container:[_imageModel boundView].superview];

    bool deletedMarkShown = [self showsDeletedMark];
    if (deletedMarkShown != _deletedMarkShown)
    {
        _deletedMarkShown = deletedMarkShown;
        [self refreshDeletedMark];
    }

    bool positionSettled = leadsGroup && _positionFlags == position;
    if (positionSettled && position != TGMessageGroupPositionUnknown && captionChanged)
        [self og_compat_rebuildContentModelUnbindingWithoutContainer:true];

    if (positionSettled && _contentModel != nil)
    {
        if (self.frame.size.width > FLT_EPSILON)
            [self layoutForContainerSize:CGSizeMake(self.frame.size.width, 0.0f)];
    }
}

- (CGSize)contentSizeForContainerSize:(CGSize)containerSize needsContentsUpdate:(bool *)needsContentsUpdate infoWidth:(CGFloat)infoWidth {
    int layoutFlags = TGReusableLabelLayoutMultiline | TGReusableLabelLayoutHighlightLinks;
    
    if (_context.commandsEnabled || _isBot)
        layoutFlags |= TGReusableLabelLayoutHighlightCommands;
    if (!_spoilersRevealed)
        layoutFlags |= TGReusableLabelLayoutCoverSpoilers;
    
    if (_textModel != nil && [TGPresentation messagesStyle])
        _textModel.additionalLineSpacing = [TGMessagesStyle textAdditionalLineSpacingForFont:_textModel.font];
    
    CGFloat textTrailingWidth = _webPageFooterModel == nil ? infoWidth : 0.0f;
    bool updateContents = [_textModel layoutNeedsUpdatingForContainerSize:containerSize additionalTrailingWidth:textTrailingWidth layoutFlags:layoutFlags];
    _textModel.layoutFlags = layoutFlags;
    _textModel.additionalTrailingWidth = textTrailingWidth;
    if (updateContents)
        [_textModel layoutForContainerSize:containerSize];
    
    if (needsContentsUpdate != NULL && updateContents)
       *needsContentsUpdate = true;
    
    CGSize size = _textModel.frame.size;
    
    if (_webPageFooterModel != nil) {
        bool webpageNeedsContentsUpdate = false;
        CGSize webpageSize = [_webPageFooterModel contentSizeForContainerSize:containerSize contentSize:containerSize infoWidth:infoWidth needsContentsUpdate:&webpageNeedsContentsUpdate];
        if (needsContentsUpdate != NULL && webpageNeedsContentsUpdate)
            *needsContentsUpdate = true;
        size.height += webpageSize.height;
        if (_caption.length == 0) {
            size.height -= 19.0f;
        }
    }
    
    return size;
}

- (bool)showsForwardHeader
{
    return _forwardPeer != nil && (!_context.isSavedMessages || [_forwardPeer isKindOfClass:[NSString class]] || [TGStoryMediaAttachment storyInMediaAttachments:_message.mediaAttachments] != nil);
}

- (bool)hasHeader
{
    if ([self _isSecondaryGroupedModel])
        return _groupedLayout.headerVisible;
    return (_positionFlags == TGMessageGroupPositionNone && (_replyHeaderModel != nil || _forwardedHeaderModel)) || (_positionFlags != TGMessageGroupPositionNone && (_replyHeader != nil || [self showsForwardHeader] || [self _showsFeedAuthor]));
}

- (void)layoutForContainerSize:(CGSize)containerSize
{
    if (_positionFlags != TGMessageGroupPositionUnknown && (_backgroundModel != nil) != [self _requiresContentModel])
    {
        [self og_compat_rebuildContentModelUnbindingWithoutContainer:false];
        [self updateImageUri:[self updatedImageUri]];
    }
    
    if ([self usesMessagesMediaShape])
    {
        [self layoutMessagesMediaForContainerSize:containerSize];
        return;
    }
    
    if (_imageUsesCutout)
    {
        _imageUsesCutout = false;
        [_imageModel setCutoutImage:nil frame:CGRectZero];
        [_imageModel setTimestampOffset:CGPointZero];
        _imageModel.additionalDataOffset = CGPointZero;
        [self refreshImageUri];
    }

    bool isPost = _authorPeer != nil && [_authorPeer isKindOfClass:[TGConversation class]];
    bool classicChrome = [TGPresentation classicThemeStyle];
    
    TGMessageViewModelLayoutConstants const *layoutConstants = TGGetMessageViewModelLayoutConstants();
    
    CGFloat topSpacing = (_collapseFlags & TGModernConversationItemCollapseTop) ? layoutConstants->topInsetCollapsed : layoutConstants->topInset;
    CGFloat bottomSpacing = (_collapseFlags & TGModernConversationItemCollapseBottom) ? layoutConstants->bottomInsetCollapsed : layoutConstants->bottomInset;
    bool mediaReactions = [self _mediaReactionsInBubble] && _backgroundModel != nil;
    
    if (isPost) {
        topSpacing = layoutConstants->topPostInset;
        bottomSpacing = layoutConstants->bottomPostInset;
    }
    
    bool messagesStyle = [TGPresentation messagesStyle];
    bool hidesMessageInfo = [self hidesMessageInfo];
    CGFloat senderNameHeight = [self senderNameHeight];
    UIEdgeInsets messagesMediaInsets = messagesStyle ? [TGMessagesStyle bubbleMediaInsetsOutgoing:!_incomingAppearance] : UIEdgeInsetsZero;
    CGFloat bubbleLeadingInset = messagesStyle ? messagesMediaInsets.left : (_incomingAppearance ? 7.0f : 2.0f);
    CGFloat bubbleHorizontalInsets = messagesStyle ? messagesMediaInsets.left + messagesMediaInsets.right : 9.0f;
    topSpacing += senderNameHeight;
    
    CGSize headerSize = CGSizeZero;
    if ([TGPresentation classicTelegramStyle] && _backgroundModel == nil)
    {
        topSpacing += 2.0f;
        bottomSpacing += 2.0f;
    }
    
    CGSize contentSize = _imageModel.frame.size;
    _ogWidePostWidth = 0.0f;
    if (isPost && _incomingAppearance && !_editing && self.groupedLayout == nil && [TGOnegramSettings boolForKey:TGOnegramSettingMessagesWidePosts])
        _ogWidePostWidth = MAX(0.0f, CGFloor(containerSize.width - layoutConstants->leftImageInset - layoutConstants->rightImageInset - (_hasAvatar ? TGMessageAvatarOffset() : 0.0f) - 4.0f));
    if (self.groupedLayout != nil)
        contentSize = [self.groupedLayout dimensions];
    else
    {
        contentSize = _originalImageSize;
        bool classicPhoneLayout = [[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad && classicChrome && _ogWidePostWidth <= FLT_EPSILON;
        if (!classicPhoneLayout)
            contentSize = [self _captionFittedMediaSize:contentSize];
        else
        {
            CGFloat widthShare = (_caption.length != 0 || _webPageFooterModel != nil) ? 0.70f : 0.50f;
            CGFloat targetMediaWidth = floorf(containerSize.width * widthShare);
            if (_telegramInfoModel != nil)
                targetMediaWidth = MIN(targetMediaWidth, CGFloor(containerSize.width - layoutConstants->leftImageInset - layoutConstants->rightImageInset - (_hasAvatar ? TGMessageAvatarOffset() : 0.0f) - [_telegramInfoModel reservedWidth] - 6.0f));
            if (fabs(contentSize.width - targetMediaWidth) > FLT_EPSILON && contentSize.width > FLT_EPSILON)
                contentSize = CGSizeMake(targetMediaWidth, ceilf(contentSize.height * (targetMediaWidth / contentSize.width)));
        }
    }
    
    bool updated = fabs(_imageModel.frame.size.width - contentSize.width) > FLT_EPSILON || fabs(_imageModel.frame.size.height - contentSize.height) > FLT_EPSILON;
    bool hasHeader = [self hasHeader];
    bool hasCaption = [self showsCaptionBelowMedia];
    bool captionAbove = _textModel != nil && [self showsCaptionAboveMedia];
    bool updateContent = false;
    
    if (hasHeader || hasCaption || captionAbove || _authorNameModel != nil || _viaUserModel != nil || _webPageFooterModel != nil)
    {
        topSpacing += 3.0f - TGScreenPixel;
        bottomSpacing += 6.0f;
        
        if (_authorNameModel != nil)
        {
            CGFloat maxWidth = contentSize.width - 11.0f;
            CGFloat maxNameWidth = _viaUserModel == nil ? maxWidth : (maxWidth - 40.0f);
            
            if (_authorNameModel.frame.size.width < FLT_EPSILON || updated) {
                [_authorNameModel layoutForContainerSize:CGSizeMake(maxNameWidth, 0.0f)];
            }
            
            CGRect authorNameFrame = _authorNameModel.frame;
            authorNameFrame.origin = CGPointMake(3.0f, 1.0f + TGScreenPixel);
            _authorNameModel.frame = authorNameFrame;
            
            headerSize = CGSizeMake(_authorNameModel.frame.size.width, _authorNameModel.frame.size.height + 1.0f);
            
            if (_viaUserModel != nil) {
                [_viaUserModel layoutForContainerSize:CGSizeMake(maxWidth - _authorNameModel.frame.size.width, 0.0f)];
                CGRect viaUserFrame = _viaUserModel.frame;
                viaUserFrame.origin = CGPointMake(CGRectGetMaxX(_authorNameModel.frame) + 4.0f, 1.0f + TGScreenPixel);
                _viaUserModel.frame = viaUserFrame;
                
                headerSize.width += viaUserFrame.size.width + 4.0f;
            }
            
            if (_replyHeaderModel == nil && _forwardedHeaderModel == nil && !captionAbove) {
                if (_caption.length > 0 || _webPageFooterModel != nil) {
                    headerSize.height += 7.0f;
                } else {
                    headerSize.height += 4.0f;
                }
            }
            
            if (_adminModel != nil) {
                [_adminModel layoutForContainerSize:CGSizeMake(maxWidth - _authorNameModel.frame.size.width - _viaUserModel.frame.size.width, CGFLOAT_MAX)];
                [_adminContentModel setNeedsSubmodelContentsUpdate];
            }
        } else if (_viaUserModel != nil) {
            [_viaUserModel layoutForContainerSize:CGSizeMake(320.0f - 80.0f - (_hasAvatar ? TGMessageAvatarOffset() : 0.0f), 0.0f)];
            
            CGRect viaUserFrame = _viaUserModel.frame;
            viaUserFrame.origin = CGPointMake(1.0f, 1.0f + TGScreenPixel);
            _viaUserModel.frame = viaUserFrame;
            
            headerSize = CGSizeMake(_viaUserModel.frame.size.width, _viaUserModel.frame.size.height + 1.0f);
            
            if (_replyHeaderModel == nil && _forwardedHeaderModel == nil && !captionAbove) {
                if (_caption.length > 0 || _webPageFooterModel != nil) {
                    headerSize.height += 7.0f;
                } else {
                    headerSize.height += 4.0f;
                }
            }
        }
        
        if (_forwardedHeaderModel != nil)
        {
            if (_forwardedHeaderModel.frame.size.width < FLT_EPSILON || updated)
                [_forwardedHeaderModel layoutForContainerSize:CGSizeMake(contentSize.width - 11.0f, 0.0f)];
            
            CGRect forwardedHeaderFrame = _forwardedHeaderModel.frame;
            forwardedHeaderFrame.origin = CGPointMake(4.0f - TGScreenPixel, (_authorNameModel != nil ? 2.0f : 2.0f) + headerSize.height);
            _forwardedHeaderModel.frame = forwardedHeaderFrame;
            
            headerSize.height += forwardedHeaderFrame.size.height + 6;
            headerSize.width = MAX(headerSize.width, forwardedHeaderFrame.size.width + 4.0f);
        }
        
        if (_replyHeaderModel != nil)
        {
            if (_replyHeaderModel.frame.size.width < FLT_EPSILON || updated)
                [_replyHeaderModel layoutForContainerSize:CGSizeMake(contentSize.width - 11.0f, 0.0f)];
            
            CGRect replyHeaderFrame = _replyHeaderModel.frame;
            replyHeaderFrame.origin = CGPointMake(4.0f - TGScreenPixel, headerSize.height + 1.0f);
            _replyHeaderModel.frame = replyHeaderFrame;
            
            headerSize.height += replyHeaderFrame.size.height + 6;
            headerSize.width = MAX(headerSize.width, replyHeaderFrame.size.width + 4.0f);
        }
    }
    
    CGFloat captionLeadingInset = TGMessageFontMetric(11.0f) + (_incomingAppearance ? 6.0f : 0.0f);
    CGFloat captionTrailingInset = TGMessageFontMetric(11.0f) + (_incomingAppearance ? 0.0f : 6.0f);
    if ([TGPresentation glossyMessagesStyle])
    {
        UIEdgeInsets captionInsets = [TGMessagesStyle bubbleTextInsetsOutgoing:!_incomingAppearance];
        captionLeadingInset = captionInsets.left;
        captionTrailingInset = captionInsets.right;
    }
    if (captionAbove)
    {
        bool alignedToHeader = headerSize.height > FLT_EPSILON || [TGPresentation brandedIOS6Style];
        CGFloat contentLeft = 3.0f + TGScreenPixel;
        CGFloat captionRight = contentSize.width - bubbleLeadingInset + bubbleHorizontalInsets - captionTrailingInset;
        CGFloat captionX = alignedToHeader ? 3.0f : captionLeadingInset - bubbleLeadingInset - contentLeft;
        CGSize captionSize = [self contentSizeForContainerSize:CGSizeMake(MAX(1.0f, captionRight - captionX - contentLeft), CGFLOAT_MAX) needsContentsUpdate:&updateContent infoWidth:0.0f];
        CGFloat ascentTop = headerSize.height > FLT_EPSILON ? headerSize.height + TGScreenPixel : TGMessageFontMetric(6.0f) - 2.0f;
        CGRect textFrame = _textModel.frame;
        textFrame.origin = CGPointMake(captionX, TGRetinaFloor(ascentTop - TGReusableLabelFirstBaselineOffset(_textModel.font) + CTFontGetAscent(_textModel.font)));
        _textModel.frame = textFrame;
        headerSize.height = TGRetinaFloor(textFrame.origin.y + _textModel.lastLineBaseline + CTFontGetDescent(_textModel.font) + TGMessageFontMetric(6.0f));
        headerSize.width = MAX(headerSize.width, captionX + captionSize.width);
    }
    
    CGFloat avatarOffset = 0.0f;
    if (_hasAvatar)
        avatarOffset = TGMessageAvatarOffset();
    
    CGFloat unsentOffset = 0.0f;
    if (!_incoming && _deliveryState == TGMessageDeliveryStateFailed)
        unsentOffset = TGMessageUnsentButtonOffset();
    
    CGRect imageFrame = _imageModel.frame;
    CGFloat leftOffset = _incomingAppearance ? (avatarOffset + layoutConstants->leftImageInset) : (containerSize.width - contentSize.width - layoutConstants->rightImageInset - unsentOffset);
    CGPoint layoutOrigin = CGPointMake(leftOffset, topSpacing + (isPost ? 2.0f : 0.0f));
    if (self.groupedLayout != nil)
    {
        if (!_editing && fabs(_replyPanOffset) > FLT_EPSILON)
            layoutOrigin.x += _replyPanOffset;
        
        CGRect inGroupFrame = [self.groupedLayout frameForMessageId:_message.mid];
        CGPoint mediaOrigin = layoutOrigin;
        if (![self hasMainPosition])
        {
            if (self.groupedLayout.hasMediaOrigin)
                mediaOrigin = CGPointMake(self.groupedLayout.mediaOrigin.x + (layoutOrigin.x - leftOffset), self.groupedLayout.mediaOrigin.y);
            else
                mediaOrigin = CGPointMake(layoutOrigin.x + _groupedMediaOffsetX, layoutOrigin.y + _groupedMediaOffsetY);
        }
        imageFrame = CGRectMake(mediaOrigin.x + inGroupFrame.origin.x, mediaOrigin.y + inGroupFrame.origin.y, inGroupFrame.size.width, inGroupFrame.size.height);
        
        TGMessageGroupPositionFlags visiblePosition = [self visiblePositionFlags];
        bool insideGroupBubble = [self _groupHasBubble];
        if (_imagePosition != visiblePosition || _imageInsideGroupBubble != insideGroupBubble || fabs(_imageSize.width - imageFrame.size.width) > FLT_EPSILON || fabs(_imageSize.height - imageFrame.size.height) > FLT_EPSILON)
        {
            _imageSize = imageFrame.size;
            _imagePosition = visiblePosition;
            _imageInsideGroupBubble = insideGroupBubble;
            [self updateImageUri:[self updatedImageUri]];
        }
        
        if (_incomingAppearance && _editing)
            imageFrame.origin.x += 42.0f;
        
        if ([self hasMainPosition])
        {
            if (hasHeader)
            {
                if (_incomingAppearance)
                    imageFrame.origin.x += 2.0f;
                else
                    imageFrame.origin.x -= 2.0f;
            }
            
            imageFrame.origin.y += headerSize.height;
        }
    }
    else
    {
        CGFloat imageOriginX = _incomingAppearance ? (avatarOffset + layoutConstants->leftImageInset) : (containerSize.width - contentSize.width - layoutConstants->rightImageInset - unsentOffset);
        CGFloat imageOriginY = topSpacing + (isPost ? 2.0f : 0.0f);
        imageFrame = CGRectMake(imageOriginX, imageOriginY, contentSize.width, contentSize.height);
        if (_incomingAppearance && _editing)
        {
            imageFrame.origin.x += 42.0f;
            
            if (_temporaryHighlightView != nil)
            {
                CGFloat inset = _backgroundModel == nil ? 1.0f : 0.0f;
                _temporaryHighlightView.frame = CGRectInset(imageFrame, inset, inset);
            }
        }
        
        if (!_editing && fabs(_replyPanOffset) > FLT_EPSILON)
            imageFrame.origin.x += _replyPanOffset;
        
        if (_authorNameModel != nil || _replyHeaderModel != nil || _forwardedHeaderModel || _caption.length > 0 || _viaUserModel != nil || _webPageFooterModel != nil)
        {
            if (_incomingAppearance)
                imageFrame.origin.x += 2.0f;
            else
                imageFrame.origin.x -= 2.0f;
            
            imageFrame.origin.y += headerSize.height;
        }
        
        if (_imagePosition != TGMessageGroupPositionNone || _imageSize.width > FLT_EPSILON)
        {
            _imageSize = CGSizeZero;
            _imagePosition = TGMessageGroupPositionNone;
            _imageInsideGroupBubble = false;
            [self updateImageUri:[self updatedImageUri]];
        }
        
        layoutOrigin = imageFrame.origin;
        contentSize = imageFrame.size;
    }

    CGRect mediaAnchorFrame = imageFrame;
    if (self.groupedLayout != nil)
    {
        CGRect memberFrame = [self.groupedLayout frameForMessageId:_message.mid];
        CGSize groupSize = self.groupedLayout.dimensions;
        mediaAnchorFrame = CGRectMake(imageFrame.origin.x - memberFrame.origin.x, imageFrame.origin.y - memberFrame.origin.y, groupSize.width, groupSize.height);
    }

    CGFloat classicBubbleWidthBonus = classicChrome ? 4.0f : 0.0f;
    CGFloat bubbleBottomPadding = (hasCaption && classicChrome) ? 4.0f : 0.0f;
    bool classicTelegramBubble = [TGPresentation classicTelegramStyle] && _backgroundModel != nil;
    CGFloat mediaBottomInset = 0.0f;
    if (messagesStyle && _backgroundModel != nil)
        mediaBottomInset = messagesMediaInsets.bottom - 2.0f;
    else if (classicTelegramBubble && !hasCaption && _webPageFooterModel == nil && !mediaReactions && (hasHeader || captionAbove || _viaUserModel != nil || _authorNameModel != nil) && !([self discussionCommentsFooterIntegratedInBubble] && [self discussionCommentsFooterHeight] > FLT_EPSILON))
        mediaBottomInset = 3.0f;
    bubbleBottomPadding += mediaBottomInset;
    CGRect presentedMediaFrame = imageFrame;
    if (classicTelegramBubble)
        presentedMediaFrame.origin.x += TGScreenPixelFloor(_incomingAppearance ? 2.5f : 1.5f);
    else if (classicChrome && (hasCaption || captionAbove) && self.groupedLayout == nil)
        presentedMediaFrame.origin.x += (_incomingAppearance ? 1.0f : -1.0f) * 2.0f * TGScreenPixel;
    
    if (!_animateNextLayout)
        _imageModel.frame = presentedMediaFrame;
    else
    {
        _animateNextLayout = false;
        [UIView animateWithDuration:0.2 delay:0.0 options:7 << 16 | UIViewAnimationOptionAllowAnimatedContent | UIViewAnimationOptionLayoutSubviews animations:^{
            _imageModel.frame = presentedMediaFrame;
        } completion:nil];
    }
    [self og_compat_layoutGloss];

    CGSize contentContainerSize = CGSizeMake(contentSize.width, 0.0f);
    bool standardCaptionLayout = hasCaption && ![TGPresentation brandedIOS6Style] && !mediaReactions && _webPageFooterModel == nil;
    CGFloat mediaContentBottom = CGRectGetMaxY(mediaAnchorFrame) - senderNameHeight;
    CGFloat captionLeft = mediaAnchorFrame.origin.x - bubbleLeadingInset + captionLeadingInset;
    CGFloat captionRight = mediaAnchorFrame.origin.x - bubbleLeadingInset + contentSize.width + bubbleHorizontalInsets + classicBubbleWidthBonus - captionTrailingInset;
    CTFontRef statusFont = standardCaptionLayout && !isPost && _messageViewsModel == nil ? [TGModernDateViewModel inlineDateFont] : [TGModernDateViewModel dateFont];
    bool statusFontUpdated = [_dateModel updateFont:statusFont];
    if ((messagesStyle || _telegramInfoModel != nil) && [self updateMessageInfoVisibility])
        statusFontUpdated = true;
    if ([_editedLabelModel updateFont:statusFont])
        statusFontUpdated = true;
    [_messageViewsModel sizeToFit];
    CGFloat captionStatusWidth = standardCaptionLayout && !_incomingAppearance && _deliveryState != TGMessageDeliveryStateFailed ? TGMessageFontMetric(20.0f) : 0.0f;
    
    bool hasSignature = false;
    if (_authorSignature.length != 0) {
        hasSignature = true;
        if (standardCaptionLayout && (_authorSignatureModel.font == NULL || !CFEqual(_authorSignatureModel.font, statusFont))) {
            _authorSignatureModel.font = statusFont;
            statusFontUpdated = true;
        }
        CGFloat signatureWidth = contentContainerSize.width - _messageViewsModel.frame.size.width - _editedLabelModel.frame.size.width - _dateModel.frame.size.width - 20.0f;
        if (standardCaptionLayout) {
            _authorSignatureModel.maxNumberOfLines = 1;
            signatureWidth = captionRight - captionLeft - _dateModel.frame.size.width - captionStatusWidth - TGMessageFontMetric(7.0f);
            if (_messageViewsModel != nil)
                signatureWidth -= _messageViewsModel.frame.size.width + TGMessageFontMetric(3.0f);
            if (_editedLabelModel != nil)
                signatureWidth -= _editedLabelModel.frame.size.width + TGMessageFontMetric(3.0f);
            signatureWidth = MAX(1.0f, signatureWidth);
            if ([_authorSignatureModel layoutNeedsUpdatingForContainerSize:CGSizeMake(signatureWidth, CGFLOAT_MAX)])
                statusFontUpdated = true;
        }
        [_authorSignatureModel layoutForContainerSize:CGSizeMake(signatureWidth, CGFLOAT_MAX)];
    } else {
        _authorSignatureModel.frame = CGRectZero;
    }
    
    CGSize textSize = CGSizeZero;
    CGFloat infoWidth = 0.0f;
    if (![TGPresentation brandedIOS6Style])
    {
        if (!_incoming) {
            if (_messageViews == nil) {
                infoWidth += 12.0f;
            } else {
                infoWidth += MAX(0.0f, 12.0f - _messageViewsModel.frame.size.width);
                if (!isPost) {
                    infoWidth += 12.0f;
                }
            }
        }
        infoWidth += _dateModel.frame.size.width + 10.0f;
    }
    if (_editedLabelModel != nil) {
        infoWidth += _editedLabelModel.frame.size.width + 4.0f;
    }
    
    if (hasSignature) {
        infoWidth += _authorSignatureModel.frame.size.width + 6.0f;
    }
    
    if (_messageViews != nil) {
        infoWidth += _messageViewsModel.frame.size.width + ([TGPresentation brandedIOS6Style] ? 6.0f : TGMessageFontMetric(3.0f));
    }
    bool materialCaptionLayout = standardCaptionLayout && [TGPresentation materialStyle] && !isPost && _messageViewsModel == nil;
    if (standardCaptionLayout) {
        infoWidth = _dateModel.frame.size.width + captionStatusWidth + TGMessageFontMetric(materialCaptionLayout ? 8.0f : 4.0f);
        if (_editedLabelModel != nil)
            infoWidth += _editedLabelModel.frame.size.width + TGMessageFontMetric(3.0f);
        if (hasSignature)
            infoWidth += _authorSignatureModel.frame.size.width + TGMessageFontMetric(3.0f);
        if (_messageViewsModel != nil)
            infoWidth += _messageViewsModel.frame.size.width + TGMessageFontMetric(3.0f);
    }
    if (hidesMessageInfo)
        infoWidth = 0.0f;
    if (hasCaption)
    {
        CGFloat captionWidth = standardCaptionLayout ? captionRight - captionLeft : mediaAnchorFrame.size.width - TGImageMessageCaptionHorizontalInset;
        textSize = [self contentSizeForContainerSize:CGSizeMake(captionWidth, containerSize.height) needsContentsUpdate:&updateContent infoWidth:mediaReactions ? 0.0f : infoWidth];
        textSize.height += 5.0;
        CGRect textFrame = _textModel.frame;
        textFrame.origin = CGPointMake(3.0f, mediaContentBottom - 3.0f + TGScreenPixel);
        
        if (_caption.length == 0 && _webPageFooterModel != nil) {
            textFrame.origin.y -= 19.0f;
        }
        
        if (isPost)
            textFrame.origin.y -= 2.0;
        if (standardCaptionLayout) {
            CGFloat contentOriginY = topSpacing + (isPost ? 2.0f : 0.0f);
            CGFloat firstBaselineOffset = TGReusableLabelFirstBaselineOffset(_textModel.font);
            textFrame.origin.x = captionLeft - imageFrame.origin.x - 3.0f - TGScreenPixel;
            textFrame.origin.y = TGRetinaFloor(CGRectGetMaxY(mediaAnchorFrame) + TGMessageFontMetric(6.0f) + TGScreenPixel - firstBaselineOffset + CTFontGetAscent(_textModel.font) - contentOriginY);
        }
        
        _textModel.frame = textFrame;
    }
    
    if (_webPageFooterModel != nil && _positionFlags == TGMessageGroupPositionNone) {
        bool bottomInset = false;
        [_webPageFooterModel layoutForContainerSize:contentContainerSize contentSize:contentContainerSize infoWidth:mediaReactions ? 0.0f : infoWidth needsContentUpdate:&updateContent bottomInset:&bottomInset];
        _webPageFooterModel.frame = CGRectMake(_textModel.frame.origin.x, _caption.length > 0 ? CGRectGetMaxY(_textModel.frame) : imageFrame.origin.y + imageFrame.size.height - senderNameHeight - 6.0f, _webPageFooterModel.frame.size.width, _webPageFooterModel.frame.size.height);
        
        if (!hasCaption)
            textSize.height += _webPageFooterModel.frame.size.height + 4.0f;
    }
    if (statusFontUpdated)
        updateContent = true;
    
    bool brandedIOS6Style = [TGPresentation brandedIOS6Style];
    CGFloat dateCapHeight = CGFloor((CGFloat)CTFontGetCapHeight(statusFont));
    CGFloat standardDateBaselineInset = 13.0f + (TGIsLocaleArabic() ? 1.0f : 0.0f);
    TGMessageReactionsLayout *mediaReactionsLayout = nil;
    bool mediaReactionsShareTimeRow = false;
    CGFloat mediaReactionsTop = 0.0f;
    CGFloat mediaReactionsDateShift = 0.0f;
    CGFloat mediaReactionsBottomSpace = 0.0f;
    CGFloat mediaReactionsAttachedHeight = 0.0f;
    if (mediaReactions)
    {
        TGMessageReactionsMetrics reactionsMetrics = TGMessageReactionsCurrentMetrics();
        mediaReactionsShareTimeRow = (hasCaption || _webPageFooterModel != nil) && _dateModel != nil && !hidesMessageInfo;
        CGFloat trailingWidth = 0.0f;
        if (mediaReactionsShareTimeRow)
        {
            trailingWidth = (_incomingAppearance ? 19.0f : 27.0f) + _dateModel.frame.size.width;
            if (_editedLabelModel != nil)
                trailingWidth += _editedLabelModel.frame.size.width + 4.0f;
            if (hasSignature)
                trailingWidth += _authorSignatureModel.frame.size.width + 6.0f;
            if (_messageViewsModel != nil)
                trailingWidth += _messageViewsModel.frame.size.width + (brandedIOS6Style ? 6.0f : TGMessageFontMetric(3.0f));

            CGFloat probeBubbleRight = mediaAnchorFrame.origin.x - bubbleLeadingInset + contentSize.width + bubbleHorizontalInsets + classicBubbleWidthBonus;
            CGFloat probeCountRight = 0.0f;
            if ([self brandedCommentsCountRight:&probeCountRight bubbleFrame:CGRectMake(0.0f, 0.0f, probeBubbleRight, 0.0f)])
            {
                CGFloat contentRight = imageFrame.origin.x + 3.0f + TGScreenPixel + contentSize.width + 1.0f;
                CGFloat defaultInfoRight = contentRight - (_incomingAppearance ? 19.0f : 8.0f) - TGScreenPixel;
                trailingWidth += MAX(0.0f, defaultInfoRight - probeCountRight);
            }
        }

        mediaReactionsLayout = [_reactionsModel layoutWithMaximumWidth:mediaAnchorFrame.size.width - TGImageMessageCaptionHorizontalInset trailingWidth:trailingWidth trailingHeight:mediaReactionsShareTimeRow ? _dateModel.frame.size.height : 0.0f];

        if (mediaReactionsShareTimeRow)
        {
            CGFloat contentHeight = mediaContentBottom + 1.0f + TGScreenPixel + textSize.height;
            CGFloat textBottom = hasCaption ? CGRectGetMaxY(_textModel.frame) : 0.0f;
            if (_webPageFooterModel != nil)
                textBottom = MAX(textBottom, CGRectGetMaxY(_webPageFooterModel.frame));
            CGFloat standardDateBottom = 24.0f + (TGIsLocaleArabic() ? 1.0f : 0.0f);
            CGFloat dateHeight = _dateModel.frame.size.height;
            CGFloat bottomSpace = brandedIOS6Style ? MAX(0.0f, standardDateBottom - dateHeight) : standardDateBaselineInset;
            mediaReactionsTop = textBottom + reactionsMetrics.topSpacing;
            CGFloat targetContentHeight = mediaReactionsTop + mediaReactionsLayout.size.height + bottomSpace;
            textSize.height += targetContentHeight - contentHeight;
            if (brandedIOS6Style)
                mediaReactionsDateShift = (mediaReactionsTop + mediaReactionsLayout.size.height - dateHeight) - (targetContentHeight - standardDateBottom);
            else
                mediaReactionsDateShift = TGRetinaFloor(mediaReactionsTop + CGRectGetMaxY(mediaReactionsLayout.trailingFrame)) - (targetContentHeight - standardDateBaselineInset);
        }
        else
        {
            CGFloat bubbleBottomInset = [TGPresentation brandedIOS6Style] ? [TGPresentation brandedIOS6BubbleImageInsetsOutgoing:!_incomingAppearance].bottom : layoutConstants->textBubblePaddingBottom;
            mediaReactionsBottomSpace = bubbleBottomInset + reactionsMetrics.topSpacing;
            mediaReactionsAttachedHeight = reactionsMetrics.topSpacing + mediaReactionsLayout.size.height + mediaReactionsBottomSpace;
            textSize.height += mediaReactionsAttachedHeight;
        }
    }
    
    CGFloat commentsFooterHeight = [self discussionCommentsFooterIntegratedInBubble] ? [self discussionCommentsFooterHeight] : 0.0f;
    CGRect backgroundFrame = CGRectMake(mediaAnchorFrame.origin.x - bubbleLeadingInset, topSpacing - 2.0f + (isPost ? 2.0f : 0.0f), contentSize.width + bubbleHorizontalInsets + classicBubbleWidthBonus, contentSize.height + 2.0f + topSpacing - senderNameHeight + headerSize.height + textSize.height + bubbleBottomPadding);
    if (commentsFooterHeight > FLT_EPSILON)
    {
        backgroundFrame.size.height += commentsFooterHeight;
    }
    if (standardCaptionLayout) {
        CGFloat contentOriginY = backgroundFrame.origin.y + 2.0f;
        CGFloat textBottom = _textModel.frame.origin.y + _textModel.lastLineBaseline + CTFontGetDescent(_textModel.font);
        CGFloat statusBottom = _textModel.frame.origin.y + _textModel.trailingBaseline + CTFontGetDescent(statusFont);
        CGFloat captionBottom = TGRetinaFloor(contentOriginY + MAX(textBottom, statusBottom) + TGMessageFontMetric(6.0f) - TGScreenPixel) + mediaBottomInset;
        CGFloat captionHeight = captionBottom - backgroundFrame.origin.y + commentsFooterHeight;
        textSize.height += captionHeight - backgroundFrame.size.height;
        backgroundFrame.size.height = captionHeight;
    }
    if (captionAbove) {
        CGFloat bubbleHeight = CGRectGetMaxY(mediaAnchorFrame) + 2.0f + mediaBottomInset + mediaReactionsAttachedHeight + commentsFooterHeight - backgroundFrame.origin.y;
        textSize.height += bubbleHeight - backgroundFrame.size.height;
        backgroundFrame.size.height = bubbleHeight;
    }
    _backgroundModel.frame = backgroundFrame;
    
    if (_textModel == nil && (hasHeader || _viaUserModel != nil || _authorNameModel != nil) && (self.groupedLayout == nil || [self hasMainPosition]))
    {
        CGRect imageFrame = _imageModel.frame;
        if (self.groupedLayout != nil)
        {
            CGRect inGroupFrame = [self.groupedLayout frameForMessageId:_message.mid];
            imageFrame.origin.y = CGRectGetMaxY(backgroundFrame) - commentsFooterHeight - mediaReactionsAttachedHeight - self.groupedLayout.dimensions.height + inGroupFrame.origin.y - 2 - mediaBottomInset;
        }
        else
        {
            imageFrame.origin.y = CGRectGetMaxY(backgroundFrame) - commentsFooterHeight - mediaReactionsAttachedHeight - _imageModel.frame.size.height - 2 - mediaBottomInset;
        }
        _imageModel.frame = imageFrame;
        presentedMediaFrame = imageFrame;
    }

    if (self.groupedLayout != nil && [self hasMainPosition])
    {
        CGRect inGroupFrame = [self.groupedLayout frameForMessageId:_message.mid];
        _groupedMediaOffsetX = _imageModel.frame.origin.x - layoutOrigin.x - inGroupFrame.origin.x;
        _groupedMediaOffsetY = _imageModel.frame.origin.y - layoutOrigin.y - inGroupFrame.origin.y;
        CGFloat replyPanShift = (!_editing && fabs(_replyPanOffset) > FLT_EPSILON) ? _replyPanOffset : 0.0f;
        CGFloat editingShift = (_incomingAppearance && _editing) ? 42.0f : 0.0f;
        self.groupedLayout.mediaOrigin = CGPointMake(_imageModel.frame.origin.x - inGroupFrame.origin.x - replyPanShift - editingShift, _imageModel.frame.origin.y - inGroupFrame.origin.y);
    }
    
    _imageOrigin = CGPointMake(_imageModel.frame.origin.x, _imageModel.frame.origin.y);
    if (_editing && _incomingAppearance)
        _imageOrigin.x -= 42.0f;
    
    if (_backgroundModel == nil) {
        if (_actionButtonModel != nil) {
            _actionButtonModel.frame = CGRectOffset(_actionButtonModel.bounds, layoutOrigin.x + contentSize.width + 7.0f, layoutOrigin.y + contentSize.height - 29.0f - 1.0f);
        }
    } else {
        if (_actionButtonModel != nil) {
            _actionButtonModel.frame = CGRectOffset(_actionButtonModel.bounds, CGRectGetMaxX(backgroundFrame) + 7.0f, CGRectGetMaxY(backgroundFrame) - 29.0f - 1.0f);
        }
    }
    
    CGRect contentModelFrame = CGRectMake(imageFrame.origin.x + 3.0f + TGScreenPixel, backgroundFrame.origin.y + 2.0f, 0, 0);
    if (captionAbove)
    {
        contentModelFrame.size = CGSizeMake(contentSize.width + 1.0f, headerSize.height);
        if (!CGSizeEqualToSize(_contentModel.frame.size, contentModelFrame.size))
            updateContent = true;
    }
    else if (hasCaption || self.groupedLayout == nil)
    {
        contentModelFrame.size = CGSizeMake(contentSize.width + 1.0f, mediaContentBottom + 1.0f + TGScreenPixel + textSize.height);
        if (standardCaptionLayout)
            contentModelFrame.size.height = CGRectGetMaxY(backgroundFrame) - commentsFooterHeight - contentModelFrame.origin.y;
    }
    else
    {
        contentModelFrame.size = headerSize;
        if ((_contentModel.frame.size.width - contentModelFrame.size.width) > FLT_EPSILON)
            [_contentModel setNeedsSubmodelContentsUpdate];
    }
    
    if (_skipContentModelAnimation)
    {
        _skipContentModelAnimation = false;
        [UIView performWithoutAnimation:^
        {
            _contentModel.frame = contentModelFrame;
        }];
    }
    else
    {
         _contentModel.frame = contentModelFrame;
    }
    _adminContentModel.frame = CGRectMake(_backgroundModel.frame.origin.x + _backgroundModel.frame.size.width - _adminModel.frame.size.width - 1.0f - 11.0f, _contentModel.frame.origin.y + 3.0f + TGScreenPixel, _adminModel.frame.size.width, _adminModel.frame.size.height);
    _adminModel.frame = CGRectMake(0.0f, 0.0f, _adminModel.frame.size.width, _adminModel.frame.size.height);
    
    CGFloat limit = _viaUserModel != nil ? _contentModel.frame.origin.x + CGRectGetMaxX(_viaUserModel.frame) + 10.0f : _contentModel.frame.origin.x + CGRectGetMaxX(_authorNameModel.frame) + 10.0f;
    if (_adminModel.frame.origin.x < limit)
        _adminModel.hidden = true;
    
    _instantPreviewTouchAreaModel.frame = imageFrame;
    
    CGFloat footerAdjustment = 0.0f;
    TGMaterialMessageStatusLayout materialStatus = {};
    if (materialCaptionLayout)
        materialStatus = TGMaterialMessageStatusLayoutMake(backgroundFrame, !_incomingAppearance, captionStatusWidth > FLT_EPSILON, _dateModel.frame.size, dateCapHeight, commentsFooterHeight + mediaBottomInset);
    if (hasCaption || _webPageFooterModel != nil)
    {
        CGFloat dateOffset = -3.0f + mediaReactionsDateShift;
        CGFloat dateY = brandedIOS6Style ? (_contentModel.frame.size.height - 21.0f - (TGIsLocaleArabic() ? 1.0f : 0.0f) + dateOffset) : (_contentModel.frame.size.height - standardDateBaselineInset + mediaReactionsDateShift - _dateModel.frame.size.height);
        CGFloat dateX = _contentModel.frame.size.width - (_incomingAppearance ? 12.0f : 20.0f) - _dateModel.frame.size.width - 7.0f - TGScreenPixel;
        if (standardCaptionLayout) {
            dateX = captionRight - _contentModel.frame.origin.x - captionStatusWidth - _dateModel.frame.size.width;
            dateY = TGRetinaFloor(_textModel.frame.origin.y + _textModel.trailingBaseline) - _dateModel.frame.size.height;
        }
        if (materialCaptionLayout) {
            dateX = materialStatus.dateOrigin.x - _contentModel.frame.origin.x;
            dateY = materialStatus.dateOrigin.y - _contentModel.frame.origin.y;
        }
        _dateModel.frame = CGRectMake(dateX, dateY, _dateModel.frame.size.width, _dateModel.frame.size.height);
        CGFloat dateBaselineY = CGRectGetMaxY(_dateModel.frame);
        CGFloat infoItemSpacing = brandedIOS6Style ? 4.0f : TGMessageFontMetric(3.0f);
        
        CGFloat brandedDateShiftX = 0.0f;
        if (brandedIOS6Style)
        {
            CGFloat brandedFooterTop = 0.0f;
            if ([self brandedCommentsFooterTop:&brandedFooterTop bubbleFrame:backgroundFrame])
            {
                CGFloat dateBottom = _contentModel.frame.origin.y + CGRectGetMaxY(_dateModel.frame);
                footerAdjustment = brandedFooterTop - [TGPresentation brandedIOS6ConversationAppearance].commentsTimeBottomSpacing - dateBottom;
                backgroundFrame.size.height -= footerAdjustment;
                _backgroundModel.frame = backgroundFrame;
            }
            
            CGFloat brandedCountRight = 0.0f;
            if ([self brandedCommentsCountRight:&brandedCountRight bubbleFrame:backgroundFrame])
            {
                CGRect dateFrame = _dateModel.frame;
                CGFloat infoRight = _incomingAppearance ? CGRectGetMaxX(dateFrame) : _contentModel.frame.size.width - 8.0f - TGScreenPixel;
                brandedDateShiftX = CGFloor(brandedCountRight - _contentModel.frame.origin.x - infoRight);
                dateFrame.origin.x += brandedDateShiftX;
                _dateModel.frame = dateFrame;
            }
        }
        
        _editedLabelModel.frame = CGRectMake(_dateModel.frame.origin.x - _editedLabelModel.frame.size.width - infoItemSpacing, dateBaselineY - _editedLabelModel.frame.size.height, _editedLabelModel.frame.size.width, _editedLabelModel.frame.size.height);
        
        CGFloat signatureSize = (hasSignature ? (_authorSignatureModel.frame.size.width + 8.0f) : 0.0f);
        
        if (_progressModel != nil) {
            if (materialCaptionLayout) {
                _progressModel.frame = CGRectMake(materialStatus.progressOrigin.x, materialStatus.progressOrigin.y, 15.0f, 15.0f);
            } else if (standardCaptionLayout && !_incomingAppearance) {
                CGFloat clockSize = TGMessageFontMetric(15.0f);
                _progressModel.frame = CGRectMake(captionRight - clockSize, _contentModel.frame.origin.y + dateBaselineY - CGRound((dateCapHeight + clockSize) / 2.0f), clockSize, clockSize);
            } else if (_incomingAppearance) {
                _progressModel.frame = CGRectMake(CGRectGetMaxX(_backgroundModel.frame) - _dateModel.frame.size.width - 29 - unsentOffset - TGScreenPixel - signatureSize, _contentModel.frame.origin.y + _contentModel.frame.size.height - 20 + 1.0f - TGScreenPixel + dateOffset, 15, 15);
            } else {
                _progressModel.frame = CGRectMake(containerSize.width - 28 - layoutConstants->rightInset - unsentOffset - TGScreenPixel - signatureSize, _contentModel.frame.origin.y + _contentModel.frame.size.height - 20 + 1.0f + dateOffset, 15, 15);
            }
        }
        
        if (_authorSignature.length != 0) {
            CGFloat minX = _dateModel.frame.origin.x;
            if (_editedLabelModel != nil) {
                minX = _editedLabelModel.frame.origin.x;
            }
            CGFloat signatureY = brandedIOS6Style ? (_dateModel.frame.origin.y - 1.0f) : (dateBaselineY - _authorSignatureModel.frame.size.height);
            if (standardCaptionLayout)
                signatureY = dateBaselineY - _authorSignatureModel.lastLineBaseline;
            _authorSignatureModel.frame = CGRectMake(minX - _authorSignatureModel.frame.size.width - (brandedIOS6Style ? 6.0f : infoItemSpacing), signatureY, _authorSignatureModel.frame.size.width, _authorSignatureModel.frame.size.height);
        } else {
            _authorSignatureModel.frame = CGRectZero;
        }
        
        if (_messageViewsModel != nil) {
            CGFloat minX = _dateModel.frame.origin.x;
            if (_editedLabelModel != nil) {
                minX = _editedLabelModel.frame.origin.x;
            }
            if (_authorSignature.length != 0) {
                minX = _authorSignatureModel.frame.origin.x;
            }
            CGFloat viewsY = dateBaselineY - _messageViewsModel.baselineOffset;
            CGFloat viewsSpacing = brandedIOS6Style ? 6.0f : TGMessageFontMetric(3.0f);
            _messageViewsModel.frame = CGRectMake(minX - _messageViewsModel.frame.size.width - viewsSpacing + _contentModel.frame.origin.x, viewsY + _contentModel.frame.origin.y, _messageViewsModel.frame.size.width, _messageViewsModel.frame.size.height);
        }
        
        CGPoint stateOffset = _contentModel.frame.origin;
        CGFloat checksY = brandedIOS6Style ? (_contentModel.frame.size.height - 17 + TGScreenPixel + dateOffset) : (dateBaselineY - CGRound((dateCapHeight + 11.0f) / 2.0f));
        if (_checkFirstModel != nil)
            _checkFirstModel.frame = CGRectMake((_checkFirstEmbeddedInContent ? 0.0f : stateOffset.x) + _contentModel.frame.size.width - 17 - 7.0f - TGScreenPixel + brandedDateShiftX, (_checkFirstEmbeddedInContent ? 0.0f : stateOffset.y) + checksY, 12, 11);
        
        if (_checkSecondModel != nil)
            _checkSecondModel.frame = CGRectMake((_checkSecondEmbeddedInContent ? 0.0f : stateOffset.x) + _contentModel.frame.size.width - 13 - 7.0f - TGScreenPixel + brandedDateShiftX, (_checkSecondEmbeddedInContent ? 0.0f : stateOffset.y) + checksY, 12, 11);
        if (standardCaptionLayout) {
            CGFloat checksRight = captionRight - _contentModel.frame.origin.x;
            if (_checkFirstModel != nil)
                _checkFirstModel.frame = CGRectMake((_checkFirstEmbeddedInContent ? 0.0f : stateOffset.x) + checksRight - 17.0f, (_checkFirstEmbeddedInContent ? 0.0f : stateOffset.y) + checksY, 12.0f, 11.0f);
            if (_checkSecondModel != nil)
                _checkSecondModel.frame = CGRectMake((_checkSecondEmbeddedInContent ? 0.0f : stateOffset.x) + checksRight - 13.0f, (_checkSecondEmbeddedInContent ? 0.0f : stateOffset.y) + checksY, 12.0f, 11.0f);
        }
        if (materialCaptionLayout) {
            CGPoint firstCheckOffset = _checkFirstEmbeddedInContent ? _contentModel.frame.origin : CGPointZero;
            CGPoint secondCheckOffset = _checkSecondEmbeddedInContent ? _contentModel.frame.origin : CGPointZero;
            _checkFirstModel.frame = CGRectMake(materialStatus.firstCheckOrigin.x - firstCheckOffset.x, materialStatus.firstCheckOrigin.y - firstCheckOffset.y, 12.0f, 11.0f);
            _checkSecondModel.frame = CGRectMake(materialStatus.secondCheckOrigin.x - secondCheckOffset.x, materialStatus.secondCheckOrigin.y - secondCheckOffset.y, 12.0f, 11.0f);
        }

        if (!brandedIOS6Style && mediaReactionsShareTimeRow && commentsFooterHeight > FLT_EPSILON)
        {
            CGFloat statusBottomInset = TGMessageFontMetric(3.0f) + layoutConstants->textBubbleTextOffsetTop + (CGFloat)CTFontGetDescent(statusFont);
            CGFloat statusBottom = _contentModel.frame.origin.y + dateBaselineY + statusBottomInset;
            CGFloat reactionsBottom = _contentModel.frame.origin.y + mediaReactionsTop + mediaReactionsLayout.size.height + TGMessageFontMetric(3.0f);
            CGFloat footerTop = CGFloor(CGRectGetMaxY(backgroundFrame) - commentsFooterHeight);
            CGFloat targetFooterTop = CGFloor(MAX(statusBottom, reactionsBottom));
            footerAdjustment = MAX(0.0f, footerTop - targetFooterTop);
            backgroundFrame.size.height -= footerAdjustment;
            _backgroundModel.frame = backgroundFrame;

            CGRect drawingFrame = _contentModel.frame;
            drawingFrame.size.height = MIN(drawingFrame.size.height, CGRectGetMaxY(backgroundFrame) - commentsFooterHeight - drawingFrame.origin.y);
            _contentModel.frame = drawingFrame;
        }
    }

    if (ABS(footerAdjustment) > FLT_EPSILON && _actionButtonModel != nil)
        _actionButtonModel.frame = CGRectOffset(_actionButtonModel.bounds, CGRectGetMaxX(backgroundFrame) + 7.0f, CGRectGetMaxY(backgroundFrame) - 29.0f - 1.0f);

    if (mediaReactionsLayout != nil)
    {
        CGFloat reactionsY = mediaReactionsShareTimeRow ? (_contentModel.frame.origin.y + mediaReactionsTop) : (CGRectGetMaxY(backgroundFrame) - commentsFooterHeight - mediaBottomInset - mediaReactionsBottomSpace - mediaReactionsLayout.size.height);
        [_reactionsModel applyLayout:mediaReactionsLayout origin:CGPointMake(_contentModel.frame.origin.x + 3.0f, reactionsY)];
        [_reactionsModel bringToFrontInContainer:[_imageModel boundView].superview];
    }
    else
        [_reactionsModel applyLayout:nil origin:CGPointZero];
    
    if (_unsentButtonModel != nil)
    {
        _unsentButtonModel.frame = CGRectMake(containerSize.width - _unsentButtonModel.frame.size.width - 9, contentSize.height + topSpacing + bottomSpacing + headerSize.height + textSize.height + bubbleBottomPadding + commentsFooterHeight - footerAdjustment - _unsentButtonModel.frame.size.height - ((_collapseFlags & TGModernConversationItemCollapseBottom) ? 5 : 6), _unsentButtonModel.frame.size.width, _unsentButtonModel.frame.size.height);
        _unsentButtonModel.frame = TGMessageUnsentButtonFrame(_unsentButtonModel.frame, [self fullContentFrame]);
    }
    
    CGFloat replyButtonsHeight = 0.0f;
    if (_replyButtonsModel != nil) {
        CGRect backgroundFrame = _imageModel.frame;
        CGFloat backgroundExtension = 10.0f;
        if (_backgroundModel != nil) {
            backgroundFrame = _backgroundModel.frame;
            backgroundExtension = 5.0f;
        }
        
        CGFloat replyButtonsAvailableWidth = _incomingAppearance ? (containerSize.width - 38.0f - backgroundFrame.origin.x) : (CGRectGetMaxX(backgroundFrame) - 38.0f);
        [_replyButtonsModel layoutForContainerSize:CGSizeMake(MAX(backgroundFrame.size.width + backgroundExtension, MIN([_replyButtonsModel minimumWidth], replyButtonsAvailableWidth)), containerSize.height)];
        
        _replyButtonsModel.frame = CGRectMake((_incomingAppearance ? backgroundFrame.origin.x : (CGRectGetMaxX(backgroundFrame) - _replyButtonsModel.frame.size.width)) + (_backgroundModel == nil ? (_incomingAppearance ? -5.0f : 5.0f) : 0.0f), CGRectGetMaxY(backgroundFrame), _replyButtonsModel.frame.size.width, _replyButtonsModel.frame.size.height);
        replyButtonsHeight = _replyButtonsModel.frame.size.height;
        self.avatarOffset = replyButtonsHeight;
    }
    else
    {
        self.avatarOffset = 7.0f;
    }
    
    CGRect frame = self.frame;
    frame.size = CGSizeMake(containerSize.width, contentSize.height + topSpacing + bottomSpacing + headerSize.height + textSize.height + bubbleBottomPadding + 1.0f + commentsFooterHeight - footerAdjustment + replyButtonsHeight);
    self.frame = frame;
    
    if (updateContent)
        [_contentModel setNeedsSubmodelContentsUpdate];
    [_contentModel updateSubmodelContentsIfNeeded];
    [_adminContentModel updateSubmodelContentsIfNeeded];
    
    [_effectBadgeModel layoutOverMediaFrame:_imageModel.frame aboveTimestamp:_dateModel == nil && _telegramInfoModel == nil];
    [self layoutTelegramInfoBesideFrame:_backgroundModel != nil ? _backgroundModel.frame : mediaAnchorFrame containerWidth:containerSize.width actionButtonModel:_actionButtonModel];
    
    [super layoutForContainerSize:containerSize];
}

- (void)refreshImageUri
{
    NSString *imageUri = [self updatedImageUri];
    if (imageUri != nil)
        [self updateImageUri:imageUri];
}

- (void)layoutMessagesMediaForContainerSize:(CGSize)containerSize
{
    TGMessageViewModelLayoutConstants const *layoutConstants = TGGetMessageViewModelLayoutConstants();
    bool isPost = [_authorPeer isKindOfClass:[TGConversation class]];
    bool outgoing = !_incomingAppearance;
    
    CGFloat topSpacing = (_collapseFlags & TGModernConversationItemCollapseTop) ? layoutConstants->topInsetCollapsed : layoutConstants->topInset;
    CGFloat bottomSpacing = (_collapseFlags & TGModernConversationItemCollapseBottom) ? layoutConstants->bottomInsetCollapsed : layoutConstants->bottomInset;
    if (isPost)
    {
        topSpacing = layoutConstants->topPostInset;
        bottomSpacing = layoutConstants->bottomPostInset;
    }
    topSpacing += [self senderNameHeight];
    
    CGFloat avatarOffset = _hasAvatar ? TGMessageAvatarOffset() : 0.0f;
    CGFloat unsentOffset = !_incoming && _deliveryState == TGMessageDeliveryStateFailed ? TGMessageUnsentButtonOffset() : 0.0f;
    CGFloat availableWidth = MAX(1.0f, containerSize.width - layoutConstants->leftInset - layoutConstants->rightInset - avatarOffset - unsentOffset);
    if (_actionButtonModel != nil)
        availableWidth = MAX(1.0f, availableWidth - _actionButtonModel.bounds.size.width - 7.0f);
    
    _ogWidePostWidth = 0.0f;
    if (isPost && _incomingAppearance && !_editing && _groupedLayout == nil && [TGOnegramSettings boolForKey:TGOnegramSettingMessagesWidePosts])
        _ogWidePostWidth = CGFloor(availableWidth);
    
    CGSize mediaSize = _groupedLayout != nil ? _groupedLayout.dimensions : [self _captionFittedMediaSize:_originalImageSize];
    CGPoint mediaOrigin = CGPointMake(outgoing ? (containerSize.width - layoutConstants->rightInset - unsentOffset - mediaSize.width) : (layoutConstants->leftInset + avatarOffset), topSpacing);
    CGFloat horizontalShift = _editing ? (_incomingAppearance ? 42.0f : 0.0f) : _replyPanOffset;
    CGFloat maximumBubbleWidth = MAX(mediaSize.width, MIN(availableWidth - (_editing && _incomingAppearance ? 42.0f : 0.0f), [TGMessagesStyle maximumBubbleWidthForContainerWidth:containerSize.width]));
    bool captionAbove = _backgroundModel != nil && [self showsCaptionAboveMedia];
    if (captionAbove)
    {
        [self layoutMessagesCaptionAtPoint:CGPointMake(mediaOrigin.x + horizontalShift, mediaOrigin.y) mediaWidth:mediaSize.width maximumWidth:maximumBubbleWidth aboveMedia:true];
        mediaOrigin.y = CGRectGetMaxY(_backgroundModel.frame) + [TGMessagesStyle mediaCaptionSpacing];
    }
    if (_groupedLayout != nil)
    {
        if ([self hasMainPosition])
        {
            _groupedMediaOffsetX = 0.0f;
            _groupedMediaOffsetY = 0.0f;
            _groupedLayout.mediaOrigin = mediaOrigin;
        }
        else if (_groupedLayout.hasMediaOrigin)
            mediaOrigin = _groupedLayout.mediaOrigin;
    }
    
    CGRect mediaFrame = CGRectMake(mediaOrigin.x + horizontalShift, mediaOrigin.y, mediaSize.width, mediaSize.height);
    CGRect memberFrame = CGRectMake(0.0f, 0.0f, mediaSize.width, mediaSize.height);
    if (_groupedLayout != nil)
        memberFrame = [_groupedLayout frameForMessageId:_message.mid];
    CGRect imageFrame = CGRectOffset(memberFrame, mediaFrame.origin.x, mediaFrame.origin.y);
    
    CGSize groupedImageSize = _groupedLayout != nil ? imageFrame.size : CGSizeZero;
    if (!_imageUsesCutout || !CGSizeEqualToSize(_imageSize, groupedImageSize))
    {
        _imageUsesCutout = true;
        _imageSize = groupedImageSize;
        _imagePosition = TGMessageGroupPositionNone;
        _imageInsideGroupBubble = false;
        [self refreshImageUri];
    }
    
    bool endsWithMedia = (_backgroundModel == nil && ![self _groupHasBubble]) || captionAbove || (_groupedLayout.groupCaption.length != 0 && _groupedLayout.captionAboveMedia);
    bool hasTail = !(_collapseFlags & TGModernConversationItemCollapseBottom) && endsWithMedia;
    UIImage *cutoutImage = [_context.presentation.images messagesMediaCutoutImageOutgoing:outgoing tail:hasTail];
    CGRect cutoutFrame = CGRectMake(-memberFrame.origin.x, -memberFrame.origin.y, mediaSize.width, mediaSize.height);
    TGMessageImageViewModel *imageModel = _imageModel;
    void (^applyImageFrame)(void) = ^
    {
        imageModel.frame = imageFrame;
        [imageModel setCutoutImage:cutoutImage frame:cutoutFrame];
    };
    if (_animateNextLayout)
    {
        _animateNextLayout = false;
        [UIView animateWithDuration:0.2 delay:0.0 options:7 << 16 | UIViewAnimationOptionAllowAnimatedContent | UIViewAnimationOptionLayoutSubviews animations:applyImageFrame completion:nil];
    }
    else
        applyImageFrame();
    
    CGFloat tailWidth = [TGMessagesStyle bubbleTailWidth];
    [_imageModel setTimestampOffset:CGPointMake(outgoing ? -tailWidth : 0.0f, 0.0f)];
    _imageModel.additionalDataOffset = CGPointMake(outgoing ? 0.0f : tailWidth, 0.0f);
    if ([self hidesMessageInfo])
        _imageModel.timestampHidden = true;
    else if (_positionFlags == TGMessageGroupPositionNone)
        _imageModel.timestampHidden = _dateModel != nil;
    
    _imageOrigin = imageFrame.origin;
    if (_editing && _incomingAppearance)
        _imageOrigin.x -= 42.0f;
    _instantPreviewTouchAreaModel.frame = imageFrame;
    
    CGRect contentFrame = mediaFrame;
    if (_backgroundModel != nil)
    {
        if (!captionAbove)
            [self layoutMessagesCaptionAtPoint:CGPointMake(mediaFrame.origin.x, CGRectGetMaxY(mediaFrame) + [TGMessagesStyle mediaCaptionSpacing]) mediaWidth:mediaSize.width maximumWidth:maximumBubbleWidth aboveMedia:false];
        contentFrame = CGRectUnion(mediaFrame, _backgroundModel.frame);
    }
    else
        [_reactionsModel applyLayout:nil origin:CGPointZero];
    
    if (_actionButtonModel != nil)
        _actionButtonModel.frame = CGRectOffset(_actionButtonModel.bounds, CGRectGetMaxX(contentFrame) + 7.0f, CGRectGetMaxY(contentFrame) - 29.0f - 1.0f);
    
    if (_unsentButtonModel != nil)
    {
        _unsentButtonModel.frame = CGRectMake(containerSize.width - _unsentButtonModel.frame.size.width - 9.0f, CGRectGetMaxY(contentFrame) + bottomSpacing - _unsentButtonModel.frame.size.height - ((_collapseFlags & TGModernConversationItemCollapseBottom) ? 5.0f : 6.0f), _unsentButtonModel.frame.size.width, _unsentButtonModel.frame.size.height);
        _unsentButtonModel.frame = TGMessageUnsentButtonFrame(_unsentButtonModel.frame, contentFrame);
    }
    
    CGFloat replyButtonsHeight = 0.0f;
    if (_replyButtonsModel != nil)
    {
        CGFloat replyButtonsAvailableWidth = _incomingAppearance ? (containerSize.width - 38.0f - contentFrame.origin.x) : (CGRectGetMaxX(contentFrame) - 38.0f);
        [_replyButtonsModel layoutForContainerSize:CGSizeMake(MAX(contentFrame.size.width, MIN([_replyButtonsModel minimumWidth], replyButtonsAvailableWidth)), containerSize.height)];
        CGSize replyButtonsSize = _replyButtonsModel.frame.size;
        _replyButtonsModel.frame = CGRectMake(outgoing ? (CGRectGetMaxX(contentFrame) - replyButtonsSize.width) : contentFrame.origin.x, CGRectGetMaxY(contentFrame), replyButtonsSize.width, replyButtonsSize.height);
        replyButtonsHeight = replyButtonsSize.height;
    }
    
    CGRect frame = self.frame;
    frame.size = CGSizeMake(containerSize.width, CGRectGetMaxY(contentFrame) + bottomSpacing + replyButtonsHeight);
    self.frame = frame;
    
    CGRect effectFrame = imageFrame;
    if (outgoing)
        effectFrame.size.width -= tailWidth;
    [_effectBadgeModel layoutOverMediaFrame:effectFrame aboveTimestamp:!_imageModel.timestampHidden];
    
    [super layoutForContainerSize:containerSize];
}

- (void)layoutMessagesCaptionAtPoint:(CGPoint)origin mediaWidth:(CGFloat)mediaWidth maximumWidth:(CGFloat)maximumWidth aboveMedia:(bool)aboveMedia
{
    bool outgoing = !_incomingAppearance;
    bool hasCaption = _textModel != nil && [self og_compat_showsCaption];
    bool showsInfo = _dateModel != nil && ![self hidesMessageInfo];
    UIEdgeInsets textInsets = [TGMessagesStyle bubbleTextInsetsOutgoing:outgoing];
    CGFloat contentWidth = MAX(1.0f, maximumWidth - textInsets.left - textInsets.right);
    CGFloat infoSpacing = TGMessageFontMetric(3.0f);
    CTFontRef infoFont = [TGModernDateViewModel dateFont];
    
    bool updateContent = [self updateMessageInfoVisibility];
    if ([_dateModel updateFont:infoFont])
        updateContent = true;
    if ([_editedLabelModel updateFont:infoFont])
        updateContent = true;
    [_messageViewsModel sizeToFit];
    
    CGFloat checksWidth = outgoing && _deliveryState != TGMessageDeliveryStateFailed ? TGMessageFontMetric(20.0f) : 0.0f;
    CGFloat infoWidth = 0.0f;
    if (showsInfo)
    {
        infoWidth = _dateModel.frame.size.width + checksWidth;
        if (_editedLabelModel != nil)
            infoWidth += _editedLabelModel.frame.size.width + infoSpacing;
        if (_messageViewsModel != nil)
            infoWidth += _messageViewsModel.frame.size.width + infoSpacing;
    }
    
    bool showsSignature = showsInfo && _authorSignature.length != 0 && _authorSignatureModel != nil;
    if (showsSignature)
    {
        if (_authorSignatureModel.font == NULL || !CFEqual(_authorSignatureModel.font, infoFont))
        {
            _authorSignatureModel.font = infoFont;
            updateContent = true;
        }
        _authorSignatureModel.maxNumberOfLines = 1;
        CGSize signatureContainerSize = CGSizeMake(MAX(1.0f, contentWidth - infoWidth - infoSpacing), CGFLOAT_MAX);
        if ([_authorSignatureModel layoutNeedsUpdatingForContainerSize:signatureContainerSize])
        {
            updateContent = true;
            [_authorSignatureModel layoutForContainerSize:signatureContainerSize];
        }
        infoWidth += _authorSignatureModel.frame.size.width + infoSpacing;
    }
    
    TGMessageReactionsMetrics reactionsMetrics = TGMessageReactionsCurrentMetrics();
    bool showsReactions = [self _mediaReactionsInBubble];
    CGSize textSize = CGSizeZero;
    CGFloat bubbleHeight = 0.0f;
    if (hasCaption)
    {
        CGFloat trailingWidth = showsInfo && !showsReactions ? infoWidth + TGMessageFontMetric(4.0f) : 0.0f;
        textSize = [self contentSizeForContainerSize:CGSizeMake(contentWidth, CGFLOAT_MAX) needsContentsUpdate:&updateContent infoWidth:trailingWidth];
        textSize.height = [TGMessagesStyle textBottomForLayoutHeight:textSize.height font:_textModel.font outgoing:outgoing];
        
        CGRect textFrame = _textModel.frame;
        textFrame.origin = CGPointMake(textInsets.left, [TGMessagesStyle textTopOffsetForFont:_textModel.font outgoing:outgoing]);
        _textModel.frame = textFrame;
        bubbleHeight = textSize.height + textInsets.bottom;
    }
    
    CGFloat reactionsTop = 0.0f;
    CGFloat reactionsTrailingWidth = showsInfo ? infoWidth : 0.0f;
    CGFloat reactionsTrailingHeight = showsInfo ? _dateModel.frame.size.height : 0.0f;
    TGMessageReactionsLayout *reactionsLayout = nil;
    if (showsReactions)
    {
        reactionsLayout = [_reactionsModel layoutWithMaximumWidth:contentWidth trailingWidth:reactionsTrailingWidth trailingHeight:reactionsTrailingHeight];
        reactionsTop = hasCaption ? CGCeil(textSize.height + (CGFloat)CTFontGetDescent(_textModel.font)) + reactionsMetrics.topSpacing : 8.0f;
        bubbleHeight = reactionsTop + reactionsLayout.size.height + 8.0f;
    }
    
    CGFloat commentsFooterHeight = [self discussionCommentsFooterIntegratedInBubble] ? [self discussionCommentsFooterHeight] : 0.0f;
    if (hasCaption || showsReactions)
        bubbleHeight = MAX([TGMessagesStyle minimumBubbleHeight], bubbleHeight);
    bubbleHeight = MAX([TGMessagesStyle minimumBubbleHeight], bubbleHeight + commentsFooterHeight);
    
    CGFloat reactionsWidth = reactionsLayout == nil ? 0.0f : reactionsLayout.size.width;
    CGFloat bubbleWidth = MAX(MAX(textSize.width, infoWidth), reactionsWidth) + textInsets.left + textInsets.right;
    if (commentsFooterHeight > FLT_EPSILON)
        bubbleWidth = MAX(bubbleWidth, MAX(mediaWidth, [self discussionCommentsFooterMinimumWidth]));
    bubbleWidth = CGCeil(MIN(maximumWidth, MAX([TGMessagesStyle minimumBubbleWidth], bubbleWidth)));
    if (showsReactions)
        reactionsLayout = [_reactionsModel layoutWithMaximumWidth:MAX(1.0f, bubbleWidth - textInsets.left - textInsets.right) trailingWidth:reactionsTrailingWidth trailingHeight:reactionsTrailingHeight];
    
    CGRect bubbleFrame = CGRectMake(outgoing ? (origin.x + mediaWidth - bubbleWidth) : origin.x, origin.y, bubbleWidth, bubbleHeight);
    [_backgroundModel setPartialMode:aboveMedia || (_collapseFlags & TGModernConversationItemCollapseBottom) != 0];
    _backgroundModel.frame = bubbleFrame;
    
    CGRect contentFrame = bubbleFrame;
    contentFrame.size.height = MAX(1.0f, contentFrame.size.height - commentsFooterHeight);
    if (!CGSizeEqualToSize(_contentModel.frame.size, contentFrame.size))
        updateContent = true;
    if (_skipContentModelAnimation)
    {
        _skipContentModelAnimation = false;
        [UIView performWithoutAnimation:^
        {
            _contentModel.frame = contentFrame;
        }];
    }
    else
        _contentModel.frame = contentFrame;
    
    if (showsInfo)
    {
        CGFloat infoRight = bubbleWidth - textInsets.right;
        CGFloat infoBaseline = reactionsLayout != nil ? TGRetinaFloor(reactionsTop + CGRectGetMinY(reactionsLayout.trailingFrame)) + _dateModel.frame.size.height : TGRetinaFloor(_textModel.frame.origin.y + _textModel.trailingBaseline);
        CGFloat capHeight = CGFloor((CGFloat)CTFontGetCapHeight(infoFont));
        CGFloat leadingX = infoRight - checksWidth - _dateModel.frame.size.width;
        _dateModel.frame = CGRectMake(leadingX, infoBaseline - _dateModel.frame.size.height, _dateModel.frame.size.width, _dateModel.frame.size.height);
        if (_editedLabelModel != nil)
        {
            leadingX -= _editedLabelModel.frame.size.width + infoSpacing;
            _editedLabelModel.frame = CGRectMake(leadingX, infoBaseline - _editedLabelModel.frame.size.height, _editedLabelModel.frame.size.width, _editedLabelModel.frame.size.height);
        }
        if (showsSignature)
        {
            leadingX -= _authorSignatureModel.frame.size.width + infoSpacing;
            _authorSignatureModel.frame = CGRectMake(leadingX, infoBaseline - _authorSignatureModel.lastLineBaseline, _authorSignatureModel.frame.size.width, _authorSignatureModel.frame.size.height);
        }
        if (_messageViewsModel != nil)
        {
            leadingX -= _messageViewsModel.frame.size.width + infoSpacing;
            _messageViewsModel.frame = CGRectMake(contentFrame.origin.x + leadingX, contentFrame.origin.y + infoBaseline - _messageViewsModel.baselineOffset, _messageViewsModel.frame.size.width, _messageViewsModel.frame.size.height);
        }
        if (_progressModel != nil)
        {
            CGFloat clockSize = TGMessageFontMetric(15.0f);
            _progressModel.frame = CGRectMake(contentFrame.origin.x + infoRight - clockSize, contentFrame.origin.y + infoBaseline - CGRound((capHeight + clockSize) / 2.0f), clockSize, clockSize);
        }
        CGFloat checksY = infoBaseline - CGRound((capHeight + 11.0f) / 2.0f);
        CGPoint firstCheckOffset = _checkFirstEmbeddedInContent ? CGPointZero : contentFrame.origin;
        CGPoint secondCheckOffset = _checkSecondEmbeddedInContent ? CGPointZero : contentFrame.origin;
        _checkFirstModel.frame = CGRectMake(firstCheckOffset.x + infoRight - 17.0f, firstCheckOffset.y + checksY, 12.0f, 11.0f);
        _checkSecondModel.frame = CGRectMake(secondCheckOffset.x + infoRight - 13.0f, secondCheckOffset.y + checksY, 12.0f, 11.0f);
    }
    
    [_reactionsModel applyLayout:reactionsLayout origin:CGPointMake(contentFrame.origin.x + textInsets.left, contentFrame.origin.y + reactionsTop)];
    if (reactionsLayout != nil)
        [_reactionsModel bringToFrontInContainer:[_imageModel boundView].superview];
    
    if (updateContent)
        [_contentModel setNeedsSubmodelContentsUpdate];
    [_contentModel updateSubmodelContentsIfNeeded];
}

- (CGRect)editingCheckButtonFrame
{
    if (_positionFlags == TGMessageGroupPositionNone)
        return [super editingCheckButtonFrame];
    
    return CGRectMake(_imageOrigin.x + _imageModel.frame.size.width - 30.0f - 5.0f + (_incomingAppearance ? 42.0f : 0.0f), _imageOrigin.y + 5.0f, 30.0f, 30.0f);
}

- (CGRect)editingCheckAreaFrame
{
    if (_positionFlags == TGMessageGroupPositionNone)
        return [super editingCheckButtonFrame];
    
    return CGRectOffset(_imageModel.frame, _incomingAppearance ? 42.0f : 0.0f, 0.0f);
}

- (int)visibleOverlayActionType
{
    return [self isMediaCoveredBySpoiler] ? TGMessageImageViewOverlayNone : [self defaultOverlayActionType];
}

- (int)defaultOverlayActionType
{
    if (!_isSecret)
        return TGMessageImageViewOverlayNone;
    if (_isMessageViewed)
        return TGMessageImageViewOverlaySecretViewed;
    return TGMessageLifetimeIsViewOnce(_messageLifetime) ? TGMessageImageViewOverlaySecretViewOnce : TGMessageImageViewOverlaySecret;
}

- (void)refreshMetrics
{
    if (_textModel != nil)
    {
        [_textModel setFont:textFontForSize(TGGetMessageViewModelLayoutConstants()->textFontSize)];
        if (_customEmojiEntities.count != 0)
            [self updateCaptionCustomEmojiAttributes];
    }
}

- (void)clearLinkSelection
{
    for (UIView *linkView in _currentLinkSelectionViews)
    {
        [linkView removeFromSuperview];
    }
    _currentLinkSelectionViews = nil;
}

- (void)updateLinkSelection:(CGPoint)point
{
    if ([_contentModel boundView] != nil)
    {
        [self clearLinkSelection];
        
        CGPoint offset = CGPointMake(_contentModel.frame.origin.x - _backgroundModel.frame.origin.x, _contentModel.frame.origin.y - _backgroundModel.frame.origin.y);
        
        NSArray *regionData = nil;
        NSString *link = [_textModel linkAtPoint:CGPointMake(point.x - _textModel.frame.origin.x - offset.x, point.y - _textModel.frame.origin.y - offset.y) regionData:&regionData];
        
        CGPoint regionOffset = CGPointZero;
        
        if (link != nil)
        {
            CGRect topRegion = regionData.count > 0 ? [regionData[0] CGRectValue] : CGRectZero;
            CGRect middleRegion = regionData.count > 1 ? [regionData[1] CGRectValue] : CGRectZero;
            CGRect bottomRegion = regionData.count > 2 ? [regionData[2] CGRectValue] : CGRectZero;
            
            topRegion.origin = CGPointMake(topRegion.origin.x + regionOffset.x, topRegion.origin.y + regionOffset.y);
            middleRegion.origin = CGPointMake(middleRegion.origin.x + regionOffset.x, middleRegion.origin.y + regionOffset.y);
            bottomRegion.origin = CGPointMake(bottomRegion.origin.x + regionOffset.x, bottomRegion.origin.y + regionOffset.y);
            
            UIImageView *topView = nil;
            UIImageView *middleView = nil;
            UIImageView *bottomView = nil;
            
            UIImageView *topCornerLeft = nil;
            UIImageView *topCornerRight = nil;
            UIImageView *bottomCornerLeft = nil;
            UIImageView *bottomCornerRight = nil;
            
            NSMutableArray *linkHighlightedViews = [[NSMutableArray alloc] init];
            
            topView = [[UIImageView alloc] init];
            middleView = [[UIImageView alloc] init];
            bottomView = [[UIImageView alloc] init];
            
            topCornerLeft = [[UIImageView alloc] init];
            topCornerRight = [[UIImageView alloc] init];
            bottomCornerLeft = [[UIImageView alloc] init];
            bottomCornerRight = [[UIImageView alloc] init];
            
            if (topRegion.size.height != 0)
            {
                topView.hidden = false;
                topView.frame = topRegion;
                if (middleRegion.size.height == 0 && bottomRegion.size.height == 0)
                    topView.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull];
                else
                    topView.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull];
            }
            else
            {
                topView.hidden = true;
                topView.frame = CGRectZero;
            }
            
            if (middleRegion.size.height != 0)
            {
                middleView.hidden = false;
                middleView.frame = middleRegion;
                if (bottomRegion.size.height == 0)
                    middleView.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull];
                else
                    middleView.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull];
            }
            else
            {
                middleView.hidden = true;
                middleView.frame = CGRectZero;
            }
            
            if (bottomRegion.size.height != 0)
            {
                bottomView.hidden = false;
                bottomView.frame = bottomRegion;
                bottomView.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull];
            }
            else
            {
                bottomView.hidden = true;
                bottomView.frame = CGRectZero;
            }
            
            topCornerLeft.hidden = true;
            topCornerRight.hidden = true;
            bottomCornerLeft.hidden = true;
            bottomCornerRight.hidden = true;
            
            if (topRegion.size.height != 0 && middleRegion.size.height != 0)
            {
                if (topRegion.origin.x == middleRegion.origin.x)
                {
                    topCornerLeft.hidden = false;
                    topCornerLeft.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerLR];
                    topCornerLeft.frame = CGRectMake(topRegion.origin.x, topRegion.origin.y + topRegion.size.height - 3.5f, 4, 7);
                }
                else if (topRegion.origin.x < middleRegion.origin.x + middleRegion.size.width - 3.5f)
                {
                    topCornerLeft.hidden = false;
                    topCornerLeft.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerBT];
                    topCornerLeft.frame = CGRectMake(topRegion.origin.x - 3.5f, topRegion.origin.y + topRegion.size.height - 4, 7, 4);
                }
                
                if (topRegion.origin.x + topRegion.size.width == middleRegion.origin.x + middleRegion.size.width)
                {
                    topCornerRight.hidden = false;
                    topCornerRight.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerRL];
                    topCornerRight.frame = CGRectMake(topRegion.origin.x + topRegion.size.width - 4, topRegion.origin.y + topRegion.size.height - 3.5f, 4, 7);
                }
                else if (topRegion.origin.x + topRegion.size.width < middleRegion.origin.x + middleRegion.size.width - 3.5f)
                {
                    topCornerRight.hidden = false;
                    topCornerRight.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerBT];
                    topCornerRight.frame = CGRectMake(topRegion.origin.x + topRegion.size.width - 3.5f, topRegion.origin.y + topRegion.size.height - 4, 7, 4);
                }
                else if (bottomRegion.size.height == 0 && topRegion.origin.x < middleRegion.origin.x + middleRegion.size.width - 3.5f && topRegion.origin.x + topRegion.size.width > middleRegion.origin.x + middleRegion.size.width + 3.5f)
                {
                    topCornerRight.hidden = false;
                    topCornerRight.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerTB];
                    topCornerRight.frame = CGRectMake(middleRegion.origin.x + middleRegion.size.width - 3.5f, middleRegion.origin.y, 7, 4);
                }
            }
            
            if (middleRegion.size.height != 0 && bottomRegion.size.height != 0)
            {
                if (middleRegion.origin.x == bottomRegion.origin.x)
                {
                    bottomCornerLeft.hidden = false;
                    bottomCornerLeft.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerLR];
                    bottomCornerLeft.frame = CGRectMake(middleRegion.origin.x, middleRegion.origin.y + middleRegion.size.height - 3.5f, 4, 7);
                }
                
                if (bottomRegion.origin.x + bottomRegion.size.width < middleRegion.origin.x + middleRegion.size.width - 3.5f)
                {
                    bottomCornerRight.hidden = false;
                    bottomCornerRight.image = [[TGTelegraphConversationMessageAssetsSource instance] messageLinkCornerTB];
                    bottomCornerRight.frame = CGRectMake(bottomRegion.origin.x + bottomRegion.size.width - 3.5f, bottomRegion.origin.y, 7, 4);
                }
            }
            
            if (!topView.hidden)
                [linkHighlightedViews addObject:topView];
            if (!middleView.hidden)
                [linkHighlightedViews addObject:middleView];
            if (!bottomView.hidden)
                [linkHighlightedViews addObject:bottomView];
            
            if (!topCornerLeft.hidden)
                [linkHighlightedViews addObject:topCornerLeft];
            if (!topCornerRight.hidden)
                [linkHighlightedViews addObject:topCornerRight];
            if (!bottomCornerLeft.hidden)
                [linkHighlightedViews addObject:bottomCornerLeft];
            if (!bottomCornerRight.hidden)
                [linkHighlightedViews addObject:bottomCornerRight];
            
            for (UIView *partView in linkHighlightedViews)
            {
                partView.frame = CGRectOffset(partView.frame, _textModel.frame.origin.x, _textModel.frame.origin.y + 1);
                [[_contentModel boundView] addSubview:partView];
            }
            
            _currentLinkSelectionViews = linkHighlightedViews;
        }
    }
}

- (void)updateAssets {
    [super updateAssets];
    
    _actionButtonModel.image = _savedMessage ? _context.presentation.images.chatActionGoToImage : _context.presentation.images.chatActionShareImage;
}

- (void)actionPressed {
    if (_savedMessage)
    {
        int64_t peerId = 0;
        int32_t messageId = 0;
        for (TGMediaAttachment *attachment in _message.mediaAttachments)
        {
            if (attachment.type == TGForwardedMessageMediaAttachmentType)
            {
                peerId = ((TGForwardedMessageMediaAttachment *)attachment).forwardSourcePeerId ? : ((TGForwardedMessageMediaAttachment *)attachment).forwardPeerId;
                messageId = ((TGForwardedMessageMediaAttachment *)attachment).forwardMid ?: ((TGForwardedMessageMediaAttachment *)attachment).forwardPostId;
                break;
            }
        }
        
        [_context.companionHandle requestAction:@"peerAvatarTapped" options:@{@"peerId": @(peerId), @"messageId": @(messageId)}];
    }
    else
    {
        if (_positionFlags != TGMessageGroupPositionNone)
            [_context.companionHandle requestAction:@"fastForwardMessage" options:@{@"groupedId": @(_message.groupedId), @"peerId": @(_message.cid)}];
        else
            [_context.companionHandle requestAction:@"fastForwardMessage" options:@{@"mid": @(_mid), @"peerId": @(_message.cid)}];
    }
}

- (bool)_requiresContentModel
{
    bool hostsGroupCaption = _caption.length != 0 && [self hasMainPosition];
    return (_positionFlags == TGMessageGroupPositionNone && ([self _showsFeedAuthor] || _replyHeader != nil || _caption.length != 0 || [self showsForwardHeader] || _viaUser != nil || _webPageFooterModel != nil || OGCompatImageMessageHasDiscussionFooter(_message) || [self og_compat_needsBubbleBackground])) || (_positionFlags & TGMessageGroupPositionTop && _positionFlags & TGMessageGroupPositionLeft && ([self hasHeader] || hostsGroupCaption || [self og_compat_needsBubbleBackground]));
}

- (void)setupContentModel:(TGModernViewStorage *)viewStorage {
    if (_positionFlags == TGMessageGroupPositionUnknown)
        return;
    
    [self removeContentModel:viewStorage];

    if ([self _requiresContentModel])
    {
        static TGTelegraphConversationMessageAssetsSource *assetsSource = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^
        {
            assetsSource = [TGTelegraphConversationMessageAssetsSource instance];
        });
        
        _backgroundModel = [[TGTextMessageBackgroundViewModel alloc] initWithType:(_incomingAppearance) ? TGTextMessageBackgroundIncoming : TGTextMessageBackgroundOutgoing context:_context];
        [self insertSubmodel:_backgroundModel belowSubmodel:_imageModel];
        if (_isChannel) {
            [_backgroundModel setPartialMode:false];
        }
        
        _contentModel = [[TGModernFlatteningViewModel alloc] init];
        _contentModel.viewUserInteractionDisabled = true;
        _contentModel.alpha = _imageModel.alpha;
        [self insertSubmodel:_contentModel aboveSubmodel:_backgroundModel];
        
        if ([self showsForwardHeader])
        {
            bool isStory = [TGStoryMediaAttachment storyInMediaAttachments:_message.mediaAttachments] != nil;
            NSString *forwardFormat = TGLocalized(isStory ? @"Message.ForwardedStoryShort" : @"Message.ForwardedMessage");
            NSRange formatNameRange = [forwardFormat rangeOfString:@"%@"];
            
            NSString *authorName = @"";
            
            if ([_forwardPeer isKindOfClass:[TGUser class]]) {
                _forwardedPeerId = ((TGUser *)_forwardPeer).uid;
                authorName = ((TGUser *)_forwardPeer).displayName;
            } else if ([_forwardPeer isKindOfClass:[TGConversation class]]) {
                _forwardedPeerId = ((TGConversation *)_forwardPeer).conversationId;
                authorName = ((TGConversation *)_forwardPeer).chatTitle;
            } else if ([_forwardPeer isKindOfClass:[NSString class]]) {
                authorName = _forwardPeer;
            }
            
            if ([_forwardAuthor isKindOfClass:[TGUser class]]) {
                authorName = [[NSString alloc] initWithFormat:@"%@ (%@)", authorName, ((TGUser *)_forwardAuthor).displayName];
            }
            
            NSString *text = [[NSString alloc] initWithFormat:forwardFormat, authorName];
            
            NSMutableArray *additionalAttributes = [[NSMutableArray alloc] init];
            NSMutableArray *textCheckingResults = [[NSMutableArray alloc] init];
            
            NSArray *fontAttributes = [[NSArray alloc] initWithObjects:(__bridge id)[[TGTelegraphConversationMessageAssetsSource instance] messageForwardNameFont], (__bridge NSString *)kCTFontAttributeName, nil];
            
            if (_viaUser != nil) {
                NSString *formatString = [@" " stringByAppendingString:TGLocalized(@"Conversation.MessageViaUser")];
                NSString *viaUserName = [@"@" stringByAppendingString:_viaUser.userName == nil ? @"" : _viaUser.userName];
                NSRange range = [formatString rangeOfString:@"%@"];
                NSString *finalString = [[NSString alloc] initWithFormat:formatString, viaUserName];
                
                if (range.location != NSNotFound) {
                    range.location += text.length;
                    range.length = viaUserName.length;
                    [textCheckingResults addObject:[[TGTextCheckingResult alloc] initWithRange:range type:TGTextCheckingResultTypeLink contents:@"via"]];
                    [textCheckingResults addObject:[[TGTextCheckingResult alloc] initWithRange:range type:TGTextCheckingResultTypeUltraBold contents:nil]];
                }
                
                text = [text stringByAppendingString:finalString];
            }
            
            _forwardedHeaderModel = [[TGModernTextViewModel alloc] initWithText:text font:[[TGTelegraphConversationMessageAssetsSource instance] messageForwardTitleFont]];
            _forwardedHeaderModel.textColor = _incomingAppearance ? _context.presentation.pallete.chatIncomingAccentColor : _context.presentation.pallete.chatOutgoingAccentColor;
            _forwardedHeaderModel.layoutFlags = TGReusableLabelLayoutMultiline;
            _forwardedHeaderModel.textCheckingResults = textCheckingResults;
            if (formatNameRange.location != NSNotFound && authorName.length != 0)
            {
                NSRange range = NSMakeRange(formatNameRange.location, authorName.length);
                [additionalAttributes addObjectsFromArray:@[[[NSValue alloc] initWithBytes:&range objCType:@encode(NSRange)], fontAttributes]];
            }
            _forwardedHeaderModel.additionalAttributes = additionalAttributes;
            
            [_contentModel addSubmodel:_forwardedHeaderModel];
        }
        
        if (_authorPeer != nil)
        {
            NSString *title = @"";
            if ([_authorPeer isKindOfClass:[TGUser class]]) {
                if (_savedMessage && ((TGUser *)_authorPeer).uid == TGTelegraphInstance.clientUserId)
                    title = TGLocalized(@"DialogList.You");
                else
                    title = ((TGUser *)_authorPeer).displayName;
            } else if ([_authorPeer isKindOfClass:[TGConversation class]]) {
                title = ((TGConversation *)_authorPeer).chatTitle;
            }
            bool showsSenderAboveBubble = [TGPresentation messagesStyle];
            if (!showsSenderAboveBubble)
            {
                _authorNameModel = [[TGModernTextViewModel alloc] initWithText:title font:[[TGTelegraphConversationMessageAssetsSource instance] messageAuthorNameFont]];
                [_contentModel addSubmodel:_authorNameModel];
                _authorNameModel.textColor = _authorNameColor;
            }
            
            static CTFontRef dateFont = NULL;
            static CTFontRef adminFont = NULL;
            static dispatch_once_t onceToken;
            dispatch_once(&onceToken, ^
            {
                dateFont = OGCompatCreateCTFont(TGItalicSystemFontOfSize(12.0f));
                adminFont = OGCompatCreateCTFont(TGSystemFontOfSize(12.0f));
            });
            _authorSignatureModel = [[TGModernTextViewModel alloc] initWithText:@"" font:dateFont];
            _authorSignatureModel.ellipsisString = @"\u2026,";
            _authorSignatureModel.textColor = _incomingAppearance ? _context.presentation.pallete.chatIncomingDateColor : _context.presentation.pallete.chatOutgoingDateColor;
            [_contentModel addSubmodel:_authorSignatureModel];
            
            if (_byAdmin && !showsSenderAboveBubble)
            {
                _adminContentModel = [[TGModernFlatteningViewModel alloc] init];
                _adminContentModel.viewUserInteractionDisabled = true;
                [self insertSubmodel:_adminContentModel aboveSubmodel:_contentModel];
                [_adminContentModel bindViewToContainer:[_imageModel.boundView superview] viewStorage:viewStorage];
                
                _adminModel = [[TGModernTextViewModel alloc] initWithText:TGLocalized(@"Conversation.Admin") font:adminFont];
                _adminModel.textColor = _context.presentation.pallete.chatIncomingDateColor;
                [_adminContentModel addSubmodel:_adminModel];
            }
        }
        
        if (_viaUser != nil && _forwardedHeaderModel == nil) {
            NSString *formatString = TGLocalized(@"Conversation.MessageViaUser");
            NSString *viaUserName = [@"@" stringByAppendingString:_viaUser.userName != nil ? _viaUser.userName : @""];
            NSRange range = [formatString rangeOfString:@"%@"];
            
            _viaUserModel = [[TGModernTextViewModel alloc] initWithText:[[NSString alloc] initWithFormat:formatString, viaUserName] font:[[TGTelegraphConversationMessageAssetsSource instance] messageAuthorNameFont]];
            if (range.location != NSNotFound) {
                _viaUserModel.textCheckingResults = @[[[TGTextCheckingResult alloc] initWithRange:NSMakeRange(range.location, viaUserName.length) type:TGTextCheckingResultTypeBold contents:nil]];
            }
            _viaUserModel.textColor = _incomingAppearance ? _context.presentation.pallete.chatIncomingAccentColor : _context.presentation.pallete.chatOutgoingAccentColor;
            [_contentModel addSubmodel:_viaUserModel];
        }
        
        if (_replyHeader != nil)
        {
            _replyMessageId = _replyHeader.mid;
            
            _replyHeaderModel = [TGContentBubbleViewModel replyHeaderModelFromMessage:_replyHeader peer:_replyAuthor incoming:_incomingAppearance system:false presentation:_context.presentation];
            _replyHeaderModel.frame = CGRectOffset(_replyHeaderModel.frame, 4.0f - TGScreenPixel, 1.0f);
            [_contentModel addSubmodel:_replyHeaderModel];
        }
        
        bool hasCaption = [self showsCaptionBelowMedia];
        
        if (hasCaption) {
            _authorSignatureModel.text = _authorSignature;
        }
        
        if (hasCaption || _webPageFooterModel != nil)
        {
            int daytimeVariant = 0;
            NSString *dateText = [TGDateUtils stringForShortTime:(int)_message.date daytimeVariant:&daytimeVariant];
            if ([self showsDeletedMark])
                dateText = [[NSString alloc] initWithFormat:@"%@ %@", [TGOnegramMessageHistory deletedMarkText], dateText];
            _dateModel = [[TGModernDateViewModel alloc] initWithText:dateText textColor:_incomingAppearance ? _context.presentation.pallete.chatIncomingDateColor : _context.presentation.pallete.chatOutgoingDateColor daytimeVariant:daytimeVariant];
            _dateModel.hidden = false;
            [_contentModel addSubmodel:_dateModel];
            
            if (!_incoming)
            {
                _checkFirstModel = [[TGModernImageViewModel alloc] initWithImage:_context.presentation.images.chatDeliveredIcon];
                _checkSecondModel = [[TGModernImageViewModel alloc] initWithImage:_context.presentation.images.chatReadIcon];
                
                if (_deliveryState == TGMessageDeliveryStatePending)
                {
                    _progressModel = [[TGModernClockProgressViewModel alloc] initWithType:_incomingAppearance ? TGModernClockProgressTypeIncomingClock : TGModernClockProgressTypeOutgoingClock];
                    _progressModel.presentation = _context.presentation;
                    [self addSubmodel:_progressModel];
                    
                    if (!_incomingAppearance) {
                        [self insertSubmodel:_checkFirstModel aboveSubmodel:_contentModel];
                        [self insertSubmodel:_checkSecondModel aboveSubmodel:_contentModel];
                    }
                    _checkFirstModel.alpha = 0.0f;
                    _checkSecondModel.alpha = 0.0f;
                }
                else if (_deliveryState == TGMessageDeliveryStateDelivered)
                {
                    if (!_incomingAppearance) {
                        [_contentModel addSubmodel:_checkFirstModel];
                    }
                    _checkFirstEmbeddedInContent = true;
                    
                    if (!_incomingAppearance) {
                        if (_read)
                        {
                            [_contentModel addSubmodel:_checkSecondModel];
                            _checkSecondEmbeddedInContent = true;
                        }
                        else
                        {
                            [self insertSubmodel:_checkSecondModel aboveSubmodel:_contentModel];
                            _checkSecondModel.alpha = 0.0f;
                        }
                    }
                }
            }
        }
        
        if ([self og_compat_showsCaption] || _webPageFooterModel != nil)
        {
            _textModel = [[TGModernTextViewModel alloc] initWithText:_caption font:_captionFont != NULL ? _captionFont : textFontForSize(TGGetMessageViewModelLayoutConstants()->textFontSize)];
            _textModel.underlineAllLinks = _incomingAppearance ? _context.presentation.pallete.underlineAllIncomingLinks : _context.presentation.pallete.underlineAllOutgoingLinks;
            _textModel.textCheckingResults = _textCheckingResults;
            _textModel.textColor = _incomingAppearance ? _context.presentation.pallete.chatIncomingTextColor : _context.presentation.pallete.chatOutgoingTextColor;
            _textModel.linkColor = _incomingAppearance ? _context.presentation.pallete.chatIncomingLinkColor : _context.presentation.pallete.chatOutgoingLinkColor;
            if ([TGPresentation glossyMessagesStyle])
            {
                _textModel.shadowColor = [TGGlossyMessagesStyle balloonTextShadowColorOutgoing:!_incomingAppearance];
                _textModel.shadowOffset = CGSizeMake(0.0f, 1.0f);
            }
            if (_message.isBroadcast)
                _textModel.additionalTrailingWidth += 10.0f;
            [self updateCaptionCustomEmojiAttributes];
            [_contentModel addSubmodel:_textModel];
        }
        
        if (hasCaption || _webPageFooterModel != nil)
        {
            if (_messageViews != nil) {
                _messageViewsModel = [[TGMessageViewsViewModel alloc] init];
                _messageViewsModel.presentation = _context.presentation;
                _messageViewsModel.type = _incomingAppearance ? TGMessageViewsViewTypeIncoming : TGMessageViewsViewTypeOutgoing;
                _messageViewsModel.count = _messageViews.viewCount;
                _messageViewsModel.forwardCount = _messageViews.forwardCount;
                [_messageViewsModel sizeToFit];
                [self addSubmodel:_messageViewsModel];
                _messageViewsModel.hidden = _deliveryState != TGMessageDeliveryStateDelivered;
            }
            
            if (!_ignoreEditing && _isEdited) {
                _editedLabelModel = [[TGModernLabelViewModel alloc] initWithText:TGOnegramEditedLabel() textColor:_dateModel.textColor font:[TGModernDateViewModel dateFont] maxWidth:CGFLOAT_MAX];
                [_contentModel addSubmodel:_editedLabelModel];
            }
        }
        
        if (_webPageFooterModel != nil) {
            [_contentModel addSubmodel:_webPageFooterModel];
        }
        
        if (!hasCaption && _webPageFooterModel == nil && (_positionFlags == TGMessageGroupPositionNone || (_positionFlags & TGMessageGroupPositionBottom && _positionFlags & TGMessageGroupPositionRight)))
        {
            [_imageModel setTimestampString:[self timestampString] signatureString:[self signatureString] displayCheckmarks:!_incoming && !(_incomingAppearance && _context.isSavedMessages) && _deliveryState != TGMessageDeliveryStateFailed checkmarkValue:(_incoming ? 0 : ((_deliveryState == TGMessageDeliveryStateDelivered ? 1 : 0) + (_read ? 1 : 0))) displayViews:_messageViews != nil viewsValue:_messageViews.viewCount animated:false];
            [_imageModel setDisplayTimestampProgress:_deliveryState == TGMessageDeliveryStatePending];
            _imageModel.timestampHidden = [self hidesMessageInfo];
        }
        else
        {
            _imageModel.timestampHidden = true;
        }
    } else {
        [self removeContentModel:viewStorage];
    }

    [_reactionsModel moveToFrontInParent:self viewStorage:viewStorage container:[_imageModel boundView].superview];
}

- (void)removeContentModel:(TGModernViewStorage *)viewStorage {
    [self removeSubmodel:_backgroundModel viewStorage:viewStorage];
    _backgroundModel = nil;
    
    [self removeSubmodel:_contentModel viewStorage:viewStorage];
    
    _forwardedHeaderModel = nil;
    _authorNameModel = nil;
    _textModel = nil;
    _dateModel = nil;
    _authorSignatureModel = nil;
    
    [self removeSubmodel:_messageViewsModel viewStorage:viewStorage];
    _messageViewsModel = nil;
    
    [_contentModel removeSubmodel:_editedLabelModel viewStorage:viewStorage];
    
    [self removeSubmodel:_checkFirstModel viewStorage:viewStorage];
    _checkFirstModel = nil;
    
    [self removeSubmodel:_checkSecondModel viewStorage:viewStorage];
    _checkSecondModel = nil;
    
    [self removeSubmodel:_progressModel viewStorage:viewStorage];
    _progressModel = nil;
    
    [self removeSubmodel:_adminContentModel viewStorage:viewStorage];
    _adminContentModel = nil;
    
    [self removeSubmodel:_adminModel viewStorage:viewStorage];
    _adminModel = nil;
    
    [_imageModel setTimestampString:[self timestampString] signatureString:[self signatureString] displayCheckmarks:!_incoming && _deliveryState != TGMessageDeliveryStateFailed checkmarkValue:(_incoming ? 0 : ((_deliveryState == TGMessageDeliveryStateDelivered ? 1 : 0) + (_read ? 1 : 0))) displayViews:_messageViews != nil viewsValue:_messageViews.viewCount animated:false];
    [_imageModel setDisplayTimestampProgress:_deliveryState == TGMessageDeliveryStatePending];
    
    bool bottomRightOfGroup = _positionFlags & TGMessageGroupPositionBottom && _positionFlags & TGMessageGroupPositionRight;
    bool groupCaptioned = [self groupShowsCaptionBelowMedia];
    _imageModel.timestampHidden = [self hidesMessageInfo] || groupCaptioned || (_positionFlags != TGMessageGroupPositionNone && !bottomRightOfGroup);
    
    _contentModel = nil;
    [_reactionsModel moveToFrontInParent:self viewStorage:viewStorage container:[_imageModel boundView].superview];
}

- (void)setWebPageFooter:(TGWebPageMediaAttachment *)webPage invoice:(TGInvoiceMediaAttachment *)invoice viewStorage:(TGModernViewStorage *)viewStorage
{
    _webPage = webPage;
    if (webPage.url.length == 0 && ![webPage.pageType isEqualToString:@"game"] && ![webPage.pageType isEqualToString:@"invoice"] && ![webPage.pageType isEqualToString:@"message"])
    {
    }
    else
    {
        bool isAnimationOrVideo = false;
        bool imageInText = true;
        if ([webPage.pageType isEqualToString:@"photo"] || [webPage.pageType isEqualToString:@"video"] || [webPage.pageType isEqualToString:@"gif"] || [webPage.pageType isEqualToString:@"game"] || [webPage.pageType isEqualToString:@"invoice"] || [webPage.pageType isEqualToString:@"message"] || [webPage.pageType isEqualToString:@"telegram_album"]) {
            imageInText = false;
            isAnimationOrVideo = true;
        } else if ([webPage.pageType isEqualToString:@"article"]) {
            CGSize imageSize = CGSizeZero;
            [webPage.photo.imageInfo imageUrlForLargestSize:&imageSize];
            if (imageSize.width > 400.0f && webPage.instantPage != nil) {
                imageInText = false;
            }
        }
        
        if ([webPage.document.mimeType isEqualToString:@"image/gif"]) {
            imageInText = false;
        }
        
        bool isMusic = false;
        bool isVoice = false;
        bool isSticker = false;
        bool isRoundVideo = false;
        
        for (id attribute in webPage.document.attributes) {
            if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]]) {
                if (((TGDocumentAttributeAudio *)attribute).isVoice) {
                    isVoice = true;
                } else {
                    isMusic = true;
                }
            } else if ([attribute isKindOfClass:[TGDocumentAttributeVideo class]]) {
                if (((TGDocumentAttributeVideo *)attribute).isRoundMessage) {
                    isRoundVideo = true;
                }
                else {
                    isAnimationOrVideo = true;
                }
            } else if ([attribute isKindOfClass:[TGDocumentAttributeSticker class]]) {
                isSticker = true;
            }
        }
        
        if (isVoice) {
            _webPageFooterModel = [[TGAudioWebpageFooterModel alloc] initWithContext:_context messageId:_mid authorPeerId:_authorPeerId incoming:_incomingAppearance webPage:webPage hasViews:_messageViews != nil];
            _webPageFooterModel.mediaIsAvailable = _mediaIsAvailable;
            _webPageFooterModel.boundToContainer = _boundToContainer;
            [_contentModel addSubmodel:_webPageFooterModel];
        } else if (isMusic) {
            _webPageFooterModel = [[TGMusicWebpageFooterModel alloc] initWithContext:_context messageId:_mid authorPeerId:_authorPeerId incoming:_incomingAppearance webPage:webPage hasViews:_messageViews != nil];
            _webPageFooterModel.mediaIsAvailable = _mediaIsAvailable;
            _webPageFooterModel.boundToContainer = _boundToContainer;
            [_contentModel addSubmodel:_webPageFooterModel];
        } else if (isSticker) {
            _webPageFooterModel = [[TGStickerWebpageFooterModel alloc] initWithContext:_context incoming:_incomingAppearance webPage:webPage hasViews:_messageViews != nil];
            _webPageFooterModel.mediaIsAvailable = _mediaIsAvailable;
            _webPageFooterModel.boundToContainer = _boundToContainer;
            [_contentModel addSubmodel:_webPageFooterModel];
        } else if (isRoundVideo) {
            _webPageFooterModel = [[TGRoundVideoWebpageFooterModel alloc] initWithContext:_context messageId:_mid incoming:_incomingAppearance webPage:webPage];
            _webPageFooterModel.mediaIsAvailable = _mediaIsAvailable;
            _webPageFooterModel.boundToContainer = _boundToContainer;
            [_contentModel addSubmodel:_webPageFooterModel];
        } else if (webPage.photo == nil && webPage.document != nil && !isAnimationOrVideo) {
            _webPageFooterModel = [[TGDocumentWebpageFooterModel alloc] initWithContext:_context incoming:_incomingAppearance webPage:webPage hasViews:_messageViews != nil];
            _webPageFooterModel.mediaIsAvailable = _mediaIsAvailable;
            _webPageFooterModel.boundToContainer = _boundToContainer;
            [_contentModel addSubmodel:_webPageFooterModel];
        } else {
            if (TGPeerIdIsAdminLog(_message.cid))
                imageInText = true;
            
            _webPageFooterModel = [[TGArticleWebpageFooterModel alloc] initWithContext:_context incoming:_incomingAppearance webPage:webPage imageInText:imageInText invoice:invoice];
            _webPageFooterModel.mediaIsAvailable = _mediaIsAvailable;
            _webPageFooterModel.boundToContainer = _boundToContainer;
            TGMessageViewModelReference *messageLifetimeReference2 = [self lifetimeReference];
            ((TGArticleWebpageFooterModel *)_webPageFooterModel).instantPagePressed = ^{
                [messageLifetimeReference2 withValue:^(void *value)
                {
                    __strong TGImageMessageViewModel *strongSelf = (__bridge TGImageMessageViewModel *)value;
                    if (strongSelf != nil) {
                        [strongSelf instantPageButtonPressed];
                    }
                }];
            };
            id companionHandle = _context.companionHandle;
            NSString *webPageUrl = [webPage.url copy];
            ((TGArticleWebpageFooterModel *)_webPageFooterModel).viewGroupPressed = ^{
                if (webPageUrl != nil) {
                    [companionHandle requestAction:@"openLinkRequested" options:@{@"url": webPageUrl}];
                }
            };
            [_contentModel addSubmodel:_webPageFooterModel];
        }
    }
    
    if ([_contentModel boundView] != nil)
    {
        [_webPageFooterModel bindSpecialViewsToContainer:_contentModel.boundView viewStorage:viewStorage atItemPosition:CGPointMake(_boundOffset.x + _webPageFooterModel.frame.origin.x, _boundOffset.y + _webPageFooterModel.frame.origin.y)];
    }
    
    [self setupContentModel:viewStorage];
}

- (void)instantPageButtonPressed {
    
}

- (bool)isStreamable {
    return false;
}

- (bool)isStreamingDownload {
    return _progressVisible && ![_message local] && [self isStreamable];
}

- (bool)isStreamingCancelAreaHit:(UIGestureRecognizer *)recognizer {
    UIView *imageView = [_imageModel boundView];
    if (imageView == nil)
        return false;
    CGPoint point = [recognizer locationInView:imageView];
    return point.x >= 0.0f && point.y >= 0.0f && point.x < MIN(140.0f, imageView.bounds.size.width / 2.0f) && point.y < 36.0f;
}

- (bool)isInstant {
    return false;
}

- (void)avatarTapGesture:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateRecognized)
    {
        int64_t peerId = _message.fromUid;
        bool peer = !TGPeerIdIsUser(peerId);
        if (_context.isSavedMessages)
        {
            for (TGMediaAttachment *attachment in _message.mediaAttachments)
            {
                if (attachment.type == TGForwardedMessageMediaAttachmentType)
                {
                    peerId = ((TGForwardedMessageMediaAttachment *)attachment).forwardPeerId;
                    peer = true;
                    break;
                }
            }
        }
        
        if (peer)
        {
            [_context.companionHandle requestAction:@"peerAvatarTapped" options:@{@"peerId": @(peerId), @"messageId": @(_mid), @"chat": @(_context.isSavedMessages)}];
        }
        else
        {
           [_context.companionHandle requestAction:@"userAvatarTapped" options:@{@"uid": @(peerId), @"mid": @(_mid)}];
        }
    }
}

- (bool (^)(CGPoint))pointInside
{
    if (_positionFlags == TGMessageGroupPositionNone)
        return nil;
    
    return ^bool (CGPoint point)
    {
        for (TGModernButtonViewModel *button in _reactionsModel.buttons)
        {
            if (!button.hidden && CGRectContainsPoint(button.frame, point))
                return true;
        }
        return CGRectContainsPoint(_imageModel.frame, point) || (_groupCheckButtonModel != nil && CGRectContainsPoint(_groupCheckButtonModel.frame, point)) || [self insideGroupCheckArea:point] || [self insideBackground:point] || (!_avatarModel.hidden && CGRectContainsPoint(_avatarModel.frame, point)) || (!_actionButtonModel.hidden && CGRectContainsPoint(_actionButtonModel.frame, point)) || (!_unsentButtonModel.hidden && CGRectContainsPoint(_unsentButtonModel.frame, point)) || (_replyHeaderModel != nil && CGRectContainsPoint(CGRectOffset(_replyHeaderModel.frame, _contentModel.frame.origin.x, _contentModel.frame.origin.y), point)) || (_forwardedHeaderModel != nil && CGRectContainsPoint(CGRectOffset(_forwardedHeaderModel.frame, _contentModel.frame.origin.x, _contentModel.frame.origin.y), point)) || (_unsentButtonModel != nil && CGRectContainsPoint(_unsentButtonModel.frame, point));
    };
}

- (bool)insideGroupCheckArea:(CGPoint)point
{
    if (_groupCheckAreaModel == nil)
        return false;
    
    if (point.x < _imageModel.frame.origin.x)
        return true;
    
    if (point.x > _imageModel.frame.origin.x + self.groupedLayout.dimensions.width)
        return true;
    
    return false;
}

- (bool)insideBackground:(CGPoint)point
{
    if (_backgroundModel == nil)
        return false;
    
    if (!CGRectContainsPoint(_backgroundModel.frame, point))
        return false;
    
    CGRect frame = [_groupedLayout frameForMessageId:_message.mid];
    CGPoint offset = CGPointMake(_imageModel.frame.origin.x - frame.origin.x, _imageModel.frame.origin.y - frame.origin.y);
    
    __block bool hitOtherMessage = false;
    [_groupedLayout enumerateMessageFrames:^(int32_t messageId, CGRect frame)
    {
        if (messageId == _message.mid || hitOtherMessage)
            return;
        
        CGRect messageFrame = CGRectOffset(frame, offset.x, offset.y);
        if (CGRectContainsPoint(messageFrame, point))
            hitOtherMessage = true;
    }];
    
    return !hitOtherMessage;
}

- (void)updateEditingState:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage animationDelay:(NSTimeInterval)animationDelay
{
    if (!_needsEditingCheckButton)
        return;
    
    if (_positionFlags & TGMessageGroupPositionTop && _positionFlags & TGMessageGroupPositionLeft)
    {
        bool editing = _context.editing;
        
        if (editing != _editing)
        {
            if (editing)
            {
                if (_groupCheckAreaModel == nil)
                {
                    _groupCheckAreaModel = [[TGModernButtonViewModel alloc] init];
                    _groupCheckAreaModel.skipDrawInContext = true;
                    _groupCheckAreaModel.frame = [super editingCheckAreaFrame];
                    [self addSubmodel:_groupCheckAreaModel];
                    
                    if (container != nil)
                    {
                        [_groupCheckAreaModel bindViewToContainer:container viewStorage:viewStorage];
                        
                        [(UIButton *)[_groupCheckAreaModel boundView] addTarget:self action:@selector(groupCheckButtonPressed) forControlEvents:UIControlEventTouchUpInside];
                    }
                }
            }
            else if (_groupCheckAreaModel != nil)
            {
                if ([_groupCheckAreaModel boundView] != nil)
                {
                    [(UIButton *)[_groupCheckAreaModel boundView] removeTarget:self action:@selector(groupCheckButtonPressed) forControlEvents:UIControlEventTouchUpInside];
                }
                
                [self removeSubmodel:_groupCheckAreaModel viewStorage:viewStorage];
                _groupCheckAreaModel = nil;
            }
            
            if (animationDelay > -FLT_EPSILON && container != nil)
            {
                UIView<TGModernView> *checkView = nil;
                
                if (editing)
                {
                    if (_groupCheckButtonModel == nil)
                    {
                        _groupCheckButtonModel = [[TGModernCheckButtonViewModel alloc] initWithFrame:[super editingCheckButtonFrame]];
                        _groupCheckButtonModel.isChecked = [_context isGroupChecked:_message.groupedId];
                        [self addSubmodel:_groupCheckButtonModel];
                        
                        if (container != nil)
                        {
                            [_groupCheckButtonModel bindViewToContainer:container viewStorage:viewStorage];
                            
                            [(UIButton *)[_groupCheckButtonModel boundView] addTarget:self action:@selector(groupCheckButtonPressed) forControlEvents:UIControlEventTouchUpInside];
                        }
                    }
                    
                    [_groupCheckButtonModel boundView].frame = CGRectOffset(_groupCheckButtonModel.frame, -49.0f, 0.0f);
                }
                else if (_groupCheckButtonModel != nil)
                {
                    if ([_groupCheckButtonModel boundView] != nil)
                    {
                        [(UIButton *)[_groupCheckButtonModel boundView] removeTarget:self action:@selector(groupCheckButtonPressed) forControlEvents:UIControlEventTouchUpInside];
                    }
                    
                    [self removeSubmodel:_groupCheckButtonModel viewStorage:viewStorage];
                    checkView = [_groupCheckButtonModel _dequeueView:viewStorage];
                    checkView.frame = _groupCheckButtonModel.frame;
                    [container addSubview:checkView];
                    _groupCheckButtonModel = nil;
                }
                
                UIViewAnimationOptions options = UIViewAnimationOptionAllowAnimatedContent;
                if (iosMajorVersion() >= 7)
                    options |= 7 << 16;
                [UIView animateWithDuration:MAX(0.025, 0.18 - animationDelay) delay:animationDelay options:options animations:^
                {
                    if (self.frame.size.width > FLT_EPSILON)
                        [self layoutForContainerSize:CGSizeMake(self.frame.size.width, 0.0f)];
                    
                    if (editing)
                        [_groupCheckButtonModel boundView].frame = _groupCheckButtonModel.frame;
                    else
                        checkView.frame = CGRectOffset(checkView.frame, -49.0f, 0.0f);
                } completion:^(__unused BOOL finished)
                {
                    if (checkView != nil)
                    {
                        [checkView removeFromSuperview];
                        checkView.transform = CGAffineTransformIdentity;
                        [viewStorage enqueueView:checkView];
                    }
                }];
            }
            else
            {
                if (self.frame.size.width > FLT_EPSILON)
                    [self layoutForContainerSize:CGSizeMake(self.frame.size.width, 0.0f)];
                
                if (editing)
                {
                    if (_groupCheckButtonModel == nil)
                    {
                        _groupCheckButtonModel = [[TGModernCheckButtonViewModel alloc] initWithFrame:[super editingCheckButtonFrame]];
                        _groupCheckButtonModel.isChecked = [_context isGroupChecked:_message.groupedId];
                        [self addSubmodel:_groupCheckButtonModel];
                        
                        if (container != nil)
                        {
                            [_groupCheckButtonModel bindViewToContainer:container viewStorage:viewStorage];
                            
                            [(UIButton *)[_groupCheckButtonModel boundView] addTarget:self action:@selector(groupCheckButtonPressed) forControlEvents:UIControlEventTouchUpInside];
                        }
                    }
                }
                else if (_groupCheckButtonModel != nil)
                {
                    if ([_groupCheckButtonModel boundView] != nil)
                    {
                        [(UIButton *)[_groupCheckButtonModel boundView] removeTarget:self action:@selector(groupCheckButtonPressed) forControlEvents:UIControlEventTouchUpInside];
                    }
                    
                    [self removeSubmodel:_groupCheckButtonModel viewStorage:viewStorage];
                    _groupCheckButtonModel = nil;
                }
            }
        }
        else if (editing)
            _groupCheckButtonModel.isChecked = [_context isGroupChecked:_message.groupedId];
    }
    
    [super updateEditingState:container viewStorage:viewStorage animationDelay:animationDelay];
}

- (void)groupCheckButtonPressed
{
    if (_groupCheckButtonModel != nil)
    {
        _groupCheckButtonModel.isChecked = !_groupCheckButtonModel.isChecked;
        [_context.companionHandle requestAction:@"messageGroupSelectionChanged" options:@{@"groupedId": @(_message.groupedId), @"selected": @(_groupCheckButtonModel.isChecked)}];
    }
}

@end
