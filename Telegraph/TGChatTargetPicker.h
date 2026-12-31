#import <UIKit/UIKit.h>

@class TGConversation;

@interface TGChatTargetPicker : NSObject

+ (void)presentFromController:(UIViewController *)controller title:(NSString *)title showSecretChats:(bool)showSecretChats completion:(void (^)(int64_t peerId, TGConversation *conversation))completion;

@end
