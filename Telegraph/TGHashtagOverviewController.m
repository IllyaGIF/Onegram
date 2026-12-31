#import "TGHashtagOverviewController.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"

#import "TGInterfaceManager.h"
#import "TGModernConversationController.h"
#import "TGHashtagSearchController.h"
#import "TGPostSearchController.h"

#import "TGPresentation.h"

typedef NS_ENUM(NSInteger, TGHashtagOverviewSegment)
{
    TGHashtagOverviewSegmentCurrentChat = 0,
    TGHashtagOverviewSegmentAllChats = 1,
    TGHashtagOverviewSegmentPublicPosts = 2
};

@interface TGHashtagOverviewController () <UINavigationControllerDelegate>
{
    TGModernConversationController *_conversationController;
    TGHashtagSearchController *_searchController;
    TGPostSearchController *_postSearchController;
        
    UIView *_navbarExtensionClipView;
    UIView *_navbarExtensionView;
    UIView *_stripeView;
    UISegmentedControl *_segmentedControl;
    UILabel *_titleLabel;
    
    NSArray *_chatControllers;
    NSArray *_postControllers;
    NSInteger _displayedSegment;
}
@end

@implementation TGHashtagOverviewController

- (instancetype)initWithQuery:(NSString *)query peerId:(int64_t)peerId
{
    self = [super initWithNavigationBarClass:[TGNavigationBar class] toolbarClass:nil];
    if (self != nil)
    {
        self.forceAdditionalNavigationBarHeight = true;
        self.currentAdditionalNavigationBarHeight = 38 + TGScreenPixel;
        self.delegate = self;
        
        [self setNavigationBarPallete:TGPresentation.current.navigationBarPallete];
        
        [self setQuery:query peerId:peerId];
    }
    return self;
}

- (void)setQuery:(NSString *)query peerId:(int64_t)peerId
{
    _query = query;
    _titleLabel.text = _query;
    [self _layoutTitleLabel];
    
    _conversationController = [[TGInterfaceManager instance] configuredConversationControlerWithId:peerId performActions:nil preview:false];
    if (_conversationController == nil) {
        [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
        return;
    }
    [self setViewControllers:@[_conversationController]];
    
    __weak TGHashtagOverviewController *weakSelf = self;
    _searchController = [[TGHashtagSearchController alloc] initWithQuery:query peerId:0 accessHash:0];
    _searchController.presentation = _conversationController.presentation;
    _searchController.customResultBlockPeerId = peerId;
    _searchController.customResultBlock = ^(int32_t messageId)
    {
        __strong TGHashtagOverviewController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            strongSelf->_segmentedControl.selectedSegmentIndex = 0;
            [strongSelf segmentedControlChanged];
            
            [strongSelf->_conversationController scrollToMessage:messageId peerId:0 sourceMessageId:0 animated:true];
        }
    };
    
    _postSearchController = [[TGPostSearchController alloc] initWithHashtag:query];
    _postSearchController.presentation = _conversationController.presentation;
    
    _chatControllers = nil;
    _postControllers = nil;
    _displayedSegment = TGHashtagOverviewSegmentCurrentChat;
    
    _segmentedControl.selectedSegmentIndex = 0;
    [_segmentedControl setTitle:TGLocalized(@"HashtagSearch.PublicPosts") forSegmentAtIndex:TGHashtagOverviewSegmentPublicPosts];
    
    [self updateNavigationItem];
    [self updateSegmentItems];
    
    [_conversationController setExclusiveSearchQuery:_query];
    [_conversationController setLeftBarButtonItem:nil];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    
    [self createNavigationBarExtension];
    [_conversationController setExclusiveSearchQuery:_query];
    [_conversationController setLeftBarButtonItem:nil];
    
    [self updateNavigationItem];
}

