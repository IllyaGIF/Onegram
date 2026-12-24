#import "TGMessagesSelectionToolbar.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"

static const CGFloat TGMessagesSelectionToolbarHeight = 44.0f;
static const CGFloat TGMessagesSelectionToolbarEdgeInset = 16.0f;
static const CGFloat TGMessagesSelectionToolbarFontSize = 17.0f;
static const CGFloat TGMessagesSelectionToolbarHighlightedAlpha = 0.3f;

@interface TGMessagesSelectionToolbar ()
{
    UIView *_stripeView;
    UIButton *_readButton;
    UIButton *_deleteButton;
}

@end

@implementation TGMessagesSelectionToolbar

+ (CGFloat)contentHeight
{
    return TGMessagesSelectionToolbarHeight;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _stripeView = [[UIView alloc] init];
        [self addSubview:_stripeView];

        _readButton = [self buttonWithAction:@selector(readButtonPressed)];
        _deleteButton = [self buttonWithAction:@selector(deleteButtonPressed)];
        [_deleteButton setTitle:TGLocalized(@"Common.Delete") forState:UIControlStateNormal];
    }
    return self;
}

- (UIButton *)buttonWithAction:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.exclusiveTouch = true;
    button.titleLabel.font = TGSystemFontOfSize(TGMessagesSelectionToolbarFontSize);
    button.contentEdgeInsets = UIEdgeInsetsMake(0.0f, TGMessagesSelectionToolbarEdgeInset, 0.0f, TGMessagesSelectionToolbarEdgeInset);
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:button];
    return button;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    TGPresentationPallete *pallete = presentation.pallete;
    self.backgroundColor = pallete.barBackgroundColor;
    _stripeView.backgroundColor = pallete.barSeparatorColor;
    for (UIButton *button in @[_readButton, _deleteButton])
    {
        [button setTitleColor:pallete.navigationButtonColor forState:UIControlStateNormal];
        [button setTitleColor:[pallete.navigationButtonColor colorWithAlphaComponent:TGMessagesSelectionToolbarHighlightedAlpha] forState:UIControlStateHighlighted];
        [button setTitleColor:pallete.navigationDisabledButtonColor forState:UIControlStateDisabled];
    }
}

- (void)setReadTitle:(NSString *)readTitle enabled:(bool)enabled
{
    [_readButton setTitle:readTitle forState:UIControlStateNormal];
    _readButton.enabled = enabled;
    [self setNeedsLayout];
}

- (void)setDeleteEnabled:(bool)enabled
{
    _deleteButton.enabled = enabled;
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    _stripeView.frame = CGRectMake(0.0f, 0.0f, size.width, TGScreenPixel);
    CGFloat readWidth = CGCeil([_readButton sizeThatFits:CGSizeZero].width);
    CGFloat deleteWidth = CGCeil([_deleteButton sizeThatFits:CGSizeZero].width);
    _readButton.frame = CGRectMake(0.0f, 0.0f, readWidth, TGMessagesSelectionToolbarHeight);
    _deleteButton.frame = CGRectMake(size.width - deleteWidth, 0.0f, deleteWidth, TGMessagesSelectionToolbarHeight);
}

- (void)readButtonPressed
{
    if (_readPressed != nil)
        _readPressed();
}

- (void)deleteButtonPressed
{
    if (_deletePressed != nil)
        _deletePressed();
}

@end
