#import "TGLoginPhoneController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppDelegate.h"
#import "TGApplication.h"

#import "TGInterfaceAssets.h"

#import "TGLoginCodeController.h"
#import "TGLoginCountriesController.h"
#import "TGProxySetupController.h"

#import "../submodules/LegacyComponents/LegacyComponents/SGraphObjectNode.h"

#import "TGLoginProfileController.h"

#import "../OnegramPlatform/OGPlatformTelephony.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"
#import "../OnegramPlatform/OGPlatformDispatch.h"
#import "../OnegramPlatform/OGPlatformVersion.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGHighlightableButton.h"
#import "TGBackspaceTextField.h"

#import "TGSendCodeRequestBuilder.h"

#import "TGAlertView.h"
#import "TGCustomAlertView.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGObserverProxy.h"

#import "TGUpdateStateRequestBuilder.h"

#import <MessageUI/MessageUI.h>

#import "TGAccountSignals.h"
#import "TGPresentation.h"

static UIImage *TGLoginPhoneCountryButtonImage(TGPresentationPallete *pallete, bool highlighted)
{
    CGSize size = CGSizeMake(320.0f, 67.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();

    CGContextSetFillColorWithColor(context, (highlighted ? pallete.selectionColor : pallete.backgroundColor).CGColor);
    CGContextFillRect(context, CGRectMake(0.0f, 0.0f, size.width, 57.0f));
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, 40.0f, 57.0f);
    CGContextAddLineToPoint(context, 49.25f, 66.5f);
    CGContextAddLineToPoint(context, 58.5f, 57.0f);
    CGContextClosePath(context);
    CGContextFillPath(context);

    CGContextSetFillColorWithColor(context, pallete.separatorColor.CGColor);
    CGContextFillRect(context, CGRectMake(highlighted ? 0.0f : 15.0f, 0.0f, size.width, TGScreenPixel));
    if (!highlighted)
    {
        CGFloat lineY = 57.0f - TGScreenPixel / 2.0f;
        CGContextSetStrokeColorWithColor(context, pallete.separatorColor.CGColor);
        CGContextSetLineWidth(context, TGScreenPixel);
        CGContextBeginPath(context);
        CGContextMoveToPoint(context, 15.0f, lineY);
        CGContextAddLineToPoint(context, 40.0f, lineY);
        CGContextAddLineToPoint(context, 49.25f, 66.5f - TGScreenPixel);
        CGContextAddLineToPoint(context, 58.5f, lineY);
        CGContextAddLineToPoint(context, size.width, lineY);
        CGContextStrokePath(context);
    }

    CGContextSetStrokeColorWithColor(context, pallete.collectionMenuAccessoryColor.CGColor);
    CGContextSetLineWidth(context, 1.5f);
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, 297.5f, 23.75f);
    CGContextAddLineToPoint(context, 303.75f, 29.25f);
    CGContextAddLineToPoint(context, 297.5f, 34.75f);
    CGContextStrokePath(context);

    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGLoginPhoneInputBackgroundImage(TGPresentationPallete *pallete)
{
    CGSize size = CGSizeMake(320.0f, 57.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, pallete.separatorColor.CGColor);
    CGContextFillRect(context, CGRectMake(83.5f, 0.0f, TGScreenPixel, size.height - TGScreenPixel));
    CGContextFillRect(context, CGRectMake(15.0f, size.height - TGScreenPixel, size.width - 15.0f, TGScreenPixel));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@interface TGLoginPhoneController () <UITextFieldDelegate, MFMailComposeViewControllerDelegate>
{
    UILabel *_titleLabel;
    UILabel *_noticeLabel;
    UILabel *_termsOfServiceLabel;
    UIImageView *_inputBackgroundView;
    
    NSString *_countryId;
    
    TGObserverProxy *_keyValueStoreChangeProxy;
    bool _editedText;
    
    bool _didDisappear;
}

@property (nonatomic, strong) NSString *presetPhoneCountry;
@property (nonatomic, strong) NSString *presetPhoneNumber;

@property (nonatomic, strong) TGProgressWindow *progressWindow;

@property (nonatomic, strong) UIButton *countryButton;

@property (nonatomic, strong) UITextField *countryCodeField;
@property (nonatomic, strong) TGBackspaceTextField *phoneField;

@property (nonatomic) CGRect basePhoneFieldFrame;
@property (nonatomic) CGRect baseInputBackgroundViewFrame;
@property (nonatomic) CGRect baseCountryCodeFieldFrame;

@property (nonatomic) bool inProgress;
@property (nonatomic) int currentActionIndex;

@property (nonatomic, strong) NSString *phoneNumber;

@property (nonatomic, strong) UIAlertView *currentAlert;

@property (nonatomic, strong) UIView *shadeView;

@end

@implementation TGLoginPhoneController

- (id)init
{
    self = [super initWithNibName:nil bundle:nil];
    if (self)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
        
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Next") style:UIBarButtonItemStyleDone target:self action:@selector(nextButtonPressed)]];
    }
    return self;
}

- (void)dealloc
{
    [self doUnloadView];
    
    _currentAlert.delegate = nil;
    
    [_actionHandle reset];
    [ActionStageInstance() removeWatcher:self];
}

- (void)setPhoneNumber:(NSString *)phoneNumber
{
    if ([phoneNumber rangeOfString:@"|"].location == NSNotFound)
        return;
    
    _presetPhoneCountry = [phoneNumber substringToIndex:[phoneNumber rangeOfString:@"|"].location];
    _presetPhoneNumber = [phoneNumber substringFromIndex:[phoneNumber rangeOfString:@"|"].location + 1];
    
    if (self.isViewLoaded)
        [self _applyPresetNumber];
}

