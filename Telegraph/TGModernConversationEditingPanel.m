#import "TGModernConversationEditingPanel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "TGPresentation.h"
#import "TGCurrentStyle.h"
#import "TGGlossyMessagesStyle.h"

static const CGFloat TGModernConversationEditingPanelCurrentButtonSide = 40.0f;
static const CGFloat TGModernConversationEditingPanelCurrentInset = 8.0f;
static const CGFloat TGModernConversationEditingPanelCurrentVerticalInset = 6.0f;

static const CGFloat TGGlossyToolbarHeight = 44.0f;
static const CGFloat TGGlossyToolbarEdgeMargin = 12.0f;
static const CGFloat TGGlossyToolbarButtonHeight = 30.0f;
static const CGFloat TGGlossyToolbarButtonWidth = 130.0f;
static const CGFloat TGGlossyToolbarAlternateButtonWidth = 107.0f;
static const CGFloat TGGlossyToolbarPadButtonWidth = 150.0f;
static const CGFloat TGGlossyToolbarPadButtonSpacing = 18.0f;

static const CGFloat TGTelegramToolbarHeight = 43.0f;
static const CGFloat TGTelegramToolbarEdgeMargin = 9.0f;
static const CGFloat TGTelegramToolbarButtonSpacing = 8.0f;
static const CGFloat TGTelegramToolbarButtonHeight = 32.0f;
static const CGFloat TGTelegramToolbarIconWidth = 44.0f;

@interface TGGlossyToolbarButton : UIButton
{
    UIImageView *_glyphView;
    UILabel *_captionLabel;
}

- (instancetype)initWithDestructive:(bool)destructive;
- (void)setCaption:(NSString *)caption;
- (void)applyTelegramAppearance:(TGPresentation *)presentation destructive:(bool)destructive;

@end

@implementation TGGlossyToolbarButton

- (instancetype)initWithDestructive:(bool)destructive
{
    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, TGGlossyToolbarButtonWidth, TGGlossyToolbarButtonHeight)];
    if (self != nil)
    {
        self.exclusiveTouch = true;
        [self setBackgroundImage:[TGGlossyMessagesStyle toolbarButtonImageDestructive:destructive highlighted:false] forState:UIControlStateNormal];
        [self setBackgroundImage:[TGGlossyMessagesStyle toolbarButtonImageDestructive:destructive highlighted:true] forState:UIControlStateHighlighted];
        
        _glyphView = [[UIImageView alloc] initWithImage:[TGGlossyMessagesStyle toolbarIconImageDestructive:destructive]];
        [self addSubview:_glyphView];
        
        _captionLabel = [[UILabel alloc] init];
        _captionLabel.backgroundColor = [UIColor clearColor];
        _captionLabel.opaque = false;
        _captionLabel.textColor = [UIColor whiteColor];
        _captionLabel.font = [UIFont boldSystemFontOfSize:12.0f];
        _captionLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [self addSubview:_captionLabel];
    }
    return self;
}

- (void)setCaption:(NSString *)caption
{
    if ([_captionLabel.text isEqualToString:caption])
        return;
    _captionLabel.text = caption;
    self.accessibilityLabel = caption;
    [self setNeedsLayout];
}

- (void)applyTelegramAppearance:(TGPresentation *)presentation destructive:(bool)destructive
{
    [self setBackgroundImage:[presentation.images classicEditingButtonImageDestructive:destructive highlighted:false] forState:UIControlStateNormal];
    [self setBackgroundImage:[presentation.images classicEditingButtonImageDestructive:destructive highlighted:true] forState:UIControlStateHighlighted];
    self.adjustsImageWhenDisabled = false;
    _glyphView.image = [presentation.images classicEditingIconImageDestructive:destructive];
    _captionLabel.font = [UIFont boldSystemFontOfSize:13.0f];
    _captionLabel.shadowColor = destructive ? UIColorRGBA(0x9e0a01, 0.3f) : UIColorRGBA(0x3c6696, 0.5f);
    _captionLabel.shadowOffset = CGSizeMake(0.0f, -1.0f);
    [self setNeedsLayout];
}

