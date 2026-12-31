#import <UIKit/UIKit.h>

@class SSignal;
@class TGMessage;

@interface TGSpoilerThumbnail : NSObject

+ (bool)coversMessage:(TGMessage *)message;
+ (UIImage *)coveredImage:(UIImage *)image size:(CGSize)size cornerRadius:(CGFloat)cornerRadius;
+ (SSignal *)coveredThumbnailSignal:(SSignal *)thumbnailSignal size:(CGSize)size cornerRadius:(CGFloat)cornerRadius;

@end
