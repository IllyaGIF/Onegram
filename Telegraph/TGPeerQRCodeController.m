#import "TGPeerQRCodeController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"

#import <QuartzCore/QuartzCore.h>

#import "TGTelegraph.h"
#import "TGTelegramNetworking.h"
#import "TGTLDynamic.h"
#import "TGQRCodeImage.h"
#import "TGPresentation.h"
#import "TGCustomActionSheet.h"

static NSString *const TGPeerQRCodeThemeKey = @"TGPeerQRCodeTheme";
static const NSUInteger TGPeerQRCodeThemeCount = 6;
static const uint32_t TGPeerQRCodeThemes[TGPeerQRCodeThemeCount][2] = {
    { 0x5ba9f5, 0x3a63d4 },
    { 0x78cf6a, 0x269c6a },
    { 0xb486f5, 0x6b4bd6 },
    { 0xf6b45b, 0xe2604b },
    { 0xf28fb6, 0xbf4aa9 },
    { 0x4b5d73, 0x1c2632 }
};

@interface TGPeerQRCodeController ()
{
    int64_t _peerId;
    NSString *_title;
    NSString *_username;
    NSString *_firstName;
    NSString *_lastName;
    NSString *_photoUrl;
    bool _isUser;
    bool _isSelf;
    
    NSString *_link;
    int32_t _linkExpires;
    NSUInteger _themeIndex;
    
    UIView *_contentView;
    CAGradientLayer *_gradientLayer;
    UIView *_cardView;
    UIView *_codeBackgroundView;
    UIImageView *_codeView;
    UIActivityIndicatorView *_activityIndicator;
    UILabel *_nameLabel;
    UIView *_avatarBackgroundView;
    TGLetteredAvatarView *_avatarView;
    UILabel *_expiryLabel;
    NSArray *_themeButtons;
    TGModernButton *_shareButton;
    
    SMetaDisposable *_linkDisposable;
    NSTimer *_expiryTimer;
}

@end

@implementation TGPeerQRCodeController

