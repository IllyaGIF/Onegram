#import "OGCoreSupport.h"

typedef NS_ENUM(NSInteger, OGVLESSFailure) {
    OGVLESSFailureNoAnswer = 1,
    OGVLESSFailureAddressMissing = 4,
    OGVLESSFailureEveryServer = 5,
    OGVLESSFailurePublicServers = 6,
    OGVLESSFailurePublicLists = 7
};

@class VLESSSubscriptions;

@interface OGVLESSTunnel : NSObject
- (BOOL)startWithError:(NSError **)error;
- (BOOL)keepsServerOf:(VLESSSubscriptions *)subscriptions;
- (void)stop;
- (BOOL)checkHealth;
@property (nonatomic, readonly) BOOL needsCheck;
@property (nonatomic, readonly) BOOL usesPublicServers;
- (void)handleSOCKSClient:(int)fd;
@property (nonatomic, readonly) BOOL connected;
@property (nonatomic, readonly) NSString *serverName;
@property (nonatomic, readonly) BOOL supportsDatagrams;
@end
