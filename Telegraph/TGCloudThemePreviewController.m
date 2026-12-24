#import "TGCloudThemePreviewController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGWallpaperInfo.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGNavigationController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGAppDelegate.h"
#import "TGCustomAlertView.h"
#import "TGPresentation.h"
#import "TGPresentationPallete.h"
#import "TGCloudTheme.h"
#import "TGCloudThemePreviewPageView.h"

@interface TGCloudThemePageIndicator : UIView

@property (nonatomic) NSUInteger currentPage;
@property (nonatomic, strong) UIColor *activeColor;
@property (nonatomic, strong) UIColor *inactiveColor;

@end

@implementation TGCloudThemePageIndicator

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.opaque = false;
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)setCurrentPage:(NSUInteger)currentPage
{
    if (_currentPage == currentPage)
        return;
    _currentPage = currentPage;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)__unused rect
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    const CGFloat diameter = 7.0f;
    const CGFloat spacing = 9.0f;
    CGFloat x = CGFloor((self.bounds.size.width - diameter * 2.0f - spacing) / 2.0f);
    CGFloat y = CGFloor((self.bounds.size.height - diameter) / 2.0f);
    for (NSUInteger i = 0; i < 2; i++)
    {
        CGContextSetFillColorWithColor(context, (i == _currentPage ? _activeColor : _inactiveColor).CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(x + (diameter + spacing) * (CGFloat)i, y, diameter, diameter));
    }
}

@end

@interface TGCloudThemePreviewView : UIView <UIScrollViewDelegate>
{
    UIScrollView *_scrollView;
    NSArray *_pageViews;
    UIView *_panelView;
    UIView *_panelSeparatorView;
    UIView *_buttonSeparatorView;
    TGCloudThemePageIndicator *_pageIndicator;
    UIButton *_cancelButton;
    UIButton *_applyButton;
}

@property (nonatomic) UIEdgeInsets insets;
@property (nonatomic, copy) void (^cancelPressed)(void);
@property (nonatomic, copy) void (^applyPressed)(void);

- (instancetype)initWithFrame:(CGRect)frame theme:(TGCloudTheme *)theme presentation:(TGPresentation *)presentation;

@end

@implementation TGCloudThemePreviewView

- (instancetype)initWithFrame:(CGRect)frame theme:(TGCloudTheme *)theme presentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        TGPresentationPallete *pallete = presentation.pallete;
        self.backgroundColor = pallete.collectionMenuBackgroundColor;

        _scrollView = [[UIScrollView alloc] init];
        _scrollView.pagingEnabled = true;
        _scrollView.showsHorizontalScrollIndicator = false;
        _scrollView.showsVerticalScrollIndicator = false;
        _scrollView.alwaysBounceVertical = false;
        _scrollView.scrollsToTop = false;
        _scrollView.delegate = self;
        [self addSubview:_scrollView];

        TGPresentationPallete *themePallete = [theme previewPallete];
        UIImage *wallpaperImage = [[theme wallpaperInfo] image];
        _pageViews = @[
            [[TGCloudThemePreviewPageView alloc] initWithPage:TGCloudThemePreviewPageChatList pallete:themePallete wallpaperImage:nil],
            [[TGCloudThemePreviewPageView alloc] initWithPage:TGCloudThemePreviewPageChat pallete:themePallete wallpaperImage:wallpaperImage]
        ];
        for (UIView *pageView in _pageViews)
            [_scrollView addSubview:pageView];

        _panelView = [[UIView alloc] init];
        _panelView.backgroundColor = pallete.barBackgroundColor;
        [self addSubview:_panelView];

        _panelSeparatorView = [[UIView alloc] init];
        _panelSeparatorView.backgroundColor = pallete.barSeparatorColor;
        [_panelView addSubview:_panelSeparatorView];

        _pageIndicator = [[TGCloudThemePageIndicator alloc] init];
        _pageIndicator.activeColor = pallete.accentColor;
        _pageIndicator.inactiveColor = [pallete.secondaryTextColor colorWithAlphaComponent:0.4f];
        [_panelView addSubview:_pageIndicator];

        _cancelButton = [self buttonWithTitle:TGLocalized(@"Common.Cancel") font:TGSystemFontOfSize(17.0f) color:pallete.accentColor action:@selector(cancelButtonPressed)];
        _applyButton = [self buttonWithTitle:TGLocalized(@"OnegramTheme.Apply") font:TGBoldSystemFontOfSize(17.0f) color:pallete.accentColor action:@selector(applyButtonPressed)];

        _buttonSeparatorView = [[UIView alloc] init];
        _buttonSeparatorView.backgroundColor = pallete.barSeparatorColor;
        [_panelView addSubview:_buttonSeparatorView];
    }
    return self;
}

- (UIButton *)buttonWithTitle:(NSString *)title font:(UIFont *)font color:(UIColor *)color action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:color forState:UIControlStateNormal];
    [button setTitleColor:[color colorWithAlphaComponent:0.4f] forState:UIControlStateHighlighted];
    button.titleLabel.font = font;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [_panelView addSubview:button];
    return button;
}

