#import "TGCopyProtectionRequestViewModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCopyProtection.h"
#import "TGDatabase.h"
#import "TGModernButtonViewModel.h"
#import "TGModernFlatteningViewModel.h"
#import "TGModernImageViewModel.h"
#import "TGModernTextViewModel.h"
#import "TGPresentation.h"
#import "TGReusableLabel.h"

static const CGFloat TGCopyProtectionRequestWidth = 246.0f;
static const CGFloat TGCopyProtectionRequestPadding = 14.0f;
static const CGFloat TGCopyProtectionRequestButtonHeight = 36.0f;

@interface TGCopyProtectionRequestViewModel ()
{
    TGMessage *_requestMessage;
    TGModernImageViewModel *_backgroundModel;
    TGModernFlatteningViewModel *_contentModel;
    TGModernTextViewModel *_titleModel;
    TGModernTextViewModel *_listModel;
    NSArray *_buttonModels;
    UILongPressGestureRecognizer *_longPressRecognizer;
}

@end

@implementation TGCopyProtectionRequestViewModel

- (instancetype)initWithMessage:(TGMessage *)message context:(TGModernViewContext *)context
{
    self = [super initWithAuthorPeer:nil context:context];
    if (self != nil)
    {
        _mid = message.mid;
        _requestMessage = message;
        
        _backgroundModel = [[TGModernImageViewModel alloc] initWithImage:context.presentation.images.chatSystemBackground];
        _backgroundModel.skipDrawInContext = true;
        [self addSubmodel:_backgroundModel];
        
        _contentModel = [[TGModernFlatteningViewModel alloc] initWithContext:context];
        _contentModel.viewUserInteractionDisabled = true;
        [self addSubmodel:_contentModel];
        
        NSString *peerName = [TGDatabaseInstance() loadUser:message.cid].displayFirstName ?: @"";
        NSString *title = message.outgoing ? TGLocalized(@"Notification.CopyProtection.RequestChatYou") : [[NSString alloc] initWithFormat:TGLocalized(@"Notification.CopyProtection.RequestChat"), peerName];
        _titleModel = [self textModelWithText:title];
        _titleModel.alignment = NSTextAlignmentCenter;
        [_contentModel addSubmodel:_titleModel];
        
        NSString *list = [@"\u2713  " stringByAppendingString:[TGLocalized(@"Notification.CopyProtection.RequestChatInfo") stringByReplacingOccurrencesOfString:@"\n" withString:@"\n\u2713  "]];
        _listModel = [self textModelWithText:list];
        [_contentModel addSubmodel:_listModel];
        
        [self rebuildButtons];
    }
    return self;
}

- (TGModernTextViewModel *)textModelWithText:(NSString *)text
{
    TGModernTextViewModel *model = [[TGModernTextViewModel alloc] initWithText:text font:TGCoreTextSystemFontOfSize(13.0f)];
    model.textColor = _context.presentation.pallete.chatSystemTextColor;
    model.layoutFlags = TGReusableLabelLayoutMultiline;
    return model;
}

- (void)rebuildButtons
{
    if (![TGCopyProtection canAnswerRequestInMessage:_requestMessage])
        return;
    _buttonModels = @[
        [self buttonModelWithTitle:TGLocalized(@"Chat.EnableSharingOffer.Reject") accept:false],
        [self buttonModelWithTitle:TGLocalized(@"Chat.EnableSharingOffer.Accept") accept:true]
    ];
    for (TGModernButtonViewModel *button in _buttonModels)
        [self addSubmodel:button];
}

