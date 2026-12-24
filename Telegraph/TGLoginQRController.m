#import "TGLoginQRController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "TGAppDelegate.h"
#import "TGTelegraph.h"
#import "TGTelegramNetworking.h"
#import "TGOnegramCoreController.h"
#import "TGAccountSwitcher.h"
#import "TGAccountSwitcherPanel.h"
#import "TGLoginPhoneController.h"
#import "TGLoginPasswordController.h"
#import "TGQRCodeImage.h"
#import "TGPresentation.h"
#import "../OnegramRuntime/OGRemoteClock.h"

static const NSUInteger TGLoginQRStepCount = 3;

static NSString *TGLoginQRBase64Url(NSData *data)
{
    static const char alphabet[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSUInteger length = data.length;
    NSMutableString *result = [[NSMutableString alloc] initWithCapacity:((length + 2) / 3) * 4];
    for (NSUInteger offset = 0; offset < length; offset += 3)
    {
        NSUInteger remaining = length - offset;
        uint32_t group = (uint32_t)bytes[offset] << 16;
        if (remaining > 1)
            group |= (uint32_t)bytes[offset + 1] << 8;
        if (remaining > 2)
            group |= bytes[offset + 2];
        NSUInteger symbols = remaining > 2 ? 4 : remaining + 1;
        for (NSUInteger symbol = 0; symbol < symbols; symbol++)
            [result appendFormat:@"%c", alphabet[(group >> (18 - 6 * symbol)) & 63]];
    }
    return result;
}

@interface TGLoginQRController ()
{
    UILabel *_titleLabel;
    UIView *_codeContainerView;
    UIImageView *_codeImageView;
    UIActivityIndicatorView *_activityIndicator;
    UILabel *_statusLabel;
    NSArray *_stepBadgeViews;
    NSArray *_stepLabels;
    TGModernButton *_phoneButton;
    UIButton *_onegramCoreButton;
    
    NSData *_token;
    NSTimer *_refreshTimer;
    NSObject *_requestToken;
    id _loginTokenObserver;
    bool _requestInProgress;
    bool _refreshPending;
    bool _passwordControllerPresented;
}

@end

@implementation TGLoginQRController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        if (iosMajorVersion() >= 7)
            self.automaticallyAdjustsScrollViewInsets = false;
        self.wantsFullScreenLayout = true;
        
        TGIOS6SetQRLoginFlowActive(true);
        
        _onegramCoreButton = [TGOnegramCoreController lockButtonWithTarget:self action:@selector(onegramCoreButtonPressed)];
        [self updateOnegramCoreButton];
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:_onegramCoreButton];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onegramCoreStateChanged:) name:OGOnegramCoreDidChangeNotification object:nil];
        
        __unsafe_unretained TGLoginQRController *weakSelf = self;
        _loginTokenObserver = [[NSNotificationCenter defaultCenter] addObserverForName:TGLoginTokenUpdatedNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *notification)
        {
            __strong TGLoginQRController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf refreshLoginToken];
        }];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (_loginTokenObserver != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:_loginTokenObserver];
    TGIOS6SetQRLoginFlowActive(false);
    [_refreshTimer invalidate];
    if (_requestToken != nil)
        [TGTelegraphInstance cancelRequestByToken:_requestToken softCancel:true];
}

- (UILabel *)labelWithFont:(UIFont *)font color:(UIColor *)color
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