- (void)_applyPresetNumber
{
    if (_presetPhoneNumber != nil && _presetPhoneCountry != nil)
    {
        _countryCodeField.text = _presetPhoneCountry;
        _phoneField.text = _presetPhoneNumber;
        
        _presetPhoneCountry = nil;
        _presetPhoneNumber = nil;
        
        [self updatePhoneTextForCountryFieldText:_countryCodeField.text];
        [self updateCountry];
    }
}

- (void)loadView
{
    [super loadView];
    
    TGPresentationPallete *pallete = TGPresentation.current.pallete;
    self.view.backgroundColor = pallete.backgroundColor;
    
    CGSize screenSize = [self referenceViewSizeForOrientation:UIInterfaceOrientationPortrait];
    
    _titleLabel = [[UILabel alloc] init];
    _titleLabel.backgroundColor = [UIColor clearColor];
    _titleLabel.textColor = pallete.textColor;
    _titleLabel.font = TGIsPad() ? TGUltralightSystemFontOfSize(48.0f) : TGLightSystemFontOfSize(30.0f);
    _titleLabel.text = TGLocalized(@"Login.PhoneTitle");
    [_titleLabel sizeToFit];
    _titleLabel.frame = CGRectMake(CGFloor((screenSize.width - _titleLabel.frame.size.width) / 2), [TGViewController isWidescreen] ? 71.0f : 48.0f, _titleLabel.frame.size.width, _titleLabel.frame.size.height);
    [self.view addSubview:_titleLabel];
    
    _noticeLabel = [[UILabel alloc] init];
    _noticeLabel.font = TGSystemFontOfSize(17.0f);
    _noticeLabel.textColor = pallete.textColor;
    _noticeLabel.text = TGLocalized(@"Login.PhoneAndCountryHelp");
    _noticeLabel.backgroundColor = [UIColor clearColor];
    _noticeLabel.lineBreakMode = NSLineBreakByWordWrapping;
    _noticeLabel.textAlignment = NSTextAlignmentCenter;
    _noticeLabel.contentMode = UIViewContentModeCenter;
    _noticeLabel.numberOfLines = 0;
    CGSize noticeSize = [_noticeLabel sizeThatFits:CGSizeMake(278.0f, CGFLOAT_MAX)];
    _noticeLabel.frame = CGRectMake(CGFloor((screenSize.width - noticeSize.width) / 2.0f), [TGViewController isWidescreen] ? 274.0f : 214.0f, noticeSize.width, noticeSize.height);
    [self.view addSubview:_noticeLabel];
    
    UIImage *rawCountryImage = TGLoginPhoneCountryButtonImage(pallete, false);
    UIImage *rawCountryImageHighlighted = TGLoginPhoneCountryButtonImage(pallete, true);
    
    _countryButton = [[UIButton alloc] initWithFrame:CGRectMake(0, 0, screenSize.width, rawCountryImage.size.height)];
    _countryButton.exclusiveTouch = true;
    [_countryButton setBackgroundImage:[rawCountryImage stretchableImageWithLeftCapWidth:(int)(rawCountryImage.size.width / 2.0f) topCapHeight:0] forState:UIControlStateNormal];
    [_countryButton setBackgroundImage:[rawCountryImageHighlighted stretchableImageWithLeftCapWidth:(int)(rawCountryImageHighlighted.size.width / 2.0f) topCapHeight:0] forState:UIControlStateHighlighted];
    _countryButton.titleLabel.font = TGSystemFontOfSize(20.0f);
    _countryButton.titleLabel.textAlignment = NSTextAlignmentLeft;
    _countryButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [_countryButton setTitleColor:pallete.textColor forState:UIControlStateNormal];
    _countryButton.titleEdgeInsets = UIEdgeInsetsMake(0, 14, 9, 14);
    [_countryButton addTarget:self action:@selector(countryButtonPressed:) forControlEvents:UIControlEventTouchUpInside];
    _countryButton.frame = CGRectMake(0.0f, [TGViewController isWidescreen] ? 131.0f : 90.0f, screenSize.width, rawCountryImage.size.height);
    [self.view addSubview:_countryButton];
    
    UIImage *rawInputImage = TGLoginPhoneInputBackgroundImage(pallete);
    _inputBackgroundView = [[UIImageView alloc] initWithImage:[rawInputImage stretchableImageWithLeftCapWidth:(int)(rawInputImage.size.width / 2) topCapHeight:(int)(rawInputImage.size.height / 2)]];
    _inputBackgroundView.frame = CGRectMake(0.0f, _countryButton.frame.origin.y + 57.0f, screenSize.width, rawInputImage.size.height + TGScreenPixel);
    [self.view addSubview:_inputBackgroundView];
    
    _inputBackgroundView.userInteractionEnabled = true;
    [_inputBackgroundView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(inputBackgroundTapped:)]];
    
    _countryCodeField = [[UITextField alloc] init];
    _countryCodeField.font = TGSystemFontOfSize(20.0f);
    _countryCodeField.backgroundColor = [UIColor clearColor];
    _countryCodeField.textColor = pallete.textColor;
    _countryCodeField.keyboardAppearance = pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    _countryCodeField.text = @"+";
    _countryCodeField.textAlignment = NSTextAlignmentCenter;
    _countryCodeField.keyboardType = UIKeyboardTypeNumberPad;
    _countryCodeField.delegate = self;
    _countryCodeField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    _countryCodeField.frame = CGRectMake(14.0f, _inputBackgroundView.frame.origin.y + 1.0f + TGScreenPixel, 68.0f, 56.0f);
    [self.view addSubview:_countryCodeField];
    
    _phoneField = [[TGBackspaceTextField alloc] init];
    _phoneField.delegate = self;
    _phoneField.font = TGSystemFontOfSize(20.0f);
    _phoneField.backgroundColor = [UIColor clearColor];
    _phoneField.textColor = pallete.textColor;
    _phoneField.keyboardAppearance = pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    _phoneField.placeholder = TGLocalized(@"Login.PhonePlaceholder");
    _phoneField.keyboardType = UIKeyboardTypeNumberPad;
    _phoneField.delegate = self;
    _phoneField.placeholderColor = pallete.collectionMenuPlaceholderColor;
    _phoneField.placeholderFont = _phoneField.font;
    _phoneField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    _phoneField.frame = CGRectMake(96.0f, _inputBackgroundView.frame.origin.y + 1.0f + TGScreenPixel, screenSize.width - 96.0f - 10.0f, 56.0f);
    [self.view addSubview:_phoneField];
    
        [self updateInterface:self.interfaceOrientation];
    
    NSString *countryId = nil;
    
    countryId = OGPlatformCarrierISOCountryCode();
    if (countryId == nil)
    {
        NSLocale *locale = [NSLocale currentLocale];
        countryId = [locale objectForKey:NSLocaleCountryCode];
    }
    
    int code = 0;
    [TGLoginCountriesController countryNameByCountryId:countryId code:&code];
    if (code == 0)
        code = 1;
    
    _countryCodeField.text = [NSString stringWithFormat:@"+%d", code];
    
    _shadeView = [[UIView alloc] initWithFrame:self.view.bounds];
    _shadeView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _shadeView.hidden = true;
    [self.view addSubview:_shadeView];
    
    [self updatePhoneTextForCountryFieldText:_countryCodeField.text];
    
    [self updateCountry];
    
