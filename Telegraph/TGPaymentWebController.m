#import "TGPaymentWebController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/WebKit/WebKit.h"

#import "TGCustomAlertView.h"

@interface TGWeakPaymentScriptMessageHandler : NSObject <WKScriptMessageHandler> {
    void (^_block)(WKScriptMessage *);
}

@end

@implementation TGWeakPaymentScriptMessageHandler

- (instancetype)initWithBlock:(void (^)(WKScriptMessage *))block {
    self = [super init];
    if (self != nil) {
        _block = [block copy];
    }
    return self;
}

- (void)userContentController:(WKUserContentController *)__unused userContentController didReceiveScriptMessage:(WKScriptMessage *)message {
    if (_block) {
        _block(message);
    }
}

@end


static NSString *const TGPaymentWebEventScheme = @"tgpaymentevent";

@interface TGPaymentWebController () <WKNavigationDelegate, UIWebViewDelegate> {
    NSURL *_url;
    UIView *_webView;
    bool _confirmation;
    bool _canSave;
    bool _allowSaving;
}

@end

@implementation TGPaymentWebController

- (instancetype)initWithUrl:(NSString *)url confirmation:(bool)confirmation canSave:(bool)canSave allowSaving:(bool)allowSaving {
    self = [super init];
    if (self != nil) {
        _url = [NSURL URLWithString:url];
        _confirmation = confirmation;
        
        _canSave = canSave && allowSaving;
        _allowSaving = allowSaving;
        
        if (_confirmation) {
            self.title = TGLocalized(@"Checkout.WebConfirmation.Title");
        } else {
            self.title = TGLocalized(@"Checkout.NewCard.Title");
        }
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)];
    }
    return self;
}

- (void)dealloc {
    if ([_webView isKindOfClass:[UIWebView class]]) {
        ((UIWebView *)_webView).delegate = nil;
    }
}

- (void)cancelPressed {
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    
    if ([self isViewLoaded])
        _webView.frame = CGRectMake(0.0f, self.controllerInset.top, self.view.frame.size.width, self.view.bounds.size.height - self.controllerInset.top);
}

- (void)loadView {
    [super loadView];
    
    if (iosMajorVersion() >= 8) {
        WKWebViewConfiguration *configuration = [[WKWebViewConfiguration alloc] init];
        
        WKUserContentController *userController = [[WKUserContentController alloc] init];
        NSString *js = @"var TelegramWebviewProxyProto = function() {}; \
        TelegramWebviewProxyProto.prototype.postEvent = function(eventName, eventData) { \
        window.webkit.messageHandlers.performAction.postMessage({'eventName': eventName, 'eventData': eventData}); \
        };\
        var TelegramWebviewProxy = new TelegramWebviewProxyProto();";
        
        WKUserScript *userScript = [[WKUserScript alloc] initWithSource:js injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:false];
        [userController addUserScript:userScript];
        __weak TGPaymentWebController *weakSelf = self;
        [userController addScriptMessageHandler:[[TGWeakPaymentScriptMessageHandler alloc] initWithBlock:^(WKScriptMessage *message){
            __strong TGPaymentWebController *strongSelf = weakSelf;
            if (strongSelf != nil) {
                [strongSelf userContentControllerDidReceiveScriptMessage:message];
            }
        }] name:@"performAction"];
        
        configuration.userContentController = userController;
        
        WKWebView *webView = [[WKWebView alloc] initWithFrame:self.view.bounds configuration:configuration];
        [self.view addSubview:webView];
        webView.scrollView.alwaysBounceVertical = false;
        webView.scrollView.alwaysBounceHorizontal = false;
        webView.navigationDelegate = self;
        _webView = webView;
        if ([[_url.absoluteString lowercaseString] hasPrefix:@"http://"] || [[_url.absoluteString lowercaseString] hasPrefix:@"https://"]) {
            [webView loadRequest:[NSURLRequest requestWithURL:_url]];
        }
    } else {
        UIWebView *webView = [[UIWebView alloc] init];
        [self.view addSubview:webView];
        UIScrollView *scrollView = TGUIWebViewScrollView(webView);
        scrollView.alwaysBounceVertical = false;
        scrollView.alwaysBounceHorizontal = false;
        webView.delegate = self;
        _webView = webView;
        if ([[_url.absoluteString lowercaseString] hasPrefix:@"http://"] || [[_url.absoluteString lowercaseString] hasPrefix:@"https://"]) {
            [webView loadRequest:[NSURLRequest requestWithURL:_url]];
        }
    }
    
    if (![self _updateControllerInset:false])
        [self controllerInsetUpdated:UIEdgeInsetsZero];
}

