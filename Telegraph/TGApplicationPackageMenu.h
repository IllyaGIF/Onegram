#import <UIKit/UIKit.h>

@class TGDocumentMediaAttachment;

@interface TGApplicationPackageMenu : NSObject

+ (bool)isApplicationPackageAtPath:(NSString *)path document:(TGDocumentMediaAttachment *)document;
+ (bool)presentForFileAtPath:(NSString *)path document:(TGDocumentMediaAttachment *)document inView:(UIView *)view sourceRect:(CGRect)sourceRect openInOtherApplication:(void (^)(NSURL *packageURL))openInOtherApplication;

@end
