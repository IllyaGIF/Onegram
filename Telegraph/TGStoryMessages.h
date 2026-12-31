#import <UIKit/UIKit.h>

@class TGMessage;
@class TGStoryItem;
@class TGViewController;

@interface TGStoryMessages : NSObject

+ (void)loadStoryInMessage:(TGMessage *)message;
+ (bool)canShareStory:(TGStoryItem *)story;
+ (void)shareStory:(TGStoryItem *)story fromController:(TGViewController *)controller sourceView:(UIView *)sourceView finished:(void (^)(void))finished;

@end