- (void)_layoutTitleLabel
{
    [_titleLabel sizeToFit];
    
    bool landscape = self.view.frame.size.width > self.view.frame.size.height;
    _titleLabel.frame = CGRectMake((_navbarExtensionView.frame.size.width - _titleLabel.frame.size.width) / 2.0f, landscape ? -15.0f : -20.0f, _titleLabel.frame.size.width, _titleLabel.frame.size.height);
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    
    if (_navbarExtensionClipView != nil)
    {
        TGNavigationBar *navigationBar = (TGNavigationBar *)self.navigationBar;
        [navigationBar insertSubview:_navbarExtensionClipView atIndex:1];
        
        if (navigationBar == nil || navigationBar.frame.origin.y < 0)
            return;
        
        CGRect frame = _navbarExtensionClipView.frame;
        frame.origin.y = navigationBar.frame.size.height - 12.0f;
        _navbarExtensionClipView.frame = frame;
        
        UIEdgeInsets safeAreaInset = [TGViewController safeAreaInsetForOrientation:self.interfaceOrientation];
        _segmentedControl.frame = CGRectMake(12.0f + safeAreaInset.left, 0.0f, _navbarExtensionView.frame.size.width - 24.0f - safeAreaInset.left - safeAreaInset.right, 29.0f);
        
        [self _layoutTitleLabel];
    }
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _conversationController.presentation = presentation;
    _searchController.presentation = presentation;
    _postSearchController.presentation = presentation;
    
    [self setNavigationBarExtensionPresentation:presentation];
}

- (void)setNavigationBarExtensionPresentation:(TGPresentation *)presentation
{
    static UIImage *maskImage = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(10.0f, 10.0f), false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        
        UIColor *whiteColor = TGIsPad() ? [UIColor whiteColor] : presentation.pallete.navigationPanelBackgroundColor;
        
        CGColorRef colors[3] = {
            CGColorRetain(whiteColor.CGColor),
            CGColorRetain(whiteColor.CGColor),
            CGColorRetain([whiteColor colorWithAlphaComponent:0.0f].CGColor)
        };
        
        CFArrayRef colorsArray = CFArrayCreate(kCFAllocatorDefault, (const void **)&colors, 3, NULL);
        CGFloat locations[3] = {0.0f, 0.45f, 1.0f};
        
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColors(colorSpace, colorsArray, (CGFloat const *)&locations);
        
        CFRelease(colorsArray);
        CFRelease(colors[0]);
        CFRelease(colors[1]);
        CFRelease(colors[2]);
        
        CGColorSpaceRelease(colorSpace);
        
        if (context != NULL)
        {
            CGContextDrawLinearGradient(context, gradient, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, 10.0f), 0);
        }

        
        CFRelease(gradient);
        
        maskImage = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    
    _navbarExtensionView.backgroundColor = presentation.pallete.navigationPanelBackgroundColor;
    _titleLabel.textColor = presentation.pallete.navigationTitleColor;
    
    OGPlatformSetSegmentedControlBackgroundImage(_segmentedControl, presentation.images.segmentedControlBackgroundImage, UIControlStateNormal, UIBarMetricsDefault);
    OGPlatformSetSegmentedControlBackgroundImage(_segmentedControl, presentation.images.segmentedControlSelectedImage, UIControlStateSelected, UIBarMetricsDefault);
    OGPlatformSetSegmentedControlBackgroundImage(_segmentedControl, presentation.images.segmentedControlSelectedImage, UIControlStateSelected | UIControlStateHighlighted, UIBarMetricsDefault);
    OGPlatformSetSegmentedControlBackgroundImage(_segmentedControl, presentation.images.segmentedControlHighlightedImage, UIControlStateHighlighted, UIBarMetricsDefault);
    OGPlatformSetSegmentedControlDividerImage(_segmentedControl, presentation.images.segmentedControlDividerImage, UIControlStateNormal, UIControlStateNormal, UIBarMetricsDefault);
    
    OGPlatformSetSegmentedControlTitleTextAttributes(_segmentedControl, OGPlatformSegmentedControlTitleTextAttributes(presentation.pallete.navigationButtonColor, [UIColor clearColor], TGSystemFontOfSize(13)), UIControlStateNormal);
    OGPlatformSetSegmentedControlTitleTextAttributes(_segmentedControl, OGPlatformSegmentedControlTitleTextAttributes(presentation.pallete.accentContrastColor, [UIColor clearColor], TGSystemFontOfSize(13)), UIControlStateSelected);
    
    _stripeView.backgroundColor = presentation.pallete.barSeparatorColor;
}

