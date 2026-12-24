#import "TGScheduledMessagesAssets.h"

@implementation TGScheduledMessagesAssets

+ (void)addRoundedRect:(CGRect)rect radius:(CGFloat)radius toContext:(CGContextRef)context
{
    CGContextMoveToPoint(context, CGRectGetMinX(rect) + radius, CGRectGetMinY(rect));
    CGContextAddArcToPoint(context, CGRectGetMaxX(rect), CGRectGetMinY(rect), CGRectGetMaxX(rect), CGRectGetMaxY(rect), radius);
    CGContextAddArcToPoint(context, CGRectGetMaxX(rect), CGRectGetMaxY(rect), CGRectGetMinX(rect), CGRectGetMaxY(rect), radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(rect), CGRectGetMaxY(rect), CGRectGetMinX(rect), CGRectGetMinY(rect), radius);
    CGContextAddArcToPoint(context, CGRectGetMinX(rect), CGRectGetMinY(rect), CGRectGetMaxX(rect), CGRectGetMinY(rect), radius);
    CGContextClosePath(context);
}

+ (UIImage *)inputPanelScheduledIconWithColor:(UIColor *)color
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(22.0f, 22.0f), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.3f);
    CGContextSetLineCap(context, kCGLineCapRound);
    
    [self addRoundedRect:CGRectMake(3.5f, 4.5f, 15.0f, 14.0f) radius:2.5f toContext:context];
    CGContextStrokePath(context);
    
    CGContextMoveToPoint(context, 3.5f, 8.5f);
    CGContextAddLineToPoint(context, 18.5f, 8.5f);
    CGContextStrokePath(context);
    
    CGContextMoveToPoint(context, 7.5f, 2.5f);
    CGContextAddLineToPoint(context, 7.5f, 5.5f);
    CGContextMoveToPoint(context, 14.5f, 2.5f);
    CGContextAddLineToPoint(context, 14.5f, 5.5f);
    CGContextStrokePath(context);
    
    for (NSInteger row = 0; row < 2; row++)
    {
        for (NSInteger column = 0; column < 3; column++)
        {
            if (row == 1 && column == 2)
                continue;
            CGContextFillEllipseInRect(context, CGRectMake(6.6f + column * 3.5f, 11.1f + row * 3.3f, 1.8f, 1.8f));
        }
    }
    
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIImage *)sendOptionsBadgeWithColor:(UIColor *)color glyphColor:(UIColor *)glyphColor scheduled:(bool)scheduled
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(20.0f, 20.0f), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillEllipseInRect(context, CGRectMake(1.0f, 1.0f, 18.0f, 18.0f));
    
    CGContextSetStrokeColorWithColor(context, glyphColor.CGColor);
    CGContextSetFillColorWithColor(context, glyphColor.CGColor);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    
    if (scheduled)
    {
        CGContextSetLineWidth(context, 1.4f);
        CGContextStrokeEllipseInRect(context, CGRectMake(5.0f, 5.0f, 10.0f, 10.0f));
        CGContextMoveToPoint(context, 10.0f, 7.2f);
        CGContextAddLineToPoint(context, 10.0f, 10.0f);
        CGContextAddLineToPoint(context, 12.2f, 11.3f);
        CGContextStrokePath(context);
    }
    else
    {
        CGContextMoveToPoint(context, 6.0f, 13.0f);
        CGContextAddLineToPoint(context, 6.9f, 11.8f);
        CGContextAddLineToPoint(context, 6.9f, 9.2f);
        CGContextAddArc(context, 10.0f, 9.2f, 3.1f, (CGFloat)M_PI, 0.0f, 0);
        CGContextAddLineToPoint(context, 13.1f, 11.8f);
        CGContextAddLineToPoint(context, 14.0f, 13.0f);
        CGContextClosePath(context);
        CGContextFillPath(context);
        CGContextFillEllipseInRect(context, CGRectMake(9.0f, 13.3f, 2.0f, 1.8f));
        
        CGContextSetStrokeColorWithColor(context, color.CGColor);
        CGContextSetLineWidth(context, 2.6f);
        CGContextMoveToPoint(context, 5.6f, 5.6f);
        CGContextAddLineToPoint(context, 14.4f, 14.4f);
        CGContextStrokePath(context);
        
        CGContextSetStrokeColorWithColor(context, glyphColor.CGColor);
        CGContextSetLineWidth(context, 1.2f);
        CGContextMoveToPoint(context, 5.6f, 5.6f);
        CGContextAddLineToPoint(context, 14.4f, 14.4f);
        CGContextStrokePath(context);
    }
    
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@end
