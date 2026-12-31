#import <UIKit/UIKit.h>

BOOL layersRoundCorners();
BOOL layersHaveMasks();
BOOL clipboardAvailable();
BOOL composesText(UIView* field);
void roundCorners(CALayer* layer, CGFloat radius);
void outlineLayer(CALayer* layer, CGFloat width, UIColor* color);
CGRect keyboardFrame(NSNotification* notification);
