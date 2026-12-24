#import "OnegramIOS3Compatibility.h"
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <MediaPlayer/MediaPlayer.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <dlfcn.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
#include <math.h>
#include <pthread.h>
#include <stdlib.h>

@interface UITableViewCell (OnegramNativeSubviews)
- (UILabel *)_textLabel;
- (UIImageView *)_imageView;
@end

@interface UIButton (OnegramNativeSubviews)
- (void)_initSubviews;
@end

@interface UIApplication (OnegramNativeProximity)
- (void)setProximitySensingEnabled:(BOOL)enabled;
- (BOOL)isProximitySensingEnabled;
@end

@interface UIWebView (OnegramNativeDetection)
- (void)setDetectsPhoneNumbers:(BOOL)detectsPhoneNumbers;
- (BOOL)detectsPhoneNumbers;
@end

static id OnegramObjectIvar(id object, const char *name)
{
    Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
    return ivar == NULL ? nil : object_getIvar(object, ivar);
}

static IMP OnegramReplaceMethod(Class targetClass, SEL selector, IMP implementation)
{
    Method method = class_getInstanceMethod(targetClass, selector);
    IMP original = method_getImplementation(method);
    if (!class_addMethod(targetClass, selector, implementation, method_getTypeEncoding(method)))
        method_setImplementation(method, implementation);
    return original;
}

static char OnegramAccessibilityKey;

@interface OnegramAccessibilityAttributes : NSObject
{
@public
    BOOL _element;
    UIAccessibilityTraits _traits;
    NSString *_label;
    NSString *_hint;
    NSString *_value;
}
@end

@implementation OnegramAccessibilityAttributes

- (void)dealloc
{
    [_label release];
    [_hint release];
    [_value release];
    [super dealloc];
}

@end

static OnegramAccessibilityAttributes *OnegramExistingAccessibility(id object)
{
    return objc_getAssociatedObject(object, &OnegramAccessibilityKey);
}

