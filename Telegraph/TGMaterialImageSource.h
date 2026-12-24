#import <Foundation/Foundation.h>

#import "../OnegramMaterial/Public/OGMaterial.h"

@interface TGMaterialImageSource : NSObject <OGMaterialImageSource>

+ (TGMaterialImageSource *)sharedSource;

- (NSString *)uriForMediaAttachment:(id)attachment;
- (NSString *)uriForImage:(UIImage *)image side:(CGFloat)side;
- (NSString *)uriForAvatarImage:(UIImage *)image side:(CGFloat)side;

@end
