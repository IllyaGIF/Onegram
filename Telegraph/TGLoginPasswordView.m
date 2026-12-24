#import "TGLoginPasswordView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGTextField.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "TGPresentation.h"

@interface TGLoginPasswordView () <UITextFieldDelegate>
{
    TGTextField *_passwordField;
    UIView *_passwordSeparatorView;
    UILabel *_titleLabel;
    UILabel *_helpLabel;
    TGModernButton *_forgotPasswordButton;
    TGModernButton *_resetButton;
    CGFloat _keyboardHeight;
}

@end

@implementation TGLoginPasswordView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        TGPresentationPallete *pallete = TGPresentation.current.pallete;
        self.backgroundColor = pallete.backgroundColor;
        
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textColor = pallete.textColor;
        _titleLabel.font = TGIsPad() ? TGUltralightSystemFontOfSize(48.0f) : TGLightSystemFontOfSize(30.0f);
        _titleLabel.text = TGLocalized(@"LoginPassword.Title");
        [_titleLabel sizeToFit];
        [self addSubview:_titleLabel];
        
        _helpLabel = [[UILabel alloc] init];
        _helpLabel.backgroundColor = [UIColor clearColor];
        _helpLabel.textColor = pallete.textColor;
        _helpLabel.font = TGSystemFontOfSize(16.0f);
        _helpLabel.text = TGLocalized(@"LoginPassword.PasswordHelp");
        _helpLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _helpLabel.numberOfLines = 0;
        _helpLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_helpLabel];
        
        _passwordSeparatorView = [[UIView alloc] init];
        _passwordSeparatorView.backgroundColor = pallete.separatorColor;
        [self addSubview:_passwordSeparatorView];
        
        _passwordField = [[TGTextField alloc] init];
        _passwordField.font = TGSystemFontOfSize(18.0f);
        _passwordField.placeholderFont = _passwordField.font;
        _passwordField.placeholderColor = pallete.collectionMenuPlaceholderColor;
        _passwordField.backgroundColor = [UIColor clearColor];
        _passwordField.textColor = pallete.textColor;
        _passwordField.keyboardAppearance = pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
        _passwordField.textAlignment = NSTextAlignmentLeft;
        _passwordField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
        _passwordField.placeholder = TGLocalized(@"LoginPassword.PasswordPlaceholder");
        _passwordField.secureTextEntry = true;
        _passwordField.autocorrectionType = UITextAutocorrectionTypeNo;
        _passwordField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        _passwordField.delegate = self;
        [_passwordField addTarget:self action:@selector(passwordFieldChanged) forControlEvents:UIControlEventEditingChanged];
        [self addSubview:_passwordField];
        
        _forgotPasswordButton = [[TGModernButton alloc] init];
        [_forgotPasswordButton setTitleColor:pallete.accentColor];
        [_forgotPasswordButton setTitle:TGLocalized(@"LoginPassword.ForgotPassword") forState:UIControlStateNormal];
        [_forgotPasswordButton setContentEdgeInsets:UIEdgeInsetsMake(10, 10, 10, 10)];
        _forgotPasswordButton.titleLabel.font = TGSystemFontOfSize(16.0f);
        [self addSubview:_forgotPasswordButton];
        [_forgotPasswordButton addTarget:self action:@selector(forgotPasswordPressed) forControlEvents:UIControlEventTouchUpInside];
        
        _resetButton = [[TGModernButton alloc] init];
        [_resetButton setTitleColor:pallete.destructiveColor];
        [_resetButton setTitle:TGLocalized(@"LoginPassword.ResetAccount") forState:UIControlStateNormal];
        [_resetButton setContentEdgeInsets:UIEdgeInsetsMake(10, 10, 10, 10)];
        _resetButton.titleLabel.font = TGSystemFontOfSize(16.0f);
        [self addSubview:_resetButton];
        _resetButton.hidden = true;
        [_resetButton addTarget:self action:@selector(resetPasswordPressed) forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}


- (void)setKeyboardHeight:(CGFloat)keyboardHeight
{
    if (ABS(_keyboardHeight - keyboardHeight) > FLT_EPSILON)
    {
        _keyboardHeight = keyboardHeight;
        [self setNeedsLayout];
    }
}

- (void)setHint:(NSString *)hint
{
    _hint = hint;
    _passwordField.placeholder = hint;
}