static OnegramAccessibilityAttributes *OnegramRequiredAccessibility(id object)
{
    OnegramAccessibilityAttributes *attributes = OnegramExistingAccessibility(object);
    if (attributes == nil)
    {
        attributes = [[OnegramAccessibilityAttributes alloc] init];
        objc_setAssociatedObject(object, &OnegramAccessibilityKey, attributes, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [attributes release];
    }
    return attributes;
}

static void OnegramAssignString(NSString **storage, NSString *value)
{
    NSString *copiedValue = [value copy];
    [*storage release];
    *storage = copiedValue;
}

@implementation NSObject (OnegramAccessibilityBaseline)

- (BOOL)onegramIOS3Fallback_isAccessibilityElement
{
    OnegramAccessibilityAttributes *attributes = OnegramExistingAccessibility(self);
    return attributes != nil && attributes->_element;
}

- (void)onegramIOS3Fallback_setIsAccessibilityElement:(BOOL)element
{
    OnegramRequiredAccessibility(self)->_element = element;
}

- (UIAccessibilityTraits)onegramIOS3Fallback_accessibilityTraits
{
    OnegramAccessibilityAttributes *attributes = OnegramExistingAccessibility(self);
    return attributes == nil ? UIAccessibilityTraitNone : attributes->_traits;
}

- (void)onegramIOS3Fallback_setAccessibilityTraits:(UIAccessibilityTraits)traits
{
    OnegramRequiredAccessibility(self)->_traits = traits;
}

- (NSString *)onegramIOS3Fallback_accessibilityLabel
{
    OnegramAccessibilityAttributes *attributes = OnegramExistingAccessibility(self);
    return attributes == nil ? nil : attributes->_label;
}

- (void)onegramIOS3Fallback_setAccessibilityLabel:(NSString *)label
{
    OnegramAssignString(&OnegramRequiredAccessibility(self)->_label, label);
}

- (NSString *)onegramIOS3Fallback_accessibilityHint
{
    OnegramAccessibilityAttributes *attributes = OnegramExistingAccessibility(self);
    return attributes == nil ? nil : attributes->_hint;
}

- (void)onegramIOS3Fallback_setAccessibilityHint:(NSString *)hint
{
    OnegramAssignString(&OnegramRequiredAccessibility(self)->_hint, hint);
}

- (NSString *)onegramIOS3Fallback_accessibilityValue
{
    OnegramAccessibilityAttributes *attributes = OnegramExistingAccessibility(self);
    return attributes == nil ? nil : attributes->_value;
}

- (void)onegramIOS3Fallback_setAccessibilityValue:(NSString *)value
{
    OnegramAssignString(&OnegramRequiredAccessibility(self)->_value, value);
}

@end

@implementation UIEvent (OnegramBaseline)

- (UIEventType)onegramIOS3Fallback_type
{
    return UIEventTypeTouches;
}

- (UIEventSubtype)onegramIOS3Fallback_subtype
{
    return UIEventSubtypeNone;
}

@end

@implementation UIResponder (OnegramBaseline)

- (BOOL)onegramIOS3Fallback_canPerformAction:(SEL)action withSender:(__unused id)sender
{
    return [self respondsToSelector:action];
}

@end

@interface OnegramButtonTitleLabel : UILabel
@end

@implementation OnegramButtonTitleLabel

- (UIButton *)ownerButton
{
    UIView *owner = self.superview;
    return [owner isKindOfClass:[UIButton class]] ? (UIButton *)owner : nil;
}

- (void)setFont:(UIFont *)font
{
    [super setFont:font];
    UIButton *button = [self ownerButton];
    if (font != nil && button.font != font)
        button.font = font;
}

- (void)setLineBreakMode:(UILineBreakMode)lineBreakMode
{
    [super setLineBreakMode:lineBreakMode];
    UIButton *button = [self ownerButton];
    if (button != nil && button.lineBreakMode != lineBreakMode)
        button.lineBreakMode = lineBreakMode;
}

- (void)setShadowOffset:(CGSize)shadowOffset
{
    [super setShadowOffset:shadowOffset];
    UIButton *button = [self ownerButton];
    if (button != nil && !button.highlighted && !CGSizeEqualToSize(button.titleShadowOffset, shadowOffset))
        button.titleShadowOffset = shadowOffset;
}

@end

@implementation UIButton (OnegramBaseline)

- (id)onegramSubviewNamed:(const char *)name
{
    id subview = OnegramObjectIvar(self, name);
    if (subview == nil)
    {
        [self _initSubviews];
        subview = OnegramObjectIvar(self, name);
    }
    return subview;
}

- (UILabel *)onegramIOS3Fallback_titleLabel
{
    UILabel *label = [self onegramSubviewNamed:"_titleView"];
    if (label != nil && object_getClass(label) == [UILabel class])
        object_setClass(label, [OnegramButtonTitleLabel class]);
    return label;
}

- (UIImageView *)onegramIOS3Fallback_imageView
{
    return [self onegramSubviewNamed:"_imageView"];
}

@end

static CGRect (*OnegramOriginalTitleRect)(id, SEL, CGRect) = NULL;
static CGRect (*OnegramOriginalImageRect)(id, SEL, CGRect) = NULL;

static CGRect OnegramExpandedContentRect(UIButton *button, CGRect rect, UIEdgeInsets insets, CGSize availableSize)
{
    if (rect.size.width <= 0.0f || rect.size.height <= 0.0f)
        return rect;
    CGFloat horizontalInset = insets.left + insets.right;
    CGFloat verticalInset = insets.top + insets.bottom;
    CGFloat width = MAX(rect.size.width, MIN(rect.size.width + horizontalInset, availableSize.width - horizontalInset));
    CGFloat height = MAX(rect.size.height, MIN(rect.size.height + verticalInset, availableSize.height - verticalInset));
    if (button.contentHorizontalAlignment == UIControlContentHorizontalAlignmentCenter)
        rect.origin.x -= (width - rect.size.width) / 2.0f;
    else if (button.contentHorizontalAlignment == UIControlContentHorizontalAlignmentRight)
        rect.origin.x -= width - rect.size.width;
    if (button.contentVerticalAlignment == UIControlContentVerticalAlignmentCenter)
        rect.origin.y -= (height - rect.size.height) / 2.0f;
    else if (button.contentVerticalAlignment == UIControlContentVerticalAlignmentBottom)
        rect.origin.y -= height - rect.size.height;
    rect.size = CGSizeMake(width, height);
    return rect;
}

static CGRect OnegramButtonImageRect(UIButton *self, SEL _cmd, CGRect contentRect)
{
    CGRect rect = OnegramOriginalImageRect(self, _cmd, contentRect);
    UIEdgeInsets insets = self.imageEdgeInsets;
    if (UIEdgeInsetsEqualToEdgeInsets(insets, UIEdgeInsetsZero))
        return rect;
    return OnegramExpandedContentRect(self, rect, insets, contentRect.size);
}

static CGRect OnegramButtonTitleRect(UIButton *self, SEL _cmd, CGRect contentRect)
{
    CGRect rect = OnegramOriginalTitleRect(self, _cmd, contentRect);
    UIEdgeInsets insets = self.titleEdgeInsets;
    if (UIEdgeInsetsEqualToEdgeInsets(insets, UIEdgeInsetsZero))
        return rect;
    UIImage *image = self.currentImage;
    CGFloat imageWidth = image == nil ? 0.0f : MIN(image.size.width, contentRect.size.width);
    return OnegramExpandedContentRect(self, rect, insets, CGSizeMake(contentRect.size.width - imageWidth, contentRect.size.height));
}

static char OnegramImageHighlightKey;
static void (*OnegramOriginalImageViewSetImage)(id, SEL, UIImage *) = NULL;
static UIImage *(*OnegramOriginalImageViewImage)(id, SEL) = NULL;

@interface OnegramImageHighlight : NSObject
{
@public
    UIImage *_image;
    UIImage *_highlightedImage;
    BOOL _highlighted;
}
@end

@implementation OnegramImageHighlight

- (void)dealloc
{
    [_image release];
    [_highlightedImage release];
    [super dealloc];
}

- (UIImage *)visibleImage
{
    return _highlighted && _highlightedImage != nil ? _highlightedImage : _image;
}

@end

static OnegramImageHighlight *OnegramExistingImageHighlight(UIImageView *view)
{
    return objc_getAssociatedObject(view, &OnegramImageHighlightKey);
}

static OnegramImageHighlight *OnegramRequiredImageHighlight(UIImageView *view)
{
    OnegramImageHighlight *highlight = OnegramExistingImageHighlight(view);
    if (highlight == nil)
    {
        highlight = [[OnegramImageHighlight alloc] init];
        highlight->_image = [OnegramOriginalImageViewImage(view, @selector(image)) retain];
        objc_setAssociatedObject(view, &OnegramImageHighlightKey, highlight, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [highlight release];
    }
    return highlight;
}

static void OnegramImageViewSetImage(UIImageView *self, SEL _cmd, UIImage *image)
{
    OnegramImageHighlight *highlight = OnegramExistingImageHighlight(self);
    if (highlight != nil)
    {
        [image retain];
        [highlight->_image release];
        highlight->_image = image;
        image = [highlight visibleImage];
    }
    OnegramOriginalImageViewSetImage(self, _cmd, image);
}

static UIImage *OnegramImageViewImage(UIImageView *self, SEL _cmd)
{
    OnegramImageHighlight *highlight = OnegramExistingImageHighlight(self);
    return highlight != nil ? highlight->_image : OnegramOriginalImageViewImage(self, _cmd);
}

@implementation UIImageView (OnegramBaseline)

- (id)onegramIOS3Fallback_initWithImage:(UIImage *)image highlightedImage:(UIImage *)highlightedImage
{
    self = [self initWithImage:image];
    if (self != nil)
        [self setHighlightedImage:highlightedImage];
    return self;
}

- (UIImage *)onegramIOS3Fallback_highlightedImage
{
    OnegramImageHighlight *highlight = OnegramExistingImageHighlight(self);
    return highlight == nil ? nil : highlight->_highlightedImage;
}

- (void)onegramIOS3Fallback_setHighlightedImage:(UIImage *)highlightedImage
{
    if (highlightedImage == nil && OnegramExistingImageHighlight(self) == nil)
        return;
    OnegramImageHighlight *highlight = OnegramRequiredImageHighlight(self);
    [highlightedImage retain];
    [highlight->_highlightedImage release];
    highlight->_highlightedImage = highlightedImage;
    OnegramOriginalImageViewSetImage(self, @selector(setImage:), [highlight visibleImage]);
}

- (BOOL)onegramIOS3Fallback_isHighlighted
{
    OnegramImageHighlight *highlight = OnegramExistingImageHighlight(self);
    return highlight != nil && highlight->_highlighted;
}

- (void)onegramIOS3Fallback_setHighlighted:(BOOL)highlighted
{
    if ([self isHighlighted] == highlighted)
        return;
    OnegramImageHighlight *highlight = OnegramRequiredImageHighlight(self);
    highlight->_highlighted = highlighted;
    OnegramOriginalImageViewSetImage(self, @selector(setImage:), [highlight visibleImage]);
}

@end

static char OnegramCellDetailLabelKey;
static char OnegramCellHighlightedKey;
static void (*OnegramOriginalCellLayoutSubviews)(id, SEL) = NULL;

static void OnegramCellLayoutSubviews(UITableViewCell *self, SEL _cmd)
{
    OnegramOriginalCellLayoutSubviews(self, _cmd);
    UILabel *detailLabel = objc_getAssociatedObject(self, &OnegramCellDetailLabelKey);
    if (detailLabel == nil || detailLabel.text.length == 0)
        return;
    UILabel *textLabel = [self _textLabel];
    CGRect textFrame = textLabel.frame;
    CGRect bounds = self.contentView.bounds;
    CGFloat titleHeight = ceilf([textLabel.text sizeWithFont:textLabel.font].height);
    CGFloat detailHeight = ceilf([detailLabel.text sizeWithFont:detailLabel.font].height);
    CGFloat top = floorf((bounds.size.height - titleHeight - detailHeight) / 2.0f);
    textLabel.frame = CGRectMake(textFrame.origin.x, top, textFrame.size.width, titleHeight);
    detailLabel.frame = CGRectMake(textFrame.origin.x, top + titleHeight, textFrame.size.width, detailHeight);
}

@implementation UITableViewCell (OnegramBaseline)

- (id)onegramIOS3Fallback_initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier
{
    self = [self initWithFrame:CGRectMake(0.0f, 0.0f, 320.0f, 44.0f) reuseIdentifier:reuseIdentifier];
    if (self != nil && style != UITableViewCellStyleDefault)
    {
        UILabel *detailLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        detailLabel.backgroundColor = [UIColor clearColor];
        detailLabel.font = [UIFont systemFontOfSize:14.0f];
        detailLabel.textColor = [UIColor grayColor];
        detailLabel.highlightedTextColor = [UIColor whiteColor];
        [self.contentView addSubview:detailLabel];
        objc_setAssociatedObject(self, &OnegramCellDetailLabelKey, detailLabel, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [detailLabel release];
    }
    return self;
}

- (UILabel *)onegramIOS3Fallback_textLabel
{
    return [self _textLabel];
}

- (UILabel *)onegramIOS3Fallback_detailTextLabel
{
    return objc_getAssociatedObject(self, &OnegramCellDetailLabelKey);
}

- (UIImageView *)onegramIOS3Fallback_imageView
{
    return [self _imageView];
}

- (BOOL)onegramIOS3Fallback_isHighlighted
{
    return [objc_getAssociatedObject(self, &OnegramCellHighlightedKey) boolValue];
}

- (void)onegramIOS3Fallback_setHighlighted:(BOOL)highlighted
{
    [self setHighlighted:highlighted animated:NO];
}

- (void)onegramIOS3Fallback_setHighlighted:(BOOL)highlighted animated:(__unused BOOL)animated
{
    objc_setAssociatedObject(self, &OnegramCellHighlightedKey, highlighted ? [NSNumber numberWithBool:YES] : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@end

@implementation UITableView (OnegramBaseline)

- (void)onegramPerformRowAnimation:(UITableViewRowAnimation)animation updates:(void (^)(UITableViewRowAnimation supportedAnimation))updates
{
    BOOL animationsEnabled = [UIView areAnimationsEnabled];
    BOOL suppressed = animation == UITableViewRowAnimationNone && animationsEnabled;
    if (suppressed)
        [UIView setAnimationsEnabled:NO];
    [self beginUpdates];
    updates(animation == UITableViewRowAnimationNone ? UITableViewRowAnimationFade : animation);
    [self endUpdates];
    if (suppressed)
        [UIView setAnimationsEnabled:YES];
}

- (void)onegramIOS3Fallback_reloadRowsAtIndexPaths:(NSArray *)indexPaths withRowAnimation:(UITableViewRowAnimation)animation
{
    [self onegramPerformRowAnimation:animation updates:^(UITableViewRowAnimation supportedAnimation)
    {
        [self deleteRowsAtIndexPaths:indexPaths withRowAnimation:supportedAnimation];
        [self insertRowsAtIndexPaths:indexPaths withRowAnimation:supportedAnimation];
    }];
}

- (void)onegramIOS3Fallback_reloadSections:(NSIndexSet *)sections withRowAnimation:(UITableViewRowAnimation)animation
{
    [self onegramPerformRowAnimation:animation updates:^(UITableViewRowAnimation supportedAnimation)
    {
        [self deleteSections:sections withRowAnimation:supportedAnimation];
        [self insertSections:sections withRowAnimation:supportedAnimation];
    }];
}

@end

static char OnegramDecelerationRateKey;

@implementation UIScrollView (OnegramBaseline)

- (UIView *)onegramZoomingView
{
    id<UIScrollViewDelegate> delegate = self.delegate;
    return [delegate respondsToSelector:@selector(viewForZoomingInScrollView:)] ? [delegate viewForZoomingInScrollView:self] : nil;
}

- (CGFloat)onegramClampedZoomScale:(CGFloat)scale
{
    return MAX(self.minimumZoomScale, MIN(self.maximumZoomScale, scale));
}

- (void)onegramApplyZoomScale:(CGFloat)scale center:(CGPoint)center view:(UIView *)view
{
    CGSize viewportSize = self.bounds.size;
    view.transform = CGAffineTransformMakeScale(scale, scale);
    CGRect frame = view.frame;
    frame.origin = CGPointZero;
    view.frame = frame;
    self.contentSize = frame.size;
    CGFloat maximumX = MAX(0.0f, frame.size.width - viewportSize.width);
    CGFloat maximumY = MAX(0.0f, frame.size.height - viewportSize.height);
    CGFloat offsetX = MAX(0.0f, MIN(maximumX, center.x * scale - viewportSize.width / 2.0f));
    CGFloat offsetY = MAX(0.0f, MIN(maximumY, center.y * scale - viewportSize.height / 2.0f));
    self.contentOffset = CGPointMake(offsetX, offsetY);
}

- (void)onegramZoomAnimationDidStop:(__unused NSString *)animationId finished:(__unused NSNumber *)finished context:(__unused void *)context
{
    id<UIScrollViewDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(scrollViewDidEndZooming:withView:atScale:)])
        [delegate scrollViewDidEndZooming:self withView:[self onegramZoomingView] atScale:self.zoomScale];
}

- (void)onegramSetZoomScale:(CGFloat)scale center:(CGPoint)center animated:(BOOL)animated
{
    UIView *view = [self onegramZoomingView];
    if (view == nil)
        return;
    if (animated)
    {
        [UIView beginAnimations:@"OnegramZoom" context:NULL];
        [UIView setAnimationDuration:0.3];
        [UIView setAnimationDelegate:self];
        [UIView setAnimationDidStopSelector:@selector(onegramZoomAnimationDidStop:finished:context:)];
    }
    [self onegramApplyZoomScale:[self onegramClampedZoomScale:scale] center:center view:view];
    if (animated)
        [UIView commitAnimations];
}

- (CGFloat)onegramBaselineZoomScale
{
    UIView *view = [self onegramZoomingView];
    if (view == nil)
        return 1.0f;
    CGAffineTransform transform = view.transform;
    return sqrtf(transform.a * transform.a + transform.b * transform.b);
}

- (void)onegramBaselineSetZoomScale:(CGFloat)scale animated:(BOOL)animated
{
    CGFloat currentScale = self.zoomScale;
    CGRect bounds = self.bounds;
    CGPoint center = CGPointMake(CGRectGetMidX(bounds) / currentScale, CGRectGetMidY(bounds) / currentScale);
    [self onegramSetZoomScale:scale center:center animated:animated];
}

- (void)onegramBaselineSetZoomScale:(CGFloat)scale
{
    [self setZoomScale:scale animated:NO];
}

- (void)onegramBaselineZoomToRect:(CGRect)rect animated:(BOOL)animated
{
    if (rect.size.width <= 0.0f || rect.size.height <= 0.0f)
        return;
    CGSize viewportSize = self.bounds.size;
    CGFloat scale = MIN(viewportSize.width / rect.size.width, viewportSize.height / rect.size.height);
    [self onegramSetZoomScale:scale center:CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect)) animated:animated];
}

- (float)onegramIOS3Fallback_decelerationRate
{
    NSNumber *rate = objc_getAssociatedObject(self, &OnegramDecelerationRateKey);
    return rate == nil ? UIScrollViewDecelerationRateNormal : [rate floatValue];
}

- (void)onegramIOS3Fallback_setDecelerationRate:(float)decelerationRate
{
    objc_setAssociatedObject(self, &OnegramDecelerationRateKey, [NSNumber numberWithFloat:decelerationRate], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@end

static char OnegramPendingViewControllersKey;
static void (*OnegramOriginalTransitionDidComplete)(id, SEL, id, id, id) = NULL;

static void OnegramNavigationTransitionDidComplete(UINavigationController *self, SEL _cmd, id transitionView, id fromView, id toView)
{
    OnegramOriginalTransitionDidComplete(self, _cmd, transitionView, fromView, toView);
    NSArray *pending = [objc_getAssociatedObject(self, &OnegramPendingViewControllersKey) retain];
    if (pending == nil)
        return;
    objc_setAssociatedObject(self, &OnegramPendingViewControllersKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (self.topViewController == [pending lastObject] && ![self.viewControllers isEqualToArray:pending])
        [self setViewControllers:pending];
    [pending release];
}

@implementation UINavigationController (OnegramBaseline)

- (void)onegramIOS3Fallback_setViewControllers:(NSArray *)viewControllers animated:(BOOL)animated
{
    UIViewController *destination = [viewControllers lastObject];
    NSArray *current = self.viewControllers;
    objc_setAssociatedObject(self, &OnegramPendingViewControllersKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!animated || destination == nil || current.count == 0 || destination == [current lastObject])
    {
        [self setViewControllers:viewControllers];
        return;
    }
    objc_setAssociatedObject(self, &OnegramPendingViewControllersKey, viewControllers, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if ([current indexOfObjectIdenticalTo:destination] != NSNotFound)
        [self popToViewController:destination animated:YES];
    else
        [self pushViewController:destination animated:YES];
}

@end

@interface UINavigationItem (OnegramNativeButtons)
- (void)updateNavigationBarButtonsAnimated:(BOOL)animated;
@end

@interface UIBarButtonItem (OnegramNativeView)
- (UIView *)view;
@end

@interface UINavigationController (OnegramNativeLayout)
- (void)_positionNavigationBarHidden:(BOOL)hidden;
- (void)_layoutNavigationTransitionView;
- (UIView *)navigationTransitionView;
@end

@interface UITabBarController (OnegramNativeControllers)
- (NSArray *)allViewControllers;
@end

static void (*OnegramOriginalPositionNavigationBar)(id, SEL, BOOL) = NULL;
static void (*OnegramOriginalUpdateNavigationBarButtons)(id, SEL, BOOL) = NULL;
static void (*OnegramOriginalSetCustomView)(id, SEL, UIView *) = NULL;

static CGFloat OnegramStatusBarOverlap(UINavigationController *navigationController)
{
    UIApplication *application = [UIApplication sharedApplication];
    if (application.statusBarHidden)
        return 0.0f;
    CGRect statusBarFrame = application.statusBarFrame;
    CGFloat statusBarHeight = MIN(statusBarFrame.size.width, statusBarFrame.size.height);
    UIView *view = navigationController.view;
    if (view.window == nil)
        return navigationController.wantsFullScreenLayout || navigationController.topViewController.wantsFullScreenLayout ? statusBarHeight : 0.0f;
    CGRect bounds = view.bounds;
    CGRect topEdge = [view convertRect:CGRectMake(bounds.origin.x, bounds.origin.y, bounds.size.width, 1.0f) toView:nil];
    return CGRectIntersectsRect(topEdge, statusBarFrame) ? statusBarHeight : 0.0f;
}

static void OnegramPositionNavigationBar(UINavigationController *self, SEL _cmd, BOOL hidden)
{
    OnegramOriginalPositionNavigationBar(self, _cmd, hidden);
    CGFloat overlap = hidden ? 0.0f : OnegramStatusBarOverlap(self);
    if (overlap > 0.0f)
        self.navigationBar.frame = CGRectOffset(self.navigationBar.frame, 0.0f, overlap);
}

static void (*OnegramOriginalTableUpdateDidStop)(id, SEL, NSString *, NSNumber *, void *) = NULL;

static void OnegramTableUpdateDidStop(UITableView *self, SEL _cmd, NSString *animationIdentifier, NSNumber *finished, void *context)
{
    BOOL animationsEnabled = [UIView areAnimationsEnabled];
    [UIView setAnimationsEnabled:NO];
    OnegramOriginalTableUpdateDidStop(self, _cmd, animationIdentifier, finished, context);
    [UIView setAnimationsEnabled:animationsEnabled];
}

typedef struct OnegramTableUpdateBuffer
{
    struct OnegramTableUpdateBuffer *next;
    uint32_t leadingEntries[3];
} OnegramTableUpdateBuffer;

static uintptr_t OnegramTableUpdateStart = 0;
static uintptr_t OnegramTableUpdateEnd = 0;
static OnegramTableUpdateBuffer *volatile OnegramTableUpdateBuffers = NULL;

static void *OnegramTableUpdateAllocate(size_t size)
{
    uintptr_t caller = (uintptr_t)__builtin_return_address(0);
    if (caller < OnegramTableUpdateStart || caller >= OnegramTableUpdateEnd || !pthread_main_np())
        return malloc(size);
    OnegramTableUpdateBuffer *buffer = (OnegramTableUpdateBuffer *)malloc(sizeof(OnegramTableUpdateBuffer) + size);
    if (buffer == NULL)
        return NULL;
    buffer->next = OnegramTableUpdateBuffers;
    OnegramTableUpdateBuffers = buffer;
    return buffer + 1;
}

static void OnegramTableUpdateDeallocate(void *pointer)
{
    if (OnegramTableUpdateBuffers != NULL && pthread_main_np())
    {
        OnegramTableUpdateBuffer *previous = NULL;
        for (OnegramTableUpdateBuffer *buffer = OnegramTableUpdateBuffers; buffer != NULL; previous = buffer, buffer = buffer->next)
        {
            if (buffer + 1 != pointer)
                continue;
            if (previous == NULL)
                OnegramTableUpdateBuffers = buffer->next;
            else
                previous->next = buffer->next;
            free(buffer);
            return;
        }
    }
    free(pointer);
}

static void **OnegramImportedFunctionPointer(const struct mach_header *header, const char *name)
{
    const struct segment_command *text = NULL;
    const struct segment_command *linkEdit = NULL;
    const struct symtab_command *symbols = NULL;
    const struct dysymtab_command *dynamicSymbols = NULL;
    const struct load_command *command = (const struct load_command *)(header + 1);
    for (uint32_t index = 0; index < header->ncmds; index++)
    {
        if (command->cmd == LC_SEGMENT)
        {
            const struct segment_command *segment = (const struct segment_command *)command;
            if (strcmp(segment->segname, SEG_TEXT) == 0)
                text = segment;
            else if (strcmp(segment->segname, SEG_LINKEDIT) == 0)
                linkEdit = segment;
        }
        else if (command->cmd == LC_SYMTAB)
            symbols = (const struct symtab_command *)command;
        else if (command->cmd == LC_DYSYMTAB)
            dynamicSymbols = (const struct dysymtab_command *)command;
        command = (const struct load_command *)((const uint8_t *)command + command->cmdsize);
    }
    if (text == NULL || linkEdit == NULL || symbols == NULL || dynamicSymbols == NULL)
        return NULL;

    uintptr_t slide = (uintptr_t)header - text->vmaddr;
    uintptr_t linkEditBase = slide + linkEdit->vmaddr - linkEdit->fileoff;
    const struct nlist *symbolTable = (const struct nlist *)(linkEditBase + symbols->symoff);
    const char *strings = (const char *)(linkEditBase + symbols->stroff);
    const uint32_t *indirectSymbols = (const uint32_t *)(linkEditBase + dynamicSymbols->indirectsymoff);

    command = (const struct load_command *)(header + 1);
    for (uint32_t index = 0; index < header->ncmds; index++)
    {
        const struct segment_command *segment = (const struct segment_command *)command;
        const struct section *sections = (const struct section *)(segment + 1);
        for (uint32_t sectionIndex = 0; command->cmd == LC_SEGMENT && sectionIndex < segment->nsects; sectionIndex++)
        {
            const struct section *section = &sections[sectionIndex];
            if ((section->flags & SECTION_TYPE) != S_LAZY_SYMBOL_POINTERS)
                continue;
            for (uint32_t entry = 0; entry < section->size / sizeof(void *); entry++)
            {
                uint32_t symbolIndex = indirectSymbols[section->reserved1 + entry];
                if (symbolIndex < symbols->nsyms && strcmp(strings + symbolTable[symbolIndex].n_un.n_strx, name) == 0)
                    return (void **)(slide + section->addr) + entry;
            }
        }
        command = (const struct load_command *)((const uint8_t *)command + command->cmdsize);
    }
    return NULL;
}

static uintptr_t OnegramMethodEnd(Class targetClass, uintptr_t start)
{
    uintptr_t end = 0;
    unsigned int count = 0;
    Method *methods = class_copyMethodList(targetClass, &count);
    for (unsigned int index = 0; index < count; index++)
    {
        uintptr_t address = (uintptr_t)method_getImplementation(methods[index]) & ~(uintptr_t)1;
        if (address > start && (end == 0 || address < end))
            end = address;
    }
    free(methods);
    return end;
}

static void OnegramInstallTableUpdateBuffers(void)
{
    Method method = class_getInstanceMethod([UITableView class], NSSelectorFromString(@"_updateWithItems:withOldRowData:oldRowRange:newRowRange:"));
    if (method == NULL)
        return;
    uintptr_t start = (uintptr_t)method_getImplementation(method) & ~(uintptr_t)1;
    uintptr_t end = OnegramMethodEnd([UITableView class], start);
    Dl_info image;
    if (end == 0 || dladdr((const void *)start, &image) == 0)
        return;
    void **allocatePointer = OnegramImportedFunctionPointer((const struct mach_header *)image.dli_fbase, "_malloc");
    void **deallocatePointer = OnegramImportedFunctionPointer((const struct mach_header *)image.dli_fbase, "_free");
    if (allocatePointer == NULL || deallocatePointer == NULL)
        return;
    OnegramTableUpdateStart = start;
    OnegramTableUpdateEnd = end;
    *deallocatePointer = (void *)OnegramTableUpdateDeallocate;
    *allocatePointer = (void *)OnegramTableUpdateAllocate;
}

static void (*OnegramOriginalLayoutNavigationTransitionView)(id, SEL, UIScrollView *) = NULL;

static void OnegramLayoutNavigationTransitionView(UINavigationController *self, SEL _cmd, UIScrollView *scrollView)
{
    OnegramOriginalLayoutNavigationTransitionView(self, _cmd, scrollView);
    UIView *transitionView = [self navigationTransitionView];
    CGRect frame = transitionView.frame;
    CGFloat overlap = frame.origin.y > 0.0f ? OnegramStatusBarOverlap(self) : 0.0f;
    if (overlap > 0.0f)
        transitionView.frame = CGRectMake(frame.origin.x, frame.origin.y + overlap, frame.size.width, frame.size.height - overlap);
}

static void (*OnegramOriginalNavigationControllerDidAppear)(id, SEL, BOOL) = NULL;

static void OnegramNavigationControllerDidAppear(UINavigationController *self, SEL _cmd, BOOL animated)
{
    CGFloat expectedOrigin = self.navigationBarHidden ? self.navigationBar.frame.origin.y : OnegramStatusBarOverlap(self);
    if (self.navigationBar.frame.origin.y != expectedOrigin)
    {
        [self _positionNavigationBarHidden:NO];
        [self _layoutNavigationTransitionView];
    }
    OnegramOriginalNavigationControllerDidAppear(self, _cmd, animated);
}

static id (*OnegramOriginalControllerInitialize)(id, SEL, NSString *, NSBundle *) = NULL;
static void (*OnegramOriginalSetSelectedIndex)(id, SEL, NSUInteger) = NULL;

static id OnegramTabBarControllerInitialize(UITabBarController *self, SEL _cmd, NSString *nibName, NSBundle *bundle)
{
    self = OnegramOriginalControllerInitialize(self, _cmd, nibName, bundle);
    if (self != nil && OnegramObjectIvar(self, "_viewControllers") == nil)
        object_setInstanceVariable(self, "_viewControllers", [[NSMutableArray alloc] init]);
    return self;
}

static id OnegramTabBarControllerInitializeWithoutNib(UITabBarController *self, __unused SEL _cmd)
{
    return [self initWithNibName:nil bundle:nil];
}

static void OnegramTabBarControllerSetSelectedViewController(UITabBarController *self, __unused SEL _cmd, UIViewController *viewController)
{
    OnegramOriginalSetSelectedIndex(self, @selector(setSelectedIndex:), [[self allViewControllers] indexOfObjectIdenticalTo:viewController]);
}

static void OnegramUpdateNavigationBarButtons(UINavigationItem *self, SEL _cmd, BOOL animated)
{
    OnegramOriginalUpdateNavigationBarButtons(self, _cmd, animated);
    [(UINavigationBar *)OnegramObjectIvar(self, "_navigationBar") setNeedsLayout];
}

static UIView *(*OnegramOriginalCustomLeftView)(id, SEL) = NULL;
static UIView *(*OnegramOriginalCustomRightView)(id, SEL) = NULL;

static void OnegramDiscardReplacedItemView(UINavigationItem *navigationItem, const char *viewName, const char *itemName)
{
    UIBarButtonItem *item = OnegramObjectIvar(navigationItem, itemName);
    UIView *cachedView = OnegramObjectIvar(navigationItem, viewName);
    if (item == nil || cachedView == nil || cachedView == [item view])
        return;
    object_setInstanceVariable(navigationItem, viewName, nil);
    [cachedView release];
}

static UIView *OnegramNavigationItemCustomLeftView(UINavigationItem *self, SEL _cmd)
{
    OnegramDiscardReplacedItemView(self, "_customLeftView", "_leftBarButtonItem");
    return OnegramOriginalCustomLeftView(self, _cmd);
}

static UIView *OnegramNavigationItemCustomRightView(UINavigationItem *self, SEL _cmd)
{
    OnegramDiscardReplacedItemView(self, "_customRightView", "_rightBarButtonItem");
    return OnegramOriginalCustomRightView(self, _cmd);
}

static void OnegramBarButtonItemSetCustomView(UIBarButtonItem *self, SEL _cmd, UIView *customView)
{
    UIView *owner = [[self view] superview];
    OnegramOriginalSetCustomView(self, _cmd, customView);
    if ([owner isKindOfClass:[UINavigationBar class]])
        [((UINavigationBar *)owner).topItem updateNavigationBarButtonsAnimated:NO];
}

#define ONEGRAM_BAR_TRANSLUCENCY(BarClass) \
static char Onegram##BarClass##TranslucentKey; \
@implementation BarClass (OnegramBaseline) \
- (BOOL)onegramIOS3Fallback_isTranslucent \
{ \
    return self.barStyle == UIBarStyleBlackTranslucent || [objc_getAssociatedObject(self, &Onegram##BarClass##TranslucentKey) boolValue]; \
} \
- (void)onegramIOS3Fallback_setTranslucent:(BOOL)translucent \
{ \
    objc_setAssociatedObject(self, &Onegram##BarClass##TranslucentKey, [NSNumber numberWithBool:translucent], OBJC_ASSOCIATION_RETAIN_NONATOMIC); \
    if (translucent && self.barStyle == UIBarStyleBlackOpaque) \
        self.barStyle = UIBarStyleBlackTranslucent; \
    else if (!translucent && self.barStyle == UIBarStyleBlackTranslucent) \
        self.barStyle = UIBarStyleBlackOpaque; \
} \
@end

ONEGRAM_BAR_TRANSLUCENCY(UINavigationBar)
ONEGRAM_BAR_TRANSLUCENCY(UIToolbar)

static BOOL OnegramApplicationProximityState = NO;
static void (*OnegramOriginalProximityStateChanged)(id, SEL, BOOL) = NULL;

static void OnegramApplicationProximityStateChanged(UIApplication *self, SEL _cmd, BOOL state)
{
    OnegramOriginalProximityStateChanged(self, _cmd, state);
    if (OnegramApplicationProximityState == state)
        return;
    OnegramApplicationProximityState = state;
    [[NSNotificationCenter defaultCenter] postNotificationName:UIDeviceProximityStateDidChangeNotification object:[UIDevice currentDevice]];
}

@implementation UIApplication (OnegramBaseline)

- (BOOL)onegramIOS3Fallback_canOpenURL:(NSURL *)url
{
    NSString *scheme = [url.scheme lowercaseString];
    if (scheme.length == 0)
        return NO;
    for (NSDictionary *type in [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleURLTypes"])
    {
        for (NSString *ownScheme in [type objectForKey:@"CFBundleURLSchemes"])
        {
            if ([[ownScheme lowercaseString] isEqualToString:scheme])
                return YES;
        }
    }
    if ([scheme isEqualToString:@"tel"] || [scheme isEqualToString:@"sms"])
        return [[UIDevice currentDevice].model hasPrefix:@"iPhone"];
    return [[NSArray arrayWithObjects:@"http", @"https", @"mailto", @"maps", @"itms", @"itms-apps", nil] containsObject:scheme];
}

- (void)onegramIOS3Fallback_registerForRemoteNotificationTypes:(__unused UIRemoteNotificationType)types
{
    NSDictionary *userInfo = [NSDictionary dictionaryWithObject:@"Remote notifications require iPhone OS 3.0" forKey:NSLocalizedDescriptionKey];
    [self performSelector:@selector(onegramReportRemoteNotificationError:) withObject:[NSError errorWithDomain:NSCocoaErrorDomain code:3010 userInfo:userInfo] afterDelay:0.0];
}

- (void)onegramReportRemoteNotificationError:(NSError *)error
{
    id<UIApplicationDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(application:didFailToRegisterForRemoteNotificationsWithError:)])
        [delegate application:self didFailToRegisterForRemoteNotificationsWithError:error];
}

- (UIRemoteNotificationType)onegramIOS3Fallback_enabledRemoteNotificationTypes
{
    return UIRemoteNotificationTypeNone;
}

@end

static char OnegramBatteryMonitoringKey;

@implementation UIDevice (OnegramBaseline)

- (float)onegramIOS3Fallback_batteryLevel
{
    return -1.0f;
}

- (BOOL)onegramIOS3Fallback_isBatteryMonitoringEnabled
{
    return [objc_getAssociatedObject(self, &OnegramBatteryMonitoringKey) boolValue];
}

- (void)onegramIOS3Fallback_setBatteryMonitoringEnabled:(BOOL)enabled
{
    objc_setAssociatedObject(self, &OnegramBatteryMonitoringKey, [NSNumber numberWithBool:enabled], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (BOOL)onegramIOS3Fallback_proximityState
{
    return OnegramApplicationProximityState;
}

- (BOOL)onegramIOS3Fallback_isProximityMonitoringEnabled
{
    return [[UIApplication sharedApplication] isProximitySensingEnabled];
}

- (void)onegramIOS3Fallback_setProximityMonitoringEnabled:(BOOL)enabled
{
    [[UIApplication sharedApplication] setProximitySensingEnabled:enabled];
    if (!enabled)
        OnegramApplicationProximityState = NO;
}

@end

static char OnegramFullScreenLayoutKey;
static void (*OnegramOriginalAnimateFirstHalf)(id, SEL, UIInterfaceOrientation, NSTimeInterval) = NULL;

static void OnegramAnimateFirstHalfOfRotation(UIViewController *self, SEL _cmd, UIInterfaceOrientation orientation, NSTimeInterval duration)
{
    OnegramOriginalAnimateFirstHalf(self, _cmd, orientation, duration);
    [self willAnimateRotationToInterfaceOrientation:orientation duration:duration * 2.0];
}

@implementation UIViewController (OnegramBaseline)

- (BOOL)onegramIOS3Fallback_isViewLoaded
{
    return OnegramObjectIvar(self, "_view") != nil;
}

- (BOOL)onegramIOS3Fallback_wantsFullScreenLayout
{
    return [objc_getAssociatedObject(self, &OnegramFullScreenLayoutKey) boolValue];
}

- (void)onegramIOS3Fallback_setWantsFullScreenLayout:(BOOL)wantsFullScreenLayout
{
    objc_setAssociatedObject(self, &OnegramFullScreenLayoutKey, wantsFullScreenLayout ? [NSNumber numberWithBool:YES] : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)onegramIOS3Fallback_viewDidUnload
{
}

- (void)onegramIOS3Fallback_willAnimateRotationToInterfaceOrientation:(__unused UIInterfaceOrientation)orientation duration:(__unused NSTimeInterval)duration
{
}

@end

@implementation UIWebView (OnegramBaseline)

- (UIDataDetectorTypes)onegramIOS3Fallback_dataDetectorTypes
{
    return self.detectsPhoneNumbers ? UIDataDetectorTypePhoneNumber : UIDataDetectorTypeNone;
}

- (void)onegramIOS3Fallback_setDataDetectorTypes:(UIDataDetectorTypes)dataDetectorTypes
{
    self.detectsPhoneNumbers = (dataDetectorTypes & UIDataDetectorTypePhoneNumber) != 0;
}

@end

@implementation UIImagePickerController (OnegramBaseline)

+ (NSArray *)onegramIOS3Fallback_availableMediaTypesForSourceType:(UIImagePickerControllerSourceType)sourceType
{
    return [self isSourceTypeAvailable:sourceType] ? [NSArray arrayWithObject:@"public.image"] : nil;
}

- (NSArray *)onegramIOS3Fallback_mediaTypes
{
    return [NSArray arrayWithObject:@"public.image"];
}

- (void)onegramIOS3Fallback_setMediaTypes:(NSArray *)mediaTypes
{
    if (![mediaTypes containsObject:@"public.image"])
        [NSException raise:NSInvalidArgumentException format:@"No available types for source %d", (int)self.sourceType];
}

@end

@implementation CATransaction (OnegramBaseline)

+ (CFTimeInterval)onegramIOS3Fallback_animationDuration
{
    NSNumber *duration = [self valueForKey:kCATransactionAnimationDuration];
    return duration == nil ? 0.25 : [duration doubleValue];
}

+ (void)onegramIOS3Fallback_setAnimationDuration:(CFTimeInterval)duration
{
    [self setValue:[NSNumber numberWithDouble:duration] forKey:kCATransactionAnimationDuration];
}

+ (BOOL)onegramIOS3Fallback_disableActions
{
    return [[self valueForKey:kCATransactionDisableActions] boolValue];
}

+ (void)onegramIOS3Fallback_setDisableActions:(BOOL)disableActions
{
    [self setValue:[NSNumber numberWithBool:disableActions] forKey:kCATransactionDisableActions];
}

+ (CAMediaTimingFunction *)onegramIOS3Fallback_animationTimingFunction
{
    return [self valueForKey:@"animationTimingFunction"];
}

+ (void)onegramIOS3Fallback_setAnimationTimingFunction:(CAMediaTimingFunction *)function
{
    [self setValue:function forKey:@"animationTimingFunction"];
}

@end

static BOOL OnegramColorIsEqual(UIColor *self, SEL _cmd, id object)
{
    if (self == object)
        return YES;
    if (![object isKindOfClass:[UIColor class]])
        return NO;
    CGColorRef color = self.CGColor;
    CGColorRef otherColor = ((UIColor *)object).CGColor;
    return color != NULL && otherColor != NULL && CGColorEqualToColor(color, otherColor);
}

static void OnegramInstallColorComparison(void)
{
    static NSString *const classNames[] = { @"UICGColor", @"UIDeviceRGBColor", @"UIDeviceWhiteColor", @"UICachedDeviceRGBColor", @"UICachedDeviceWhiteColor" };
    for (NSUInteger index = 0; index < sizeof(classNames) / sizeof(classNames[0]); index++)
    {
        Class colorClass = NSClassFromString(classNames[index]);
        if (colorClass != Nil)
            OnegramReplaceMethod(colorClass, @selector(isEqual:), (IMP)OnegramColorIsEqual);
    }
}

static BOOL OnegramLacksNativeMethod(Class targetClass, SEL selector)
{
    Method method = class_getInstanceMethod(targetClass, selector);
    if (method == NULL)
        return YES;
    NSString *fallbackName = [@"onegramIOS3Fallback_" stringByAppendingString:NSStringFromSelector(selector)];
    Method fallback = class_getInstanceMethod(targetClass, NSSelectorFromString(fallbackName));
    return fallback != NULL && method_getImplementation(method) == method_getImplementation(fallback);
}

static UIImage *(*OnegramOriginalImageNamed)(id, SEL, NSString *) = NULL;
static NSMutableDictionary *OnegramDoubleScaleImages = nil;
static pthread_mutex_t OnegramDoubleScaleImagesMutex = PTHREAD_MUTEX_INITIALIZER;

static UIImage *OnegramCreateStandardScaleImage(NSString *path)
{
    UIImage *source = [[UIImage alloc] initWithContentsOfFile:path];
    if (source.CGImage == NULL)
    {
        [source release];
        return nil;
    }
    size_t width = (CGImageGetWidth(source.CGImage) + 1) / 2;
    size_t height = (CGImageGetHeight(source.CGImage) + 1) / 2;
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, colorSpace, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(colorSpace);
    UIImage *image = nil;
    if (context != NULL)
    {
        CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
        CGContextDrawImage(context, CGRectMake(0.0f, 0.0f, width, height), source.CGImage);
        CGImageRef scaledImage = CGBitmapContextCreateImage(context);
        if (scaledImage != NULL)
            image = [[UIImage alloc] initWithCGImage:scaledImage];
        CGImageRelease(scaledImage);
        CGContextRelease(context);
    }
    [source release];
    return image;
}

static NSString *OnegramDoubleScaleImagePath(NSString *name)
{
    NSString *extension = [name pathExtension];
    NSString *stem = extension.length == 0 ? name : [name stringByDeletingPathExtension];
    if (extension.length == 0)
        extension = @"png";
    if (![stem hasSuffix:@"@2x"])
        stem = [stem stringByAppendingString:@"@2x"];
    return [[NSBundle mainBundle] pathForResource:stem ofType:extension];
}

static UIImage *OnegramImageNamed(id self, SEL _cmd, NSString *name)
{
    UIImage *image = OnegramOriginalImageNamed(self, _cmd, name);
    if (image != nil || name.length == 0)
        return image;
    pthread_mutex_lock(&OnegramDoubleScaleImagesMutex);
    image = [[OnegramDoubleScaleImages objectForKey:name] retain];
    pthread_mutex_unlock(&OnegramDoubleScaleImagesMutex);
    if (image != nil)
        return [image autorelease];
    NSString *path = OnegramDoubleScaleImagePath(name);
    image = path == nil ? nil : OnegramCreateStandardScaleImage(path);
    if (image != nil)
    {
        pthread_mutex_lock(&OnegramDoubleScaleImagesMutex);
        [OnegramDoubleScaleImages setObject:image forKey:name];
        pthread_mutex_unlock(&OnegramDoubleScaleImagesMutex);
    }
    return [image autorelease];
}

static void OnegramReleaseDoubleScaleImages(__unused CFNotificationCenterRef center, __unused void *observer, __unused CFStringRef name, __unused const void *object, __unused CFDictionaryRef userInfo)
{
    pthread_mutex_lock(&OnegramDoubleScaleImagesMutex);
    [OnegramDoubleScaleImages removeAllObjects];
    pthread_mutex_unlock(&OnegramDoubleScaleImagesMutex);
}

static void OnegramInstallDoubleScaleImages(void)
{
    OnegramDoubleScaleImages = [[NSMutableDictionary alloc] init];
    CFNotificationCenterAddObserver(CFNotificationCenterGetLocalCenter(), &OnegramDoubleScaleImages, OnegramReleaseDoubleScaleImages, (CFStringRef)UIApplicationDidReceiveMemoryWarningNotification, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    OnegramOriginalImageNamed = (UIImage *(*)(id, SEL, NSString *))OnegramReplaceMethod(object_getClass([UIImage class]), @selector(imageNamed:), (IMP)OnegramImageNamed);
}

@interface OnegramUIKitBaselineInstaller : NSObject
@end

@implementation OnegramUIKitBaselineInstaller

+ (void)installScrollViewMethod:(SEL)selector implementation:(SEL)implementation
{
    Method method = class_getInstanceMethod([UIScrollView class], implementation);
    class_addMethod([UIScrollView class], selector, method_getImplementation(method), method_getTypeEncoding(method));
}

+ (void)load
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    if (![UIScrollView instancesRespondToSelector:@selector(zoomToRect:animated:)])
    {
        [self installScrollViewMethod:@selector(zoomScale) implementation:@selector(onegramBaselineZoomScale)];
        [self installScrollViewMethod:@selector(setZoomScale:) implementation:@selector(onegramBaselineSetZoomScale:)];
        [self installScrollViewMethod:@selector(setZoomScale:animated:) implementation:@selector(onegramBaselineSetZoomScale:animated:)];
        [self installScrollViewMethod:@selector(zoomToRect:animated:) implementation:@selector(onegramBaselineZoomToRect:animated:)];
    }
    if (OnegramLacksNativeMethod([UIImage class], @selector(scale)))
        OnegramInstallDoubleScaleImages();
    if (OnegramLacksNativeMethod([UIImageView class], @selector(setHighlightedImage:)))
    {
        OnegramOriginalImageViewImage = (UIImage *(*)(id, SEL))OnegramReplaceMethod([UIImageView class], @selector(image), (IMP)OnegramImageViewImage);
        OnegramOriginalImageViewSetImage = (void (*)(id, SEL, UIImage *))OnegramReplaceMethod([UIImageView class], @selector(setImage:), (IMP)OnegramImageViewSetImage);
    }
    if (OnegramLacksNativeMethod([UITableViewCell class], @selector(detailTextLabel)))
        OnegramOriginalCellLayoutSubviews = (void (*)(id, SEL))OnegramReplaceMethod([UITableViewCell class], @selector(layoutSubviews), (IMP)OnegramCellLayoutSubviews);
    if (OnegramLacksNativeMethod([UIButton class], @selector(titleLabel)))
    {
        OnegramOriginalImageRect = (CGRect (*)(id, SEL, CGRect))OnegramReplaceMethod([UIButton class], @selector(imageRectForContentRect:), (IMP)OnegramButtonImageRect);
        OnegramOriginalTitleRect = (CGRect (*)(id, SEL, CGRect))OnegramReplaceMethod([UIButton class], @selector(titleRectForContentRect:), (IMP)OnegramButtonTitleRect);
    }
    if (OnegramLacksNativeMethod([UIViewController class], @selector(wantsFullScreenLayout)))
    {
        OnegramInstallColorComparison();
        OnegramOriginalPositionNavigationBar = (void (*)(id, SEL, BOOL))OnegramReplaceMethod([UINavigationController class], NSSelectorFromString(@"_positionNavigationBarHidden:"), (IMP)OnegramPositionNavigationBar);
        OnegramOriginalTableUpdateDidStop = (void (*)(id, SEL, NSString *, NSNumber *, void *))OnegramReplaceMethod([UITableView class], NSSelectorFromString(@"_updateAnimationDidStop:finished:context:"), (IMP)OnegramTableUpdateDidStop);
        OnegramInstallTableUpdateBuffers();
        OnegramOriginalLayoutNavigationTransitionView = (void (*)(id, SEL, UIScrollView *))OnegramReplaceMethod([UINavigationController class], NSSelectorFromString(@"_layoutNavigationTransitionViewForScrollView:"), (IMP)OnegramLayoutNavigationTransitionView);
        OnegramOriginalNavigationControllerDidAppear = (void (*)(id, SEL, BOOL))OnegramReplaceMethod([UINavigationController class], @selector(viewDidAppear:), (IMP)OnegramNavigationControllerDidAppear);
        OnegramOriginalControllerInitialize = (id (*)(id, SEL, NSString *, NSBundle *))OnegramReplaceMethod([UITabBarController class], @selector(initWithNibName:bundle:), (IMP)OnegramTabBarControllerInitialize);
        OnegramReplaceMethod([UITabBarController class], @selector(init), (IMP)OnegramTabBarControllerInitializeWithoutNib);
        OnegramOriginalSetSelectedIndex = (void (*)(id, SEL, NSUInteger))class_getMethodImplementation([UITabBarController class], @selector(setSelectedIndex:));
        OnegramReplaceMethod([UITabBarController class], @selector(setSelectedViewController:), (IMP)OnegramTabBarControllerSetSelectedViewController);
        OnegramOriginalUpdateNavigationBarButtons = (void (*)(id, SEL, BOOL))OnegramReplaceMethod([UINavigationItem class], @selector(updateNavigationBarButtonsAnimated:), (IMP)OnegramUpdateNavigationBarButtons);
        OnegramOriginalCustomLeftView = (UIView *(*)(id, SEL))OnegramReplaceMethod([UINavigationItem class], NSSelectorFromString(@"customLeftView"), (IMP)OnegramNavigationItemCustomLeftView);
        OnegramOriginalCustomRightView = (UIView *(*)(id, SEL))OnegramReplaceMethod([UINavigationItem class], NSSelectorFromString(@"customRightView"), (IMP)OnegramNavigationItemCustomRightView);
        OnegramOriginalSetCustomView = (void (*)(id, SEL, UIView *))OnegramReplaceMethod([UIBarButtonItem class], @selector(setCustomView:), (IMP)OnegramBarButtonItemSetCustomView);
    }
    if (OnegramLacksNativeMethod([UINavigationController class], @selector(setViewControllers:animated:)))
        OnegramOriginalTransitionDidComplete = (void (*)(id, SEL, id, id, id))OnegramReplaceMethod([UINavigationController class], NSSelectorFromString(@"transitionViewDidComplete:fromView:toView:"), (IMP)OnegramNavigationTransitionDidComplete);
    if (OnegramLacksNativeMethod([UIDevice class], @selector(proximityState)))
        OnegramOriginalProximityStateChanged = (void (*)(id, SEL, BOOL))OnegramReplaceMethod([UIApplication class], NSSelectorFromString(@"proximityStateChanged:"), (IMP)OnegramApplicationProximityStateChanged);
    if (OnegramLacksNativeMethod([UIViewController class], @selector(willAnimateRotationToInterfaceOrientation:duration:)))
        OnegramOriginalAnimateFirstHalf = (void (*)(id, SEL, UIInterfaceOrientation, NSTimeInterval))OnegramReplaceMethod([UIViewController class], @selector(willAnimateFirstHalfOfRotationToInterfaceOrientation:duration:), (IMP)OnegramAnimateFirstHalfOfRotation);
    OnegramInstallFallbackMethods([NSObject class]);
    OnegramInstallFallbackMethods([UIEvent class]);
    OnegramInstallFallbackMethods([UIResponder class]);
    OnegramInstallFallbackMethods([UIImageView class]);
    OnegramInstallFallbackMethods([UIButton class]);
    OnegramInstallFallbackMethods([UITableViewCell class]);
    OnegramInstallFallbackMethods([UITableView class]);
    OnegramInstallFallbackMethods([UIScrollView class]);
    OnegramInstallFallbackMethods([UINavigationController class]);
    OnegramInstallFallbackMethods([UINavigationBar class]);
    OnegramInstallFallbackMethods([UIToolbar class]);
    OnegramInstallFallbackMethods([UIApplication class]);
    OnegramInstallFallbackMethods([UIDevice class]);
    OnegramInstallFallbackMethods([UIViewController class]);
    OnegramInstallFallbackMethods([UIWebView class]);
    OnegramInstallFallbackMethods([UIImagePickerController class]);
    OnegramInstallFallbackMethods([CATransaction class]);
    [pool drain];
}

@end
