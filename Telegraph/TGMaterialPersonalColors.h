#import <UIKit/UIKit.h>

@class TGPresentation;

@interface TGMaterialPersonalColors : NSObject

+ (UIColor *)defaultSeedColorForPeerId:(int64_t)peerId;
+ (UIColor *)storedSeedColorForPeerId:(int64_t)peerId avatarUrl:(NSString *)avatarUrl;
+ (void)loadSeedColorForAvatarUrl:(NSString *)avatarUrl completion:(void (^)(UIColor *seedColor))completion;

+ (TGPresentation *)presentationForSeedColor:(UIColor *)seedColor basePresentation:(TGPresentation *)basePresentation;

@end
