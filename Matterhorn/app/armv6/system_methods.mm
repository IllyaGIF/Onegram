#import <Foundation/Foundation.h>

#include <objc/runtime.h>
#include <stdlib.h>

extern "C" {

NSString* const UIApplicationDidEnterBackgroundNotification = @"UIApplicationDidEnterBackgroundNotification";
NSString* const UIApplicationWillEnterForegroundNotification = @"UIApplicationWillEnterForegroundNotification";
NSString* const UIApplicationLaunchOptionsLocalNotificationKey = @"UIApplicationLaunchOptionsLocalNotificationKey";
NSString* const UIImagePickerControllerReferenceURL = @"UIImagePickerControllerReferenceURL";
const CGFloat UIScrollViewDecelerationRateNormal = 0.998f;
const UIBackgroundTaskIdentifier UIBackgroundTaskInvalid = 0;
UIAccessibilityTraits UIAccessibilityTraitButton = 1;
UIAccessibilityTraits UIAccessibilityTraitSelected = 4;

void UIGraphicsBeginImageContextWithOptions(CGSize size, BOOL, CGFloat)
{
    UIGraphicsBeginImageContext(size);
}

}

namespace {

constexpr CGFloat kCellTextInset = 10;
UIApplicationState applicationState = UIApplicationStateInactive;
Method originalCellLayout;

id privateObject(id owner, const char* name)
{
    void* value = NULL;
    object_getInstanceVariable(owner, name, &value);
    return static_cast<id>(value);
}

void addMissingMethods(Class target, Class source)
{
    unsigned count = 0;
    Method* const methods = class_copyMethodList(source, &count);
    for (unsigned index = 0; index < count; ++index)
        class_addMethod(target, method_getName(methods[index]), method_getImplementation(methods[index]), method_getTypeEncoding(methods[index]));
    free(methods);
}

void addMissing(Class target, Class source)
{
    addMissingMethods(target, source);
    addMissingMethods(object_getClass(target), object_getClass(source));
}

}

@interface MHAnimationEnd : NSObject {
    void (^_completion)(BOOL);
}
- (id)initWithCompletion:(void (^)(BOOL))completion;
- (void)animation:(NSString*)name finished:(NSNumber*)finished context:(void*)context;
@end

@implementation MHAnimationEnd

- (id)initWithCompletion:(void (^)(BOOL))completion
{
    self = [super init];
    if (self)
        _completion = [completion copy];
    return self;
}

- (void)animation:(NSString*)name finished:(NSNumber*)finished context:(void*)context
{
    _completion([finished boolValue]);
    [self release];
}

- (void)dealloc
{
    [_completion release];
    [super dealloc];
}

@end

@interface MHNotificationBlock : NSObject {
    void (^_block)(NSNotification*);
}
- (id)initWithBlock:(void (^)(NSNotification*))block;
- (void)receive:(NSNotification*)notification;
@end

@implementation MHNotificationBlock

- (id)initWithBlock:(void (^)(NSNotification*))block
{
    self = [super init];
    if (self)
        _block = [block copy];
    return self;
}

- (void)receive:(NSNotification*)notification
{
    _block(notification);
}

- (void)dealloc
{
    [_block release];
    [super dealloc];
}

@end

@interface MHButtonTitle : NSObject {
    UIButton* _button;
}
- (id)initWithButton:(UIButton*)button;
@end

@implementation MHButtonTitle

- (id)initWithButton:(UIButton*)button
{
    self = [super init];
    if (self)
        _button = button;
    return self;
}

- (UILabel*)label
{
    if (!privateObject(_button, "_titleView"))
        [_button layoutSubviews];
    return privateObject(_button, "_titleView");
}

- (UIFont*)font { return _button.font; }
- (void)setFont:(UIFont*)font { _button.font = font; }
- (NSString*)text { return _button.currentTitle; }
- (UILineBreakMode)lineBreakMode { return _button.lineBreakMode; }
- (void)setLineBreakMode:(UILineBreakMode)mode { _button.lineBreakMode = mode; }
- (void)setAdjustsFontSizeToFitWidth:(BOOL)adjusts { [self label].adjustsFontSizeToFitWidth = adjusts; }
- (void)setMinimumFontSize:(CGFloat)size { [self label].minimumFontSize = size; }

@end

@interface MHMissingViewMethods : UIView
@end

@implementation MHMissingViewMethods