+ (UIImage *)navigationIconWithColor:(UIColor *)color
{
    CGSize size = CGSizeMake(22.0f, 22.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.6f);
    CGRect finders[3] = { CGRectMake(2.0f, 2.0f, 7.0f, 7.0f), CGRectMake(13.0f, 2.0f, 7.0f, 7.0f), CGRectMake(2.0f, 13.0f, 7.0f, 7.0f) };
    for (int index = 0; index < 3; index++)
    {
        CGContextStrokeRect(context, finders[index]);
        CGContextFillRect(context, CGRectInset(finders[index], 2.3f, 2.3f));
    }
    CGRect modules[4] = { CGRectMake(12.5f, 12.5f, 3.0f, 3.0f), CGRectMake(17.0f, 12.5f, 3.0f, 3.0f), CGRectMake(12.5f, 17.0f, 3.0f, 3.0f), CGRectMake(17.0f, 17.0f, 3.0f, 3.0f) };
    for (int index = 0; index < 4; index++)
        CGContextFillRect(context, modules[index]);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (instancetype)initWithUser:(TGUser *)user
{
    self = [super init];
    if (self != nil)
    {
        _peerId = user.uid;
        _isUser = true;
        _isSelf = user.uid == TGTelegraphInstance.clientUserId;
        _title = user.displayName;
        _username = user.userName;
        _firstName = user.firstName;
        _lastName = user.lastName;
        _photoUrl = user.photoFullUrlSmall.length != 0 ? user.photoFullUrlSmall : user.photoUrlSmall;
        [self commonInit];
    }
    return self;
}

- (instancetype)initWithConversation:(TGConversation *)conversation
{
    self = [super init];
    if (self != nil)
    {
        _peerId = conversation.conversationId;
        _title = conversation.chatTitle;
        _username = conversation.username;
        _photoUrl = conversation.chatPhotoFullSmall.length != 0 ? conversation.chatPhotoFullSmall : conversation.chatPhotoSmall;
        [self commonInit];
    }
    return self;
}

- (void)commonInit
{
    _linkDisposable = [[SMetaDisposable alloc] init];
    NSNumber *storedTheme = [[NSUserDefaults standardUserDefaults] objectForKey:TGPeerQRCodeThemeKey];
    _themeIndex = [storedTheme isKindOfClass:[NSNumber class]] ? MIN((NSUInteger)[storedTheme unsignedIntegerValue], TGPeerQRCodeThemeCount - 1) : 0;
    if (_username.length != 0)
        _link = [@"https://t.me/" stringByAppendingString:_username];
    [self setTitleText:TGLocalized(@"PeerQRCode.Title")];
}

- (void)dealloc
{
    [_linkDisposable dispose];
    [_expiryTimer invalidate];
}

- (UIColor *)themeColorAtIndex:(NSUInteger)index component:(NSUInteger)component
{
    CGColorRef accent = index == 0 ? TGPresentation.current.pallete.accentColor.CGColor : NULL;
    if (accent != NULL && CGColorGetNumberOfComponents(accent) >= 3)
    {
        const CGFloat *rgb = CGColorGetComponents(accent);
        if (component == 0)
            return [UIColor colorWithRed:rgb[0] + (1.0f - rgb[0]) * 0.25f green:rgb[1] + (1.0f - rgb[1]) * 0.25f blue:rgb[2] + (1.0f - rgb[2]) * 0.25f alpha:1.0f];
        return [UIColor colorWithRed:rgb[0] * 0.78f green:rgb[1] * 0.78f blue:rgb[2] * 0.78f alpha:1.0f];
    }
    return UIColorRGB(TGPeerQRCodeThemes[index][component]);
}

- (void)loadView
{
    [super loadView];
    self.view.backgroundColor = [UIColor blackColor];
    
    _contentView = [[UIView alloc] initWithFrame:self.view.bounds];
    _contentView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_contentView];
    
    _gradientLayer = [CAGradientLayer layer];
    _gradientLayer.startPoint = CGPointMake(0.0f, 0.0f);
    _gradientLayer.endPoint = CGPointMake(1.0f, 1.0f);
    [_contentView.layer addSublayer:_gradientLayer];
    
    TGPresentationPallete *pallete = TGPresentation.current.pallete;
    UIColor *surfaceColor = pallete.isDark ? pallete.backgroundColor : [UIColor whiteColor];
    
    _cardView = [[UIView alloc] init];
    _cardView.backgroundColor = surfaceColor;
    _cardView.layer.cornerRadius = [TGPresentation materialStyle] ? 28.0f : 24.0f;
    [_contentView addSubview:_cardView];
    
    _codeBackgroundView = [[UIView alloc] init];
    _codeBackgroundView.backgroundColor = [UIColor whiteColor];
    _codeBackgroundView.layer.cornerRadius = 12.0f;
    [_cardView addSubview:_codeBackgroundView];
    
    _codeView = [[UIImageView alloc] init];
    _codeView.contentMode = UIViewContentModeScaleAspectFit;
    [_cardView addSubview:_codeView];
    
    _activityIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    _activityIndicator.hidesWhenStopped = true;
    [_cardView addSubview:_activityIndicator];
    
    _nameLabel = [[UILabel alloc] init];
    _nameLabel.backgroundColor = [UIColor clearColor];
    _nameLabel.font = TGBoldSystemFontOfSize(22.0f);
    _nameLabel.textAlignment = NSTextAlignmentCenter;
    _nameLabel.adjustsFontSizeToFitWidth = true;
    _nameLabel.minimumFontSize = 13.0f;
    _nameLabel.text = _username.length != 0 ? [@"@" stringByAppendingString:_username].uppercaseString : _title.uppercaseString;
    [_cardView addSubview:_nameLabel];
    
    _avatarBackgroundView = [[UIView alloc] init];
    _avatarBackgroundView.backgroundColor = surfaceColor;
    [_contentView addSubview:_avatarBackgroundView];
    
    _avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 80.0f, 80.0f)];
    [_avatarView setSingleFontSize:32.0f doubleFontSize:32.0f useBoldFont:true];
    _avatarView.fadeTransition = true;
    [_contentView addSubview:_avatarView];
    [self loadAvatar];
    
    _expiryLabel = [[UILabel alloc] init];
    _expiryLabel.backgroundColor = [UIColor clearColor];
    _expiryLabel.textColor = [UIColor colorWithWhite:1.0f alpha:0.85f];
    _expiryLabel.font = TGSystemFontOfSize(13.0f);
    _expiryLabel.textAlignment = NSTextAlignmentCenter;
    _expiryLabel.numberOfLines = 2;
    [_contentView addSubview:_expiryLabel];
    
    NSMutableArray *themeButtons = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < TGPeerQRCodeThemeCount; index++)
    {
        UIButton *button = [[UIButton alloc] init];
        button.tag = (NSInteger)index;
        button.adjustsImageWhenHighlighted = false;
        [button addTarget:self action:@selector(themeButtonPressed:) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:button];
        [themeButtons addObject:button];
    }
    _themeButtons = themeButtons;
    
    _shareButton = [[TGModernButton alloc] init];
    _shareButton.modernHighlight = true;
    _shareButton.backgroundColor = surfaceColor;
    _shareButton.layer.cornerRadius = [TGPresentation materialStyle] ? 25.0f : 12.0f;
    _shareButton.titleLabel.font = TGMediumSystemFontOfSize(17.0f);
    [_shareButton setTitle:TGLocalized(@"PeerQRCode.Share") forState:UIControlStateNormal];
    [_shareButton addTarget:self action:@selector(sharePressed) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_shareButton];
    
    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
    
    [self applyTheme:false];
    if (_link == nil)
        [self requestContactLink];
}

