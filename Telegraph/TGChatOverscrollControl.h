#import <UIKit/UIKit.h>

@class TGNextUnreadChat;
@class TGPresentation;

extern const CGFloat TGChatOverscrollControlHeight;

@interface TGChatOverscrollControl : UIView

@property (nonatomic, readonly) bool fullyExpanded;

- (instancetype)initWithPresentation:(TGPresentation *)presentation nextChat:(TGNextUnreadChat *)nextChat topicChat:(bool)topicChat;
- (void)setExpandDistance:(CGFloat)expandDistance;

@end
