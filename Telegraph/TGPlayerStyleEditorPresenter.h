#import <UIKit/UIKit.h>

@class TGPlayerStyleEditorView;

@interface TGPlayerStyleEditorPresenter : NSObject

@property (nonatomic, strong, readonly) TGPlayerStyleEditorView *editorView;
@property (nonatomic, assign, readonly) bool editing;
@property (nonatomic, assign) UIEdgeInsets safeAreaInset;
@property (nonatomic, copy) NSString *(^elementAtPoint)(CGPoint point);
@property (nonatomic, copy) void (^willDismiss)(void);
@property (nonatomic, copy) void (^didDismiss)(void);

- (instancetype)initWithContainerView:(UIView *)containerView previewView:(UIView *)previewView overlayView:(UIView *)overlayView editorView:(TGPlayerStyleEditorView *)editorView;

- (void)setBackdropColor:(UIColor *)backdropColor borderColor:(UIColor *)borderColor;
- (void)layout;
- (void)present;
- (void)dismiss;

@end