- (void)loadAvatar
{
    CGSize size = CGSizeMake(80.0f, 80.0f);
    UIImage *placeholder = [[TGPresentation current].images avatarPlaceholderWithDiameter:80.0f];
    if (_photoUrl.length != 0)
        [_avatarView loadImage:_photoUrl filter:@"circle:80x80" placeholder:placeholder];
    else if (_isUser)
        [_avatarView loadUserPlaceholderWithSize:size uid:_peerId firstName:_firstName lastName:_lastName placeholder:placeholder];
    else
        [_avatarView loadGroupPlaceholderWithSize:size conversationId:_peerId title:_title placeholder:placeholder];
}

- (UIImage *)themeSwatchImageAtIndex:(NSUInteger)index selected:(bool)selected
{
    CGFloat side = 36.0f;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect circle = selected ? CGRectMake(5.0f, 5.0f, side - 10.0f, side - 10.0f) : CGRectMake(2.0f, 2.0f, side - 4.0f, side - 4.0f);
    CGContextSaveGState(context);
    CGContextAddEllipseInRect(context, circle);
    CGContextClip(context);
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGColorRef colors[2] = { [self themeColorAtIndex:index component:0].CGColor, [self themeColorAtIndex:index component:1].CGColor };
    CFArrayRef colorArray = CFArrayCreate(NULL, (const void **)colors, 2, NULL);
    CGGradientRef gradient = CGGradientCreateWithColors(colorSpace, colorArray, NULL);
    CGContextDrawLinearGradient(context, gradient, circle.origin, CGPointMake(CGRectGetMaxX(circle), CGRectGetMaxY(circle)), 0);
    CGGradientRelease(gradient);
    CFRelease(colorArray);
    CGColorSpaceRelease(colorSpace);
    CGContextRestoreGState(context);
    if (selected)
    {
        CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
        CGContextSetLineWidth(context, 2.0f);
        CGContextStrokeEllipseInRect(context, CGRectMake(1.0f, 1.0f, side - 2.0f, side - 2.0f));
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)applyTheme:(bool)animated
{
    UIColor *startColor = [self themeColorAtIndex:_themeIndex component:0];
    UIColor *endColor = [self themeColorAtIndex:_themeIndex component:1];
    [CATransaction begin];
    [CATransaction setDisableActions:!animated];
    _gradientLayer.colors = @[(__bridge id)startColor.CGColor, (__bridge id)endColor.CGColor];
    [CATransaction commit];
    UIColor *labelColor = TGPresentation.current.pallete.isDark ? startColor : endColor;
    _nameLabel.textColor = labelColor;
    [_shareButton setTitleColor:labelColor forState:UIControlStateNormal];
    for (UIButton *button in _themeButtons)
        [button setImage:[self themeSwatchImageAtIndex:(NSUInteger)button.tag selected:(NSUInteger)button.tag == _themeIndex] forState:UIControlStateNormal];
    [self renderCode];
}

- (void)renderCode
{
    CGFloat side = _codeView.bounds.size.width;
    if (_link.length == 0 || side < 1.0f)
    {
        _codeView.image = nil;
        if (_link.length == 0)
            [_activityIndicator startAnimating];
        return;
    }
    [_activityIndicator stopAnimating];
    _codeView.image = [TGQRCodeImage imageWithString:_link side:side foregroundColor:[self themeColorAtIndex:_themeIndex component:1] backgroundColor:[UIColor whiteColor] icon:[TGQRCodeImage applicationIcon]];
}

- (void)themeButtonPressed:(UIButton *)button
{
    NSUInteger index = (NSUInteger)button.tag;
    if (index == _themeIndex || index >= TGPeerQRCodeThemeCount)
        return;
    _themeIndex = index;
    [[NSUserDefaults standardUserDefaults] setObject:@(index) forKey:TGPeerQRCodeThemeKey];
    [self applyTheme:true];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self layoutContent];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutContent];
}

