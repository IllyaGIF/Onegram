#import <UIKit/UIKit.h>

extern NSString *const TGOnegramLockedChatsDidChangeNotification;

@interface TGOnegramLockedChats : NSObject

+ (bool)passcodeAvailable;
+ (bool)isLockedPeerId:(int64_t)peerId;
+ (void)setLocked:(bool)locked peerId:(int64_t)peerId;
+ (bool)requiresUnlockForPeerId:(int64_t)peerId;
+ (void)verifyPasscodeFromController:(UIViewController *)controller completion:(void (^)(bool success))completion;
+ (void)unlockPeerId:(int64_t)peerId fromController:(UIViewController *)controller completion:(void (^)(void))completion;

@end