#if !defined(ONEGRAM_DISABLE_ICLOUD_ACCOUNT_SERVICES) && __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    if (_presetPhoneNumber.length == 0 || _presetPhoneCountry.length == 0)
    {
        if (iosMajorVersion() >= 7)
        {
            NSUbiquitousKeyValueStore *store = [NSUbiquitousKeyValueStore defaultStore];
            _keyValueStoreChangeProxy = [[TGObserverProxy alloc] initWithTarget:self targetSelector:@selector(keyValueStoreChanged:) name:NSUbiquitousKeyValueStoreDidChangeExternallyNotification object:store];
            
            NSString *phoneNumber = [TGPhoneUtils cleanPhone:[store objectForKey:@"telegram_currentPhoneNumber"]];
            if (phoneNumber.length != 0)
            {
                for (int i = 0; i < (int)phoneNumber.length; i++)
                {
                    int countryCode = [[phoneNumber substringWithRange:NSMakeRange(0, phoneNumber.length - i)] intValue];
                    NSString *countryName = [TGLoginCountriesController countryNameByCode:countryCode];
                    if (countryName != nil)
                    {
                        _presetPhoneCountry = [[NSString alloc] initWithFormat:@"+%@", [phoneNumber substringWithRange:NSMakeRange(0, phoneNumber.length - i)]];
                        _presetPhoneNumber = [phoneNumber substringFromIndex:phoneNumber.length - i];
                    }
                }
            }
        }
    }
#endif
    
    [self _applyPresetNumber];
}

- (void)keyValueStoreChanged:(NSNotification *)__unused notification
{
#if !defined(ONEGRAM_DISABLE_ICLOUD_ACCOUNT_SERVICES) && __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    if (iosMajorVersion() >= 7)
    {
        NSUbiquitousKeyValueStore *store = [NSUbiquitousKeyValueStore defaultStore];
        NSString *phoneNumber = [TGPhoneUtils cleanPhone:[store objectForKey:@"telegram_currentPhoneNumber"]];
        if (phoneNumber.length != 0)
        {
            for (int i = 0; i < (int)phoneNumber.length; i++)
            {
                int countryCode = [[phoneNumber substringWithRange:NSMakeRange(0, phoneNumber.length - i)] intValue];
                NSString *countryName = [TGLoginCountriesController countryNameByCode:countryCode];
                if (countryName != nil)
                {
                    NSString *presetPhoneCountry = [[NSString alloc] initWithFormat:@"+%@", [phoneNumber substringWithRange:NSMakeRange(0, phoneNumber.length - i)]];
                    NSString *presetPhoneNumber = [phoneNumber substringFromIndex:phoneNumber.length - i];
                    
                    if (!TGStringCompare(_presetPhoneCountry, presetPhoneCountry) || !TGStringCompare(_presetPhoneNumber, presetPhoneNumber))
                    {
                        _presetPhoneCountry = presetPhoneCountry;
                        _presetPhoneNumber = presetPhoneNumber;
                        
                        [self _applyPresetNumber];
                    }
                }
            }
        }
    }
#endif
}

- (void)performClose
{
    [ActionStageInstance() removeWatcher:self];
    [self setInProgress:false];
    
    [self.navigationController popViewControllerAnimated:true];
}

- (void)doUnloadView
{
    _countryCodeField.delegate = nil;
    _phoneField.delegate = nil;
}

- (void)viewDidUnload
{
    [self doUnloadView];
    
    [super viewDidUnload];
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)interfaceOrientation
{
    return interfaceOrientation != UIInterfaceOrientationPortraitUpsideDown;
}

- (BOOL)shouldAutorotate
{
    return true;
}

- (void)viewWillAppear:(BOOL)animated
{
    [self updateInterface:self.interfaceOrientation];
    
    [super viewWillAppear:animated];
    
    if (_didDisappear)
    {
        if (!_phoneField.isFirstResponder && !_countryCodeField.isFirstResponder)
            [_phoneField becomeFirstResponder];
    }
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    
    _didDisappear = true;
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];

    if (!_phoneField.isFirstResponder && !_countryCodeField.isFirstResponder)
        [_phoneField becomeFirstResponder];

    [self updateInterface:self.interfaceOrientation];
}

- (void)viewDidLayoutSubviews
{
    if (!_phoneField.isFirstResponder && !_countryCodeField.isFirstResponder)
        [_phoneField becomeFirstResponder];
    
    [super viewDidLayoutSubviews];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self updateInterface:self.interfaceOrientation];
}