- (void)createNavigationBarExtension
{
    if (iosMajorVersion() < 7 || _navbarExtensionClipView != nil)
        return;
    
    TGPresentation *presentation = TGPresentation.current;
    TGNavigationBar *navigationBar = (TGNavigationBar *)self.navigationBar;
    
    _navbarExtensionClipView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, navigationBar.frame.size.height - 12.0f, navigationBar.frame.size.width, 51.0f)];
    _navbarExtensionClipView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [navigationBar insertSubview:_navbarExtensionClipView atIndex:1];
    
    navigationBar.additionalView = _navbarExtensionClipView;
    
    _navbarExtensionView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 11.0f, navigationBar.frame.size.width, 40.0f)];
    _navbarExtensionView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_navbarExtensionClipView addSubview:_navbarExtensionView];
    
    _titleLabel = [[UILabel alloc] init];
    _titleLabel.backgroundColor = [UIColor clearColor];
    _titleLabel.font = TGMediumSystemFontOfSize(17.0f);
    _titleLabel.text = _query;
    [_titleLabel sizeToFit];
    [_navbarExtensionClipView addSubview:_titleLabel];
    
    NSString *title = [_conversationController.companion title] ?: @"";
    NSArray *items = @[title, TGLocalized(@"HashtagSearch.AllChats"), TGLocalized(@"HashtagSearch.PublicPosts")];
    _segmentedControl = [[UISegmentedControl alloc] initWithItems:items];
    
    _segmentedControl.frame = CGRectMake(12.0f, 0.0f, _navbarExtensionView.frame.size.width - 24.0f, 29.0f);
    _segmentedControl.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin;
    
    [_segmentedControl setSelectedSegmentIndex:0];
    [_segmentedControl addTarget:self action:@selector(segmentedControlChanged) forControlEvents:UIControlEventValueChanged];
    
    _stripeView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, _navbarExtensionView.frame.size.height - TGScreenPixel, _navbarExtensionView.frame.size.width, TGScreenPixel)];
    _stripeView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_navbarExtensionView addSubview:_stripeView];
    
    [_navbarExtensionView addSubview:_segmentedControl];
    
    [self _layoutTitleLabel];
    
    _segmentedControl.selectedSegmentIndex = 0;
    
    navigationBar.musicPlayerOffset = 39.0f;
    
    [self setNavigationBarExtensionPresentation:presentation];
}

- (void)segmentedControlChanged
{
    NSInteger selectedSegment = _segmentedControl.selectedSegmentIndex;
    if (selectedSegment == _displayedSegment)
        return;
    
    if (_displayedSegment == TGHashtagOverviewSegmentAllChats)
        _chatControllers = self.viewControllers;
    else if (_displayedSegment == TGHashtagOverviewSegmentPublicPosts)
        _postControllers = self.viewControllers;
    _displayedSegment = selectedSegment;
    
    NSArray *controllers = @[_conversationController];
    if (selectedSegment == TGHashtagOverviewSegmentAllChats)
        controllers = _chatControllers ?: @[_searchController];
    else if (selectedSegment == TGHashtagOverviewSegmentPublicPosts)
        controllers = _postControllers ?: @[_postSearchController];
    [self setViewControllers:controllers];
    [self updateNavigationItem];
}

- (void)navigationController:(UINavigationController *)__unused navigationController willShowViewController:(UIViewController *)__unused viewController animated:(BOOL)__unused animated
{
    [self updateNavigationItem];
}