+ (void)animateWithDuration:(NSTimeInterval)duration delay:(NSTimeInterval)delay options:(UIViewAnimationOptions)options
                 animations:(void (^)(void))animations completion:(void (^)(BOOL))completion
{
    [UIView beginAnimations:nil context:NULL];
    [UIView setAnimationDuration:duration];
    [UIView setAnimationDelay:delay];
    [UIView setAnimationCurve:static_cast<UIViewAnimationCurve>((options >> 16) & 3)];
    [UIView setAnimationBeginsFromCurrentState:(options & UIViewAnimationOptionBeginFromCurrentState) != 0];
    if (completion) {
        [UIView setAnimationDelegate:[[MHAnimationEnd alloc] initWithCompletion:completion]];
        [UIView setAnimationDidStopSelector:@selector(animation:finished:context:)];
    }
    animations();
    [UIView commitAnimations];
}

+ (void)animateWithDuration:(NSTimeInterval)duration animations:(void (^)(void))animations completion:(void (^)(BOOL))completion
{
    [UIView animateWithDuration:duration delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:animations completion:completion];
}

+ (void)animateWithDuration:(NSTimeInterval)duration animations:(void (^)(void))animations
{
    [UIView animateWithDuration:duration delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:animations completion:nil];
}

- (NSString*)accessibilityLabel { return [self.layer valueForKey:@"accessibilityLabel"]; }
- (void)setAccessibilityLabel:(NSString*)label { [self.layer setValue:label forKey:@"accessibilityLabel"]; }
- (NSString*)accessibilityValue { return [self.layer valueForKey:@"accessibilityValue"]; }
- (void)setAccessibilityValue:(NSString*)value { [self.layer setValue:value forKey:@"accessibilityValue"]; }
- (UIAccessibilityTraits)accessibilityTraits { return [[self.layer valueForKey:@"accessibilityTraits"] unsignedLongLongValue]; }
- (void)setAccessibilityTraits:(UIAccessibilityTraits)traits { [self.layer setValue:[NSNumber numberWithUnsignedLongLong:traits] forKey:@"accessibilityTraits"]; }
- (BOOL)isAccessibilityElement { return [[self.layer valueForKey:@"isAccessibilityElement"] boolValue]; }
- (void)setIsAccessibilityElement:(BOOL)element { [self.layer setValue:[NSNumber numberWithBool:element] forKey:@"isAccessibilityElement"]; }

@end

@interface MHMissingScrollMethods : UIScrollView
@end

@implementation MHMissingScrollMethods

- (UIView*)zoomedView
{
    return [self.delegate respondsToSelector:@selector(viewForZoomingInScrollView:)] ? [self.delegate viewForZoomingInScrollView:self] : nil;
}

- (CGFloat)zoomScale
{
    UIView* const view = [self performSelector:@selector(zoomedView)];
    return view ? view.transform.a : 1;
}

- (void)setZoomScale:(CGFloat)scale
{
    [self setZoomScale:scale animated:NO];
}

- (void)setZoomScale:(CGFloat)scale animated:(BOOL)animated
{
    UIView* const view = [self performSelector:@selector(zoomedView)];
    scale = MAX(self.minimumZoomScale, MIN(self.maximumZoomScale, scale));
    if (!view || view.transform.a == scale)
        return;
    if (animated) {
        [UIView beginAnimations:nil context:NULL];
        [UIView setAnimationDuration:0.3];
    }
    const CGPoint origin = view.frame.origin;
    view.transform = CGAffineTransformMakeScale(scale, scale);
    CGRect frame = view.frame;
    frame.origin = origin;
    view.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
    self.contentSize = frame.size;
    if (animated)
        [UIView commitAnimations];
    if ([self.delegate respondsToSelector:@selector(scrollViewDidZoom:)])
        [self.delegate scrollViewDidZoom:self];
    if (animated && [self.delegate respondsToSelector:@selector(scrollViewDidEndZooming:withView:atScale:)])
        [self.delegate scrollViewDidEndZooming:self withView:view atScale:scale];
}

@end

@interface MHMissingButtonMethods : UIButton
@end

@implementation MHMissingButtonMethods

- (UILabel*)titleLabel
{
    MHButtonTitle* title = [self.layer valueForKey:@"buttonTitle"];
    if (!title) {
        title = [[[MHButtonTitle alloc] initWithButton:self] autorelease];
        [self.layer setValue:title forKey:@"buttonTitle"];
    }
    return reinterpret_cast<UILabel*>(title);
}

@end

@interface MHMissingCellMethods : UITableViewCell
@end

@implementation MHMissingCellMethods