- (void)setEnabled:(BOOL)enabled
{
    [super setEnabled:enabled];
    _glyphView.alpha = enabled ? 1.0f : 0.5f;
    _captionLabel.alpha = enabled ? 1.0f : 0.5f;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGSize size = self.bounds.size;
    CGSize glyphSize = _glyphView.image.size;
    CGSize captionSize = [_captionLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
    CGFloat availableWidth = size.width - 8.0f;
    CGFloat spacing = MAX(3.0f, MIN(12.0f, availableWidth - glyphSize.width - captionSize.width));
    captionSize.width = MAX(0.0f, MIN(captionSize.width, availableWidth - glyphSize.width - spacing));
    CGFloat contentWidth = glyphSize.width + spacing + captionSize.width;
    CGFloat originX = CGFloor((size.width - contentWidth) / 2.0f + 0.5f);
    _glyphView.frame = CGRectMake(originX, CGFloor((size.height - glyphSize.height) / 2.0f) - 1.0f, glyphSize.width, glyphSize.height);
    _captionLabel.frame = CGRectMake(originX + glyphSize.width + spacing, CGFloor((size.height - captionSize.height) / 2.0f), captionSize.width, captionSize.height);
    [self bringSubviewToFront:_glyphView];
    [self bringSubviewToFront:_captionLabel];
}

@end

@interface TGModernConversationEditingPanel ()
{
    UIEdgeInsets _safeAreaInset;
 
    UIButton *_reportButton;
    UIButton *_deleteButton;
    UIButton *_forwardButton;
    UIButton *_shareButton;
    
    CALayer *_stripeLayer;
    
    bool _current;
    NSArray *_currentGlassViews;
    
    bool _glossy;
    bool _telegramStyle;
    UIImageView *_glossyBackgroundView;
    UIImageView *_glossyShadowView;
}

@end

@implementation TGModernConversationEditingPanel

- (CGFloat)baseHeight
{
    if ([TGPresentation currentStyle])
        return TGModernConversationEditingPanelCurrentButtonSide + TGModernConversationEditingPanelCurrentVerticalInset * 2.0f;
    
    if ([TGPresentation glossyMessagesStyle])
        return TGGlossyToolbarHeight;
    
    if ([TGPresentation classicTelegramStyle])
        return TGTelegramToolbarHeight;
    
    static CGFloat value = 0.0f;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        value = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone ? 45.0f : 56.0f;
    });
    
    return value;
}

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, frame.size.width, [self baseHeight])];
    if (self)
    {
        self.backgroundColor = UIColorRGB(0xf7f7f7);
        
        _stripeLayer = [[CALayer alloc] init];
        _stripeLayer.backgroundColor = UIColorRGB(0xb2b2b2).CGColor;
        [self.layer addSublayer:_stripeLayer];
        
        _glossy = [TGPresentation glossyMessagesStyle];
        _telegramStyle = [TGPresentation classicTelegramStyle];
        if (_glossy)
        {
            _glossyShadowView = [[UIImageView alloc] initWithImage:[TGGlossyMessagesStyle toolbarShadowImage]];
            [self addSubview:_glossyShadowView];
            _glossyBackgroundView = [[UIImageView alloc] initWithImage:[TGGlossyMessagesStyle toolbarBackgroundImage]];
            [self addSubview:_glossyBackgroundView];
            _deleteButton = [[TGGlossyToolbarButton alloc] initWithDestructive:true];
            _forwardButton = [[TGGlossyToolbarButton alloc] initWithDestructive:false];
        }
        else if (_telegramStyle)
        {
            _glossyShadowView = [[UIImageView alloc] init];
            [self addSubview:_glossyShadowView];
            _glossyBackgroundView = [[UIImageView alloc] init];
            [self addSubview:_glossyBackgroundView];
            _deleteButton = [[TGGlossyToolbarButton alloc] initWithDestructive:true];
            _forwardButton = [[TGGlossyToolbarButton alloc] initWithDestructive:false];
        }
        else
        {
            _deleteButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 52.0f, [self baseHeight])];
            _deleteButton.adjustsImageWhenDisabled = false;
            _deleteButton.adjustsImageWhenHighlighted = false;
            _forwardButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 56.0f, [self baseHeight])];
            _forwardButton.adjustsImageWhenDisabled = false;
            _forwardButton.adjustsImageWhenHighlighted = false;
        }
        [_deleteButton addTarget:self action:@selector(deleteButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_deleteButton];
        
        _reportButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 52.0f, [self baseHeight])];
        _reportButton.adjustsImageWhenDisabled = false;
        _reportButton.adjustsImageWhenHighlighted = false;
        [_reportButton addTarget:self action:@selector(reportButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_reportButton];
        
        [_forwardButton addTarget:self action:@selector(forwardButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_forwardButton];
        
        _shareButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 56.0f, [self baseHeight])];
        _shareButton.adjustsImageWhenDisabled = false;
        _shareButton.adjustsImageWhenHighlighted = false;
        [_shareButton addTarget:self action:@selector(shareButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_shareButton];
        
        if (_glossy || _telegramStyle)
            [self setSelectedCount:0];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    _current = [TGPresentation currentStyle];
    self.backgroundColor = _current ? [UIColor clearColor] : (_glossy ? [TGGlossyMessagesStyle toolbarExtensionColor] : presentation.pallete.barBackgroundColor);
    _stripeLayer.backgroundColor = presentation.pallete.barSeparatorColor.CGColor;
    _stripeLayer.hidden = _current || _glossy || _telegramStyle;
    if (_current && _currentGlassViews == nil)
    {
        NSMutableArray *glassViews = [[NSMutableArray alloc] init];
        for (UIButton *button in [self currentButtons])
        {
            OGCurrentGlassView *glassView = [[OGCurrentGlassView alloc] init];
            glassView.userInteractionEnabled = false;
            [self insertSubview:glassView belowSubview:button];
            [glassViews addObject:glassView];
        }
        _currentGlassViews = glassViews;
    }
    for (OGCurrentGlassView *glassView in _currentGlassViews)
    {
        [TGCurrentStyle configureGlassView:glassView dark:presentation.pallete.isDark];
        glassView.cornerRadius = TGModernConversationEditingPanelCurrentButtonSide / 2.0f;
    }
    [self setNeedsLayout];
    
    [_reportButton setImage:presentation.images.chatTitleReportIcon forState:UIControlStateNormal];
    
    if (_telegramStyle)
    {
        _glossyShadowView.image = presentation.images.classicInputPanelShadowImage;
        _glossyBackgroundView.image = presentation.images.classicInputPanelBackgroundImage;
        if ([TGPresentation classicTelegramArtworkStyle])
            self.backgroundColor = UIColorRGB(0xdfe3e8);
        [(TGGlossyToolbarButton *)_deleteButton applyTelegramAppearance:presentation destructive:true];
        [(TGGlossyToolbarButton *)_forwardButton applyTelegramAppearance:presentation destructive:false];
    }
    else if (!_glossy)
    {
        [_deleteButton setImage:presentation.images.chatEditDeleteIcon forState:UIControlStateNormal];
        [_deleteButton setImage:presentation.images.chatEditDeleteDisabledIcon forState:UIControlStateDisabled];
        
        [_forwardButton setImage:presentation.images.chatEditForwardIcon forState:UIControlStateNormal];
        [_forwardButton setImage:presentation.images.chatEditForwardDisabledIcon forState:UIControlStateDisabled];
    }
    
    [_shareButton setImage:presentation.images.chatEditShareIcon forState:UIControlStateNormal];
    [_shareButton setImage:presentation.images.chatEditShareDisabledIcon forState:UIControlStateDisabled];
}

