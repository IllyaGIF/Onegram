#import <UIKit/UIKit.h>

BOOL deletesNothing(id<UITextInput> field);

@interface NSObject (FormAreaDelegate)

- (void)backspaceWithoutText;

@end

@interface MHFormArea : UITextView {
    NSArray* _fallbackFonts;
    CGFloat _lineHeight;
    CGFloat _baseline;
    CGFloat _pageBaseline;
    CGFloat _letterSpacing;
    NSUInteger _lineAlignment;
    BOOL _wrapsLines;
    NSString* _lineStyle;
    NSString* _fontFaces;
    id _fontSheet;
    id _probe;
    NSDictionary* _lineAttributes;
}

@property (nonatomic, copy) NSArray* fallbackFonts;
@property (nonatomic, assign) CGFloat lineHeight;
@property (nonatomic, assign) CGFloat baseline;
@property (nonatomic, assign) CGFloat letterSpacing;
@property (nonatomic, assign) NSUInteger lineAlignment;
@property (nonatomic, assign) BOOL wrapsLines;

- (void)arrangeInBounds:(CGRect)bounds font:(UIFont*)font;

@end
