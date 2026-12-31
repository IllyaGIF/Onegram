#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGImageMediaAttachment;
@class TGMessage;

@interface TGSuggestedPhoto : NSObject

+ (TGImageMediaAttachment *)photoInMessage:(TGMessage *)message;
+ (NSString *)textForMessage:(TGMessage *)message;
+ (SSignal *)roundImageForPhoto:(TGImageMediaAttachment *)photo side:(CGFloat)side;
+ (void)presentPhotoInMessage:(TGMessage *)message;

@end
