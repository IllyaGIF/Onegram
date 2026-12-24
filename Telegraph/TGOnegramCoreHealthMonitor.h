#import <Foundation/Foundation.h>

#import "../OnegramCore/OGOnegramCore.h"

typedef enum {
    TGOnegramCoreHealthChecking,
    TGOnegramCoreHealthGood,
    TGOnegramCoreHealthFair,
    TGOnegramCoreHealthPoor,
    TGOnegramCoreHealthNoResponse
} TGOnegramCoreHealth;

@interface TGOnegramCoreHealthMonitor : NSObject

@property (nonatomic, readonly) OGWarpMetrics metrics;
@property (nonatomic, readonly) NSString *durationText;
@property (nonatomic, readonly) NSString *downloadText;
@property (nonatomic, readonly) NSString *uploadText;
@property (nonatomic, readonly) NSString *speedText;
@property (nonatomic, readonly) NSString *volumeText;
@property (nonatomic, readonly) TGOnegramCoreHealth health;
@property (nonatomic, readonly) NSInteger pingMilliseconds;
@property (nonatomic, readonly) double incomingBytesPerSecond;
@property (nonatomic, readonly) double outgoingBytesPerSecond;
@property (nonatomic, copy) void (^updated)(void);

- (void)start;
- (void)stop;
- (void)restart;

@end
