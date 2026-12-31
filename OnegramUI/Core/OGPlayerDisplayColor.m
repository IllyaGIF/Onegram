#import "OGPlayerDisplayColor.h"
#import "OGSurfaceStyle.h"

OGSurfaceStyle *OGPlayerDisplaySurfaceStyle(OGSurfaceStyle *originalStyle, OGPlayerDisplayColor color)
{
    if (originalStyle == nil || color == OGPlayerDisplayColorOriginal)
        return originalStyle;
    OGSurfaceStyle *style = [originalStyle copy];
    switch (color)
    {
        case OGPlayerDisplayColorWhite:
            style.fillColor = [UIColor colorWithWhite:0.94f alpha:1.0f];
            break;
        case OGPlayerDisplayColorBlue:
            style.fillColor = [UIColor colorWithRed:176.0f / 255.0f green:204.0f / 255.0f blue:230.0f / 255.0f alpha:1.0f];
            break;
        case OGPlayerDisplayColorDark:
            style.fillColor = [UIColor colorWithRed:36.0f / 255.0f green:41.0f / 255.0f blue:38.0f / 255.0f alpha:1.0f];
            style.shadows = @[
                [OGSurfaceShadow insetShadowWithColor:[UIColor colorWithWhite:0.0f alpha:0.5f] offset:CGSizeMake(0.0f, 4.0f) blur:4.0f],
                [OGSurfaceShadow insetShadowWithColor:[UIColor colorWithWhite:1.0f alpha:0.2f] offset:CGSizeMake(0.0f, -1.0f) blur:0.5f],
                [OGSurfaceShadow insetShadowWithColor:[UIColor colorWithWhite:0.0f alpha:0.6f] offset:CGSizeMake(0.0f, 2.0f) blur:0.5f]
            ];
            break;
        case OGPlayerDisplayColorOriginal:
            break;
    }
    return style;
}

UIColor *OGPlayerDisplayTextColor(UIColor *originalColor, OGPlayerDisplayColor color)
{
    if (color != OGPlayerDisplayColorDark)
        return originalColor;
    return [UIColor colorWithRed:198.0f / 255.0f green:216.0f / 255.0f blue:164.0f / 255.0f alpha:1.0f];
}