- (void)layoutContent
{
    CGRect bounds = self.view.bounds;
    UIEdgeInsets inset = self.controllerInset;
    _gradientLayer.frame = _contentView.bounds;
    
    CGFloat width = bounds.size.width;
    bool compact = bounds.size.height - inset.top - inset.bottom < 440.0f;
    CGFloat shareHeight = 50.0f;
    CGFloat buttonWidth = MIN(width - 40.0f, 340.0f);
    _shareButton.frame = CGRectMake(CGFloor((width - buttonWidth) / 2.0f), bounds.size.height - inset.bottom - (compact ? 12.0f : 24.0f) - shareHeight, buttonWidth, shareHeight);
    
    CGFloat swatchSide = 36.0f;
    CGFloat swatchSpacing = 10.0f;
    CGFloat swatchesWidth = TGPeerQRCodeThemeCount * swatchSide + (TGPeerQRCodeThemeCount - 1) * swatchSpacing;
    CGFloat swatchY = CGRectGetMinY(_shareButton.frame) - (compact ? 10.0f : 18.0f) - swatchSide;
    for (NSUInteger index = 0; index < _themeButtons.count; index++)
        ((UIView *)_themeButtons[index]).frame = CGRectMake(CGFloor((width - swatchesWidth) / 2.0f) + index * (swatchSide + swatchSpacing), swatchY, swatchSide, swatchSide);
    
    CGFloat expiryHeight = _expiryLabel.text.length == 0 ? 0.0f : 34.0f;
    CGFloat avatarSide = compact ? 64.0f : 80.0f;
    CGFloat top = inset.top + (compact ? 8.0f : 20.0f);
    CGFloat bottom = swatchY - (compact ? 8.0f : 16.0f) - expiryHeight;
    CGFloat nameHeight = 30.0f;
    CGFloat cardPadding = compact ? 18.0f : 24.0f;
    CGFloat availableHeight = bottom - top - avatarSide / 2.0f;
    CGFloat codeSide = MIN(MIN(width - 64.0f, 300.0f) - cardPadding * 2.0f, availableHeight - avatarSide / 2.0f - cardPadding - nameHeight - cardPadding);
    codeSide = CGFloor(MAX(100.0f, codeSide));
    CGFloat cardWidth = codeSide + cardPadding * 2.0f;
    CGFloat cardHeight = avatarSide / 2.0f + 12.0f + codeSide + 10.0f + nameHeight + cardPadding - 6.0f;
    CGFloat blockHeight = avatarSide / 2.0f + cardHeight;
    CGFloat blockTop = top + MAX(0.0f, CGFloor((bottom - top - blockHeight) / 2.0f));
    
    _cardView.frame = CGRectMake(CGFloor((width - cardWidth) / 2.0f), blockTop + avatarSide / 2.0f, cardWidth, cardHeight);
    _codeView.frame = CGRectMake(cardPadding, avatarSide / 2.0f + 12.0f, codeSide, codeSide);
    _codeBackgroundView.frame = CGRectInset(_codeView.frame, -8.0f, -8.0f);
    _activityIndicator.center = CGPointMake(CGRectGetMidX(_codeView.frame), CGRectGetMidY(_codeView.frame));
    _nameLabel.frame = CGRectMake(12.0f, CGRectGetMaxY(_codeView.frame) + 10.0f, cardWidth - 24.0f, nameHeight);
    
    CGFloat ringSide = avatarSide + 8.0f;
    _avatarBackgroundView.frame = CGRectMake(CGFloor((width - ringSide) / 2.0f), blockTop - 4.0f, ringSide, ringSide);
    _avatarBackgroundView.layer.cornerRadius = ringSide / 2.0f;
    _avatarView.frame = CGRectMake(CGFloor((width - avatarSide) / 2.0f), blockTop, avatarSide, avatarSide);
    _expiryLabel.frame = CGRectMake(20.0f, CGRectGetMaxY(_cardView.frame) + 8.0f, width - 40.0f, expiryHeight);
    
    if (_codeView.image == nil || CGFloor(_codeView.image.size.width) != codeSide)
        [self renderCode];
}