- (void)setInsets:(UIEdgeInsets)insets
{
    _insets = insets;
    [self setNeedsLayout];
}

- (void)cancelButtonPressed
{
    if (_cancelPressed)
        _cancelPressed();
}

- (void)applyButtonPressed
{
    if (_applyPressed)
        _applyPressed();
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    const CGFloat indicatorHeight = 22.0f;
    const CGFloat buttonsHeight = 48.0f;
    CGFloat panelHeight = indicatorHeight + buttonsHeight + _insets.bottom;
    _panelView.frame = CGRectMake(0.0f, size.height - panelHeight, size.width, panelHeight);
    _panelSeparatorView.frame = CGRectMake(0.0f, 0.0f, size.width, TGScreenPixel);
    _pageIndicator.frame = CGRectMake(0.0f, 4.0f, size.width, indicatorHeight - 4.0f);
    CGFloat half = CGFloor(size.width / 2.0f);
    _cancelButton.frame = CGRectMake(0.0f, indicatorHeight, half, buttonsHeight);
    _applyButton.frame = CGRectMake(half, indicatorHeight, size.width - half, buttonsHeight);
    _buttonSeparatorView.frame = CGRectMake(half, indicatorHeight + 10.0f, TGScreenPixel, buttonsHeight - 20.0f);

    CGFloat pageHeight = MAX(0.0f, size.height - panelHeight - _insets.top);
    NSUInteger currentPage = _pageIndicator.currentPage;
    _scrollView.frame = CGRectMake(0.0f, _insets.top, size.width, pageHeight);
    _scrollView.contentSize = CGSizeMake(size.width * (CGFloat)_pageViews.count, pageHeight);
    for (NSUInteger i = 0; i < _pageViews.count; i++)
    {
        UIView *pageView = _pageViews[i];
        CGRect frame = CGRectMake(size.width * (CGFloat)i, 0.0f, size.width, pageHeight);
        if (!CGRectEqualToRect(pageView.frame, frame))
        {
            pageView.frame = frame;
            [pageView setNeedsDisplay];
        }
    }
    _scrollView.contentOffset = CGPointMake(size.width * (CGFloat)currentPage, 0.0f);
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView
{
    CGFloat width = scrollView.bounds.size.width;
    if (width <= 0.0f)
        return;
    NSInteger page = (NSInteger)floor(scrollView.contentOffset.x / width + 0.5f);
    _pageIndicator.currentPage = (NSUInteger)MAX(0, MIN((NSInteger)_pageViews.count - 1, page));
}

@end

@interface TGCloudThemePreviewController ()
{
    TGCloudTheme *_theme;
    TGCloudThemePreviewView *_previewView;
}

@end

@implementation TGCloudThemePreviewController

- (instancetype)initWithTheme:(TGCloudTheme *)theme
{
    self = [super init];
    if (self != nil)
    {
        _theme = theme;
        self.title = theme.title.length != 0 ? theme.title : TGLocalized(@"OnegramTheme.Preview");
    }
    return self;
}

- (void)loadView
{
    [super loadView];
    self.view.backgroundColor = [TGPresentation current].pallete.collectionMenuBackgroundColor;
    _previewView = [[TGCloudThemePreviewView alloc] initWithFrame:self.view.bounds theme:_theme presentation:[TGPresentation current]];
    _previewView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    __weak TGCloudThemePreviewController *weakSelf = self;
    _previewView.cancelPressed = ^
    {
        __strong TGCloudThemePreviewController *strongSelf = weakSelf;
        [strongSelf.presentingViewController dismissViewControllerAnimated:true completion:nil];
    };
    _previewView.applyPressed = ^
    {
        __strong TGCloudThemePreviewController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGCloudTheme *theme = strongSelf->_theme;
        [strongSelf.presentingViewController dismissViewControllerAnimated:true completion:^
        {
            [TGAppDelegateInstance rebuildInterfaceApplyingChange:^
            {
                [theme install];
            }];
        }];
    };
    [self.view addSubview:_previewView];

    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    _previewView.insets = UIEdgeInsetsMake(self.controllerInset.top, 0.0f, self.controllerSafeAreaInset.bottom, 0.0f);
}

+ (void)presentTheme:(TGCloudTheme *)theme
{
    UIViewController *parentController = TGAppDelegateInstance.rootController;
    while (parentController.presentedViewController != nil)
        parentController = parentController.presentedViewController;
    [parentController.view endEditing:true];

    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[[[TGCloudThemePreviewController alloc] initWithTheme:theme]]];
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad)
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [parentController presentViewController:navigationController animated:true completion:nil];
}

+ (void)presentThemeWithSignal:(SSignal *)signal
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];
    [[[signal deliverOn:[SQueue mainQueue]] onDispose:^
    {
        TGDispatchOnMainThread(^
        {
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(TGCloudTheme *theme)
    {
        [self presentTheme:theme];
    } error:^(id error)
    {
        bool unsupported = [error isKindOfClass:[NSNumber class]] && [error intValue] == TGCloudThemeErrorUnsupported;
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(unsupported ? @"OnegramTheme.Unsupported" : @"OnegramTheme.LoadFailed") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil];
}

@end