- (void)loadView
{
    [super loadView];
    TGPresentationPallete *pallete = TGPresentation.current.pallete;
    self.view.backgroundColor = pallete.backgroundColor;
    
    _titleLabel = [self labelWithFont:TGBoldSystemFontOfSize(22.0f) color:pallete.textColor];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.text = TGLocalized(@"Login.QRCodeTitle");
    [self.view addSubview:_titleLabel];
    
    _codeContainerView = [[UIView alloc] init];
    _codeContainerView.backgroundColor = [UIColor whiteColor];
    _codeContainerView.layer.cornerRadius = 12.0f;
    [self.view addSubview:_codeContainerView];
    
    _codeImageView = [[UIImageView alloc] init];
    _codeImageView.contentMode = UIViewContentModeScaleAspectFit;
    _codeImageView.alpha = 0.0f;
    [_codeContainerView addSubview:_codeImageView];
    
    _activityIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    _activityIndicator.hidesWhenStopped = true;
    [_activityIndicator startAnimating];
    [_codeContainerView addSubview:_activityIndicator];
    
    _statusLabel = [self labelWithFont:TGSystemFontOfSize(13.0f) color:pallete.secondaryTextColor];
    _statusLabel.textAlignment = NSTextAlignmentCenter;
    _statusLabel.numberOfLines = 1;
    [self.view addSubview:_statusLabel];
    
    NSMutableArray *badges = [[NSMutableArray alloc] init];
    NSMutableArray *labels = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < TGLoginQRStepCount; index++)
    {
        UILabel *badge = [self labelWithFont:TGBoldSystemFontOfSize(13.0f) color:pallete.accentContrastColor];
        badge.textAlignment = NSTextAlignmentCenter;
        badge.numberOfLines = 1;
        badge.backgroundColor = pallete.accentColor;
        badge.layer.cornerRadius = 10.0f;
        badge.layer.masksToBounds = true;
        badge.text = [NSString stringWithFormat:@"%d", (int)index + 1];
        [self.view addSubview:badge];
        [badges addObject:badge];
        
        UILabel *label = [self labelWithFont:TGSystemFontOfSize(14.0f) color:pallete.textColor];
        label.text = TGLocalized(([NSString stringWithFormat:@"Login.QRCodeStep%d", (int)index + 1]));
        [self.view addSubview:label];
        [labels addObject:label];
    }
    _stepBadgeViews = badges;
    _stepLabels = labels;
    
    _phoneButton = [[TGModernButton alloc] init];
    _phoneButton.modernHighlight = true;
    [_phoneButton setTitle:TGLocalized(@"Login.PhoneLogin") forState:UIControlStateNormal];
    [_phoneButton setTitleColor:pallete.accentColor forState:UIControlStateNormal];
    _phoneButton.titleLabel.font = TGMediumSystemFontOfSize(17.0f);
    [_phoneButton addTarget:self action:@selector(phoneButtonPressed) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_phoneButton];
    
    [self layoutViews];
}

- (CGFloat)topInset
{
    UINavigationBar *navigationBar = self.navigationController.navigationBar;
    if (navigationBar != nil && !self.navigationController.navigationBarHidden && navigationBar.superview != nil)
    {
        CGRect frame = [self.view convertRect:navigationBar.frame fromView:navigationBar.superview];
        return MAX(0.0f, CGRectGetMaxY(frame));
    }
    CGFloat statusBarHeight = iosMajorVersion() >= 7 || self.wantsFullScreenLayout ? 20.0f : 0.0f;
    return MAX(statusBarHeight, [TGViewController safeAreaInsetForOrientation:self.interfaceOrientation].top);
}

- (void)layoutViews
{
    CGRect bounds = self.view.bounds;
    CGFloat width = bounds.size.width;
    bool compact = bounds.size.height <= 480.0f;
    CGFloat sideInset = compact ? 24.0f : 32.0f;
    CGFloat contentWidth = MIN(width - sideInset * 2.0f, 360.0f);
    CGFloat contentLeft = CGFloor((width - contentWidth) / 2.0f);
    
    CGFloat phoneHeight = 44.0f;
    CGFloat safeBottom = [TGViewController safeAreaInsetForOrientation:self.interfaceOrientation].bottom;
    _phoneButton.frame = CGRectMake(contentLeft, bounds.size.height - safeBottom - (compact ? 8.0f : 20.0f) - phoneHeight, contentWidth, phoneHeight);
    
    CGFloat badgeSide = 20.0f;
    CGFloat stepTextLeft = badgeSide + 10.0f;
    CGFloat stepSpacing = compact ? 6.0f : 10.0f;
    CGFloat stepsHeight = 0.0f;
    NSMutableArray *stepHeights = [[NSMutableArray alloc] init];
    for (UILabel *label in _stepLabels)
    {
        CGSize size = [label.text sizeWithFont:label.font constrainedToSize:CGSizeMake(contentWidth - stepTextLeft, 200.0f) lineBreakMode:NSLineBreakByWordWrapping];
        CGFloat height = MAX(badgeSide, CGCeil(size.height));
        [stepHeights addObject:@(height)];
        stepsHeight += height;
    }
    stepsHeight += stepSpacing * (_stepLabels.count - 1);
    
    CGFloat top = [self topInset] + (compact ? 4.0f : 16.0f);
    CGSize titleSize = [_titleLabel.text sizeWithFont:_titleLabel.font constrainedToSize:CGSizeMake(contentWidth, 80.0f) lineBreakMode:NSLineBreakByWordWrapping];
    CGFloat titleHeight = CGCeil(titleSize.height);
    CGFloat titleGap = compact ? 8.0f : 18.0f;
    CGFloat statusHeight = compact ? 14.0f : 18.0f;
    CGFloat stepsGap = compact ? 6.0f : 18.0f;
    CGFloat bottomLimit = CGRectGetMinY(_phoneButton.frame) - (compact ? 6.0f : 16.0f);
    
    CGFloat available = bottomLimit - top - titleHeight - titleGap - statusHeight - stepsGap - stepsHeight;
    CGFloat codeSide = CGFloor(MIN(MIN(contentWidth - 16.0f, 280.0f), available));
    codeSide = MAX(120.0f, codeSide);
    
    CGFloat totalHeight = titleHeight + titleGap + codeSide + statusHeight + stepsGap + stepsHeight;
    CGFloat y = top + MAX(0.0f, CGFloor((bottomLimit - top - totalHeight) / 2.0f));
    
    _titleLabel.frame = CGRectMake(contentLeft, y, contentWidth, titleHeight);
    y += titleHeight + titleGap;
    
    _codeContainerView.frame = CGRectMake(CGFloor((width - codeSide) / 2.0f), y, codeSide, codeSide);
    _codeImageView.frame = CGRectInset(_codeContainerView.bounds, 8.0f, 8.0f);
    _activityIndicator.center = CGPointMake(codeSide / 2.0f, codeSide / 2.0f);
    y += codeSide;
    
    _statusLabel.frame = CGRectMake(contentLeft, y, contentWidth, statusHeight);
    y += statusHeight + stepsGap;
    
    for (NSUInteger index = 0; index < _stepLabels.count; index++)
    {
        CGFloat height = (CGFloat)[stepHeights[index] doubleValue];
        ((UIView *)_stepBadgeViews[index]).frame = CGRectMake(contentLeft, y, badgeSide, badgeSide);
        ((UIView *)_stepLabels[index]).frame = CGRectMake(contentLeft + stepTextLeft, y + (height > badgeSide ? 0.0f : 1.0f), contentWidth - stepTextLeft, height);
        y += height + stepSpacing;
    }
    
    if (_token != nil && (_codeImageView.image == nil || CGFloor(_codeImageView.image.size.width) != codeSide))
        [self renderToken:_token animated:false];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutViews];
}

