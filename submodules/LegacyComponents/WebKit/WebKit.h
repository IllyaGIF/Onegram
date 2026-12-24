#ifndef OG_COMPAT_WEBKIT_H
#define OG_COMPAT_WEBKIT_H

#import <UIKit/UIKit.h>

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 80000

@interface WKFrameInfo : NSObject
@end

@interface WKNavigation : NSObject
@end

typedef NSInteger WKNavigationActionPolicy;
enum
{
    WKNavigationActionPolicyCancel = 0,
    WKNavigationActionPolicyAllow = 1
};

@interface WKNavigationAction : NSObject
@property (nonatomic, readonly) NSURLRequest *request;
@property (nonatomic, readonly) WKFrameInfo *targetFrame;
@end

@protocol WKNavigationDelegate <NSObject>
@end

@interface WKScriptMessage : NSObject
@property (nonatomic, readonly) id body;
@end

@protocol WKScriptMessageHandler <NSObject>
- (void)userContentController:(id)userContentController didReceiveScriptMessage:(WKScriptMessage *)message;
@end

typedef NSInteger WKUserScriptInjectionTime;
enum
{
    WKUserScriptInjectionTimeAtDocumentStart = 0,
    WKUserScriptInjectionTimeAtDocumentEnd = 1
};

@interface WKUserScript : NSObject
- (instancetype)initWithSource:(NSString *)source injectionTime:(WKUserScriptInjectionTime)injectionTime forMainFrameOnly:(BOOL)forMainFrameOnly;
@end

@interface WKUserContentController : NSObject
- (void)addUserScript:(WKUserScript *)userScript;
- (void)addScriptMessageHandler:(id<WKScriptMessageHandler>)scriptMessageHandler name:(NSString *)name;
@end

@interface WKPreferences : NSObject
@property (nonatomic) BOOL javaScriptEnabled;
@end

@interface WKWebViewConfiguration : NSObject
@property (nonatomic, retain) WKPreferences *preferences;
@property (nonatomic, retain) WKUserContentController *userContentController;
@property (nonatomic) BOOL allowsInlineMediaPlayback;
@property (nonatomic) BOOL allowsPictureInPictureMediaPlayback;
@property (nonatomic) BOOL mediaPlaybackRequiresUserAction;
@property (nonatomic) BOOL requiresUserActionForMediaPlayback;
@end

@interface WKWebView : UIView
@property (nonatomic, assign) id<WKNavigationDelegate> navigationDelegate;
@property (nonatomic, readonly) UIScrollView *scrollView;
@property (nonatomic, readonly) double estimatedProgress;
- (instancetype)initWithFrame:(CGRect)frame configuration:(WKWebViewConfiguration *)configuration;
- (WKNavigation *)loadRequest:(NSURLRequest *)request;
- (WKNavigation *)loadHTMLString:(NSString *)string baseURL:(NSURL *)baseURL;
- (void)evaluateJavaScript:(NSString *)javaScriptString completionHandler:(void (^)(id result, NSError *error))completionHandler;
@end

#elif __has_feature(modules)

@import WebKit;

#else

#import <WebKit/WKFrameInfo.h>
#import <WebKit/WKNavigation.h>
#import <WebKit/WKNavigationAction.h>
#import <WebKit/WKNavigationDelegate.h>
#import <WebKit/WKScriptMessage.h>
#import <WebKit/WKScriptMessageHandler.h>
#import <WebKit/WKUserScript.h>
#import <WebKit/WKUserContentController.h>
#import <WebKit/WKPreferences.h>
#import <WebKit/WKWebViewConfiguration.h>
#import <WebKit/WKWebView.h>

#endif

#endif
