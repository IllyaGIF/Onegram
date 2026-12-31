#import "OGCoreSupport.h"

@class VLESSConfig;

extern NSString *const VLESSChainKey;

enum {
    VLESSChainDepthLimit = 3
};

@interface VLESSChain : NSObject

+ (NSString *)relayLineForLine:(NSString *)line;
+ (void)setRelayLine:(NSString *)relay forLine:(NSString *)line;
+ (NSString *)reasonLine:(NSString *)line cannotUseRelay:(NSString *)relay;

+ (NSString *)relayLineForConfig:(VLESSConfig *)config;
+ (NSString *)routeForConfig:(VLESSConfig *)config;

@end
