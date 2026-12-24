#import <UIKit/UIKit.h>

@class TGPresentation;

extern NSString *const TGOnegramChatThemeDidChangeNotification;

@interface TGOnegramChatThemes : NSObject

+ (UIColor *)accentColorForPeerId:(int64_t)peerId;
+ (void)setAccentColor:(UIColor *)color forPeerId:(int64_t)peerId;
+ (TGPresentation *)presentationForPeerId:(int64_t)peerId basePresentation:(TGPresentation *)basePresentation;
+ (void)presentPickerForPeerId:(int64_t)peerId fromController:(UIViewController *)controller;

@end
