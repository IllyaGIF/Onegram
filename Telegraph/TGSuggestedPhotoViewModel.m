#import "TGSuggestedPhotoViewModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGModernButtonViewModel.h"
#import "TGModernFlatteningViewModel.h"
#import "TGModernImageViewModel.h"
#import "TGModernTextViewModel.h"
#import "TGPresentation.h"
#import "TGReusableLabel.h"
#import "TGSignalImageViewModel.h"
#import "TGSuggestedPhoto.h"

static const CGFloat TGSuggestedPhotoCardWidth = 220.0f;
static const CGFloat TGSuggestedPhotoCardPadding = 14.0f;
static const CGFloat TGSuggestedPhotoSide = 100.0f;
static const CGFloat TGSuggestedPhotoButtonHeight = 36.0f;

@interface TGSuggestedPhotoViewModel ()
{
    TGMessage *_suggestionMessage;
    TGModernImageViewModel *_backgroundModel;
    TGSignalImageViewModel *_photoModel;
    TGModernFlatteningViewModel *_contentModel;
    TGModernTextViewModel *_textModel;
    TGModernButtonViewModel *_buttonModel;
    UILongPressGestureRecognizer *_longPressRecognizer;
}

@end

@implementation TGSuggestedPhotoViewModel

- (instancetype)initWithMessage:(TGMessage *)message context:(TGModernViewContext *)context
{
    self = [super initWithAuthorPeer:nil context:context];
    if (self != nil)
    {
        _mid = message.mid;
        _suggestionMessage = message;
        
        _backgroundModel = [[TGModernImageViewModel alloc] initWithImage:context.presentation.images.chatSystemBackground];
        _backgroundModel.skipDrawInContext = true;
        [self addSubmodel:_backgroundModel];
        
        TGImageMediaAttachment *photo = [TGSuggestedPhoto photoInMessage:message];
        _photoModel = [[TGSignalImageViewModel alloc] init];
        _photoModel.viewUserInteractionDisabled = true;
        [_photoModel setSignalGenerator:^SSignal *
        {
            return photo == nil ? [SSignal complete] : [TGSuggestedPhoto roundImageForPhoto:photo side:TGSuggestedPhotoSide];
        } identifier:[[NSString alloc] initWithFormat:@"suggested-photo-%lld", photo.imageId]];
        [self addSubmodel:_photoModel];
        
        _contentModel = [[TGModernFlatteningViewModel alloc] initWithContext:context];
        _contentModel.viewUserInteractionDisabled = true;
        [self addSubmodel:_contentModel];
        
        _textModel = [[TGModernTextViewModel alloc] initWithText:[TGSuggestedPhoto textForMessage:message] font:TGCoreTextSystemFontOfSize(13.0f)];
        _textModel.textColor = context.presentation.pallete.chatSystemTextColor;
        _textModel.layoutFlags = TGReusableLabelLayoutMultiline;
        _textModel.alignment = NSTextAlignmentCenter;
        [_contentModel addSubmodel:_textModel];
        
        _buttonModel = [[TGModernButtonViewModel alloc] init];
        _buttonModel.title = TGLocalized(@"Conversation.SuggestedPhotoView");
        _buttonModel.font = TGMediumSystemFontOfSize(14.0f);
        _buttonModel.titleColor = context.presentation.pallete.chatSystemTextColor;
        _buttonModel.backgroundImage = context.presentation.images.chatSystemBackground;
        _buttonModel.modernHighlight = true;
        TGMessageViewModelReference *lifetime = [self lifetimeReference];
        _buttonModel.pressed = ^
        {
            [lifetime withValue:^(void *value)
            {
                TGSuggestedPhotoViewModel *strongSelf = (__bridge TGSuggestedPhotoViewModel *)value;
                if (strongSelf != nil)
                    [TGSuggestedPhoto presentPhotoInMessage:strongSelf->_suggestionMessage];
            }];
        };
        [self addSubmodel:_buttonModel];
    }
    return self;
}

- (void)updateMessage:(TGMessage *)message viewStorage:(TGModernViewStorage *)viewStorage sizeUpdated:(bool *)sizeUpdated
{
    _mid = message.mid;
    _suggestionMessage = message;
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
    for (TGModernViewModel *model in @[_backgroundModel, _photoModel])
    {
        [model bindViewToContainer:container viewStorage:viewStorage];
        [model boundView].frame = CGRectOffset([model boundView].frame, itemPosition.x, itemPosition.y);
    }
}

- (void)longPressed:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateBegan)
        [_context.companionHandle requestAction:@"messageSelectionRequested" options:@{@"mid": @(_mid), @"peerId": @(_suggestionMessage.cid)}];
}

- (void)layoutForContainerSize:(CGSize)containerSize
{
    CGFloat width = MIN(TGSuggestedPhotoCardWidth, containerSize.width - 24.0f);
    CGFloat contentWidth = width - TGSuggestedPhotoCardPadding * 2.0f;
    [_textModel layoutForContainerSize:CGSizeMake(contentWidth, CGFLOAT_MAX)];
    CGSize textSize = _textModel.frame.size;
    _textModel.frame = CGRectMake(CGFloor((contentWidth - textSize.width) / 2.0f), 0.0f, textSize.width, textSize.height);
    
    CGFloat originX = CGFloor((containerSize.width - width) / 2.0f);
    CGFloat photoOriginY = 3.0f + TGSuggestedPhotoCardPadding;
    CGFloat textOriginY = photoOriginY + TGSuggestedPhotoSide + 12.0f;
    CGFloat backgroundHeight = textOriginY + textSize.height + 13.0f - 3.0f;
    _backgroundModel.frame = CGRectMake(originX, 3.0f, width, backgroundHeight);
    _photoModel.frame = CGRectMake(CGFloor((containerSize.width - TGSuggestedPhotoSide) / 2.0f), photoOriginY, TGSuggestedPhotoSide, TGSuggestedPhotoSide);
    _contentModel.frame = CGRectMake(originX + TGSuggestedPhotoCardPadding, textOriginY, contentWidth, textSize.height);
    _buttonModel.frame = CGRectMake(originX, 3.0f + backgroundHeight + 4.0f, width, TGSuggestedPhotoButtonHeight);
    
    [_contentModel setNeedsSubmodelContentsUpdate];
    [_contentModel updateSubmodelContentsIfNeeded];
    self.frame = CGRectMake(0.0f, 0.0f, containerSize.width, backgroundHeight + TGSuggestedPhotoButtonHeight + 10.0f);
    [super layoutForContainerSize:containerSize];
}

@end