- (UILabel*)storedLabel:(NSString*)key
{
    UIView* const content = self.contentView;
    UILabel* label = [content.layer valueForKey:key];
    if (!label) {
        label = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
        label.backgroundColor = [UIColor clearColor];
        label.highlightedTextColor = [UIColor whiteColor];
        [content addSubview:label];
        [content.layer setValue:label forKey:key];
    }
    return label;
}

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString*)identifier
{
    self = [self initWithFrame:CGRectZero reuseIdentifier:identifier];
    if (self)
        [self.contentView.layer setValue:[NSNumber numberWithInt:style] forKey:@"cellStyle"];
    return self;
}

- (UILabel*)textLabel
{
    return [self storedLabel:@"textLabel"];
}

- (UILabel*)detailTextLabel
{
    if ([[self.contentView.layer valueForKey:@"cellStyle"] intValue] == UITableViewCellStyleDefault)
        return nil;
    return [self storedLabel:@"detailTextLabel"];
}

@end

namespace {

void layoutCell(UITableViewCell* cell, SEL action)
{
    reinterpret_cast<void (*)(id, SEL)>(method_getImplementation(originalCellLayout))(cell, action);
    UIView* const content = cell.contentView;
    if (![content.layer valueForKey:@"cellStyle"])
        return;
    const CGSize area = content.bounds.size;
    const CGFloat width = MAX(0, area.width - kCellTextInset * 2);
    UILabel* const text = cell.textLabel;
    UILabel* const detail = cell.detailTextLabel;
    if (![detail.text length]) {
        text.frame = CGRectMake(kCellTextInset, 0, width, area.height);
        return;
    }
    const CGFloat textHeight = text.font.leading;
    const CGFloat detailHeight = detail.font.leading;
    const CGFloat top = floorf((area.height - textHeight - detailHeight) / 2);
    text.frame = CGRectMake(kCellTextInset, top, width, textHeight);
    detail.frame = CGRectMake(kCellTextInset, top + textHeight, width, detailHeight);
}

void replaceCellLayout()
{
    Method const layout = class_getInstanceMethod([UITableViewCell class], @selector(layoutSubviews));
    class_addMethod([UITableViewCell class], @selector(originalLayoutSubviews), method_getImplementation(layout), method_getTypeEncoding(layout));
    originalCellLayout = class_getInstanceMethod([UITableViewCell class], @selector(originalLayoutSubviews));
    method_setImplementation(layout, reinterpret_cast<IMP>(&layoutCell));
}

}

@interface MHMissingWindowMethods : UIWindow
@end

@implementation MHMissingWindowMethods

- (UIViewController*)rootViewController
{
    return [self.layer valueForKey:@"rootViewController"];
}

- (void)setRootViewController:(UIViewController*)controller
{
    [[self rootViewController].view removeFromSuperview];
    [self.layer setValue:controller forKey:@"rootViewController"];
    if (!controller)
        return;
    controller.view.frame = [[UIScreen mainScreen] applicationFrame];
    [controller viewWillAppear:NO];
    [self addSubview:controller.view];
    [controller viewDidAppear:NO];
}

@end

@interface MHMissingControllerMethods : UIViewController
@end

@implementation MHMissingControllerMethods

- (BOOL)isViewLoaded
{
    return privateObject(self, "_view") != nil;
}

@end

@interface MHMissingApplicationMethods : UIApplication
@end

@implementation MHMissingApplicationMethods

- (void)setStatusBarHidden:(BOOL)hidden withAnimation:(UIStatusBarAnimation)animation
{
    [self setStatusBarHidden:hidden animated:animation != UIStatusBarAnimationNone];
}

- (UIApplicationState)applicationState
{
    return applicationState;
}

@end

@interface MHMissingFontMethods : UIFont
@end

@implementation MHMissingFontMethods

- (CGFloat)lineHeight
{
    return self.leading;
}

@end

@interface MHMissingTransactionMethods : CATransaction
@end

@implementation MHMissingTransactionMethods

+ (void)setDisableActions:(BOOL)disabled
{
    [CATransaction setValue:[NSNumber numberWithBool:disabled] forKey:kCATransactionDisableActions];
}

@end

@interface MHMissingNotificationMethods : NSNotificationCenter
@end

@implementation MHMissingNotificationMethods

- (id)addObserverForName:(NSString*)name object:(id)object queue:(NSOperationQueue*)queue usingBlock:(void (^)(NSNotification*))block
{
    if (queue)
        [NSException raise:NSInvalidArgumentException format:@"operation queues are not supported for block observers"];
    MHNotificationBlock* const observer = [[MHNotificationBlock alloc] initWithBlock:block];
    [self addObserver:observer selector:@selector(receive:) name:name object:object];
    return observer;
}