- (void)willAnimateRotationToInterfaceOrientation:(UIInterfaceOrientation)toInterfaceOrientation duration:(NSTimeInterval)duration
{
    [super willAnimateRotationToInterfaceOrientation:toInterfaceOrientation duration:duration];
    
    [self updateInterface:toInterfaceOrientation];
}

- (CGFloat)contentViewTopOffset
{
    UINavigationController *navigationController = self.navigationController;
    UINavigationBar *navigationBar = navigationController.navigationBar;
    if (navigationController == nil || navigationController.navigationBarHidden || navigationBar.superview == nil || ![self.view isDescendantOfView:navigationController.view] || ![navigationBar isDescendantOfView:navigationController.view])
        return 0.0f;
    CGFloat navigationBarBottom = [navigationBar convertPoint:CGPointMake(0.0f, navigationBar.bounds.size.height) toView:self.view].y;
    return MAX(0.0f, 20.0f + 44.0f - navigationBarBottom);
}

- (void)updateInterface:(UIInterfaceOrientation)orientation
{
    CGSize screenSize = [self referenceViewSizeForOrientation:orientation];

    CGFloat countryButtonOffset = 0.0f;
    CGFloat sideInset = 0.0f;
    CGFloat titleAdditionalOffset = 0.0f;
    CGFloat fieldsAdditionalOffset = 0.0f;
    
    if (TGIsPad())
    {
        sideInset = 130.0f;
        if (screenSize.width < screenSize.height) {
            titleAdditionalOffset = 20.0f;
            fieldsAdditionalOffset = 50.0f;
        } else {
            titleAdditionalOffset = -40.0f;
            fieldsAdditionalOffset = -10.0f;
        }
    }
    else
    {
        if (screenSize.height < 481.0) {
            titleAdditionalOffset = -28.0f;
            fieldsAdditionalOffset = 18.0f;
        } else if (screenSize.height < 569.0) {
            titleAdditionalOffset = -15.0f;
            fieldsAdditionalOffset = 22.0f;
        }
    }
    
    CGSize titleSize = _titleLabel.bounds.size;
    CGSize noticeSize = [_noticeLabel sizeThatFits:CGSizeMake(278.0f, CGFLOAT_MAX)];
    
    CGFloat keyboardHeight = self.controllerCleanInset.bottom;
    if (keyboardHeight < FLT_EPSILON && [TGHacks isKeyboardVisible])
        keyboardHeight = [TGHacks keyboardHeightForOrientation:orientation];
    if (keyboardHeight < FLT_EPSILON && iosMajorVersion() <= 3 && (_phoneField.isFirstResponder || _countryCodeField.isFirstResponder))
        keyboardHeight = UIInterfaceOrientationIsPortrait(orientation) ? 216.0f : 162.0f;
    
    CGFloat viewTopOffset = [self contentViewTopOffset];
    screenSize.height -= viewTopOffset;
    
    CGFloat topOrigin = 20.0f + 44.0f + 10.0f + titleAdditionalOffset - viewTopOffset;
    CGFloat minimumTitleTop = viewTopOffset > FLT_EPSILON ? 8.0f : -CGFLOAT_MAX;
    topOrigin = MAX(topOrigin, minimumTitleTop);
    CGFloat bottomOffset = screenSize.height - keyboardHeight - 10.0f;
    
    CGFloat titlePlusNoticeHeight = titleSize.height + noticeSize.height;
    
    CGFloat maxHeight = 396.0f;
    
    CGFloat contentHeight = MIN(maxHeight, bottomOffset - topOrigin);
    CGFloat adjustedTopOrigin = topOrigin;
    
    _titleLabel.frame = CGRectMake(CGFloor((screenSize.width - _titleLabel.frame.size.width) / 2), adjustedTopOrigin, _titleLabel.frame.size.width, _titleLabel.frame.size.height);
    _noticeLabel.frame = CGRectMake(CGFloor((screenSize.width - noticeSize.width) / 2.0f), CGRectGetMaxY(_titleLabel.frame) + 10.0f, noticeSize.width, noticeSize.height);
    
    countryButtonOffset = topOrigin + MAX(titlePlusNoticeHeight, CGFloor((contentHeight - 112.0f) / 2.0f)) + fieldsAdditionalOffset;

    if (!TGIsPad() && keyboardHeight > FLT_EPSILON)
    {
        CGFloat maximumCountryButtonOffset = bottomOffset - 115.0f;
        countryButtonOffset = MIN(countryButtonOffset, maximumCountryButtonOffset);

        CGFloat overlap = CGRectGetMaxY(_noticeLabel.frame) + 10.0f - countryButtonOffset;
        if (overlap > 0.0f)
        {
            _titleLabel.frame = CGRectOffset(_titleLabel.frame, 0.0f, -overlap);
            _noticeLabel.frame = CGRectOffset(_noticeLabel.frame, 0.0f, -overlap);
        }
    }
    
    bool noticeFits = _titleLabel.frame.origin.y >= minimumTitleTop;
    if (!noticeFits)
    {
        CGRect titleFrame = _titleLabel.frame;
        titleFrame.origin.y = minimumTitleTop;
        _titleLabel.frame = titleFrame;
        countryButtonOffset = MAX(countryButtonOffset, CGRectGetMaxY(titleFrame) + 10.0f);
    }
    _noticeLabel.hidden = !noticeFits;

    if (!_termsOfServiceLabel.hidden) {
        CGSize termsOfServiceSize = [_termsOfServiceLabel sizeThatFits:CGSizeMake(278.0f, CGFLOAT_MAX)];
        
        CGFloat termsOfServiceOffset = 40.0f;
        if (!TGIsPad() && ![TGViewController hasLargeScreen]) {
            termsOfServiceOffset = 20.0f;
        }
        
        _termsOfServiceLabel.frame = CGRectMake(CGFloor((screenSize.width - termsOfServiceSize.width) / 2.0f), screenSize.height - termsOfServiceSize.height - termsOfServiceOffset - keyboardHeight, termsOfServiceSize.width, termsOfServiceSize.height);
    }
    
    _countryButton.frame = CGRectMake(sideInset, countryButtonOffset, screenSize.width - sideInset * 2.0f, _countryButton.frame.size.height);
    
    _inputBackgroundView.frame = CGRectMake(sideInset - (TGIsPad() ? 15.0f : 0.0f), _countryButton.frame.origin.y + 57.0f, screenSize.width - sideInset * 2.0f + (TGIsPad() ? 15.0f : 0.0f), _inputBackgroundView.frame.size.height);
    
    _countryCodeField.frame = CGRectMake(14.0f + sideInset - (TGIsPad() ? 15.0f : 0.0f), _inputBackgroundView.frame.origin.y + 1.0f + TGScreenPixel, 68.0f, 56.0f);
    
    _phoneField.frame = CGRectMake(96.0f + sideInset - (TGIsPad() ? 15.0f : 0.0f), _inputBackgroundView.frame.origin.y + 1.0f + TGScreenPixel, screenSize.width - 96.0f - 10.0f - sideInset * 2.0f, 56.0f);
}

