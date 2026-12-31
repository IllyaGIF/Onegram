#import "TGMaterialChatKeyboard.h"

#import "TGCommandKeyboardView.h"
#import "TGCustomEmojiSignals.h"
#import "TGPresentation.h"
#import "TGStickerKeyboardView.h"

@implementation TGMaterialChatKeyboard
{
    __weak TGViewController *_hostController;
    UIView *_containerView;
    TGStickerKeyboardView *_stickerKeyboardView;
    UIView<TGModernConversationKeyboardView> *_keyboardView;
    bool _expanded;
}

- (instancetype)initWithHostController:(TGViewController *)hostController
{
    self = [super init];
    if (self != nil)
        _hostController = hostController;
    return self;
}

- (void)dealloc
{
    [_containerView removeFromSuperview];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    _containerView.backgroundColor = presentation.pallete.backgroundColor;
    _keyboardView.presentation = presentation;
}

- (void)setSafeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    _keyboardView.safeAreaInset = safeAreaInset;
}

- (CGFloat)height
{
    if (_keyboardView == nil)
        return 0.0f;
    bool landscape = UIInterfaceOrientationIsLandscape([UIApplication sharedApplication].statusBarOrientation);
    CGFloat height = [_keyboardView preferredHeight:landscape];
    if (_maximumHeight <= FLT_EPSILON)
        return height;
    return _expanded ? _maximumHeight : MIN(height, _maximumHeight);
}

- (void)showStickers
{
    if (_mode == TGMaterialChatKeyboardModeStickers)
        return;
    if (_stickerKeyboardView == nil)
    {
        _stickerKeyboardView = [[TGStickerKeyboardView alloc] init];
        _stickerKeyboardView.parentViewController = _hostController;
        __weak TGMaterialChatKeyboard *weakSelf = self;
        _stickerKeyboardView.stickerSelected = ^(TGDocumentMediaAttachment *sticker)
        {
            [weakSelf selectSticker:sticker];
        };
        _stickerKeyboardView.gifSelected = ^(TGDocumentMediaAttachment *animation)
        {
            __strong TGMaterialChatKeyboard *strongSelf = weakSelf;
            if (animation == nil || strongSelf.documentSelected == nil)
                return;
            [strongSelf setExpanded:false];
            strongSelf.documentSelected(animation, true);
        };
        _stickerKeyboardView.customEmojiSelected = ^(TGCustomEmojiItem *item, __unused UIImage *image)
        {
            __strong TGMaterialChatKeyboard *strongSelf = weakSelf;
            if (item != nil && strongSelf.emojiSelected != nil)
                strongSelf.emojiSelected(item);
        };
        _stickerKeyboardView.requestedExpand = ^(bool expand)
        {
            [weakSelf setExpanded:expand];
        };
    }
    [_stickerKeyboardView updateIfNeeded];
    [self showKeyboardView:_stickerKeyboardView mode:TGMaterialChatKeyboardModeStickers];
    _stickerKeyboardView.enableAnimation = true;
}

- (void)selectSticker:(TGDocumentMediaAttachment *)sticker
{
    if (![sticker isKindOfClass:[TGDocumentMediaAttachment class]])
        return;
    TGCustomEmojiItem *item = [TGCustomEmojiSignals itemForDocument:sticker];
    if (item != nil)
    {
        [TGCustomEmojiSignals addRecentItem:item];
        if (_emojiSelected != nil)
            _emojiSelected(item);
        return;
    }
    [self setExpanded:false];
    if (_documentSelected != nil)
        _documentSelected(sticker, false);
}

- (void)showCommandsWithReplyMarkup:(TGBotReplyMarkup *)replyMarkup
{
    if (replyMarkup == nil)
        return;
    TGCommandKeyboardView *commandKeyboardView = [[TGCommandKeyboardView alloc] init];
    commandKeyboardView.matchDefaultHeight = replyMarkup.matchDefaultHeight;
    [commandKeyboardView setReplyMarkup:replyMarkup];
    __weak TGMaterialChatKeyboard *weakSelf = self;
    commandKeyboardView.commandActivated = ^(TGBotReplyMarkupButton *button, __unused int64_t userId, int32_t messageId)
    {
        __strong TGMaterialChatKeyboard *strongSelf = weakSelf;
        if (strongSelf.commandActivated != nil)
            strongSelf.commandActivated(button, messageId);
    };
    [self showKeyboardView:commandKeyboardView mode:TGMaterialChatKeyboardModeCommands];
}

- (void)showKeyboardView:(UIView<TGModernConversationKeyboardView> *)keyboardView mode:(TGMaterialChatKeyboardMode)mode
{
    TGViewController *hostController = _hostController;
    if (hostController == nil)
        return;
    [self removeKeyboardView];
    if (_containerView == nil)
    {
        _containerView = [[UIView alloc] init];
        _containerView.clipsToBounds = true;
        _containerView.backgroundColor = _presentation.pallete.backgroundColor;
        [hostController.view addSubview:_containerView];
    }
    _mode = mode;
    _keyboardView = keyboardView;
    keyboardView.presentation = _presentation;
    keyboardView.safeAreaInset = _safeAreaInset;
    _containerView.hidden = false;
    [_containerView addSubview:keyboardView];
    [self layoutInBounds:hostController.view.bounds];
    [keyboardView setVisible:true animated:false];
    [self notifyHeightChanged];
}

- (void)removeKeyboardView
{
    if (_keyboardView == nil)
        return;
    if (_expanded)
    {
        _expanded = false;
        [_keyboardView setExpanded:false];
    }
    [_keyboardView setVisible:false animated:false];
    if (_keyboardView == _stickerKeyboardView)
        _stickerKeyboardView.enableAnimation = false;
    [_keyboardView removeFromSuperview];
    _keyboardView = nil;
    _mode = TGMaterialChatKeyboardModeNone;
}

- (void)hide
{
    if (_keyboardView == nil)
        return;
    [_containerView endEditing:true];
    [self removeKeyboardView];
    _containerView.hidden = true;
    [self notifyHeightChanged];
}

- (void)setExpanded:(bool)expanded
{
    if (_keyboardView == nil || _expanded == expanded)
        return;
    _expanded = expanded;
    [_keyboardView setExpanded:expanded];
    [self layoutInBounds:_hostController.view.bounds];
    [self notifyHeightChanged];
}

- (void)notifyHeightChanged
{
    if (_heightChanged != nil)
        _heightChanged();
}

- (void)layoutInBounds:(CGRect)bounds
{
    if (_keyboardView == nil)
        return;
    CGFloat height = [self height];
    _containerView.frame = CGRectMake(0.0f, bounds.size.height - height, bounds.size.width, height);
    _keyboardView.frame = _containerView.bounds;
}

@end
