#import <UIKit/UIKit.h>

@interface TGOnegramPhotoEncoder : NSObject

+ (bool)usesMemoryBoundedEncoding;
+ (void)performEncoding:(void (^)(void))block;
+ (UIImage *)downsampledImageAtPath:(NSString *)path maximumSide:(CGFloat)maximumSide;

@end