- (void)setInProgress:(bool)inProgress
{
    if (_inProgress != inProgress)
    {
        _inProgress = inProgress;
        
        if (inProgress)
        {
            _progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
            [_progressWindow show:true];
            
            _shadeView.hidden = false;
        }
        else
        {
            if (_progressWindow != nil)
            {
                [_progressWindow dismiss:true];
                _progressWindow = nil;
            }
            
            _shadeView.hidden = true;
        }
    }
}

#pragma mark -

- (void)textFieldDidHitLastBackspace
{
    [_countryCodeField becomeFirstResponder];
}

- (BOOL)textField:(UITextField *)textField shouldChangeCharactersInRange:(NSRange)range replacementString:(NSString *)string
{
    if (_inProgress)
        return false;
    
    _editedText = true;
    
    if (textField == _countryCodeField)
    {
        int length = (int)string.length;
        unichar replacementCharacters[length];
        int filteredLength = 0;
        
        for (int i = 0; i < length; i++)
        {
            unichar c = [string characterAtIndex:i];
            if (c >= '0' && c <= '9')
                replacementCharacters[filteredLength++] = c;
        }
        
        if (filteredLength == 0 && (range.length == 0 || range.location == 0))
            return false;
        
        if (range.location == 0)
            range.location++;
        
        NSString *replacementString = [[NSString alloc] initWithCharacters:replacementCharacters length:filteredLength];
        
        NSString *newText = [textField.text stringByReplacingCharactersInRange:range withString:replacementString];
        if (newText.length > 5)
        {
            for (int i = 0; i < (int)newText.length - 1; i++)
            {
                int countryCode = [[newText substringWithRange:NSMakeRange(1, newText.length - 1 - i)] intValue];
                NSString *countryName = [TGLoginCountriesController countryNameByCode:countryCode];
                if (countryName != nil)
                {
                    _phoneField.text = [self filterPhoneText:[[NSString alloc] initWithFormat:@"%@%@", [newText substringFromIndex:newText.length - i], _phoneField.text]];
                    newText = [newText substringToIndex:newText.length - i];
                    [_phoneField becomeFirstResponder];
                }
            }
            
            if (newText.length > 5)
                newText = [newText substringToIndex:5];
        }
        
        textField.text = newText;
        
        [self updatePhoneTextForCountryFieldText:newText];
        
        [self updateCountry];
        
        return false;
    }
    else if (textField == _phoneField)
    {
        if (true)
        {
            int stringLength = (int)string.length;
            unichar replacementCharacters[stringLength];
            int filteredLength = 0;
            
            for (int i = 0; i < stringLength; i++)
            {
                unichar c = [string characterAtIndex:i];
                if (c >= '0' && c <= '9')
                    replacementCharacters[filteredLength++] = c;
            }
            
            NSString *replacementString = [[NSString alloc] initWithCharacters:replacementCharacters length:filteredLength];
            
            unichar rawNewString[replacementString.length];
            int rawNewStringLength = 0;
            
            int replacementLength = (int)replacementString.length;
            for (int i = 0; i < replacementLength; i++)
            {
                unichar c = [replacementString characterAtIndex:i];
                if ((c >= '0' && c <= '9'))
                    rawNewString[rawNewStringLength++] = c;
            }
            
            NSString *string = [[NSString alloc] initWithCharacters:rawNewString length:rawNewStringLength];
            
            NSMutableString *rawText = [[NSMutableString alloc] initWithCapacity:16];
            NSString *currentText = textField.text;
            int length = (int)currentText.length;
            
            int originalLocation = (int)range.location;
            int originalEndLocation = (int)range.location + (int)range.length;
            int endLocation = originalEndLocation;
            
            for (int i = 0; i < length; i++)
            {
                unichar c = [currentText characterAtIndex:i];
                if ((c >= '0' && c <= '9'))
                    [rawText appendString:[[NSString alloc] initWithCharacters:&c length:1]];
                else
                {
                    if (originalLocation > i)
                    {
                        if (range.location > 0)
                            range.location--;
                    }
                    
                    if (originalEndLocation > i)
                        endLocation--;
                }
            }
            
            int newLength = endLocation - (int)range.location;
            if (newLength == 0 && range.length == 1 && range.location > 0)
            {
                range.location--;
                newLength = 1;
            }
            if (newLength < 0)
                return false;
            
            range.length = newLength;
            
            @try
            {
                int caretPosition = (int)range.location + (int)string.length;
                
                [rawText replaceCharactersInRange:range withString:string];
                
                NSString *countryCodeText = _countryCodeField.text.length > 1 ? _countryCodeField.text : @"";
                
                NSString *formattedText = [TGPhoneUtils formatPhone:[[NSString alloc] initWithFormat:@"%@%@", countryCodeText, rawText] forceInternational:false];
                if (countryCodeText.length > 1)
                {
                    int i = 0;
                    int j = 0;
                    while (i < (int)formattedText.length && j < (int)countryCodeText.length)
                    {
                        unichar c1 = [formattedText characterAtIndex:i];
                        unichar c2 = [countryCodeText characterAtIndex:j];
                        if (c1 == c2)
                            j++;
                        i++;
                    }
                    
                    formattedText = [formattedText substringFromIndex:i];
                    
                    i = 0;
                    while (i < (int)formattedText.length)
                    {
                        unichar c = [formattedText characterAtIndex:i];
                        if ((c == ')' && i != 0) || c == '(' || (c >= '0' && c <= '9'))
                            break;
                        
                        i++;
                    }
                    
                    formattedText = [self filterPhoneText:[formattedText substringFromIndex:i]];
                }
                
                int formattedTextLength = (int)formattedText.length;
                int rawTextLength = (int)rawText.length;
                
                int newCaretPosition = caretPosition;
                
                for (int j = 0, k = 0; j < formattedTextLength && k < rawTextLength; )
                {
                    unichar c1 = [formattedText characterAtIndex:j];
                    unichar c2 = [rawText characterAtIndex:k];
                    if (c1 != c2)
                        newCaretPosition++;
                    else
                        k++;
                    
                    if (k == caretPosition)
                    {
                        break;
                    }
                    
                    j++;
                }
                
                textField.text = formattedText;
                
                if (caretPosition >= (int)textField.text.length)
                    caretPosition = (int)textField.text.length;
                
                OGPlatformSetTextFieldSelectionRange(textField, NSMakeRange((NSUInteger)newCaretPosition, 0));
            }
            @catch (NSException *e)
            {
            }
            
            return false;
        }
        else
        {
            int length = (int)string.length;
            unichar replacementCharacters[length];
            int filteredLength = 0;
            
            for (int i = 0; i < length; i++)
            {
                unichar c = [string characterAtIndex:i];
                if (c >= '0' && c <= '9')
                    replacementCharacters[filteredLength++] = c;
            }
            
            NSString *replacementString = [[NSString alloc] initWithCharacters:replacementCharacters length:filteredLength];
            
            NSString *newText = [textField.text stringByReplacingCharactersInRange:range withString:replacementString];
            if (newText.length > 19)
                newText = [newText substringToIndex:19];
            
            textField.text = newText;
            
            return false;
        }
    }
    
    return true;
}