@end

@interface MHMissingPropertyListMethods : NSPropertyListSerialization
@end

@implementation MHMissingPropertyListMethods

+ (id)propertyListWithData:(NSData*)data options:(NSPropertyListReadOptions)options format:(NSPropertyListFormat*)format error:(NSError**)error
{
    NSString* reason = nil;
    id const result = [NSPropertyListSerialization propertyListFromData:data mutabilityOption:options format:format errorDescription:&reason];
    if (!result && error)
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError userInfo:reason ? [NSDictionary dictionaryWithObject:reason forKey:NSLocalizedDescriptionKey] : nil];
    [reason release];
    return result;
}

+ (NSData*)dataWithPropertyList:(id)list format:(NSPropertyListFormat)format options:(NSPropertyListWriteOptions)options error:(NSError**)error
{
    NSString* reason = nil;
    NSData* const result = [NSPropertyListSerialization dataFromPropertyList:list format:format errorDescription:&reason];
    if (!result && error)
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:reason ? [NSDictionary dictionaryWithObject:reason forKey:NSLocalizedDescriptionKey] : nil];
    [reason release];
    return result;
}

@end

@interface MHMissingScreenMethods : UIScreen
@end

@implementation MHMissingScreenMethods

- (CGFloat)scale
{
    return 1;
}

@end

@interface MHMissingImageMethods : UIImage
@end

@implementation MHMissingImageMethods

- (CGFloat)scale
{
    return 1;
}

@end

@interface MHMissingAddressMethods : NSURL
@end

@implementation MHMissingAddressMethods

- (NSString*)lastPathComponent
{
    return [[self path] lastPathComponent];
}

- (NSString*)pathExtension
{
    return [[self path] pathExtension];
}

@end

namespace {

IMP originalAddressParser;

id parseAddress(id type, SEL action, NSString* text)
{
    return text ? reinterpret_cast<id (*)(id, SEL, NSString*)>(originalAddressParser)(type, action, text) : nil;
}

void acceptMissingAddresses()
{
    Method const parser = class_getClassMethod([NSURL class], @selector(URLWithString:));
    originalAddressParser = method_getImplementation(parser);
    method_setImplementation(parser, reinterpret_cast<IMP>(&parseAddress));
}

}

@interface MHSystemMethods : NSObject
@end

@implementation MHSystemMethods

+ (void)load
{
    NSAutoreleasePool* pool = [[NSAutoreleasePool alloc] init];
    addMissing([UIView class], [MHMissingViewMethods class]);
    if (![UIScrollView instancesRespondToSelector:@selector(setZoomScale:animated:)])
        addMissing([UIScrollView class], [MHMissingScrollMethods class]);
    addMissing([UIButton class], [MHMissingButtonMethods class]);
    if (![UITableViewCell instancesRespondToSelector:@selector(initWithStyle:reuseIdentifier:)]) {
        addMissing([UITableViewCell class], [MHMissingCellMethods class]);
        replaceCellLayout();
    }
    addMissing([UIWindow class], [MHMissingWindowMethods class]);
    addMissing([UIViewController class], [MHMissingControllerMethods class]);
    if (![UIApplication instancesRespondToSelector:@selector(applicationState)]) {
        addMissing([UIApplication class], [MHMissingApplicationMethods class]);
        NSNotificationCenter* const center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(becameActive) name:UIApplicationDidBecomeActiveNotification object:nil];
        [center addObserver:self selector:@selector(resignedActive) name:UIApplicationWillResignActiveNotification object:nil];
    }
    addMissing([UIScreen class], [MHMissingScreenMethods class]);
    addMissing([UIImage class], [MHMissingImageMethods class]);
    if (![NSURL instancesRespondToSelector:@selector(lastPathComponent)]) {
        addMissing([NSURL class], [MHMissingAddressMethods class]);
        acceptMissingAddresses();
    }
    addMissing([UIFont class], [MHMissingFontMethods class]);
    addMissing([CATransaction class], [MHMissingTransactionMethods class]);
    addMissing([NSNotificationCenter class], [MHMissingNotificationMethods class]);
    addMissing([NSPropertyListSerialization class], [MHMissingPropertyListMethods class]);
    [pool drain];
}

+ (void)becameActive
{
    applicationState = UIApplicationStateActive;
}

+ (void)resignedActive
{
    applicationState = UIApplicationStateInactive;
}

@end
