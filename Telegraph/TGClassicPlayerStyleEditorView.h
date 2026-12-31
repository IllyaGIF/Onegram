#import "TGPlayerStyleEditorView.h"

@interface TGClassicPlayerStyleEditorView : TGPlayerStyleEditorView

- (instancetype)initWithPresentation:(TGPresentation *)presentation;

+ (UIColor *)backdropColor;
+ (UIColor *)borderColor;

@end
