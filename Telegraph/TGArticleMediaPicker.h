#import <UIKit/UIKit.h>

@class TGArticleMedia;

@interface TGArticleMediaPicker : NSObject

+ (void)presentFromController:(UIViewController *)controller visualOnly:(bool)visualOnly completion:(void (^)(TGArticleMedia *media))completion;

@end