- (void)willAnimateRotationToInterfaceOrientation:(UIInterfaceOrientation)toInterfaceOrientation duration:(NSTimeInterval)duration
{
    [super willAnimateRotationToInterfaceOrientation:toInterfaceOrientation duration:duration];
    [self layoutViews];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self updateCancelAddingAccountButton];
    [self layoutViews];
}

- (void)updateOnegramCoreButton
{
    [TGOnegramCoreController updateLockButton:_onegramCoreButton navigationTintColor:[TGPresentation classicThemeStyle] ? TGPresentation.current.navigationBarPallete.tintColor : nil];
}

- (void)updateCancelAddingAccountButton
{
    bool cancellable = self.navigationController.viewControllers.firstObject == self && [[TGAccountSwitcher instance] canCancelAddingAccount];
    if (!cancellable)
        self.navigationItem.leftBarButtonItem = nil;
    else if (self.navigationItem.leftBarButtonItem == nil)
        self.navigationItem.leftBarButtonItem = [TGPresentation classicThemeStyle] ? [TGPresentation navigationBarButtonItemWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelAddingAccountPressed)] : [[UIBarButtonItem alloc] initWithCustomView:[TGAccountSwitcherPanel cancelAddingAccountButtonWithTarget:self action:@selector(cancelAddingAccountPressed)]];
}

- (void)cancelAddingAccountPressed
{
    [[TGAccountSwitcher instance] cancelAddingAccount];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self layoutViews];
    TGIOS6SetQRLoginFlowActive(true);
    if (_passwordControllerPresented)
        _passwordControllerPresented = false;
    [self refreshLoginToken];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [_refreshTimer invalidate];
    _refreshTimer = nil;
    if (_requestToken != nil)
    {
        [TGTelegraphInstance cancelRequestByToken:_requestToken softCancel:true];
        _requestToken = nil;
    }
    _requestInProgress = false;
}

