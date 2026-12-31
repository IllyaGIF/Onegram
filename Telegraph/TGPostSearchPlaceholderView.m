#import "TGPostSearchPlaceholderView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "TGPresentation.h"

static const CGFloat TGPostSearchPlaceholderSideInset = 24.0f;
static const CGFloat TGPostSearchPlaceholderButtonWidth = 282.0f;
static const CGFloat TGPostSearchPlaceholderButtonHeight = 50.0f;

@interface TGPostSearchPlaceholderView ()
{
    UILabel *_titleLabel;
    UILabel *_textLabel;
    TGModernButton *_button;
    UILabel *_buttonTitleLabel;
    UILabel *_buttonSubtitleLabel;
    UILabel *_footerLabel;
}

@end

@implementation TGPostSearchPlaceholderView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        _titleLabel = [self labelWithFont:TGSemiboldSystemFontOfSize(17.0f) numberOfLines:0];
        [self addSubview:_titleLabel];
        _textLabel = [self labelWithFont:TGSystemFontOfSize(15.0f) numberOfLines:0];
        [self addSubview:_textLabel];
        _footerLabel = [self labelWithFont:TGSystemFontOfSize(13.0f) numberOfLines:0];
        [self addSubview:_footerLabel];

        _button = [[TGModernButton alloc] init];
        _button.modernHighlight = true;
        _button.layer.cornerRadius = 10.0f;
        [_button addTarget:self action:@selector(buttonTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_button];
        _buttonTitleLabel = [self labelWithFont:TGSemiboldSystemFontOfSize(17.0f) numberOfLines:1];
        [_button addSubview:_buttonTitleLabel];
        _buttonSubtitleLabel = [self labelWithFont:TGSystemFontOfSize(12.0f) numberOfLines:1];
        _buttonSubtitleLabel.alpha = 0.7f;
        [_button addSubview:_buttonSubtitleLabel];
    }
    return self;
}

- (UILabel *)labelWithFont:(UIFont *)font numberOfLines:(NSInteger)numberOfLines
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = numberOfLines;
    label.lineBreakMode = numberOfLines == 1 ? NSLineBreakByTruncatingTail : NSLineBreakByWordWrapping;
    return label;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    TGPresentationPallete *pallete = presentation.pallete;
    _titleLabel.textColor = pallete.textColor;
    _textLabel.textColor = pallete.secondaryTextColor;
    _footerLabel.textColor = pallete.secondaryTextColor;
    _button.backgroundColor = pallete.accentColor;
    _buttonTitleLabel.textColor = pallete.accentContrastColor;
    _buttonSubtitleLabel.textColor = pallete.accentContrastColor;
}

- (void)setTitle:(NSString *)title text:(NSString *)text buttonTitle:(NSString *)buttonTitle buttonSubtitle:(NSString *)buttonSubtitle buttonEnabled:(bool)buttonEnabled footer:(NSString *)footer
{
    _titleLabel.text = title;
    _textLabel.text = text;
    _footerLabel.text = footer;
    _buttonTitleLabel.text = buttonTitle;
    _buttonSubtitleLabel.text = buttonSubtitle;
    _button.hidden = buttonTitle.length == 0;
    _button.enabled = buttonEnabled;
    _button.accessibilityLabel = buttonSubtitle.length == 0 ? buttonTitle : [[NSString alloc] initWithFormat:@"%@, %@", buttonTitle, buttonSubtitle];
    [self setNeedsLayout];
}

- (void)setButtonSubtitle:(NSString *)buttonSubtitle
{
    if (TGStringCompare(_buttonSubtitleLabel.text, buttonSubtitle))
        return;
    _buttonSubtitleLabel.text = buttonSubtitle;
    [self setNeedsLayout];
}

- (void)buttonTapped
{
    if (_buttonPressed != nil)
        _buttonPressed();
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    CGFloat width = MAX(1.0f, size.width - TGPostSearchPlaceholderSideInset * 2.0f);
    CGFloat titleHeight = CGCeil([_titleLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    CGFloat textHeight = CGCeil([_textLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    CGFloat footerHeight = _footerLabel.text.length == 0 ? 0.0f : CGCeil([_footerLabel sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    CGFloat textSpacing = _button.hidden ? 8.0f : 18.0f;

    CGFloat totalHeight = titleHeight + textSpacing + textHeight;
    if (!_button.hidden)
        totalHeight += 15.0f + TGPostSearchPlaceholderButtonHeight;
    if (footerHeight > 0.0f)
        totalHeight += 12.0f + footerHeight;

    CGFloat y = MAX(8.0f, CGFloor((size.height - totalHeight) / 2.0f));
    _titleLabel.frame = CGRectMake(TGPostSearchPlaceholderSideInset, y, width, titleHeight);
    y += titleHeight + textSpacing;
    _textLabel.frame = CGRectMake(TGPostSearchPlaceholderSideInset, y, width, textHeight);
    y += textHeight;
    if (!_button.hidden)
    {
        y += 15.0f;
        CGFloat buttonWidth = MIN(TGPostSearchPlaceholderButtonWidth, width);
        _button.frame = CGRectMake(CGFloor((size.width - buttonWidth) / 2.0f), y, buttonWidth, TGPostSearchPlaceholderButtonHeight);
        y += TGPostSearchPlaceholderButtonHeight;
        bool hasSubtitle = _buttonSubtitleLabel.text.length != 0;
        _buttonTitleLabel.frame = CGRectMake(10.0f, hasSubtitle ? 6.0f : 14.0f, buttonWidth - 20.0f, 22.0f);
        _buttonSubtitleLabel.frame = CGRectMake(10.0f, 28.0f, buttonWidth - 20.0f, 16.0f);
        _buttonSubtitleLabel.hidden = !hasSubtitle;
    }
    if (footerHeight > 0.0f)
        _footerLabel.frame = CGRectMake(TGPostSearchPlaceholderSideInset, y + 12.0f, width, footerHeight);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    UIView *result = [super hitTest:point withEvent:event];
    return result == self ? nil : result;
}

@end
