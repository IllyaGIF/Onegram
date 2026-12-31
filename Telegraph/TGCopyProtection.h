#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGActionMediaAttachment;
@class TGMessage;
@class TGUser;

@interface TGCopyProtection : NSObject

+ (bool)isActiveInPeerId:(int64_t)peerId;
+ (bool)isAvailableForUser:(TGUser *)user;
+ (NSString *)toggleTitleForPeerId:(int64_t)peerId;
+ (void)presentToggleForUser:(TGUser *)user completion:(void (^)(void))completion;

+ (void)applyServiceMessage:(TGMessage *)message;
+ (bool)canAnswerRequestInMessage:(TGMessage *)message;
+ (void)answerRequestInMessage:(TGMessage *)message accept:(bool)accept;

+ (NSString *)serviceTextForAction:(TGActionMediaAttachment *)action outgoing:(bool)outgoing peerId:(int64_t)peerId;

@end
