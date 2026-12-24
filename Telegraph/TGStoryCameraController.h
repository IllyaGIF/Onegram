#import <UIKit/UIKit.h>

#if !defined(ONEGRAM_ARMV6)

@interface TGStoryCameraController : UIViewController

@property (nonatomic, assign) NSTimeInterval maximumVideoDuration;

@property (nonatomic, copy) void (^cancelPressed)(void);
@property (nonatomic, copy) void (^galleryPressed)(void);
@property (nonatomic, copy) void (^finishedWithImage)(UIImage *image);
@property (nonatomic, copy) void (^finishedWithVideoURL)(NSURL *videoURL);

+ (bool)isAvailable;

@end

#endif
