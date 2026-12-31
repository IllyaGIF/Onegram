#import <UIKit/UIKit.h>

extern const NSTimeInterval TGUndoBarDuration;

@interface TGUndoBarView : UIView

@property (nonatomic, copy) void (^undoPressed)(void);

- (instancetype)initWithText:(NSString *)text;
- (instancetype)initWithText:(NSString *)text icon:(NSString *)icon buttonTitle:(NSString *)buttonTitle;
- (CGFloat)heightForWidth:(CGFloat)width;
- (void)dismiss;

@end
