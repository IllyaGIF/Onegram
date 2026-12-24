#import <UIKit/UIKit.h>

@interface TGWalletCardMotion : NSObject

+ (TGWalletCardMotion *)sharedMotion;

- (void)addClient;
- (void)removeClient;
- (bool)gravityX:(double *)x y:(double *)y z:(double *)z;
- (NSString *)sourceDescription;

@end