- (void)userContentControllerDidReceiveScriptMessage:(WKScriptMessage *)message {
    if ([message.body respondsToSelector:@selector(objectForKey:)]) {
        [self handleEventWithName:[message.body objectForKey:@"eventName"] data:[message.body objectForKey:@"eventData"]];
    }
}

- (void)handleEventWithName:(NSString *)eventName data:(NSString *)eventData {
    if ([eventName isEqual:@"payment_form_submit"]) {
        if ([eventData respondsToSelector:@selector(characterAtIndex:)]) {
            __autoreleasing NSError *error = nil;
            NSDictionary *dict = [NSJSONSerialization JSONObjectWithData:[eventData dataUsingEncoding:NSUTF8StringEncoding] options:0 error:&error];
            if (dict != nil && [dict respondsToSelector:@selector(objectForKey:)] && dict[@"title"] != nil && dict[@"credentials"] != nil) {
                NSData *data = [NSJSONSerialization dataWithJSONObject:dict[@"credentials"] options:0 error:&error];
                __weak TGPaymentWebController *weakSelf = self;
                if (_canSave) {
                    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Checkout.NewCard.SaveInfoHelp") cancelButtonTitle:TGLocalized(@"Common.NotNow") okButtonTitle:TGLocalized(@"Common.Yes") completionBlock:^(bool okButtonPressed) {
                        __strong TGPaymentWebController *strongSelf = weakSelf;
                        if (strongSelf != nil) {
                            NSString *credentials = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                            if (strongSelf->_completed) {
                                strongSelf->_completed(credentials, dict[@"title"], okButtonPressed);
                            }
                        }
                    } disableKeyboardWorkaround:true];
                } else if (_allowSaving) {
                    NSString *text = TGLocalized(@"Checkout.NewCard.SaveInfoEnableHelp");
                    text = [text stringByReplacingOccurrencesOfString:@"[" withString:@""];
                    text = [text stringByReplacingOccurrencesOfString:@"]" withString:@""];
                    [TGCustomAlertView presentAlertWithTitle:nil message:text cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:^(__unused bool okButtonPressed) {
                        __strong TGPaymentWebController *strongSelf = weakSelf;
                        if (strongSelf != nil) {
                            NSString *credentials = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                            if (strongSelf->_completed) {
                                strongSelf->_completed(credentials, dict[@"title"], false);
                            }
                        }
                    } disableKeyboardWorkaround:true];
                } else {
                    NSString *credentials = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                    if (_completed) {
                        _completed(credentials, dict[@"title"], false);
                    }
                }
            }
        }
    }
}

- (void)webView:(WKWebView *)__unused webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSString *host = navigationAction.request.URL.host;
    if ([host isEqualToString:@"t.me"] || [host isEqualToString:@"telegram.me"]) {
        decisionHandler(WKNavigationActionPolicyCancel);
        if (_completedConfirmation) {
            _completedConfirmation();
        }
        return;
    }
    decisionHandler(WKNavigationActionPolicyAllow);
}

- (void)webViewDidFinishLoad:(UIWebView *)webView {
    [webView stringByEvaluatingJavaScriptFromString:[[NSString alloc] initWithFormat:@"if (!window.TelegramWebviewProxy) { window.TelegramWebviewProxy = { postEvent: function(eventName, eventData) { this.eventName = eventName; this.eventData = eventData; var frame = document.createElement('iframe'); frame.style.display = 'none'; frame.src = '%@://event'; document.documentElement.appendChild(frame); setTimeout(function() { document.documentElement.removeChild(frame); }, 0); } }; }", TGPaymentWebEventScheme]];
}

- (BOOL)webView:(UIWebView *)webView shouldStartLoadWithRequest:(NSURLRequest *)request navigationType:(UIWebViewNavigationType)__unused navigationType {
    NSURL *url = request.URL;
    if ([url.scheme isEqualToString:TGPaymentWebEventScheme]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *eventName = [webView stringByEvaluatingJavaScriptFromString:@"window.TelegramWebviewProxy.eventName"];
            NSString *eventData = [webView stringByEvaluatingJavaScriptFromString:@"window.TelegramWebviewProxy.eventData"];
            [self handleEventWithName:eventName data:eventData];
        });
        return false;
    }
    if ([url.host isEqualToString:@"t.me"] || [url.host isEqualToString:@"telegram.me"]) {
        if (_completedConfirmation) {
            _completedConfirmation();
        }
        return false;
    }
    return true;
}

@end