- (NSString *)filterPhoneText:(NSString *)text
{
    int i = 0;
    while (i < (int)text.length)
    {
        unichar c = [text characterAtIndex:i];
        if ((c >= '0' && c <= '9'))
            return text;
        
        i++;
    }
    
    return @"";
}

- (void)updatePhoneTextForCountryFieldText:(NSString *)countryCodeText
{
    NSString *rawText = _phoneField.text;
    
    NSString *formattedText = [TGPhoneUtils formatPhone:[[NSString alloc] initWithFormat:@"%@%@", countryCodeText, rawText] forceInternational:false];
    if (countryCodeText.length > 1)
    {
        int i = 0;
        int j = 0;
        while (i < (int)formattedText.length && j < (int)countryCodeText.length)
        {
            unichar c1 = [formattedText characterAtIndex:i];
            unichar c2 = [countryCodeText characterAtIndex:j];
            if (c1 == c2)
                j++;
            i++;
        }
        
        formattedText = [formattedText substringFromIndex:i];
        
        i = 0;
        while (i < (int)formattedText.length)
        {
            unichar c = [formattedText characterAtIndex:i];
            if (c == '(' || c == ')' || (c >= '0' && c <= '9'))
                break;
            
            i++;
        }
        
        formattedText = [formattedText substringFromIndex:i];
        _phoneField.text = [self filterPhoneText:formattedText];
    }
    else
        _phoneField.text = [self filterPhoneText:[TGPhoneUtils formatPhone:[[NSString alloc] initWithFormat:@"%@", _phoneField.text] forceInternational:false]];
}

- (void)setCountryFlagImage:(UIImage *)image
{
    [_countryButton setImage:image forState:UIControlStateNormal];
    [_countryButton setImage:image forState:UIControlStateHighlighted];
    if (image != nil)
    {
        _countryButton.imageEdgeInsets = UIEdgeInsetsMake(0, 14, 9, 0);
        _countryButton.titleEdgeInsets = UIEdgeInsetsMake(0, 22, 9, 14);
    }
    else
    {
        _countryButton.imageEdgeInsets = UIEdgeInsetsZero;
        _countryButton.titleEdgeInsets = UIEdgeInsetsMake(0, 14, 9, 14);
    }
}

- (void)updateCountry
{
    int countryCode = [[_countryCodeField.text substringFromIndex:1] intValue];
    NSString *countryName = [TGLoginCountriesController countryNameByCode:countryCode];
    
    if (countryName != nil)
    {
        NSString *countryId = [TGLoginCountriesController countryIdByCode:countryCode];
        NSString *localizedCountryName = [TGLoginCountriesController localizedCountryNameByCountryId:countryId];
        _countryId = countryId;
        NSString *flag = [TGLoginCountriesController emojiFlagByCountryId:countryId];
        [self setCountryFlagImage:flag.length == 0 ? nil : TGEmojiImageOfSize(flag, 24.0f)];
        [_countryButton setTitle:localizedCountryName forState:UIControlStateNormal];
    }
    else
    {
        _countryId = nil;
        [self setCountryFlagImage:nil];
        [_countryButton setTitle:_countryCodeField.text.length <= 1 ? TGLocalized(@"Login.CountryCode") : TGLocalized(@"Login.InvalidCountryCode") forState:UIControlStateNormal];
    }
    [self updateTermsVisibility];
}

