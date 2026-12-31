#import "TGStickerCollectionHeader.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"

@interface TGStickerCollectionHeader ()
{
    UILabel *_titleLabel;
    TGModernButton *_button;
    TGModernButton *_titleButton;
}
@end

@implementation TGStickerCollectionHeader

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textColor = UIColorRGB(0x949599);
        _titleLabel.font = TGBoldSystemFontOfSize(12.0f);
        [self addSubview:_titleLabel];
        
        _button = [[TGModernButton alloc] init];
        _button.adjustsImageWhenHighlighted = false;
        [_button addTarget:self action:@selector(buttonPressed) forControlEvents:UIControlEventTouchUpInside];
        _button.userInteractionEnabled = false;
        [self addSubview:_button];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    if (presentation == _presentation)
        return;
    
    _presentation = presentation;
    
    _titleLabel.textColor = presentation.pallete.chatInputKeyboardHeaderColor;
    [_titleButton setTitleColor:presentation.pallete.accentColor forState:UIControlStateNormal];
    
    UIImage *buttonImage = [_button imageForState:UIControlStateNormal];
    if (buttonImage != nil)
        [_button setImage:TGTintedImage(buttonImage, presentation.pallete.chatInputKeyboardHeaderColor) forState:UIControlStateNormal];
}

- (void)buttonPressed
{
    if (self.accessoryPressed)
        self.accessoryPressed();
}

- (void)setTitle:(NSString *)title
{
    _title = title;
    
    _titleLabel.text = [title uppercaseString];
}

- (void)setAccessoryTitle:(NSString *)accessoryTitle
{
    _accessoryTitle = accessoryTitle;
    if (accessoryTitle.length != 0 && _titleButton == nil)
    {
        _titleButton = [[TGModernButton alloc] init];
        _titleButton.titleLabel.font = TGBoldSystemFontOfSize(12.0f);
        [_titleButton setTitleColor:_presentation.pallete.accentColor ?: TGAccentColor() forState:UIControlStateNormal];
        [_titleButton addTarget:self action:@selector(buttonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_titleButton];
    }
    [_titleButton setTitle:[accessoryTitle uppercaseString] forState:UIControlStateNormal];
    _titleButton.hidden = accessoryTitle.length == 0;
    [self setNeedsLayout];
}

- (UIImage *)icon
{
    return [_button imageForState:UIControlStateNormal];
}

- (void)setIcon:(UIImage *)icon
{
    _button.userInteractionEnabled = icon != nil;
    if (_presentation != nil)
        [_button setImage:TGTintedImage(icon, _presentation.pallete.chatInputKeyboardHeaderColor) forState:UIControlStateNormal];
    else
        [_button setImage:icon forState:UIControlStateNormal];
}

- (void)layoutSubviews
{
    _titleLabel.frame = CGRectMake(13.0f, self.frame.size.height - 16.0f, self.bounds.size.width - 13.0 - self.frame.size.height - 10.0f, 16.0f);
    _button.frame = CGRectMake(self.frame.size.width - self.frame.size.height - 9.0f, 3.0f + TGScreenPixel, self.frame.size.height, self.frame.size.height);
    if (_titleButton != nil && !_titleButton.hidden)
    {
        CGFloat buttonWidth = CGCeil([_titleButton sizeThatFits:self.bounds.size].width) + 26.0f;
        _titleButton.frame = CGRectMake(self.bounds.size.width - buttonWidth, 0.0f, buttonWidth, self.bounds.size.height + 8.0f);
        CGRect titleFrame = _titleLabel.frame;
        titleFrame.size.width = MAX(0.0f, self.bounds.size.width - buttonWidth - titleFrame.origin.x);
        _titleLabel.frame = titleFrame;
    }
}

@end
