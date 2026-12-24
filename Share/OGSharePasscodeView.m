#import "OGSharePasscodeView.h"
#import "OGShareStyle.h"

static const NSUInteger OGShareSimplePasscodeLength = 4;
static const CGFloat OGSharePasscodeMargin = 20.0f;
static const CGFloat OGSharePasscodeFieldHeight = 44.0f;
static const CGFloat OGSharePasscodeShakeDistance = 10.0f;

@interface OGSharePasscodeView () <UITextFieldDelegate>

@end

@implementation OGSharePasscodeView
{
    bool _isSimple;
    bool _isChecking;
    UILabel *_titleLabel;
    UITextField *_field;
}

- (instancetype)initWithSimplePasscode:(bool)simplePasscode
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _isSimple = simplePasscode;

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = OGShareMediumFont(17.0f);
        _titleLabel.textColor = [UIColor blackColor];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.numberOfLines = 0;
        _titleLabel.text = NSLocalizedString(@"EnterPasscode.EnterPasscode", nil);
        [self.cardView addSubview:_titleLabel];

        _field = [[UITextField alloc] init];
        _field.background = OGShareRoundedImage(16.0f, OGShareFieldColor());
        _field.font = [UIFont systemFontOfSize:20.0f];
        _field.textColor = [UIColor blackColor];
        _field.textAlignment = NSTextAlignmentCenter;
        _field.secureTextEntry = true;
        _field.keyboardAppearance = UIKeyboardAppearanceLight;
        _field.keyboardType = simplePasscode ? UIKeyboardTypeNumberPad : UIKeyboardTypeDefault;
        _field.returnKeyType = UIReturnKeyDone;
        _field.enablesReturnKeyAutomatically = true;
        _field.delegate = self;
        _field.accessibilityLabel = _titleLabel.text;
        [_field addTarget:self action:@selector(passcodeChanged) forControlEvents:UIControlEventEditingChanged];
        [self.cardView addSubview:_field];
    }
    return self;
}

- (void)beginEditing
{
    [_field becomeFirstResponder];
}

- (void)submitPasscode
{
    if (_isChecking || _field.text.length == 0 || _passcodeEntered == nil)
        return;
    _isChecking = true;
    _passcodeEntered(_field.text);
}

- (void)rejectPasscode
{
    _isChecking = false;
    _field.text = @"";
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    animation.values = @[@0, @(-OGSharePasscodeShakeDistance), @(OGSharePasscodeShakeDistance), @(-OGSharePasscodeShakeDistance), @(OGSharePasscodeShakeDistance), @0];
    animation.duration = 0.4;
    [_field.layer addAnimation:animation forKey:@"shake"];
}

- (void)passcodeChanged
{
    if (_isSimple && _field.text.length == OGShareSimplePasscodeLength)
        [self submitPasscode];
}

- (BOOL)textField:(UITextField *)textField shouldChangeCharactersInRange:(NSRange)range replacementString:(NSString *)string
{
    if (_isChecking)
        return false;
    return !_isSimple || textField.text.length - range.length + string.length <= OGShareSimplePasscodeLength;
}

- (BOOL)textFieldShouldReturn:(UITextField *)__unused textField
{
    [self submitPasscode];
    return false;
}

- (CGFloat)titleHeightForWidth:(CGFloat)width
{
    return (CGFloat)ceil([_titleLabel sizeThatFits:CGSizeMake(width - OGSharePasscodeMargin * 2.0f, CGFLOAT_MAX)].height);
}

- (CGFloat)cardHeightForWidth:(CGFloat)width
{
    return OGSharePasscodeMargin * 3.0f + [self titleHeightForWidth:width] + OGSharePasscodeFieldHeight;
}

- (void)layoutCard
{
    CGFloat width = self.cardView.bounds.size.width;
    CGFloat contentWidth = width - OGSharePasscodeMargin * 2.0f;
    _titleLabel.frame = CGRectMake(OGSharePasscodeMargin, OGSharePasscodeMargin, contentWidth, [self titleHeightForWidth:width]);
    _field.frame = CGRectMake(OGSharePasscodeMargin, CGRectGetMaxY(_titleLabel.frame) + OGSharePasscodeMargin, contentWidth, OGSharePasscodeFieldHeight);
}

@end