- (void)updateTermsVisibility
{
    if (!(TGIsPad() || [TGViewController isWidescreen] || [TGViewController hasLargeScreen]))
        return;
    
    _termsOfServiceLabel.hidden = _countryId.length == 0;
}

#pragma mark -

- (void)backgroundTapped:(UITapGestureRecognizer *)__unused recognizer
{
}

- (void)inputBackgroundTapped:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateRecognized)
    {
        if ([recognizer locationInView:recognizer.view].x < _countryCodeField.frame.origin.x + _countryCodeField.frame.size.width)
            [_countryCodeField becomeFirstResponder];
        else
            [_phoneField becomeFirstResponder];
    }
}

- (void)shakeView:(UIView *)v originalX:(CGFloat)originalX
{
    CGRect r = v.frame;
    r.origin.x = originalX;
    CGRect originalFrame = r;
    CGRect rFirst = r;
    rFirst.origin.x = r.origin.x + 4;
    r.origin.x = r.origin.x - 4;
    
    v.frame = v.frame;
    
    [UIView animateWithDuration:0.05 delay:0.0 options:UIViewAnimationOptionAutoreverse animations:^
    {
        v.frame = rFirst;
    } completion:^(BOOL finished)
    {
        if (finished)
        {
            [UIView animateWithDuration:0.05 delay:0.0 options:(UIViewAnimationOptionRepeat | UIViewAnimationOptionAutoreverse) animations:^
            {
                [UIView setAnimationRepeatCount:3];
                v.frame = r;
            } completion:^(__unused BOOL secondFinished)
            {
                v.frame = originalFrame;
            }];
        }
        else
            v.frame = originalFrame;
    }];
}

- (void)_commitNextButtonPressed
{
    if (_inProgress)
        return;
    
    if (_phoneField.text.length == 0 || _countryCodeField.text.length < 2)
    {
        CGFloat sideInset = 0.0f;
        
        if (TGIsPad())
        {
            sideInset = 130.0f;
        }
        
        [self shakeView:_phoneField originalX:96.0f + sideInset];
        [self shakeView:_countryCodeField originalX:14.0f + sideInset];
        
        if (_countryCodeField.text.length < 2)
            [_countryCodeField becomeFirstResponder];
        else if (_phoneField.text.length == 0)
            [_phoneField becomeFirstResponder];
    }
    else
    {
        self.inProgress = true;
        
        static int actionIndex = 0;
        _currentActionIndex = actionIndex++;
        _phoneNumber = [NSString stringWithFormat:@"%@%@", [_countryCodeField.text substringFromIndex:1], _phoneField.text];
        [ActionStageInstance() requestActor:[NSString stringWithFormat:@"/tg/service/auth/sendCode/(%d)", _currentActionIndex] options:[NSDictionary dictionaryWithObjectsAndKeys:_phoneNumber, @"phoneNumber", nil] watcher:self];
    }
}

- (void)nextButtonPressed
{
    if (_inProgress)
        return;
    
    if (TGIsPad())
    {
        NSMutableString *string = [[NSMutableString alloc] initWithString:TGLocalized(@"Login.PadPhoneHelp")];
        NSRange range = [string rangeOfString:@"{number}"];
        if (range.location != NSNotFound)
        {
            NSString *phoneNumber = [NSString stringWithFormat:@"%@%@", [_countryCodeField.text substringFromIndex:1], _phoneField.text];
            [string replaceCharactersInRange:range withString:[TGPhoneUtils formatPhone:phoneNumber forceInternational:true]];
        }
        __weak TGLoginPhoneController *weakSelf = self;
        [[[TGAlertView alloc] initWithTitle:TGLocalized(@"Login.PadPhoneHelpTitle") message:string cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed)
        {
            if (okButtonPressed)
            {
                __strong TGLoginPhoneController *strongSelf = weakSelf;
                if (strongSelf != nil)
                {
                    [strongSelf _commitNextButtonPressed];
                }
            }
        }] show];
    }
    else
        [self _commitNextButtonPressed];
}

- (void)countryButtonPressed:(id)__unused sender
{
    [_phoneField resignFirstResponder];
    [_countryCodeField resignFirstResponder];

    TGLoginCountriesController *countriesController = [[TGLoginCountriesController alloc] init];
    countriesController.watcherHandle = _actionHandle;
    
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithRootController:countriesController];
    if (iosMajorVersion() <= 4)
        [self presentModalViewController:navigationController animated:true];
    else
        [self presentViewController:navigationController animated:true completion:nil];
}

#pragma mark -