- (void)setReportingEnabled:(bool)reportingEnabled
{
    _reportButton.hidden = !reportingEnabled;
    [self setNeedsLayout];
}

- (void)setForwardingEnabled:(bool)forwardingEnabled
{
    _forwardButton.hidden = !forwardingEnabled;
    [self setNeedsLayout];
}

- (void)setDeleteEnabled:(bool)deleteEnabled {
    _deleteButton.hidden = !deleteEnabled;
    [self setNeedsLayout];
}

- (void)setShareEnabled:(bool)shareEnabled
{
    _shareButton.hidden = !shareEnabled;
    [self setNeedsLayout];
}

- (void)setActionsEnabled:(bool)actionsEnabled
{
    _deleteButton.enabled = actionsEnabled;
    _reportButton.enabled = actionsEnabled;
    _forwardButton.enabled = actionsEnabled;
    _shareButton.enabled = actionsEnabled;
}

- (void)setSelectedCount:(NSUInteger)selectedCount
{
    if (!_glossy && !_telegramStyle)
        return;
    
    NSString *deleteCaption = TGLocalized(@"Common.Delete");
    NSString *forwardCaption = TGLocalized(@"Conversation.ContextMenuForward");
    if (selectedCount != 0)
    {
        NSString *count = [NSString stringWithFormat:@"%lu", (unsigned long)selectedCount];
        deleteCaption = [NSString stringWithFormat:TGLocalized(@"MessagesStyle.DeleteWithCount"), count];
        forwardCaption = [NSString stringWithFormat:TGLocalized(@"MessagesStyle.ForwardWithCount"), count];
    }
    [(TGGlossyToolbarButton *)_deleteButton setCaption:deleteCaption];
    [(TGGlossyToolbarButton *)_forwardButton setCaption:forwardCaption];
}

