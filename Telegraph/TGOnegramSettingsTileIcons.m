#import "TGOnegramSettingsTileIcons.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

static const CGFloat TGOnegramTileSide = 29.0f;
static const CGFloat TGOnegramTileCornerRadius = 7.0f;

static UIImage *TGOnegramTileImage(void (^draw)(CGRect bounds))
{
    CGRect bounds = CGRectMake(0.0f, 0.0f, TGOnegramTileSide, TGOnegramTileSide);
    UIGraphicsBeginImageContextWithOptions(bounds.size, false, 0.0f);
    [[UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:TGOnegramTileCornerRadius] addClip];
    draw(bounds);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *TGOnegramGlyphTileImage(UIColor *color, void (^drawGlyph)(void))
{
    return TGOnegramTileImage(^(CGRect bounds)
    {
        [color setFill];
        UIRectFill(bounds);
        [[UIColor whiteColor] setFill];
        drawGlyph();
    });
}

static void TGOnegramFillCircle(CGFloat centerX, CGFloat centerY, CGFloat radius)
{
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(centerX - radius, centerY - radius, radius * 2.0f, radius * 2.0f)] fill];
}

UIImage *TGOnegramSettingsGridTileIcon(void)
{
    return TGOnegramGlyphTileImage(UIColorRGB(0x2f8ff0), ^
    {
        const CGFloat cellSide = 6.0f;
        for (int index = 0; index < 4; index++)
        {
            CGRect cell = CGRectMake(7.5f + (index % 2) * 8.0f, 7.5f + (index / 2) * 8.0f, cellSide, cellSide);
            [[UIBezierPath bezierPathWithRoundedRect:cell cornerRadius:1.5f] fill];
        }
    });
}

UIImage *TGOnegramSettingsPuzzleTileIcon(void)
{
    UIColor *tileColor = UIColorRGB(0x35b558);
    return TGOnegramGlyphTileImage(tileColor, ^
    {
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(7.0f, 10.0f, 12.5f, 12.5f) cornerRadius:1.5f] fill];
        TGOnegramFillCircle(13.25f, 9.0f, 2.6f);
        TGOnegramFillCircle(20.5f, 16.25f, 2.6f);
        [tileColor setFill];
        TGOnegramFillCircle(8.0f, 16.25f, 2.4f);
        TGOnegramFillCircle(13.25f, 21.5f, 2.4f);
    });
}

UIImage *TGOnegramSettingsStarTileIcon(void)
{
    return TGOnegramGlyphTileImage(UIColorRGB(0xf09a37), ^
    {
        const CGFloat center = TGOnegramTileSide / 2.0f;
        UIBezierPath *path = [UIBezierPath bezierPath];
        for (int index = 0; index < 10; index++)
        {
            CGFloat angle = (CGFloat)(-M_PI_2 + index * M_PI / 5.0);
            CGFloat radius = index % 2 == 0 ? 9.0f : 4.0f;
            CGPoint point = CGPointMake(center + radius * (CGFloat)cos(angle), center + 0.5f + radius * (CGFloat)sin(angle));
            if (index == 0)
                [path moveToPoint:point];
            else
                [path addLineToPoint:point];
        }
        [path closePath];
        [path fill];
    });
}

UIImage *TGOnegramSettingsTabsTileIcon(void)
{
    UIColor *tileColor = UIColorRGB(0x7d6df2);
    return TGOnegramGlyphTileImage(tileColor, ^
    {
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(6.5f, 7.5f, 16.0f, 14.0f) cornerRadius:2.5f] fill];
        [tileColor setFill];
        for (int index = 0; index < 3; index++)
            TGOnegramFillCircle(10.0f + index * 4.5f, 18.0f, 1.3f);
    });
}

UIImage *TGOnegramSettingsPowerTileIcon(void)
{
    return TGOnegramGlyphTileImage(UIColorRGB(0xf0b429), ^
    {
        const CGPoint points[] = {{16.5f, 5.5f}, {8.5f, 16.0f}, {13.5f, 16.0f}, {12.0f, 23.5f}, {20.5f, 12.5f}, {15.3f, 12.5f}};
        UIBezierPath *path = [UIBezierPath bezierPath];
        [path moveToPoint:points[0]];
        for (NSUInteger index = 1; index < sizeof(points) / sizeof(points[0]); index++)
            [path addLineToPoint:points[index]];
        [path closePath];
        [path fill];
    });
}

UIImage *TGOnegramSettingsImageTileIcon(UIImage *image)
{
    if (image == nil)
        return nil;
    return TGOnegramTileImage(^(CGRect bounds)
    {
        [image drawInRect:bounds];
    });
}
