#import <UIKit/UIKit.h>

@class OGSurfaceStyle;

typedef enum {
    OGPlayerDisplayColorOriginal = 0,
    OGPlayerDisplayColorWhite = 1,
    OGPlayerDisplayColorBlue = 2,
    OGPlayerDisplayColorDark = 3
} OGPlayerDisplayColor;

FOUNDATION_EXPORT OGSurfaceStyle *OGPlayerDisplaySurfaceStyle(OGSurfaceStyle *originalStyle, OGPlayerDisplayColor color);
FOUNDATION_EXPORT UIColor *OGPlayerDisplayTextColor(UIColor *originalColor, OGPlayerDisplayColor color);