- (TGModernButtonViewModel *)buttonModelWithTitle:(NSString *)title accept:(bool)accept
{
    TGModernButtonViewModel *button = [[TGModernButtonViewModel alloc] init];
    button.title = title;
    button.font = TGMediumSystemFontOfSize(14.0f);
    button.titleColor = _context.presentation.pallete.chatSystemTextColor;
    button.backgroundImage = _context.presentation.images.chatSystemBackground;
    button.modernHighlight = true;
    TGMessageViewModelReference *lifetime = [self lifetimeReference];
    button.pressed = ^
    {
        [lifetime withValue:^(void *value)
        {
            TGCopyProtectionRequestViewModel *strongSelf = (__bridge TGCopyProtectionRequestViewModel *)value;
            if (strongSelf != nil)
                [TGCopyProtection answerRequestInMessage:strongSelf->_requestMessage accept:accept];
        }];
    };
    return button;
}

- (void)updateMessage:(TGMessage *)message viewStorage:(TGModernViewStorage *)viewStorage sizeUpdated:(bool *)sizeUpdated
{
    _mid = message.mid;
    _requestMessage = message;
    if (_buttonModels.count != 0 && ![TGCopyProtection canAnswerRequestInMessage:message])
    {
        for (TGModernButtonViewModel *button in _buttonModels)
            [self removeSubmodel:button viewStorage:viewStorage];
        _buttonModels = nil;
        if (sizeUpdated != NULL)
            *sizeUpdated = true;
    }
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
    [_backgroundModel bindViewToContainer:container viewStorage:viewStorage];
    [_backgroundModel boundView].frame = CGRectOffset([_backgroundModel boundView].frame, itemPosition.x, itemPosition.y);
}

- (void)longPressed:(UILongPressGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateBegan)
        [_context.companionHandle requestAction:@"messageSelectionRequested" options:@{@"mid": @(_mid), @"peerId": @(_requestMessage.cid)}];
}

- (void)layoutForContainerSize:(CGSize)containerSize
{
    CGFloat width = MIN(TGCopyProtectionRequestWidth, containerSize.width - 24.0f);
    CGFloat contentWidth = width - TGCopyProtectionRequestPadding * 2.0f;
    [_titleModel layoutForContainerSize:CGSizeMake(contentWidth, CGFLOAT_MAX)];
    [_listModel layoutForContainerSize:CGSizeMake(contentWidth, CGFLOAT_MAX)];
    
    CGSize titleSize = _titleModel.frame.size;
    CGSize listSize = _listModel.frame.size;
    CGFloat listOriginY = 12.0f + titleSize.height + 10.0f;
    _titleModel.frame = CGRectMake(CGFloor((contentWidth - titleSize.width) / 2.0f), 12.0f, titleSize.width, titleSize.height);
    _listModel.frame = CGRectMake(CGFloor((contentWidth - listSize.width) / 2.0f), listOriginY, listSize.width, listSize.height);
    
    CGFloat backgroundHeight = listOriginY + listSize.height + 13.0f;
    CGFloat originX = CGFloor((containerSize.width - width) / 2.0f);
    _backgroundModel.frame = CGRectMake(originX, 3.0f, width, backgroundHeight);
    _contentModel.frame = CGRectMake(originX + TGCopyProtectionRequestPadding, 3.0f, contentWidth, backgroundHeight);
    
    CGFloat height = backgroundHeight + 6.0f;
    if (_buttonModels.count != 0)
    {
        CGFloat buttonWidth = CGFloor((width - 4.0f) / 2.0f);
        CGFloat buttonOriginY = 3.0f + backgroundHeight + 4.0f;
        for (NSUInteger index = 0; index < _buttonModels.count; index++)
            ((TGModernButtonViewModel *)_buttonModels[index]).frame = CGRectMake(originX + index * (width - buttonWidth), buttonOriginY, buttonWidth, TGCopyProtectionRequestButtonHeight);
        height += TGCopyProtectionRequestButtonHeight + 4.0f;
    }
    
    [_contentModel setNeedsSubmodelContentsUpdate];
    [_contentModel updateSubmodelContentsIfNeeded];
    self.frame = CGRectMake(0.0f, 0.0f, containerSize.width, height);
    [super layoutForContainerSize:containerSize];
}

@end