- (void)requestContactLink
{
    if (!_isSelf)
        return;
    [_activityIndicator startAnimating];
    __weak TGPeerQRCodeController *weakSelf = self;
    [_linkDisposable setDisposable:[[[TGTLDynamicRpc requestSignalWithMethod:@"contacts.exportContactToken" parameters:@{}] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        __strong TGPeerQRCodeController *strongSelf = weakSelf;
        if (strongSelf == nil || ![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"exportedContactToken"])
            return;
        strongSelf->_link = [result stringField:@"url"];
        strongSelf->_linkExpires = [result int32Field:@"expires"];
        [strongSelf updateExpiry];
        [strongSelf renderCode];
    } error:^(__unused id error)
    {
        __strong TGPeerQRCodeController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf->_activityIndicator stopAnimating];
        strongSelf->_expiryLabel.text = TGLocalized(@"PeerQRCode.LoadFailed");
        [strongSelf.view setNeedsLayout];
    } completed:nil]];
}

- (void)updateExpiry
{
    [_expiryTimer invalidate];
    _expiryTimer = nil;
    if (_linkExpires <= 0)
    {
        _expiryLabel.text = nil;
        return;
    }
    _expiryLabel.text = [NSString stringWithFormat:TGLocalized(@"PeerQRCode.ContactLinkExpires"), [TGDateUtils stringForShortTime:_linkExpires]];
    NSTimeInterval delay = (NSTimeInterval)_linkExpires - [[TGTelegramNetworking instance] approximateRemoteTime];
    _expiryTimer = [NSTimer scheduledTimerWithTimeInterval:MAX(1.0, delay) target:self selector:@selector(linkExpired) userInfo:nil repeats:false];
    [self.view setNeedsLayout];
}

- (void)linkExpired
{
    _expiryTimer = nil;
    _link = nil;
    _codeView.image = nil;
    [self requestContactLink];
}

- (UIImage *)shareImage
{
    CGSize size = _contentView.bounds.size;
    UIGraphicsBeginImageContextWithOptions(size, true, 0.0f);
    [_contentView.layer renderInContext:UIGraphicsGetCurrentContext()];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)sharePressed
{
    if (_link.length == 0)
        return;
    UIImage *image = [self shareImage];
    NSString *link = _link;
    if (image != nil && OGPlatformPresentActivityItems(self, @[image], _shareButton, _shareButton.bounds, nil, UIPopoverArrowDirectionAny, nil))
        return;
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"PeerQRCode.SaveImage") action:@"save"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"PeerQRCode.CopyLink") action:@"copy"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"save"] && image != nil)
        {
            UIImageWriteToSavedPhotosAlbum(image, nil, NULL, NULL);
            [[[TGProgressWindow alloc] init] dismissWithSuccess];
        }
        else if ([action isEqualToString:@"copy"])
        {
            [[UIPasteboard generalPasteboard] setString:link];
            [[[TGProgressWindow alloc] init] dismissWithSuccess];
        }
    } target:self] showInView:self.view];
}

@end
