#import "OGShareStyle.h"

#import "../OnegramExtensions/OGExtensionPeer.h"

const CGFloat OGShareAvatarDiameter = 60.0f;

static const CGFloat OGShareAvatarFontSize = 28.0f;
static const CGFloat OGShareSelectionWidth = 2.0f;
static const CGFloat OGShareCheckDiameter = 24.0f;
static const CGFloat OGShareCheckBorder = 2.0f;
static const NSUInteger OGShareSavedMessagesColorIndex = 5;

static const uint32_t OGShareAvatarColors[][2] = {
    {0xff885e, 0xff516a},
    {0xffcd6a, 0xffa85c},
    {0x82b1ff, 0x665fff},
    {0xa0de7e, 0x54cb68},
    {0x53edd6, 0x28c9b7},
    {0x72d5fd, 0x2a9ef1},
    {0xe0a2f3, 0xd669ed}
};

UIColor *OGShareColor(uint32_t rgb)
{
    return [UIColor colorWithRed:((rgb >> 16) & 0xff) / 255.0f green:((rgb >> 8) & 0xff) / 255.0f blue:(rgb & 0xff) / 255.0f alpha:1.0f];
}

UIColor *OGShareAccentColor(void)
{
    return OGShareColor(0x007ee5);
}

UIColor *OGShareSecondaryTextColor(void)
{
    return OGShareColor(0x8e8e93);
}

UIColor *OGShareFieldColor(void)
{
    return OGShareColor(0xe5e5e5);
}

UIFont *OGShareMediumFont(CGFloat size)
{
    if ([UIFont respondsToSelector:@selector(systemFontOfSize:weight:)])
        return [UIFont systemFontOfSize:size weight:UIFontWeightMedium];
    return [UIFont fontWithName:@"HelveticaNeue-Medium" size:size];
}

UIImage *OGShareRoundedImage(CGFloat diameter, UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(diameter, diameter), false, 0.0f);
    [color setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0.0f, 0.0f, diameter, diameter)] fill];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    CGFloat inset = (CGFloat)floor((diameter - 1.0f) / 2.0f);
    return [image resizableImageWithCapInsets:UIEdgeInsetsMake(inset, inset, inset, inset)];
}

UIImage *OGShareSelectionImage(void)
{
    static UIImage *image = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        CGRect bounds = CGRectMake(0.0f, 0.0f, OGShareAvatarDiameter, OGShareAvatarDiameter);
        UIGraphicsBeginImageContextWithOptions(bounds.size, false, 0.0f);
        UIBezierPath *path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(bounds, OGShareSelectionWidth / 2.0f, OGShareSelectionWidth / 2.0f)];
        path.lineWidth = OGShareSelectionWidth;
        [OGShareAccentColor() setStroke];
        [path stroke];
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return image;
}

UIImage *OGShareCheckImage(void)
{
    static UIImage *image = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        CGRect bounds = CGRectMake(0.0f, 0.0f, OGShareCheckDiameter, OGShareCheckDiameter);
        UIGraphicsBeginImageContextWithOptions(bounds.size, false, 0.0f);
        [[UIColor whiteColor] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:bounds] fill];
        [OGShareAccentColor() setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectInset(bounds, OGShareCheckBorder, OGShareCheckBorder)] fill];
        UIBezierPath *mark = [UIBezierPath bezierPath];
        [mark moveToPoint:CGPointMake(7.5f, 12.5f)];
        [mark addLineToPoint:CGPointMake(10.5f, 15.5f)];
        [mark addLineToPoint:CGPointMake(16.5f, 9.0f)];
        mark.lineWidth = 1.5f;
        mark.lineCapStyle = kCGLineCapRound;
        mark.lineJoinStyle = kCGLineJoinRound;
        [[UIColor whiteColor] setStroke];
        [mark stroke];
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return image;
}

static void OGShareDrawAvatarGradient(NSUInteger colorIndex)
{
    const uint32_t *colors = OGShareAvatarColors[colorIndex];
    NSArray *gradientColors = @[(__bridge id)OGShareColor(colors[0]).CGColor, (__bridge id)OGShareColor(colors[1]).CGColor];
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient = CGGradientCreateWithColors(colorSpace, (__bridge CFArrayRef)gradientColors, NULL);
    CGContextDrawLinearGradient(UIGraphicsGetCurrentContext(), gradient, CGPointZero, CGPointMake(0.0f, OGShareAvatarDiameter), 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(colorSpace);
}

static void OGShareDrawSavedMessagesIcon(void)
{
    CGSize size = CGSizeMake(22.0f, 27.0f);
    CGPoint origin = CGPointMake((OGShareAvatarDiameter - size.width) / 2.0f, (CGFloat)ceil((OGShareAvatarDiameter - size.height) / 2.0f) + 1.0f);
    [[UIImage imageNamed:@"SavedMessagesIcon"] drawInRect:CGRectMake(origin.x, origin.y, size.width, size.height)];
}

static void OGShareDrawInitials(NSString *initials)
{
    NSDictionary *attributes = @{NSFontAttributeName: [UIFont systemFontOfSize:OGShareAvatarFontSize], NSForegroundColorAttributeName: [UIColor whiteColor]};
    CGSize size = [initials sizeWithAttributes:attributes];
    [initials drawAtPoint:CGPointMake((OGShareAvatarDiameter - size.width) / 2.0f, (OGShareAvatarDiameter - size.height) / 2.0f) withAttributes:attributes];
}

static UIImage *OGShareDrawnAvatarImage(OGExtensionPeer *peer)
{
    CGRect bounds = CGRectMake(0.0f, 0.0f, OGShareAvatarDiameter, OGShareAvatarDiameter);
    UIImage *photo = peer.avatarData == nil ? nil : [UIImage imageWithData:peer.avatarData];
    UIGraphicsBeginImageContextWithOptions(bounds.size, false, 0.0f);
    [[UIBezierPath bezierPathWithOvalInRect:bounds] addClip];
    if (photo != nil)
        [photo drawInRect:bounds];
    else
    {
        OGShareDrawAvatarGradient(peer.isSelf ? OGShareSavedMessagesColorIndex : peer.colorIndex);
        if (peer.isSelf)
            OGShareDrawSavedMessagesIcon();
        else
            OGShareDrawInitials(peer.initials);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

UIImage *OGShareAvatarImage(OGExtensionPeer *peer)
{
    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSCache alloc] init];
    });
    UIImage *image = [cache objectForKey:@(peer.peerId)];
    if (image == nil)
    {
        image = OGShareDrawnAvatarImage(peer);
        if (image != nil)
            [cache setObject:image forKey:@(peer.peerId)];
    }
    return image;
}
