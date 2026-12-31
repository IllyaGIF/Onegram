#import "OGCoreSupport.h"

extern NSString * const VLESSLatencyDidChangeNotification;

@interface VLESSLatency : NSObject

+ (VLESSLatency *)shared;

- (void)updateLines:(NSArray *)lines checkedLines:(NSArray *)checkedLines;
- (NSNumber *)latencyForLine:(NSString *)line;
- (NSNumber *)responseForLine:(NSString *)line;
- (NSString *)failureForLine:(NSString *)line;
- (BOOL)isTestingLine:(NSString *)line;

@end
