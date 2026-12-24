#import <UIKit/UIKit.h>

#import "TGPresentationCustomColors.h"

@class TGPresentationPallete;

typedef enum {
    TGOnegramColorSliderHue = 0,
    TGOnegramColorSliderSaturation,
    TGOnegramColorSliderBrightness
} TGOnegramColorSliderKind;

FOUNDATION_EXPORT CGFloat TGOnegramColorPreviewHeight(TGPresentationColorPreview preview);
FOUNDATION_EXPORT UIImage *TGOnegramColorPreviewImage(TGPresentationColorPreview preview, TGPresentationPallete *pallete, UIColor *color, CGSize size);
FOUNDATION_EXPORT UIImage *TGOnegramColorSwatchImage(UIColor *color, CGFloat diameter, UIColor *borderColor);
FOUNDATION_EXPORT void TGOnegramColorGetHSB(UIColor *color, CGFloat *hue, CGFloat *saturation, CGFloat *brightness);
FOUNDATION_EXPORT NSString *TGOnegramColorHexString(UIColor *color);
FOUNDATION_EXPORT NSArray *TGOnegramColorPresets(void);
FOUNDATION_EXPORT UIImage *TGOnegramColorSliderTrackImage(TGOnegramColorSliderKind kind, CGFloat hue, CGFloat saturation, CGFloat brightness, CGFloat width);
