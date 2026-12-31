#import <UIKit/UIKit.h>

@class TGReactionItemView;

@interface TGReactionFlightView : UIView

+ (instancetype)flightWithItemView:(TGReactionItemView *)itemView large:(bool)large hostView:(UIView *)hostView;
+ (void)landReaction:(NSString *)reaction messageId:(int32_t)messageId peerId:(int64_t)peerId flight:(TGReactionFlightView *)flight hostView:(UIView *)hostView;

@end
