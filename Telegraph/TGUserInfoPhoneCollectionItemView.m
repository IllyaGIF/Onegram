#import "TGUserInfoPhoneCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGCheckButtonView.h"

@interface TGUserInfoPhoneCollectionItemView ()
{
    CALayer *_separatorLayer;
    
    UILabel *_labelView;
    UILabel *_phoneLabel;
    
    TGCheckButtonView *_checkView;
}

@end

@implementation TGUserInfoPhoneCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.selectionInsets = UIEdgeInsetsMake(TGScreenPixel, 0.0f, 0.0f, 0.0f);
        
        _separatorLayer = [[CALayer alloc] init];
        _separatorLayer.backgroundColor = TGSeparatorColor().CGColor;
        [self.backgroundView.layer addSublayer:_separatorLayer];
        
        _labelView = [[UILabel alloc] init];
        _labelView.backgroundColor = [UIColor clearColor];
        _labelView.textColor = TGAccentColor();
        _labelView.font = TGSystemFontOfSize(14.0f);
        [self addSubview:_labelView];
        
        _phoneLabel = [[UILabel alloc] init];
        _phoneLabel.backgroundColor = [UIColor clearColor];
        _phoneLabel.textColor = [UIColor blackColor];
        _phoneLabel.font = TGSystemFontOfSize(17.0f);
        [self addSubview:_phoneLabel];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    _separatorLayer.backgroundColor = presentation.pallete.collectionMenuSeparatorColor.CGColor;
    bool telegramStyle = [TGPresentation classicTelegramStyle];
    _labelView.font = telegramStyle ? [TGPresentation classicTelegramBoldFontOfSize:13.0f] : TGSystemFontOfSize(14.0f);
    _labelView.textColor = telegramStyle && !presentation.pallete.isDark ? UIColorRGB(0x5d708f) : presentation.pallete.collectionMenuTextColor;
    _labelView.textAlignment = telegramStyle ? NSTextAlignmentRight : NSTextAlignmentLeft;
    _labelView.highlightedTextColor = telegramStyle ? [UIColor whiteColor] : nil;
    _phoneLabel.font = telegramStyle ? [TGPresentation classicTelegramBoldFontOfSize:15.0f] : TGSystemFontOfSize(17.0f);
    _phoneLabel.textColor = telegramStyle ? presentation.pallete.collectionMenuTextColor : presentation.pallete.collectionMenuAccentColor;
    _phoneLabel.highlightedTextColor = telegramStyle ? [UIColor whiteColor] : nil;
}

- (void)setChecking:(bool)checking
{
    if (_checkView == nil)
    {
        _checkView = [[TGCheckButtonView alloc] initWithStyle:TGCheckButtonStyleDefaultBlue pallete:self.presentation.checkButtonPallete];
        _checkView.userInteractionEnabled = false;
        [self addSubview:_checkView];
    }
    _checkView.hidden = !checking;
    [self setNeedsLayout];
}

- (void)setIsChecked:(bool)checked animated:(bool)animated
{
    [_checkView setSelected:checked animated:animated];
}

- (void)setLabel:(NSString *)label
{
    _labelView.text = label;
    [self setNeedsLayout];
}

- (void)setPhone:(NSString *)phone
{
    _phoneLabel.text = phone;
    [self setNeedsLayout];
}

- (void)setPhoneColor:(UIColor *)phoneColor
{
    bool usesTextColor = [TGPresentation classicTelegramStyle] && (phoneColor == nil || [phoneColor isEqual:self.presentation.pallete.collectionMenuAccentColor]);
    _phoneLabel.textColor = usesTextColor ? self.presentation.pallete.collectionMenuTextColor : phoneColor;
}

- (void)setLastInList:(bool)lastInList
{
    _separatorLayer.hidden = !lastInList;
}

- (void)layoutTelegramStyle
{
    CGRect bounds = self.bounds;
    UIEdgeInsets contentInset = TGCollectionItemViewTelegramContentInset(self.safeAreaInset);
    bool hasCheck = _checkView != nil && !_checkView.hidden;
    CGFloat left = contentInset.left + (hasCheck ? 45.0f : 0.0f);
    CGFloat right = bounds.size.width - contentInset.right;

    _separatorLayer.hidden = true;
    _checkView.frame = CGRectMake(contentInset.left + 10.0f, TGScreenPixelFloor((bounds.size.height - _checkView.frame.size.height) / 2.0f), _checkView.frame.size.width, _checkView.frame.size.height);

    CGFloat maximumLabelWidth = CGFloor((right - left) * 0.42f);
    CGFloat labelWidth = MIN(MAX(62.0f, CGCeil([_labelView sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)].width)), maximumLabelWidth);
    _labelView.frame = CGRectMake(left + 4.0f, CGFloor((bounds.size.height - 16.0f) / 2.0f) - 1.0f, labelWidth, 16.0f);
    CGFloat valueLeft = CGRectGetMaxX(_labelView.frame) + 12.0f;
    _phoneLabel.frame = CGRectMake(valueLeft, CGFloor((bounds.size.height - 20.0f) / 2.0f) - 1.0f, MAX(0.0f, right - valueLeft - 10.0f), 20.0f);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    if ([TGPresentation classicTelegramStyle])
    {
        [self layoutTelegramStyle];
        return;
    }
    
    CGRect bounds = self.bounds;
    
    bool hasCheck = _checkView != nil && !_checkView.hidden;
    
    _checkView.frame = CGRectMake(14.0f + self.safeAreaInset.left, TGScreenPixelFloor((self.frame.size.height - _checkView.frame.size.height) / 2.0f), _checkView.frame.size.width, _checkView.frame.size.height);
    
    CGFloat separatorHeight = TGScreenPixel;
    CGFloat separatorInset = (hasCheck ? 60.0f : 15.0f) + self.safeAreaInset.left;
    _separatorLayer.frame = CGRectMake(separatorInset, bounds.size.height - separatorHeight, bounds.size.width - separatorInset, separatorHeight);
    
    CGFloat leftPadding = (hasCheck ? 60.0f : 15.0f) + TGScreenPixel + self.safeAreaInset.left;
    
    CGSize labelSize = [_labelView sizeThatFits:CGSizeMake(bounds.size.width - leftPadding - self.safeAreaInset.right - 10.0f, CGFLOAT_MAX)];
    _labelView.frame = CGRectMake(leftPadding, 11.0f, labelSize.width, labelSize.height);
    
    CGSize phoneSize = [_phoneLabel sizeThatFits:CGSizeMake(bounds.size.width - leftPadding - self.safeAreaInset.right - 10.0f, CGFLOAT_MAX)];
    _phoneLabel.frame = CGRectMake(leftPadding, 30.0f, phoneSize.width, phoneSize.height);
}

@end
