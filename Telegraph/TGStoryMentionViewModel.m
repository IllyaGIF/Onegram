#import "TGStoryMentionViewModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGModernButtonViewModel.h"
#import "TGModernFlatteningViewModel.h"
#import "TGModernImageViewModel.h"
#import "TGModernTextViewModel.h"
#import "TGPresentation.h"
#import "TGReusableLabel.h"
#import "TGSignalImageViewModel.h"
#import "TGStoryMediaAttachment.h"
#import "TGSuggestedPhoto.h"
#import "TGDatabase.h"

static const CGFloat TGStoryMentionCardWidth = 180.0f;
static const CGFloat TGStoryMentionCardPadding = 14.0f;
static const CGFloat TGStoryMentionPhotoSide = 100.0f;
static const CGFloat TGStoryMentionButtonHeight = 36.0f;

@interface TGStoryMentionViewModel ()
{
    TGMessage *_storyMessage;
    TGModernImageViewModel *_backgroundModel;
    TGSignalImageViewModel *_photoModel;
    TGModernFlatteningViewModel *_contentModel;
    TGModernTextViewModel *_textModel;
    TGModernButtonViewModel *_buttonModel;
    UILongPressGestureRecognizer *_longPressRecognizer;
    bool _available;
}

@end

@implementation TGStoryMentionViewModel

- (instancetype)initWithMessage:(TGMessage *)message context:(TGModernViewContext *)context
{
    self = [super initWithAuthorPeer:nil context:context];
    if (self != nil)
    {
        _mid = message.mid;
        _storyMessage = message;
        
        _backgroundModel = [[TGModernImageViewModel alloc] initWithImage:context.presentation.images.chatSystemBackground];
        _backgroundModel.skipDrawInContext = true;
        [self addSubmodel:_backgroundModel];
        
        TGImageMediaAttachment *photo = [TGStoryMentionViewModel photoInMessage:message];
        _available = [TGStoryMediaAttachment storyInMediaAttachments:message.mediaAttachments].state != TGStoryMediaStateUnavailable;
        _photoModel = [[TGSignalImageViewModel alloc] init];
        _photoModel.viewUserInteractionDisabled = true;
        [_photoModel setSignalGenerator:^SSignal *
        {
            return photo == nil ? [SSignal complete] : [TGSuggestedPhoto roundImageForPhoto:photo side:TGStoryMentionPhotoSide];
        } identifier:[[NSString alloc] initWithFormat:@"story-mention-%lld", photo.imageId]];
        if (_available)
            [self addSubmodel:_photoModel];
        
        _contentModel = [[TGModernFlatteningViewModel alloc] initWithContext:context];
        _contentModel.viewUserInteractionDisabled = true;
        [self addSubmodel:_contentModel];
        
        _textModel = [[TGModernTextViewModel alloc] initWithText:[TGStoryMentionViewModel textForMessage:message available:_available] font:TGCoreTextSystemFontOfSize(13.0f)];
        _textModel.textColor = context.presentation.pallete.chatSystemTextColor;
        _textModel.layoutFlags = TGReusableLabelLayoutMultiline;
        _textModel.alignment = NSTextAlignmentCenter;
        [_contentModel addSubmodel:_textModel];
        
        _buttonModel = [[TGModernButtonViewModel alloc] init];
        _buttonModel.title = TGLocalized(@"Chat.StoryMentionAction");
        _buttonModel.font = TGMediumSystemFontOfSize(14.0f);
        _buttonModel.titleColor = context.presentation.pallete.chatSystemTextColor;
        _buttonModel.backgroundImage = context.presentation.images.chatSystemBackground;
        _buttonModel.modernHighlight = true;
        TGMessageViewModelReference *lifetime = [self lifetimeReference];
        _buttonModel.pressed = ^
        {
            [lifetime withValue:^(void *value)
            {
                TGStoryMentionViewModel *strongSelf = (__bridge TGStoryMentionViewModel *)value;
                if (strongSelf != nil)
                    [strongSelf->_context.companionHandle requestAction:@"openStoryRequested" options:@{@"mid": @(strongSelf->_mid), @"peerId": @(strongSelf->_storyMessage.cid)}];
            }];
        };
        if (_available)
            [self addSubmodel:_buttonModel];
    }
    return self;
}

