#import <UIKit/UIKit.h>

extern NSString *const TGOnegramChatWallpaperDidChangeNotification;

@interface TGOnegramChatWallpapers : NSObject

+ (UIImage *)scaledImage:(UIImage *)image;
+ (UIImage *)imageForPeerId:(int64_t)peerId;
+ (bool)hasImageForPeerId:(int64_t)peerId;
+ (bool)setImage:(UIImage *)image forPeerId:(int64_t)peerId;
+ (void)removeImageForPeerId:(int64_t)peerId;
+ (void)presentPhotoLibraryFromController:(UIViewController *)controller completion:(void (^)(UINavigationController *libraryController, UIImage *image))completion;
+ (void)presentPickerForPeerId:(int64_t)peerId fromController:(UIViewController *)controller;

@end
