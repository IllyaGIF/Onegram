#import <UIKit/UIKit.h>

@class TGDocumentMediaAttachment;
@class TGPresentationPallete;

FOUNDATION_EXPORT const CGFloat TGMaterialMusicCoverSide;

@interface TGMaterialMusicCover : NSObject

@property (nonatomic, strong, readonly) UIImage *image;

+ (TGMaterialMusicCover *)coverForDocument:(TGDocumentMediaAttachment *)document loaded:(void (^)(void))loaded;

- (TGPresentationPallete *)pallete;

@end
