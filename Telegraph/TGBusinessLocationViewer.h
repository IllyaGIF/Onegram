#import <UIKit/UIKit.h>

@class TGBusinessLocation;
@class TGLocationMediaAttachment;
@class TGUser;
@class TGViewController;
@class TGPresentation;

@interface TGBusinessLocationViewer : NSObject

+ (void)presentLocation:(TGBusinessLocation *)location user:(TGUser *)user fromController:(TGViewController *)parentController presentation:(TGPresentation *)presentation;
+ (void)presentLocationAttachment:(TGLocationMediaAttachment *)locationAttachment peer:(id)peer fromController:(TGViewController *)parentController presentation:(TGPresentation *)presentation;

@end
