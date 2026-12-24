#import "OnegramIOS3Compatibility.h"
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <pthread.h>

@interface UIView (OnegramNativeContent)
- (BOOL)_canDrawContent;
@end

static const char OnegramDecoratedClassPrefix[] = "OnegramDecorated_";
static char OnegramLayerDecorationKey;
static pthread_mutex_t OnegramDecoratedClassesMutex = PTHREAD_MUTEX_INITIALIZER;

@interface OnegramLayerDecoration : NSObject
{
@public
    CGFloat _cornerRadius;
    CGFloat _borderWidth;
    CGColorRef _borderColor;
    CGColorRef _backgroundColor;
    id _contents;
    BOOL _displaying;
    BOOL _attached;
}
@end

@implementation OnegramLayerDecoration

- (void)dealloc
{
    CGColorRelease(_borderColor);
    CGColorRelease(_backgroundColor);
    [_contents release];
    [super dealloc];
}

@end

static OnegramLayerDecoration *OnegramExistingDecoration(CALayer *layer)
{
    return objc_getAssociatedObject(layer, &OnegramLayerDecorationKey);
}

static OnegramLayerDecoration *OnegramRequiredDecoration(CALayer *layer)
{
    OnegramLayerDecoration *decoration = OnegramExistingDecoration(layer);
    if (decoration == nil)
    {
        decoration = [[OnegramLayerDecoration alloc] init];
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        const CGFloat black[] = { 0.0f, 0.0f, 0.0f, 1.0f };
        decoration->_borderColor = CGColorCreate(colorSpace, black);
        CGColorSpaceRelease(colorSpace);
        objc_setAssociatedObject(layer, &OnegramLayerDecorationKey, decoration, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [decoration release];
    }
    return decoration;
}

static struct objc_super OnegramUndecoratedReceiver(id layer)
{
    struct objc_super receiver;
    receiver.receiver = layer;
    receiver.super_class = class_getSuperclass(object_getClass(layer));
    return receiver;
}

static void OnegramAddRoundedRect(CGContextRef context, CGRect rect, CGFloat radius)
{
    radius = MAX(0.0f, MIN(radius, MIN(rect.size.width, rect.size.height) / 2.0f));
    CGContextBeginPath(context);
    if (radius <= 0.0f)
    {
        CGContextAddRect(context, rect);
        return;
    }
    CGFloat minX = CGRectGetMinX(rect), midX = CGRectGetMidX(rect), maxX = CGRectGetMaxX(rect);
    CGFloat minY = CGRectGetMinY(rect), midY = CGRectGetMidY(rect), maxY = CGRectGetMaxY(rect);
    CGContextMoveToPoint(context, minX, midY);
    CGContextAddArcToPoint(context, minX, minY, midX, minY, radius);
    CGContextAddArcToPoint(context, maxX, minY, maxX, midY, radius);
    CGContextAddArcToPoint(context, maxX, maxY, midX, maxY, radius);
    CGContextAddArcToPoint(context, minX, maxY, minX, midY, radius);
    CGContextClosePath(context);
}

static CGRect OnegramContentsRect(NSString *gravity, CGRect bounds, CGSize contentsSize)
{
    CGSize size = bounds.size;
    CGFloat horizontalScale = size.width / contentsSize.width;
    CGFloat verticalScale = size.height / contentsSize.height;
    if ([gravity isEqualToString:kCAGravityResizeAspect] || [gravity isEqualToString:kCAGravityResizeAspectFill])
    {
        CGFloat scale = [gravity isEqualToString:kCAGravityResizeAspect] ? MIN(horizontalScale, verticalScale) : MAX(horizontalScale, verticalScale);
        size = CGSizeMake(contentsSize.width * scale, contentsSize.height * scale);
    }
    else if (![gravity isEqualToString:kCAGravityResize])
        size = contentsSize;
    CGFloat x = CGRectGetMidX(bounds) - size.width / 2.0f;
    CGFloat y = CGRectGetMidY(bounds) - size.height / 2.0f;
    if ([gravity isEqualToString:kCAGravityLeft] || [gravity isEqualToString:kCAGravityTopLeft] || [gravity isEqualToString:kCAGravityBottomLeft])
        x = CGRectGetMinX(bounds);
    else if ([gravity isEqualToString:kCAGravityRight] || [gravity isEqualToString:kCAGravityTopRight] || [gravity isEqualToString:kCAGravityBottomRight])
        x = CGRectGetMaxX(bounds) - size.width;
    if ([gravity isEqualToString:kCAGravityTop] || [gravity isEqualToString:kCAGravityTopLeft] || [gravity isEqualToString:kCAGravityTopRight])
        y = CGRectGetMinY(bounds);
    else if ([gravity isEqualToString:kCAGravityBottom] || [gravity isEqualToString:kCAGravityBottomLeft] || [gravity isEqualToString:kCAGravityBottomRight])
        y = CGRectGetMaxY(bounds) - size.height;
    return CGRectMake(x, y, size.width, size.height);
}

static BOOL OnegramLayerDrawsItself(CALayer *layer)
{
    id delegate = layer.delegate;
    return [delegate isKindOfClass:[UIView class]] && [delegate _canDrawContent];
}

static void OnegramDecoratedDrawInContext(CALayer *self, SEL _cmd, CGContextRef context)
{
    OnegramLayerDecoration *decoration = OnegramExistingDecoration(self);
    CGRect bounds = self.bounds;
    CGContextSaveGState(context);
    if (decoration->_backgroundColor != NULL)
    {
        OnegramAddRoundedRect(context, bounds, decoration->_cornerRadius);
        CGContextSetFillColorWithColor(context, decoration->_backgroundColor);
        CGContextFillPath(context);
    }
    if (self.masksToBounds)
    {
        OnegramAddRoundedRect(context, bounds, decoration->_cornerRadius);
        CGContextClip(context);
    }
    if (decoration->_contents != nil && !OnegramLayerDrawsItself(self))
    {
        CGImageRef image = (CGImageRef)decoration->_contents;
        CGRect rect = OnegramContentsRect(self.contentsGravity, bounds, CGSizeMake(CGImageGetWidth(image), CGImageGetHeight(image)));
        CGContextTranslateCTM(context, 0.0f, CGRectGetMinY(rect) + CGRectGetMaxY(rect));
        CGContextScaleCTM(context, 1.0f, -1.0f);
        CGContextDrawImage(context, rect, image);
    }
    else
    {
        struct objc_super receiver = OnegramUndecoratedReceiver(self);
        ((void (*)(struct objc_super *, SEL, CGContextRef))objc_msgSendSuper)(&receiver, _cmd, context);
    }
    CGContextRestoreGState(context);
    if (decoration->_borderWidth > 0.0f && decoration->_borderColor != NULL)
    {
        CGFloat inset = decoration->_borderWidth / 2.0f;
        OnegramAddRoundedRect(context, CGRectInset(bounds, inset, inset), decoration->_cornerRadius - inset);
        CGContextSetStrokeColorWithColor(context, decoration->_borderColor);
        CGContextSetLineWidth(context, decoration->_borderWidth);
        CGContextStrokePath(context);
    }
}

static void OnegramDecoratedDisplay(CALayer *self, SEL _cmd)
{
    OnegramLayerDecoration *decoration = OnegramExistingDecoration(self);
    struct objc_super receiver = OnegramUndecoratedReceiver(self);
    decoration->_displaying = YES;
    ((void (*)(struct objc_super *, SEL))objc_msgSendSuper)(&receiver, _cmd);
    decoration->_displaying = NO;
}

static void OnegramDecoratedSetContents(CALayer *self, SEL _cmd, id contents)
{
    OnegramLayerDecoration *decoration = OnegramExistingDecoration(self);
    if (decoration->_displaying || (contents != nil && CFGetTypeID(contents) != CGImageGetTypeID()))
    {
        struct objc_super receiver = OnegramUndecoratedReceiver(self);
        ((void (*)(struct objc_super *, SEL, id))objc_msgSendSuper)(&receiver, _cmd, contents);
        return;
    }
    [contents retain];
    [decoration->_contents release];
    decoration->_contents = contents;
    [self setNeedsDisplay];
}

static id OnegramDecoratedContents(CALayer *self, SEL _cmd)
{
    OnegramLayerDecoration *decoration = OnegramExistingDecoration(self);
    if (decoration->_contents != nil)
        return decoration->_contents;
    struct objc_super receiver = OnegramUndecoratedReceiver(self);
    return ((id (*)(struct objc_super *, SEL))objc_msgSendSuper)(&receiver, _cmd);
}

static void OnegramDecoratedSetBackgroundColor(CALayer *self, __unused SEL _cmd, CGColorRef color)
{
    OnegramLayerDecoration *decoration = OnegramExistingDecoration(self);
    if (color == decoration->_backgroundColor || (color != NULL && decoration->_backgroundColor != NULL && CGColorEqualToColor(color, decoration->_backgroundColor)))
        return;
    CGColorRetain(color);
    CGColorRelease(decoration->_backgroundColor);
    decoration->_backgroundColor = color;
    [self setNeedsDisplay];
}

static CGColorRef OnegramDecoratedBackgroundColor(CALayer *self, __unused SEL _cmd)
{
    return OnegramExistingDecoration(self)->_backgroundColor;
}

static void OnegramDecoratedSetOpaque(CALayer *self, SEL _cmd, __unused BOOL opaque)
{
    struct objc_super receiver = OnegramUndecoratedReceiver(self);
    ((void (*)(struct objc_super *, SEL, BOOL))objc_msgSendSuper)(&receiver, _cmd, NO);
}

static Class OnegramDecoratedClass(id self, __unused SEL _cmd)
{
    return class_getSuperclass(object_getClass(self));
}

static void OnegramAddDecoratedMethod(Class decoratedClass, SEL selector, IMP implementation)
{
    Method method = class_getInstanceMethod(decoratedClass, selector);
    class_addMethod(decoratedClass, selector, implementation, method_getTypeEncoding(method));
}

static Class OnegramDecoratedClassForClass(Class layerClass)
{
    const char *layerClassName = class_getName(layerClass);
    char name[strlen(layerClassName) + sizeof(OnegramDecoratedClassPrefix)];
    strcpy(name, OnegramDecoratedClassPrefix);
    strcat(name, layerClassName);
    pthread_mutex_lock(&OnegramDecoratedClassesMutex);
    Class decoratedClass = objc_getClass(name);
    if (decoratedClass == Nil)
    {
        decoratedClass = objc_allocateClassPair(layerClass, name, 0);
        OnegramAddDecoratedMethod(decoratedClass, @selector(drawInContext:), (IMP)OnegramDecoratedDrawInContext);
        OnegramAddDecoratedMethod(decoratedClass, @selector(display), (IMP)OnegramDecoratedDisplay);
        OnegramAddDecoratedMethod(decoratedClass, @selector(setContents:), (IMP)OnegramDecoratedSetContents);
        OnegramAddDecoratedMethod(decoratedClass, @selector(contents), (IMP)OnegramDecoratedContents);
        OnegramAddDecoratedMethod(decoratedClass, @selector(setBackgroundColor:), (IMP)OnegramDecoratedSetBackgroundColor);
        OnegramAddDecoratedMethod(decoratedClass, @selector(backgroundColor), (IMP)OnegramDecoratedBackgroundColor);
        OnegramAddDecoratedMethod(decoratedClass, @selector(setOpaque:), (IMP)OnegramDecoratedSetOpaque);
        OnegramAddDecoratedMethod(decoratedClass, @selector(class), (IMP)OnegramDecoratedClass);
        objc_registerClassPair(decoratedClass);
    }
    pthread_mutex_unlock(&OnegramDecoratedClassesMutex);
    return decoratedClass;
}

static void OnegramUpdateDecoration(CALayer *layer)
{
    OnegramLayerDecoration *decoration = OnegramExistingDecoration(layer);
    if (!decoration->_attached)
    {
        if (decoration->_cornerRadius <= 0.0f && decoration->_borderWidth <= 0.0f)
            return;
        CGColorRef backgroundColor = CGColorRetain(layer.backgroundColor);
        id contents = layer.contents;
        if (contents != nil && CFGetTypeID(contents) == CGImageGetTypeID())
            decoration->_contents = [contents retain];
        layer.backgroundColor = NULL;
        layer.opaque = NO;
        layer.needsDisplayOnBoundsChange = YES;
        decoration->_backgroundColor = backgroundColor;
        decoration->_attached = YES;
        object_setClass(layer, OnegramDecoratedClassForClass(object_getClass(layer)));
    }
    [layer setNeedsDisplay];
}

@implementation CALayer (OnegramDecorationBaseline)

- (CGFloat)onegramIOS3Fallback_cornerRadius
{
    OnegramLayerDecoration *decoration = OnegramExistingDecoration(self);
    return decoration == nil ? 0.0f : decoration->_cornerRadius;
}

- (void)onegramIOS3Fallback_setCornerRadius:(CGFloat)cornerRadius
{
    if (self.cornerRadius == cornerRadius)
        return;
    OnegramRequiredDecoration(self)->_cornerRadius = cornerRadius;
    OnegramUpdateDecoration(self);
}

- (CGFloat)onegramIOS3Fallback_borderWidth
{
    OnegramLayerDecoration *decoration = OnegramExistingDecoration(self);
    return decoration == nil ? 0.0f : decoration->_borderWidth;
}

- (void)onegramIOS3Fallback_setBorderWidth:(CGFloat)borderWidth
{
    if (self.borderWidth == borderWidth)
        return;
    OnegramRequiredDecoration(self)->_borderWidth = borderWidth;
    OnegramUpdateDecoration(self);
}

- (CGColorRef)onegramIOS3Fallback_borderColor
{
    return OnegramRequiredDecoration(self)->_borderColor;
}

- (void)onegramIOS3Fallback_setBorderColor:(CGColorRef)borderColor
{
    OnegramLayerDecoration *decoration = OnegramRequiredDecoration(self);
    CGColorRetain(borderColor);
    CGColorRelease(decoration->_borderColor);
    decoration->_borderColor = borderColor;
    OnegramUpdateDecoration(self);
}

@end

@interface OnegramLayerDecorationInstaller : NSObject
@end

@implementation OnegramLayerDecorationInstaller

+ (void)load
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    OnegramInstallFallbackMethods([CALayer class]);
    [pool drain];
}

@end