- (void)adjustForSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight duration:(NSTimeInterval)duration animationCurve:(int)animationCurve contentAreaHeight:(CGFloat)contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    [self _adjustForSize:size keyboardHeight:keyboardHeight duration:duration animationCurve:animationCurve contentAreaHeight:contentAreaHeight safeAreaInset:safeAreaInset];
}

- (void)_adjustForSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight duration:(NSTimeInterval)duration animationCurve:(int)animationCurve contentAreaHeight:(CGFloat)__unused contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    
    dispatch_block_t block = ^
    {
        CGSize messageAreaSize = size;
        
        self.frame = CGRectMake(0, messageAreaSize.height - keyboardHeight - [self baseHeight] - safeAreaInset.bottom, messageAreaSize.width, [self baseHeight] + safeAreaInset.bottom);
        [self layoutSubviews];
    };
    
    if (duration > DBL_EPSILON)
        [UIView animateWithDuration:duration delay:0 options:animationCurve << 16 animations:block completion:nil];
    else
        block();
}

- (void)changeToSize:(CGSize)size keyboardHeight:(CGFloat)keyboardHeight duration:(NSTimeInterval)duration contentAreaHeight:(CGFloat)contentAreaHeight safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    [self _adjustForSize:size keyboardHeight:keyboardHeight duration:duration animationCurve:0 contentAreaHeight:contentAreaHeight safeAreaInset:safeAreaInset];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    if (_glossy)
    {
        [self layoutGlossyButtons];
        return;
    }
    if (_telegramStyle)
    {
        [self layoutTelegramButtons];
        return;
    }
    
    _stripeLayer.frame = CGRectMake(0.0f, -TGRetinaPixel, self.frame.size.width, TGRetinaPixel);
    
    if (_deleteButton.hidden && !_reportButton.hidden)
    {
        _reportButton.frame = CGRectMake(_safeAreaInset.left, 0.0f, 56.0f, [self baseHeight]);
        _shareButton.frame = CGRectMake(floor((self.frame.size.width - 56.0f) / 2.0f), 0.0f, 56.0f, [self baseHeight]);
        _forwardButton.frame = CGRectMake(self.frame.size.width - 56.0f - _safeAreaInset.right, 0.0f, 56.0f, [self baseHeight]);
    }
    else
    {
        if (_reportButton.hidden)
        {
            _deleteButton.frame = CGRectMake(_safeAreaInset.left, 0.0f, 56.0f, [self baseHeight]);
            _shareButton.frame = CGRectMake(floor((self.frame.size.width - 56.0f) / 2.0f), 0.0f, 56.0f, [self baseHeight]);
            _forwardButton.frame = CGRectMake(self.frame.size.width - 56.0f - _safeAreaInset.right, 0.0f, 56.0f, [self baseHeight]);
        }
        else
        {
            CGFloat spacing = (self.frame.size.width - _safeAreaInset.left - _safeAreaInset.right - 56.0f) / 5.0f;
            
            _deleteButton.frame = CGRectMake(_safeAreaInset.left, 0.0f, 56.0f, [self baseHeight]);
            _reportButton.frame = CGRectMake(floor((self.frame.size.width - 56.0f) / 2.0f) - spacing, 0.0f, 56.0f, [self baseHeight]);
            _shareButton.frame = CGRectMake(floor((self.frame.size.width - 56.0f) / 2.0f) + spacing, 0.0f, 56.0f, [self baseHeight]);
            _forwardButton.frame = CGRectMake(self.frame.size.width - 56.0f - _safeAreaInset.right, 0.0f, 56.0f, [self baseHeight]);
        }
    }
    
    if (_current)
        [self layoutCurrentButtons];
    else
    {
        for (OGCurrentGlassView *glassView in _currentGlassViews)
            glassView.hidden = true;
    }
}

