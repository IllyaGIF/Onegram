#import <UIKit/UIKit.h>

@interface TGStoryCaptionView : UIView

@property (nonatomic, readonly) bool expanded;
@property (nonatomic, copy) void (^linkSelected)(NSString *link);
@property (nonatomic, copy) void (^expansionRequested)(bool expanded);

- (void)setText:(NSString *)text entities:(NSArray *)entities;
- (void)setExpanded:(bool)expanded;
- (CGSize)sizeForWidth:(CGFloat)width maxHeight:(CGFloat)maxHeight;

@end
