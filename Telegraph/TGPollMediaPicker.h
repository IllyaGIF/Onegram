#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGCustomEmojiItem;

@interface TGPollMediaPicker : NSObject

+ (void)presentFromController:(UIViewController *)controller peerId:(int64_t)peerId accessHash:(int64_t)accessHash allowRemove:(bool)allowRemove selected:(void (^)(SSignal *mediaSignal, UIImage *previewImage, NSString *fileName))selected removed:(void (^)(void))removed;
+ (void)presentEmojiPickerFromController:(UIViewController *)controller selected:(void (^)(TGCustomEmojiItem *item, UIImage *image))selected;

@end