- (void)layoutTelegramButtons
{
    CGFloat width = self.frame.size.width;
    CGFloat shadowHeight = _glossyShadowView.image.size.height;
    _glossyShadowView.frame = CGRectMake(0.0f, -shadowHeight, width, shadowHeight);
    _glossyBackgroundView.frame = CGRectMake(0.0f, 0.0f, width, TGTelegramToolbarHeight);
    
    CGFloat minX = _safeAreaInset.left + TGTelegramToolbarEdgeMargin;
    CGFloat maxX = width - _safeAreaInset.right - TGTelegramToolbarEdgeMargin;
    NSMutableArray *iconButtons = [[NSMutableArray alloc] init];
    if (!_reportButton.hidden)
        [iconButtons addObject:_reportButton];
    if (!_shareButton.hidden)
        [iconButtons addObject:_shareButton];
    
    CGFloat iconsWidth = iconButtons.count * TGTelegramToolbarIconWidth;
    CGFloat buttonWidth = CGFloor((maxX - minX - MAX(TGTelegramToolbarButtonSpacing, iconsWidth)) / 2.0f);
    CGFloat buttonY = CGFloor((TGTelegramToolbarHeight - TGTelegramToolbarButtonHeight) / 2.0f) + 1.0f;
    _deleteButton.frame = CGRectMake(minX, buttonY, buttonWidth, TGTelegramToolbarButtonHeight);
    _forwardButton.frame = CGRectMake(maxX - buttonWidth, buttonY, buttonWidth, TGTelegramToolbarButtonHeight);
    
    CGFloat iconX = minX + buttonWidth;
    for (UIButton *button in iconButtons)
    {
        button.frame = CGRectMake(iconX, 0.0f, TGTelegramToolbarIconWidth, TGTelegramToolbarHeight);
        iconX += TGTelegramToolbarIconWidth;
    }
}