- (void)actorCompleted:(int)resultCode path:(NSString *)path result:(id)result
{
    if ([path isEqualToString:[NSString stringWithFormat:@"/tg/service/auth/sendCode/(%d)", _currentActionIndex]])
    {
        OGPlatformDispatchOnMainThread(^
        {
            self.inProgress = false;
            
            if (resultCode == ASStatusSuccess)
            {
                NSString *phoneCodeHash = [((SGraphObjectNode *)result).object objectForKey:@"phoneCodeHash"];
                int32_t phoneCodeLength = [(((SGraphObjectNode *)result).object)[@"phoneCodeLength"] intValue];
                
                NSTimeInterval phoneTimeout = (((SGraphObjectNode *)result).object)[@"callTimeout"] == nil ? 60 : [(((SGraphObjectNode *)result).object)[@"callTimeout"] intValue];
                
                bool messageSentToTelegram = [(((SGraphObjectNode *)result).object)[@"messageSentToTelegram"] intValue];
                bool messageSentViaPhone = [(((SGraphObjectNode *)result).object)[@"messageSentViaPhone"] intValue];
                
                TGTermsOfService *terms = (((SGraphObjectNode *)result).object)[@"termsOfService"];
                
                [TGAppDelegateInstance saveLoginStateWithDate:(int)CFAbsoluteTimeGetCurrent() phoneNumber:[[NSString alloc] initWithFormat:@"%@|%@", _countryCodeField.text, _phoneField.text] phoneCode:nil phoneCodeHash:phoneCodeHash phoneCodeLength:phoneCodeLength codeSentToTelegram:messageSentToTelegram codeSentViaPhone:messageSentViaPhone firstName:nil lastName:nil photo:nil resetAccountState:nil];
                
                TGLoginCodeController *loginCodeController = [[TGLoginCodeController alloc] initWithShowKeyboard:(_countryCodeField.isFirstResponder || _phoneField.isFirstResponder) phoneNumber:_phoneNumber phoneCodeHash:phoneCodeHash phoneCodeLength:phoneCodeLength phoneTimeout:phoneTimeout messageSentToTelegram:messageSentToTelegram messageSentViaPhone:messageSentViaPhone termsOfService:terms];
                [self.navigationController pushViewController:loginCodeController animated:true];
            }
            else
            {
                NSString *errorText = TGLocalized(@"Login.UnknownError");
                
                NSString *okButton = nil;
                if (resultCode == TGSendCodeErrorInvalidPhone)
                {
                    errorText = TGLocalized(@"Login.InvalidPhoneError");
                    okButton = TGLocalized(@"Login.PhoneNumberHelp");
                }
                else if (resultCode == TGSendCodeErrorFloodWait)
                    errorText = TGLocalized(@"Login.CodeFloodError");
                else if (resultCode == TGSendCodeErrorNetwork) {
                    errorText = TGLocalized(@"Login.NetworkError");
                    okButton = TGLocalized(@"Settings.Proxy");
                }
                else if (resultCode == TGSendCodeErrorPhoneFlood)
                    errorText = TGLocalized(@"Login.PhoneFloodError");
                else if (resultCode == TGSendCodeErrorPhoneBanned) {
                    errorText = TGLocalized(@"Login.PhoneBannedError");
                    okButton = TGLocalized(@"Login.PhoneNumberHelp");
                }
                
                __weak TGLoginPhoneController *weakSelf = self;
                [TGCustomAlertView presentAlertWithTitle:nil message:errorText cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:okButton completionBlock:^(bool okButtonPressed)
                {
                    if (okButton != nil && okButtonPressed)
                    {
                        if (resultCode == TGSendCodeErrorNetwork)
                        {
                            TGProxySetupController *controller = [[TGProxySetupController alloc] initModal:true];
                            TGNavigationController *navigationController = [TGNavigationController navigationControllerWithRootController:controller];
                            if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
                            {
                                navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
                                navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
                            }
                            [self presentViewController:navigationController animated:true completion:nil];
                        }
                        else
                        {
                            if ([MFMailComposeViewController canSendMail])
                            {
                                __strong TGLoginPhoneController *strongSelf = weakSelf;
                                if (strongSelf != nil)
                                {
                                    NSString *phoneFormatted = [TGPhoneUtils formatPhone:_phoneNumber forceInternational:true];
                                    
                                    if (resultCode == TGSendCodeErrorPhoneBanned) {
                                        MFMailComposeViewController *composeController = [[MFMailComposeViewController alloc] init];
                                        composeController.mailComposeDelegate = strongSelf;
                                        [composeController setToRecipients:@[@"login@stel.com"]];
                                        [composeController setSubject:[[NSString alloc] initWithFormat:TGLocalized(@"Login.BannedPhoneSubject"), phoneFormatted]];
                                        
                                        [composeController setMessageBody:[[NSString alloc] initWithFormat:TGLocalized(@"Login.BannedPhoneBody"), phoneFormatted] isHTML:false];
                                        [self presentViewController:composeController animated:true completion:nil];
                                    } else {
                                        MFMailComposeViewController *composeController = [[MFMailComposeViewController alloc] init];
                                        composeController.mailComposeDelegate = strongSelf;
                                        [composeController setToRecipients:@[@"login@stel.com"]];
                                        [composeController setSubject:[[NSString alloc] initWithFormat:TGLocalized(@"Login.EmailPhoneSubject"), phoneFormatted]];
                                        
                                        NSString *contryCode = OGPlatformCarrierMobileCountryCode();
                                        NSString *networkCode = OGPlatformCarrierMobileNetworkCode();
                                        
                                        [composeController setMessageBody:[[NSString alloc] initWithFormat:TGLocalized(@"Login.EmailPhoneBody"), phoneFormatted, contryCode ?: @"<>", networkCode ?: @"<>"] isHTML:false];
                                        [self presentViewController:composeController animated:true completion:nil];
                                    }
                                }
                            }
                            else
                            {
                                [[[TGAlertView alloc] initWithTitle:nil message:TGLocalized(@"Login.EmailNotConfiguredError") delegate:nil cancelButtonTitle:TGLocalized(@"Common.OK") otherButtonTitles:nil] show];
                            }
                        }
                    }
                } disableKeyboardWorkaround:false];
            }
        });
    }
}

- (void)mailComposeController:(MFMailComposeViewController *)__unused controller didFinishWithResult:(MFMailComposeResult)__unused result error:(NSError *)__unused error
{
    [self dismissViewControllerAnimated:true completion:nil];
    
    [_phoneField becomeFirstResponder];
}


- (void)actionStageActionRequested:(NSString *)action options:(NSDictionary *)options
{
    if ([action isEqualToString:@"countryCodeSelected"])
    {
        if (iosMajorVersion() <= 4)
            [self dismissModalViewControllerAnimated:true];
        else
            [self dismissViewControllerAnimated:true completion:nil];
        
        if ([options objectForKey:@"code"] != nil)
        {
            _countryCodeField.text = [NSString stringWithFormat:@"+%d", [[options objectForKey:@"code"] intValue]];
            
            [self updateCountry];
            
            [self updatePhoneTextForCountryFieldText:_countryCodeField.text];
        }
    }
}

- (UIStatusBarStyle)preferredStatusBarStyle
{
    return UIStatusBarStyleDefault;
}

@end
