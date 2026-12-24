#import <UIKit/UIKit.h>
#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

@interface OGPluginProfileViewer : UIViewController <UIScrollViewDelegate>

+ (instancetype)presentMedia:(NSArray *)sources atIndex:(NSUInteger)index labels:(NSDictionary *)labels;
- (void)close;

@end

#endif