- (void)layoutGlossyButtons
{
    CGFloat width = self.frame.size.width;
    CGFloat shadowHeight = _glossyShadowView.image.size.height;
    _glossyShadowView.frame = CGRectMake(0.0f, -shadowHeight, width, shadowHeight);
    _glossyBackgroundView.frame = CGRectMake(0.0f, 0.0f, width, TGGlossyToolbarHeight);
    
    CGFloat minX = _safeAreaInset.left + TGGlossyToolbarEdgeMargin;
    CGFloat maxX = width - _safeAreaInset.right - TGGlossyToolbarEdgeMargin;
    CGFloat buttonY = CGFloor((TGGlossyToolbarHeight - TGGlossyToolbarButtonHeight) / 2.0f);
    
    if (TGIsPad())
    {
        CGFloat buttonsWidth = TGGlossyToolbarPadButtonWidth * 2.0f + TGGlossyToolbarPadButtonSpacing;
        CGFloat originX = CGFloor((width - buttonsWidth) / 2.0f);
        _deleteButton.frame = CGRectMake(originX, buttonY, TGGlossyToolbarPadButtonWidth, TGGlossyToolbarButtonHeight);
        _forwardButton.frame = CGRectMake(originX + TGGlossyToolbarPadButtonWidth + TGGlossyToolbarPadButtonSpacing, buttonY, TGGlossyToolbarPadButtonWidth, TGGlossyToolbarButtonHeight);
        _reportButton.frame = CGRectMake(_safeAreaInset.left, 0.0f, TGGlossyToolbarHeight, TGGlossyToolbarHeight);
        _shareButton.frame = CGRectMake(width - _safeAreaInset.right - TGGlossyToolbarHeight, 0.0f, TGGlossyToolbarHeight, TGGlossyToolbarHeight);
        return;
    }
    
    bool showsBothIcons = !_reportButton.hidden && !_shareButton.hidden;
    CGFloat buttonWidth = showsBothIcons ? TGGlossyToolbarAlternateButtonWidth : TGGlossyToolbarButtonWidth;
    _deleteButton.frame = CGRectMake(minX, buttonY, buttonWidth, TGGlossyToolbarButtonHeight);
    _forwardButton.frame = CGRectMake(maxX - buttonWidth, buttonY, buttonWidth, TGGlossyToolbarButtonHeight);
    
    CGFloat iconsX = minX + buttonWidth;
    CGFloat iconsWidth = maxX - minX - buttonWidth * 2.0f;
    if (showsBothIcons)
    {
        CGFloat iconWidth = CGFloor(iconsWidth / 2.0f);
        _reportButton.frame = CGRectMake(iconsX, 0.0f, iconWidth, TGGlossyToolbarHeight);
        _shareButton.frame = CGRectMake(iconsX + iconWidth, 0.0f, iconWidth, TGGlossyToolbarHeight);
    }
    else
    {
        _reportButton.frame = CGRectMake(iconsX, 0.0f, iconsWidth, TGGlossyToolbarHeight);
        _shareButton.frame = _reportButton.frame;
    }
}

- (NSArray *)currentButtons
{
    return @[_deleteButton, _reportButton, _forwardButton, _shareButton];
}

- (void)layoutCurrentButtons
{
    CGFloat side = TGModernConversationEditingPanelCurrentButtonSide;
    CGFloat minX = _safeAreaInset.left + TGModernConversationEditingPanelCurrentInset;
    CGFloat maxX = self.frame.size.width - _safeAreaInset.right - TGModernConversationEditingPanelCurrentInset;
    CGFloat top = CGFloor(([self baseHeight] - side) / 2.0f);
    NSArray *buttons = [self currentButtons];
    for (NSUInteger index = 0; index < buttons.count; index++)
    {
        UIButton *button = buttons[index];
        CGFloat originX = MAX(minX, MIN(maxX - side, CGFloor(CGRectGetMidX(button.frame) - side / 2.0f)));
        button.frame = CGRectMake(originX, top, side, side);
        if (index < _currentGlassViews.count)
        {
            OGCurrentGlassView *glassView = _currentGlassViews[index];
            glassView.hidden = !_current || button.hidden;
            glassView.frame = button.frame;
        }
    }
}

#pragma mark -

- (void)deleteButtonPressed
{
    id<TGModernConversationEditingPanelDelegate> delegate = (id<TGModernConversationEditingPanelDelegate>)self.delegate;
    if ([delegate respondsToSelector:@selector(editingPanelRequestedDeleteMessages:)])
        [delegate editingPanelRequestedDeleteMessages:self];
}

- (void)reportButtonPressed
{
    id<TGModernConversationEditingPanelDelegate> delegate = (id<TGModernConversationEditingPanelDelegate>)self.delegate;
    if ([delegate respondsToSelector:@selector(editingPanelRequestedReportMessages:)])
        [delegate editingPanelRequestedReportMessages:self];
}

- (void)forwardButtonPressed
{
    id<TGModernConversationEditingPanelDelegate> delegate = (id<TGModernConversationEditingPanelDelegate>)self.delegate;
    if ([delegate respondsToSelector:@selector(editingPanelRequestedForwardMessages:)])
        [delegate editingPanelRequestedForwardMessages:self];
}

- (void)shareButtonPressed
{
    id<TGModernConversationEditingPanelDelegate> delegate = (id<TGModernConversationEditingPanelDelegate>)self.delegate;
    if ([delegate respondsToSelector:@selector(editingPanelRequestedShareMessages:)])
        [delegate editingPanelRequestedShareMessages:self];
}

@end
