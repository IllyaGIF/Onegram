#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <UIKit/UIKit.h>

@interface OGPluginWebAuthController : UIViewController <UIWebViewDelegate>

@property (nonatomic, strong) UIWebView *browser;
@property (nonatomic, strong) NSURL *initialURL;
@property (nonatomic, copy) NSString *callbackPrefix;
@property (nonatomic, copy) NSString *service;
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) void (^completion)(NSString *, NSString *);
@property (nonatomic) BOOL completed;

- (void)finish:(NSString *)value error:(NSString *)error;

@end

static OGPluginWebAuthController *OGPluginActiveWebAuth;

@implementation OGPluginWebAuthController

- (void)loadView
{
    UIView *container = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    container.backgroundColor = [UIColor whiteColor];
    self.view = container;
    self.browser = [[UIWebView alloc] initWithFrame:container.bounds];
    self.browser.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.browser.scalesPageToFit = YES;
    self.browser.delegate = self;
    [container addSubview:self.browser];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = self.service.length ? self.service : @"Sign in";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    if (self.service.length)
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Connect" style:UIBarButtonItemStyleDone target:self action:@selector(connect)];
    [self.browser loadRequest:[NSURLRequest requestWithURL:self.initialURL cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30.0]];
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    if (self.parentViewController == nil && self.presentingViewController == nil && !self.completed)
        [self finish:nil error:@"cancelled"];
}

- (void)cancel
{
    [self finish:nil error:@"cancelled"];
}

- (NSString *)cookie
{
    NSString *name = [self.service isEqualToString:@"spotify"] ? @"sp_dc" : @"oauth_token";
    NSArray *hosts = [self.service isEqualToString:@"spotify"] ?
        @[@"https://open.spotify.com/"] :
        @[@"https://soundcloud.com/", @"https://www.soundcloud.com/", @"https://secure.soundcloud.com/", @"https://m.soundcloud.com/"];
    NSHTTPCookieStorage *storage = [NSHTTPCookieStorage sharedHTTPCookieStorage];
    for (NSString *host in hosts)
    {
        for (NSHTTPCookie *cookie in [storage cookiesForURL:[NSURL URLWithString:host]])
        {
            if ([cookie.name isEqualToString:name] && cookie.value.length > 0 && cookie.value.length <= 8192)
                return cookie.value;
        }
    }
    return nil;
}

- (void)connect
{
    NSString *cookie = [self cookie];
    if (cookie.length)
        [self finish:cookie error:nil];
    else
    {
        UIAlertView *alert = [[UIAlertView alloc] initWithTitle:@"Sign in" message:@"The service has not created a valid session yet." delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil];
        [alert show];
    }
}

- (BOOL)matches:(NSString *)value
{
    if (!self.callbackPrefix.length || ![value hasPrefix:self.callbackPrefix])
        return NO;
    NSURL *candidate = [NSURL URLWithString:value];
    NSURL *expected = [NSURL URLWithString:self.callbackPrefix];
    return [[candidate.scheme lowercaseString] isEqualToString:[expected.scheme lowercaseString]] &&
           [[candidate.host lowercaseString] isEqualToString:[expected.host lowercaseString]] &&
           (candidate.port == nil ? expected.port == nil : [candidate.port isEqualToNumber:expected.port]);
}

- (BOOL)webView:(UIWebView *)__unused webView shouldStartLoadWithRequest:(NSURLRequest *)request navigationType:(UIWebViewNavigationType)__unused navigationType
{
    NSString *url = request.URL.absoluteString;
    if ([self matches:url])
    {
        [self finish:url error:nil];
        return NO;
    }
    return YES;
}

- (void)webViewDidFinishLoad:(UIWebView *)webView
{
    NSString *url = [webView stringByEvaluatingJavaScriptFromString:@"window.location.href"];
    if ([self matches:url])
        [self finish:url error:nil];
}

- (void)finish:(NSString *)value error:(NSString *)error
{
    if (self.completed)
        return;
    self.completed = YES;
    self.browser.delegate = nil;
    [self.browser stopLoading];
    void (^completion)(NSString *, NSString *) = self.completion;
    self.completion = nil;
    if (OGPluginActiveWebAuth == self)
        OGPluginActiveWebAuth = nil;
    [self.navigationController dismissModalViewControllerAnimated:YES];
    if (completion != nil)
        completion(value, error);
}

- (void)dealloc
{
    self.browser.delegate = nil;
}

@end

@interface OGPluginWebAuth : NSObject

+ (void)openURL:(NSString *)url callbackPrefix:(NSString *)prefix identifier:(NSString *)identifier completion:(void (^)(NSString *, NSString *))completion;
+ (void)openCookieService:(NSString *)service identifier:(NSString *)identifier completion:(void (^)(NSString *, NSString *))completion;
+ (void)cancelIdentifier:(NSString *)identifier;
+ (void)openURL:(NSString *)url callbackPrefix:(NSString *)prefix identifier:(NSString *)identifier service:(NSString *)service completion:(void (^)(NSString *, NSString *))completion;

@end

@implementation OGPluginWebAuth

+ (UIViewController *)presenter
{
    UIWindow *window = [UIApplication sharedApplication].keyWindow;
    UIViewController *controller = window.rootViewController;
    while (controller.presentedViewController != nil)
        controller = controller.presentedViewController;
    return controller;
}

+ (void)openURL:(NSString *)url callbackPrefix:(NSString *)prefix identifier:(NSString *)identifier completion:(void (^)(NSString *, NSString *))completion
{
    [self openURL:url callbackPrefix:prefix identifier:identifier service:nil completion:completion];
}

+ (void)openURL:(NSString *)url callbackPrefix:(NSString *)prefix identifier:(NSString *)identifier service:(NSString *)service completion:(void (^)(NSString *, NSString *))completion
{
    if (OGPluginActiveWebAuth != nil)
    {
        completion(nil, @"busy");
        return;
    }
    NSURL *target = [NSURL URLWithString:url];
    NSURL *callback = [NSURL URLWithString:prefix];
    if (![[target.scheme lowercaseString] isEqualToString:@"https"] || callback.scheme.length == 0 || callback.host.length == 0)
    {
        completion(nil, @"invalid_url");
        return;
    }
    UIViewController *presenter = [self presenter];
    if (presenter == nil)
    {
        completion(nil, @"no_window");
        return;
    }
    OGPluginWebAuthController *page = [[OGPluginWebAuthController alloc] init];
    page.initialURL = target;
    page.callbackPrefix = prefix;
    page.service = service;
    page.identifier = identifier;
    page.completion = completion;
    OGPluginActiveWebAuth = page;
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:page];
    [presenter presentModalViewController:navigation animated:YES];
}

+ (void)openCookieService:(NSString *)service identifier:(NSString *)identifier completion:(void (^)(NSString *, NSString *))completion
{
    NSString *url = [service isEqualToString:@"spotify"] ? @"https://open.spotify.com/" :
                    [service isEqualToString:@"soundcloud"] ? @"https://soundcloud.com/signin" : nil;
    if (url == nil)
    {
        completion(nil, @"invalid_service");
        return;
    }
    [self openURL:url callbackPrefix:@"https://onegram.invalid/oauth-complete" identifier:identifier service:service completion:completion];
}

+ (void)cancelIdentifier:(NSString *)identifier
{
    OGPluginWebAuthController *page = OGPluginActiveWebAuth;
    if (page != nil && [page.identifier isEqualToString:identifier])
        [page finish:nil error:@"cancelled"];
}

@end

#endif
