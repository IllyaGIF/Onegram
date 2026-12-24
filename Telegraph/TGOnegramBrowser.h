#import <Foundation/Foundation.h>

typedef enum {
    TGOnegramBrowserMatterhorn = 0,
    TGOnegramBrowserSafari = 1,
    TGOnegramBrowserVenetium = 7,
    TGOnegramBrowserReynard = 8
} TGOnegramBrowserKind;

@interface TGOnegramBrowser : NSObject

+ (NSArray *)availableBrowsers;
+ (NSInteger)selectedBrowser;
+ (NSString *)titleOfBrowser:(NSInteger)browser;
+ (bool)openURL:(NSURL *)url;

@end