+ (TGImageMediaAttachment *)photoInMessage:(TGMessage *)message
{
    for (TGMediaAttachment *attachment in message.mediaAttachments)
    {
        if (attachment.type == TGImageMediaAttachmentType)
            return (TGImageMediaAttachment *)attachment;
        if (attachment.type == TGVideoMediaAttachmentType)
        {
            TGVideoMediaAttachment *video = (TGVideoMediaAttachment *)attachment;
            TGImageMediaAttachment *photo = [[TGImageMediaAttachment alloc] init];
            photo.imageId = video.videoId;
            photo.imageInfo = video.thumbnailInfo;
            photo.originInfo = video.originInfo;
            return photo;
        }
    }
    return nil;
}

+ (NSString *)textForMessage:(TGMessage *)message available:(bool)available
{
    if (!message.outgoing && !available)
        return TGLocalized(@"Conversation.StoryExpiredMentionTextIncoming");
    NSString *peerName = [TGDatabaseInstance() loadUser:message.cid].displayFirstName ?: @"";
    NSString *key = @"Conversation.StoryExpiredMentionTextOutgoing";
    if (available)
        key = message.outgoing ? @"Conversation.StoryMentionTextOutgoing" : @"Conversation.StoryMentionTextIncoming";
    return [[NSString alloc] initWithFormat:TGLocalized(key), peerName];
}

- (void)updateMessage:(TGMessage *)message viewStorage:(TGModernViewStorage *)viewStorage sizeUpdated:(bool *)sizeUpdated
{
    _mid = message.mid;
    _storyMessage = message;
    [super updateMessage:message viewStorage:viewStorage sizeUpdated:sizeUpdated];
}

- (CGRect)effectiveContentFrame
{
    return _backgroundModel.frame;
}

- (void)bindViewToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage
{
    [super bindViewToContainer:container viewStorage:viewStorage];
    _longPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPressed:)];
    [[_backgroundModel boundView] addGestureRecognizer:_longPressRecognizer];
}

- (void)unbindView:(TGModernViewStorage *)viewStorage
{
    [[_backgroundModel boundView] removeGestureRecognizer:_longPressRecognizer];
    _longPressRecognizer = nil;
    [super unbindView:viewStorage];
}

- (void)bindSpecialViewsToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage atItemPosition:(CGPoint)itemPosition
{
    [super bindSpecialViewsToContainer:container viewStorage:viewStorage atItemPosition:itemPosition];
    for (TGModernViewModel *model in _available ? @[_backgroundModel, _photoModel] : @[_backgroundModel])
    {
        [model bindViewToContainer:container viewStorage:viewStorage];
        [model boundView].frame = CGRectOffset([model boundView].frame, itemPosition.x, itemPosition.y);
    }
}

- (void)longPressed:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateBegan)
        [_context.companionHandle requestAction:@"messageSelectionRequested" options:@{@"mid": @(_mid), @"peerId": @(_storyMessage.cid)}];
}

- (void)layoutForContainerSize:(CGSize)containerSize
{
    CGFloat width = MIN(TGStoryMentionCardWidth, containerSize.width - 24.0f);
    CGFloat contentWidth = width - TGStoryMentionCardPadding * 2.0f;
    [_textModel layoutForContainerSize:CGSizeMake(contentWidth, CGFLOAT_MAX)];
    CGSize textSize = _textModel.frame.size;
    _textModel.frame = CGRectMake(CGFloor((contentWidth - textSize.width) / 2.0f), 0.0f, textSize.width, textSize.height);
    
    CGFloat originX = CGFloor((containerSize.width - width) / 2.0f);
    CGFloat photoOriginY = 3.0f + TGStoryMentionCardPadding;
    CGFloat textOriginY = _available ? photoOriginY + TGStoryMentionPhotoSide + 12.0f : 3.0f + 8.0f;
    CGFloat backgroundHeight = textOriginY + textSize.height + (_available ? 13.0f : 8.0f) - 3.0f;
    _backgroundModel.frame = CGRectMake(originX, 3.0f, width, backgroundHeight);
    _photoModel.frame = CGRectMake(CGFloor((containerSize.width - TGStoryMentionPhotoSide) / 2.0f), photoOriginY, TGStoryMentionPhotoSide, TGStoryMentionPhotoSide);
    _contentModel.frame = CGRectMake(originX + TGStoryMentionCardPadding, textOriginY, contentWidth, textSize.height);
    _buttonModel.frame = CGRectMake(originX, 3.0f + backgroundHeight + 4.0f, width, TGStoryMentionButtonHeight);
    
    [_contentModel setNeedsSubmodelContentsUpdate];
    [_contentModel updateSubmodelContentsIfNeeded];
    self.frame = CGRectMake(0.0f, 0.0f, containerSize.width, backgroundHeight + (_available ? TGStoryMentionButtonHeight + 10.0f : 6.0f));
    [super layoutForContainerSize:containerSize];
}

@end
