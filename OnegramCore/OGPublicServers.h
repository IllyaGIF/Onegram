#import "OGCoreSupport.h"

@class VLESSConfig;

extern NSString * const OGPublicServersEnabledKey;
extern NSString * const OGPublicServersDidChangeNotification;

@interface OGPublicServers : NSObject
+ (OGPublicServers *)shared;
+ (BOOL)enabled;
+ (void)setEnabled:(BOOL)enabled;
@property (nonatomic, readonly) BOOL hasServers;
@property (nonatomic, readonly) BOOL restricted;
- (VLESSConfig *)chooseServerWithCancellation:(BOOL (^)(void))cancelled;
- (VLESSConfig *)replaceServer:(VLESSConfig *)config cancellation:(BOOL (^)(void))cancelled;
- (BOOL)serverLoadsPages:(VLESSConfig *)config cancellation:(BOOL (^)(void))cancelled;
- (BOOL)serverPlaysVideo:(VLESSConfig *)config cancellation:(BOOL (^)(void))cancelled;
- (VLESSConfig *)videoServerInsteadOf:(VLESSConfig *)config cancellation:(BOOL (^)(void))cancelled;
- (void)prepareReserve;
- (void)updateListsOnMobileNetwork:(BOOL)mobile;
@property (nonatomic, readonly) NSUInteger listCount;
@property (nonatomic, readonly) NSTimeInterval listTime;
@end
