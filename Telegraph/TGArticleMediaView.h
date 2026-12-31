#import <UIKit/UIKit.h>

@class TGArticleBlock;
@class TGPresentation;

@interface TGArticleMediaView : UIView

@property (nonatomic, copy) void (^mediaPressed)(NSUInteger index);

- (instancetype)initWithPresentation:(TGPresentation *)presentation;
- (void)updateWithBlock:(TGArticleBlock *)block;
- (CGFloat)layoutForWidth:(CGFloat)width;

@end
