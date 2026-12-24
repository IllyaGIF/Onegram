#import <Foundation/Foundation.h>

@class OGTorBridges;

@interface OGTorCircumvention : NSObject
+ (NSString *)networkKeyMobile:(BOOL)mobile;
+ (NSArray *)builtinLinesForTransport:(NSString *)transport;
+ (NSArray *)distributedLines;
+ (BOOL)refreshThroughSOCKSPort:(uint16_t)port force:(BOOL)force;
+ (NSArray *)rememberedLinesForNetwork:(NSString *)network direct:(BOOL *)direct;
+ (void)rememberLines:(NSArray *)lines network:(NSString *)network;
+ (void)forgetRoutes;
@end

@interface OGTorPlan : NSObject
- (id)initWithNetwork:(NSString *)network mobile:(BOOL)mobile dual:(BOOL)dual;
- (OGTorBridges *)nextBridgesWithPreference:(NSInteger *)preference budget:(NSTimeInterval *)budget;
- (void)connectedWithBridges:(OGTorBridges *)bridges fingerprints:(NSArray *)fingerprints
                  preference:(NSInteger)preference socksPort:(uint16_t)port;
- (void)directFailed;
- (void)failedWithBridges:(OGTorBridges *)bridges;
- (void)cancel;
@end