- (void)setResetMode:(bool)resetMode
{
    _resetMode = resetMode;
    _helpLabel.hidden = resetMode;
    _resetButton.hidden = !resetMode;
    
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGSize screenSize = CGSizeZero;
    screenSize = [TGViewController screenSize:(self.frame.size.width < self.frame.size.height) ? UIDeviceOrientationPortrait : UIDeviceOrientationLandscapeLeft];
    
    CGFloat topOffset = 0.0f;
    CGFloat titleLabelOffset = 0.0f;
    CGFloat noticeLabelOffset = 0.0f;
    CGFloat sideInset = 0.0f;
    
    CGFloat resetFirstButtonOffset = 0.0f;
    CGFloat resetSecondButtonOffset = 0.0f;
    
    CGFloat didNotReceiveCodeOffset = 0.0f;
    CGFloat timeoutOffset = 0.0f;
    
    if (TGIsPad())
    {
        if (screenSize.width < screenSize.height)
        {
            titleLabelOffset = 94.0f;
            noticeLabelOffset = 175.0f;
            topOffset = 310.0f;
            
            didNotReceiveCodeOffset = 660.0f;
            timeoutOffset = 660.0f;
        }
        else
        {
            titleLabelOffset = 54.0f;
            noticeLabelOffset = 125.0f;
            topOffset = 180.0f;
            
            didNotReceiveCodeOffset = 320.0f;
            timeoutOffset = 320.0f;
        }
        
        sideInset = 130.0f;
        resetFirstButtonOffset = 24.0f;
        resetSecondButtonOffset = 6.0f;
        
        if (_resetMode) {
            topOffset -= 40.0f;
            didNotReceiveCodeOffset -= 35.0f;
        }
    }
    else
    {
        topOffset = [TGViewController isWidescreen] ? 131.0f : 90.0f;
        titleLabelOffset = ([TGViewController isWidescreen] ? 71.0f : 48.0f) + 9.0f;
        noticeLabelOffset = 100.0f;
        topOffset = 120.0f;
        
        if (screenSize.height < 481.0f) {
            titleLabelOffset = 52.0f;
            noticeLabelOffset = 95.0f;
            topOffset = 138.0f;
            didNotReceiveCodeOffset = 215.0f;
            timeoutOffset = 215.0f;
            if (_resetMode) {
                topOffset -= 35.0f;
                didNotReceiveCodeOffset -= 35.0f;
            }
        } else if (screenSize.height < 569.0f) {
            titleLabelOffset = 68.0f;
            noticeLabelOffset = 115.0f;
            topOffset = 170.0f;
            didNotReceiveCodeOffset = 300.0f;
            timeoutOffset = 290.0f;
            if (_resetMode) {
                topOffset -= 35.0f;
                didNotReceiveCodeOffset -= 35.0f;
            }
        } else if (screenSize.height < 668.0f) {
            titleLabelOffset = 74.0f;
            noticeLabelOffset = 135.0f;
            topOffset = 220.0f;
            didNotReceiveCodeOffset = 388.0f;
            timeoutOffset = 388.0f;
            if (_resetMode) {
                topOffset -= 40.0f;
                didNotReceiveCodeOffset -= 35.0f;
            }
        } else {
            titleLabelOffset = 84.0f;
            noticeLabelOffset = 145.0f;
            topOffset = 260.0f;
            didNotReceiveCodeOffset = 460.0f;
            timeoutOffset = 460.0f;
            if (_resetMode) {
                topOffset -= 35.0f;
                didNotReceiveCodeOffset -= 35.0f;
            }
        }
        resetFirstButtonOffset = 24.0f;
        resetSecondButtonOffset = 6.0f;
        sideInset = 32.0f;
    }
    
    
    _titleLabel.frame = CGRectMake(CGFloor((self.frame.size.width - _titleLabel.frame.size.width) / 2), titleLabelOffset, _titleLabel.frame.size.width, _titleLabel.frame.size.height);
    
    _passwordSeparatorView.frame = CGRectMake(sideInset, topOffset + 60.0f, self.frame.size.width - sideInset * 2.0f, TGScreenPixel);
    
    _passwordField.frame = CGRectMake(sideInset, _passwordSeparatorView.frame.origin.y - 46.0f, self.frame.size.width - sideInset * 2.0f, 56.0f);
    
    CGSize helpSize = [_helpLabel.text sizeWithFont:_helpLabel.font constrainedToSize:CGSizeMake(250.0f, CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping];
    helpSize.width = CGCeil(helpSize.width);
    helpSize.height = CGCeil(helpSize.height);
    _helpLabel.frame = CGRectMake(CGFloor((self.frame.size.width - helpSize.width) / 2.0f), noticeLabelOffset, helpSize.width, helpSize.height);
    
    [_forgotPasswordButton sizeToFit];
    _forgotPasswordButton.frame = CGRectMake(CGFloor((self.frame.size.width - _forgotPasswordButton.frame.size.width) / 2.0f), _resetMode ? (didNotReceiveCodeOffset - resetSecondButtonOffset) : didNotReceiveCodeOffset, _forgotPasswordButton.frame.size.width, _forgotPasswordButton.frame.size.height);
    
    [_resetButton sizeToFit];
    _resetButton.frame = CGRectMake(CGFloor((self.frame.size.width - _resetButton.frame.size.width) / 2.0f), CGRectGetMaxY(_forgotPasswordButton.frame) + resetSecondButtonOffset, _resetButton.frame.size.width, _resetButton.frame.size.height);

    if (!TGIsPad() && _keyboardHeight > FLT_EPSILON)
    {
        CGFloat visibleBottom = self.bounds.size.height - _keyboardHeight - 10.0f;
        CGFloat shift = MAX(0.0f, CGRectGetMaxY(_passwordField.frame) - visibleBottom);
        if (shift > 0.0f)
        {
            _titleLabel.frame = CGRectOffset(_titleLabel.frame, 0.0f, -shift);
            _passwordSeparatorView.frame = CGRectOffset(_passwordSeparatorView.frame, 0.0f, -shift);
            _passwordField.frame = CGRectOffset(_passwordField.frame, 0.0f, -shift);
            _helpLabel.frame = CGRectOffset(_helpLabel.frame, 0.0f, -shift);
            _forgotPasswordButton.frame = CGRectOffset(_forgotPasswordButton.frame, 0.0f, -shift);
            _resetButton.frame = CGRectOffset(_resetButton.frame, 0.0f, -shift);
        }
    }
}

- (void)passwordFieldChanged
{
    if (_passwordChanged)
        _passwordChanged(_passwordField.text);
}

- (void)forgotPasswordPressed
{
    if (_forgotPassword)
        _forgotPassword();
}

- (void)resetPasswordPressed
{
    if (_resetPassword)
        _resetPassword();
}

- (void)setFirstReponder
{
    [_passwordField becomeFirstResponder];
}

- (void)clearFirstResponder
{
    [_passwordField resignFirstResponder];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField
{
    if (textField.text.length != 0)
    {
        if (_checkPassword)
            _checkPassword();
    }
    return false;
}

@end