- (void)renderToken:(NSData *)token animated:(bool)animated
{
    CGFloat side = _codeImageView.bounds.size.width;
    if (side < 1.0f)
        return;
    NSString *payload = [@"tg://login?token=" stringByAppendingString:TGLoginQRBase64Url(token)];
    UIImage *image = [TGQRCodeImage imageWithString:payload side:side foregroundColor:UIColorRGB(0x000000) backgroundColor:[UIColor whiteColor] icon:[TGQRCodeImage applicationIcon]];
    if (image == nil)
        return;
    [_activityIndicator stopAnimating];
    if (animated && _codeImageView.image != nil)
    {
        UIImageView *snapshotView = [[UIImageView alloc] initWithImage:_codeImageView.image];
        snapshotView.frame = _codeImageView.frame;
        [_codeContainerView addSubview:snapshotView];
        _codeImageView.image = image;
        _codeImageView.alpha = 1.0f;
        [UIView animateWithDuration:0.25 animations:^
        {
            snapshotView.alpha = 0.0f;
        } completion:^(__unused BOOL finished)
        {
            [snapshotView removeFromSuperview];
        }];
    }
    else
    {
        _codeImageView.image = image;
        if (animated)
        {
            [UIView animateWithDuration:0.25 animations:^
            {
                _codeImageView.alpha = 1.0f;
            }];
        }
        else
            _codeImageView.alpha = 1.0f;
    }
}

- (void)setStatusText:(NSString *)text
{
    _statusLabel.text = text;
    if (_codeImageView.image == nil && text.length != 0)
        [_activityIndicator startAnimating];
}

- (void)scheduleRefreshAtExpires:(int32_t)expires
{
    [_refreshTimer invalidate];
    NSTimeInterval delay = expires > 0 ? ((NSTimeInterval)expires - OGRemoteClockTime() - 3.0) : 20.0;
    delay = MAX(5.0, MIN(25.0, delay));
    _refreshTimer = [NSTimer scheduledTimerWithTimeInterval:delay target:self selector:@selector(refreshTimerFired) userInfo:nil repeats:false];
}

- (void)refreshTimerFired
{
    _refreshTimer = nil;
    [self refreshLoginToken];
}

- (void)refreshLoginToken
{
    if (!self.isViewLoaded || self.view.window == nil)
        return;
    if (_requestInProgress)
    {
        _refreshPending = true;
        return;
    }
    _requestInProgress = true;
    _refreshPending = false;
    if (_token == nil)
        [self setStatusText:TGLocalized(@"Login.QRLoading")];
    
    __unsafe_unretained TGLoginQRController *weakSelf = self;
    _requestToken = [TGTelegraphInstance doExportLoginTokenWithCompletion:^(NSData *token, int32_t expires, bool authorized, NSString *errorText)
    {
        TGDispatchOnMainThread(^
        {
            __strong TGLoginQRController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf completeRequestWithToken:token expires:expires authorized:authorized errorText:errorText];
        });
    }];
}

- (void)completeRequestWithToken:(NSData *)token expires:(int32_t)expires authorized:(bool)authorized errorText:(NSString *)errorText
{
    _requestToken = nil;
    _requestInProgress = false;
    
    if (authorized)
    {
        TGIOS6SetQRLoginFlowActive(false);
        [_refreshTimer invalidate];
        _refreshTimer = nil;
        [self setStatusText:TGLocalized(@"Login.QRAuthorized")];
        [TGAppDelegateInstance presentMainController];
        return;
    }
    
    if (token.length != 0)
    {
        bool changed = ![_token isEqualToData:token];
        _token = token;
        if (changed)
            [self renderToken:token animated:true];
        [self setStatusText:@""];
        [self scheduleRefreshAtExpires:expires];
    }
    else if ([errorText hasPrefix:@"SESSION_PASSWORD_NEEDED"])
    {
        [_refreshTimer invalidate];
        _refreshTimer = nil;
        _refreshPending = false;
        [self setStatusText:@""];
        if (!_passwordControllerPresented)
        {
            _passwordControllerPresented = true;
            [self.navigationController pushViewController:[[TGLoginPasswordController alloc] initForQrLogin] animated:true];
        }
        return;
    }
    else if ([errorText isEqualToString:@"AUTH_RESTART"])
    {
        [self setStatusText:TGLocalized(@"Login.QRLoading")];
        [_refreshTimer invalidate];
        _refreshTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 target:self selector:@selector(refreshTimerFired) userInfo:nil repeats:false];
    }
    else
    {
        [self setStatusText:TGLocalized(@"Login.QRError")];
        [self scheduleRefreshAtExpires:0];
    }
    
    if (_refreshPending)
    {
        _refreshPending = false;
        [self refreshLoginToken];
    }
}

- (void)onegramCoreButtonPressed
{
    [TGOnegramCoreController presentFromViewController:self];
}

- (void)onegramCoreStateChanged:(NSNotification *)__unused notification
{
    [self updateOnegramCoreButton];
}

- (void)phoneButtonPressed
{
    TGIOS6SetQRLoginFlowActive(false);
    [self.navigationController pushViewController:[[TGLoginPhoneController alloc] init] animated:true];
}

@end