- (void)updateNavigationItem
{
    for (TGViewController *controller in self.viewControllers)
    {
        UIBarButtonItem *backItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Back") style:UIBarButtonItemStylePlain target:self action:@selector(backPressed)];
        UIBarButtonItem *rightItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)];
        
        if ([controller isKindOfClass:[TGViewController class]])
        {
            [controller setTitleView:nil];
            [controller setTitleText:@" "];
            controller.navigationItem.backBarButtonItem = backItem;
            [controller setRightBarButtonItem:rightItem];
        }
        else
        {
            controller.navigationItem.backBarButtonItem = backItem;
            controller.navigationItem.rightBarButtonItem = rightItem;
            controller.navigationItem.title = @" ";
        }
    }
    
    [self updateNavigationBarExtension];
}

- (void)updateNavigationBarExtension
{
    TGNavigationBar *navigationBar = (TGNavigationBar *)self.navigationBar;
    if ((_segmentedControl.selectedSegmentIndex == 0 && self.viewControllers.count > 1) || (_segmentedControl.selectedSegmentIndex > 0 && self.viewControllers.count > 2))
    {
        navigationBar.additionalView = nil;
        [UIView animateWithDuration:0.3 delay:0.0 options:7 << 16 animations:^{
            _navbarExtensionView.alpha = 0.0f;
            _navbarExtensionView.transform = CGAffineTransformMakeTranslation(0.0f, -_navbarExtensionView.frame.size.height + 1.0f);
            navigationBar.musicPlayerOffset = 0.0f;
            self.currentAdditionalNavigationBarHeight = 0.0f;
            [self updatePlayerOnControllers];
        } completion:^(__unused BOOL finished)
        {
            _stripeView.alpha = 0.0f;
        }];
    }
    else
    {
        navigationBar.additionalView = _navbarExtensionClipView;
        
        _stripeView.alpha = 1.0f;
        [UIView animateWithDuration:0.3 delay:0.0 options:7 << 16 animations:^{
            _navbarExtensionView.alpha = 1.0f;
            _navbarExtensionView.transform = CGAffineTransformIdentity;
            navigationBar.musicPlayerOffset = 39.0f;
            self.currentAdditionalNavigationBarHeight = 38.0f + TGScreenPixel;
            [self updatePlayerOnControllers];
        } completion:nil];
    }
}

- (void)backPressed
{
    [self popViewControllerAnimated:true];
}

- (void)donePressed
{
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)pushViewController:(UIViewController *)viewController animated:(BOOL)animated
{
    [super pushViewController:viewController animated:animated];
    [self updateNavigationItem];
    
    if (_segmentedControl.selectedSegmentIndex > 0 && [viewController isKindOfClass:[TGModernConversationController class]])
    {
        [self updateSegmentItems];
    }
}

- (UIViewController *)popViewControllerAnimated:(BOOL)animated
{
    UIViewController *result = [super popViewControllerAnimated:animated];
    
    if (_segmentedControl.selectedSegmentIndex > 0)
        [self updateSegmentItems];
    
    [self updateNavigationBarExtension];
    
    return result;
}

- (void)updateSegmentItems
{
    NSString *leftTitle = [_conversationController.companion title];
    NSString *openedTitle = self.viewControllers.count == 2 && [self.topViewController isKindOfClass:[TGModernConversationController class]] ? [((TGModernConversationController *)self.topViewController).companion title] : nil;
    bool changesPostsTitle = _displayedSegment == TGHashtagOverviewSegmentPublicPosts;
    NSString *title = openedTitle ?: TGLocalized(changesPostsTitle ? @"HashtagSearch.PublicPosts" : @"HashtagSearch.AllChats");
    NSInteger titleSegment = changesPostsTitle ? TGHashtagOverviewSegmentPublicPosts : TGHashtagOverviewSegmentAllChats;
    
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [_segmentedControl setTitle:leftTitle forSegmentAtIndex:0];
        [_segmentedControl setTitle:title forSegmentAtIndex:titleSegment];
    });
}

@end
