#import <UIKit/UIKit.h>
#import "OGPlugins.h"

@interface OGPluginSceneView : UIView

+ (instancetype)viewWithDescription:(NSDictionary *)description;
+ (NSNumber *)textWidthForDescription:(NSDictionary *)description;
- (BOOL)updateDescription:(NSDictionary *)description;
- (void)prepareCaptureAtTime:(CFTimeInterval)time;
- (BOOL)captureReady;
- (void)stop;

@end
