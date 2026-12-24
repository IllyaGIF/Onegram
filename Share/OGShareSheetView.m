#import "OGShareSheetView.h"
#import "OGShareStyle.h"

static const CGFloat OGShareSheetMargin = 10.0f;
static const CGFloat OGShareSheetSpacing = 8.0f;
static const CGFloat OGShareSheetCornerRadius = 14.0f;
static const CGFloat OGShareSheetButtonHeight = 57.0f;
static const CGFloat OGShareSheetMaximumWidth = 414.0f;
static const CGFloat OGShareSheetMinimumCardHeight = 200.0f;
static const NSTimeInterval OGShareSheetAnimationDuration = 0.3;
static const UIViewAnimationOptions OGShareSheetAnimationOptions = 7 << 16;

@implementation OGShareSheetView
{
    UIControl *_dimView;
    UIView *_containerView;
    UIButton *_cancelButton;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _dimView = [[UIControl alloc] init];
        _dimView.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.4f];
        [_dimView addTarget:self action:@selector(cancelPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_dimView];

        _containerView = [[UIView alloc] init];
        [self addSubview:_containerView];

        _cardView = [[UIView alloc] init];
        _cardView.backgroundColor = [UIColor whiteColor];
        _cardView.layer.cornerRadius = OGShareSheetCornerRadius;
        _cardView.clipsToBounds = true;
        [_containerView addSubview:_cardView];

        _cancelButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _cancelButton.backgroundColor = [UIColor whiteColor];
        _cancelButton.layer.cornerRadius = OGShareSheetCornerRadius;
        _cancelButton.titleLabel.font = OGShareMediumFont(20.0f);
        [_cancelButton setTitle:NSLocalizedString(@"Common.Cancel", nil) forState:UIControlStateNormal];
        [_cancelButton setTitleColor:OGShareAccentColor() forState:UIControlStateNormal];
        [_cancelButton setTitleColor:[OGShareAccentColor() colorWithAlphaComponent:0.5f] forState:UIControlStateHighlighted];
        [_cancelButton addTarget:self action:@selector(cancelPressed) forControlEvents:UIControlEventTouchUpInside];
        [_containerView addSubview:_cancelButton];
    }
    return self;
}

- (void)cancelPressed
{
    if (_cancelled != nil)
        _cancelled();
}

- (void)setContentInsets:(UIEdgeInsets)contentInsets
{
    _contentInsets = contentInsets;
    [self setNeedsLayout];
}

- (CGAffineTransform)hiddenTransform
{
    return CGAffineTransformMakeTranslation(0.0f, self.bounds.size.height - _containerView.frame.origin.y);
}

- (void)presentAnimated
{
    [self layoutIfNeeded];
    _dimView.alpha = 0.0f;
    _containerView.transform = [self hiddenTransform];
    [UIView animateWithDuration:OGShareSheetAnimationDuration delay:0.0 options:OGShareSheetAnimationOptions animations:^
    {
        self->_dimView.alpha = 1.0f;
        self->_containerView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)dismissWithCompletion:(void (^)(void))completion
{
    self.userInteractionEnabled = false;
    [self endEditing:true];
    [UIView animateWithDuration:OGShareSheetAnimationDuration delay:0.0 options:OGShareSheetAnimationOptions animations:^
    {
        self->_dimView.alpha = 0.0f;
        self->_containerView.transform = [self hiddenTransform];
    } completion:^(__unused BOOL finished)
    {
        completion();
    }];
}

- (void)updateLayoutAnimated:(bool)animated
{
    [self setNeedsLayout];
    if (!animated)
        return;
    [UIView animateWithDuration:OGShareSheetAnimationDuration delay:0.0 options:OGShareSheetAnimationOptions | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^
    {
        [self layoutIfNeeded];
    } completion:nil];
}

- (CGFloat)cardHeightForWidth:(CGFloat)__unused width
{
    return 0.0f;
}

- (void)layoutCard
{
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    _dimView.frame = self.bounds;

    CGFloat width = MIN(size.width - _contentInsets.left - _contentInsets.right - OGShareSheetMargin * 2.0f, OGShareSheetMaximumWidth);
    CGFloat bottom = size.height - _contentInsets.bottom - OGShareSheetMargin;
    CGFloat cancelHeight = OGShareSheetSpacing + OGShareSheetButtonHeight;
    CGFloat availableHeight = bottom - _contentInsets.top - OGShareSheetMargin - cancelHeight;
    CGFloat preferredHeight = [self cardHeightForWidth:width];
    bool hidesCancelButton = availableHeight < MIN(preferredHeight, OGShareSheetMinimumCardHeight);
    if (hidesCancelButton)
    {
        availableHeight += cancelHeight;
        cancelHeight = 0.0f;
    }
    CGFloat cardHeight = MAX(0.0f, MIN(availableHeight, preferredHeight));
    CGFloat height = cardHeight + cancelHeight;

    _containerView.bounds = CGRectMake(0.0f, 0.0f, width, height);
    _containerView.center = CGPointMake((CGFloat)floor(size.width / 2.0f), bottom - height / 2.0f);
    _cardView.frame = CGRectMake(0.0f, 0.0f, width, cardHeight);
    _cancelButton.alpha = hidesCancelButton ? 0.0f : 1.0f;
    _cancelButton.frame = CGRectMake(0.0f, cardHeight + OGShareSheetSpacing, width, OGShareSheetButtonHeight);
    [self layoutCard];
}

@end
