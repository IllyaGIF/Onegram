#import <UIKit/UIKit.h>

@interface TGMessageReactionGlyphView : UIView

@property (nonatomic, copy) NSString *reaction;
@property (nonatomic, strong) UIColor *placeholderColor;

@end

@interface TGMessageReactionGlyphButton : UIButton

@property (nonatomic, strong, readonly) TGMessageReactionGlyphView *glyphView;
@property (nonatomic) CGFloat glyphSide;

- (instancetype)initWithReaction:(NSString *)reaction glyphSide:(CGFloat)glyphSide;

@end
