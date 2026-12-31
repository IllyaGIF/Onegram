#import "TGSessionReviewTitlePanel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "TGPresentation.h"

static const CGFloat TGSessionReviewSideInset = 14.0f;
static const CGFloat TGSessionReviewTopInset = 9.0f;
static const CGFloat TGSessionReviewSpacing = 2.0f;
static const CGFloat TGSessionReviewButtonHeight = 40.0f;

@interface TGSessionReviewTitlePanel ()
{
    UILabel *_titleLabel;
    UILabel *_textLabel;
    TGModernButton *_confirmButton;
    TGModernButton *_rejectButton;
    UIView *_separatorView;
}

@end

@implementation TGSessionReviewTitlePanel

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _titleLabel = [self labelWithFont:TGMediumSystemFontOfSize(15.0f)];
        _textLabel = [self labelWithFont:TGSystemFontOfSize(14.0f)];
        _confirmButton = [self buttonWithTitle:TGLocalized(@"ChatList.SessionReview.PanelConfirm") action:@selector(confirmPressed)];
        _rejectButton = [self buttonWithTitle:TGLocalized(@"ChatList.SessionReview.PanelReject") action:@selector(rejectPressed)];
        _separatorView = [[UIView alloc] init];
        [self addSubview:_separatorView];
    }
    return self;
}

- (UILabel *)labelWithFont:(UIFont *)font
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentCenter;
    [self addSubview:label];
    return label;
}

- (TGModernButton *)buttonWithTitle:(NSString *)title action:(SEL)action
{
    TGModernButton *button = [[TGModernButton alloc] init];
    button.titleLabel.font = TGMediumSystemFontOfSize(15.0f);
    button.titleLabel.adjustsFontSizeToFitWidth = true;
    [button setTitle:title forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:button];
    return button;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    TGPresentationPallete *pallete = presentation.pallete;
    bool usesGlass = [self usesCurrentGlass];
    self.backgroundColor = usesGlass ? [UIColor clearColor] : pallete.navigationPanelBackgroundColor;
    _separatorView.backgroundColor = pallete.barSeparatorColor;
    _separatorView.hidden = usesGlass;
    _titleLabel.textColor = pallete.navigationTitleColor;
    _textLabel.textColor = pallete.navigationSubtitleColor;
    [_confirmButton setTitleColor:pallete.collectionMenuAccentColor forState:UIControlStateNormal];
    [_rejectButton setTitleColor:pallete.collectionMenuDestructiveColor forState:UIControlStateNormal];
}

- (CGFloat)heightOfLabel:(UILabel *)label width:(CGFloat)width
{
    return CGCeil([label.text sizeWithFont:label.font constrainedToSize:CGSizeMake(width, CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping].height);
}

- (void)setTitle:(NSString *)title text:(NSString *)text width:(CGFloat)width
{
    _titleLabel.text = title;
    _textLabel.text = text;
    CGFloat contentWidth = MAX(1.0f, width - TGSessionReviewSideInset * 2.0f);
    CGFloat height = TGSessionReviewTopInset + [self heightOfLabel:_titleLabel width:contentWidth] + TGSessionReviewSpacing + [self heightOfLabel:_textLabel width:contentWidth] + TGSessionReviewButtonHeight;
    self.frame = CGRectMake(0.0f, 0.0f, width, height);
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat left = self.safeAreaInset.left + TGSessionReviewSideInset;
    CGFloat width = MAX(1.0f, self.frame.size.width - left - self.safeAreaInset.right - TGSessionReviewSideInset);
    CGFloat buttonTop = self.frame.size.height - TGSessionReviewButtonHeight;
    CGFloat buttonWidth = CGFloor(width / 2.0f);
    CGFloat titleHeight = [self heightOfLabel:_titleLabel width:width];
    CGFloat textTop = TGSessionReviewTopInset + titleHeight + TGSessionReviewSpacing;
    _titleLabel.frame = CGRectMake(left, TGSessionReviewTopInset, width, titleHeight);
    _textLabel.frame = CGRectMake(left, textTop, width, MAX(0.0f, buttonTop - textTop));
    _confirmButton.frame = CGRectMake(left, buttonTop, buttonWidth, TGSessionReviewButtonHeight);
    _rejectButton.frame = CGRectMake(left + buttonWidth, buttonTop, buttonWidth, TGSessionReviewButtonHeight);
    _separatorView.frame = CGRectMake(0.0f, self.frame.size.height - TGScreenPixel, self.frame.size.width, TGScreenPixel);
}

- (void)confirmPressed
{
    if (_confirmed != nil)
        _confirmed();
}

- (void)rejectPressed
{
    if (_rejected != nil)
        _rejected();
}

@end
