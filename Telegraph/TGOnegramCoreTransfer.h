#import <Foundation/Foundation.h>

@interface TGOnegramCoreTransfer : NSObject

+ (bool)canHandleURL:(NSURL *)url sourceApplication:(NSString *)sourceApplication;
+ (void)confirmRequestForURL:(NSURL *)url;
+ (void)sendPendingReport;

@end
