#import "TGLocationMapView.h"
#import "TGOpenStreetMapOverlay.h"
#import "TGOpenStreetMapTileView.h"

#if defined(ONEGRAM_ARMV6)
#import "LegacyComponentsIos6Compat.h"

#import <objc/runtime.h>
#import <objc/message.h>

static char TGIOS3MapUserTrackingModeKey;

static MKMapRect TGIOS3MapRectForRegion(MKCoordinateRegion region)
{
    MKMapPoint topLeft = MKMapPointForCoordinate(CLLocationCoordinate2DMake(region.center.latitude + region.span.latitudeDelta * 0.5, region.center.longitude - region.span.longitudeDelta * 0.5));
    MKMapPoint bottomRight = MKMapPointForCoordinate(CLLocationCoordinate2DMake(region.center.latitude - region.span.latitudeDelta * 0.5, region.center.longitude + region.span.longitudeDelta * 0.5));
    return MKMapRectMake(MIN(topLeft.x, bottomRight.x), MIN(topLeft.y, bottomRight.y), fabs(bottomRight.x - topLeft.x), fabs(bottomRight.y - topLeft.y));
}

static MKCoordinateRegion TGIOS3RegionForMapRect(MKMapRect rect)
{
    if (MKMapRectIsNull(rect))
        return MKCoordinateRegionMake(CLLocationCoordinate2DMake(0.0, 0.0), MKCoordinateSpanMake(180.0, 360.0));

    MKMapPoint centerPoint = MKMapPointMake(rect.origin.x + rect.size.width * 0.5, rect.origin.y + rect.size.height * 0.5);
    CLLocationCoordinate2D center = MKCoordinateForMapPoint(centerPoint);
    CLLocationCoordinate2D topLeft = MKCoordinateForMapPoint(rect.origin);
    CLLocationCoordinate2D bottomRight = MKCoordinateForMapPoint(MKMapPointMake(rect.origin.x + rect.size.width, rect.origin.y + rect.size.height));
    return MKCoordinateRegionMake(center, MKCoordinateSpanMake(fabs(topLeft.latitude - bottomRight.latitude), fabs(bottomRight.longitude - topLeft.longitude)));
}
#endif

@interface TGLocationMapView () <UIGestureRecognizerDelegate>
{
    UITapGestureRecognizer *_tapGestureRecognizer;
    UILongPressGestureRecognizer *_longPressGestureRecognizer;
}
@end

@implementation TGLocationMapView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _manipulationEnabled = true;
        _allowAnnotationSelectionChanges = true;
        
        _tapGestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tg_handleTap:)];
        _tapGestureRecognizer.numberOfTapsRequired = 1;
        _tapGestureRecognizer.numberOfTouchesRequired = 1;
        [self addGestureRecognizer:_tapGestureRecognizer];
        
        _longPressGestureRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(tg_handleLongPress:)];
        _longPressGestureRecognizer.enabled = false;
        _longPressGestureRecognizer.minimumPressDuration = 0.2f;
        [self addGestureRecognizer:_longPressGestureRecognizer];
    }
    return self;
}

#if defined(ONEGRAM_ARMV6)

- (UIView *)annotationContainerInView:(UIView *)view
{
    for (UIView *subview in view.subviews)
    {
        if ([NSStringFromClass([subview class]) rangeOfString:@"AnnotationContainer"].location != NSNotFound)
            return subview;
        UIView *container = [self annotationContainerInView:subview];
        if (container != nil)
            return container;
    }
    return nil;
}

- (void)addOpenStreetMapTiles
{
    UIView *annotationContainer = [self annotationContainerInView:self];
    if (annotationContainer == nil)
        return;
    TGOpenStreetMapTileView *tileView = [[TGOpenStreetMapTileView alloc] initWithMapView:self];
    [annotationContainer.superview insertSubview:tileView belowSubview:annotationContainer];
}

#else

- (void)addOpenStreetMapTiles
{
    [self addOverlay:[[TGOpenStreetMapOverlay alloc] init]];
}

#endif

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
    NSString *viewClass = NSStringFromClass([gestureRecognizer.view class]);
    if ([viewClass rangeOfString:@"Compass"].location != NSNotFound)
        return true;
    
    if (self.customAnnotationTap && self.customAnnotationTap([gestureRecognizer locationInView:self]))
        return false;
    
    return self.allowAnnotationSelectionChanges;
}

- (bool)tapEnabled
{
    return _tapGestureRecognizer.enabled;
}

- (void)setTapEnabled:(bool)enabled
{
    _tapGestureRecognizer.enabled = enabled;
}

- (bool)longPressAsTapEnabled
{
    return _longPressGestureRecognizer.enabled;
}

- (void)setLongPressAsTapEnabled:(bool)enabled
{
    _longPressGestureRecognizer.enabled = enabled;
}

- (void)tg_handleTap:(UITapGestureRecognizer *)__unused gestureRecognizer
{
    if (self.singleTap != nil)
        self.singleTap();
}

- (void)tg_handleLongPress:(UILongPressGestureRecognizer *)gestureRecognizer
{
    if (gestureRecognizer.state == UIGestureRecognizerStateBegan)
    {
        if (self.singleTap != nil)
            self.singleTap();
    }
}

- (void)setManipulationEnabled:(bool)enabled
{
    _manipulationEnabled = enabled;
    
    self.scrollEnabled = enabled;
    self.zoomEnabled = enabled;
    NSNumber *flag = @(enabled);
    for (NSString *property in @[@"rotateEnabled", @"pitchEnabled"])
    {
        NSString *setterName = [NSString stringWithFormat:@"set%@%@:", [[property substringToIndex:1] uppercaseString], [property substringFromIndex:1]];
        if ([self respondsToSelector:NSSelectorFromString(setterName)])
            [self setValue:flag forKey:property];
    }
}

- (void)setCompassInsets:(UIEdgeInsets)compassInsets
{
    _compassInsets = compassInsets;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    if (UIEdgeInsetsEqualToEdgeInsets(self.compassInsets, UIEdgeInsetsZero))
        return;
    
    for (UIView *view in self.subviews)
    {
        if ([NSStringFromClass([view class]) rangeOfString:@"Compass"].location != NSNotFound)
        {
            view.frame = CGRectMake(self.frame.size.width - self.compassInsets.right - view.frame.size.width, self.compassInsets.top, view.frame.size.width, view.frame.size.height);
        }
    }
}

#if defined(ONEGRAM_ARMV6)

- (MKUserTrackingMode)userTrackingMode
{
    NSNumber *value = objc_getAssociatedObject(self, &TGIOS3MapUserTrackingModeKey);
    return value == nil ? MKUserTrackingModeNone : (MKUserTrackingMode)[value integerValue];
}

- (void)setUserTrackingMode:(MKUserTrackingMode)mode
{
    [self setUserTrackingMode:mode animated:NO];
}

- (void)setUserTrackingMode:(MKUserTrackingMode)mode animated:(BOOL)animated
{
    MKUserTrackingMode previousMode = self.userTrackingMode;
    if (previousMode == mode)
        return;

    objc_setAssociatedObject(self, &TGIOS3MapUserTrackingModeKey, [NSNumber numberWithInteger:mode], OBJC_ASSOCIATION_RETAIN);

    if (mode != MKUserTrackingModeNone && self.userLocation.location != nil)
        [self setCenterCoordinate:self.userLocation.location.coordinate animated:animated];

    id<MKMapViewDelegate> delegate = self.delegate;
    SEL selector = @selector(mapView:didChangeUserTrackingMode:animated:);
    if ([delegate respondsToSelector:selector])
        ((void (*)(id, SEL, MKMapView *, MKUserTrackingMode, BOOL))objc_msgSend)(delegate, selector, self, mode, animated);
}

- (MKMapRect)visibleMapRect
{
    return TGIOS3MapRectForRegion(self.region);
}

- (NSSet *)annotationsInMapRect:(MKMapRect)mapRect
{
    NSMutableSet *result = [NSMutableSet set];
    for (id<MKAnnotation> annotation in self.annotations)
    {
        if (MKMapRectContainsPoint(mapRect, MKMapPointForCoordinate(annotation.coordinate)))
            [result addObject:annotation];
    }
    return result;
}

- (MKMapRect)mapRectThatFits:(MKMapRect)mapRect edgePadding:(UIEdgeInsets)insets
{
    if (MKMapRectIsNull(mapRect))
        return mapRect;

    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    CGFloat availableWidth = MAX(1.0f, width - insets.left - insets.right);
    CGFloat availableHeight = MAX(1.0f, height - insets.top - insets.bottom);
    double expandedWidth = mapRect.size.width * width / availableWidth;
    double expandedHeight = mapRect.size.height * height / availableHeight;
    double horizontalShift = ((insets.left - insets.right) * 0.5 / availableWidth) * mapRect.size.width;
    double verticalShift = ((insets.top - insets.bottom) * 0.5 / availableHeight) * mapRect.size.height;
    MKMapRect expanded = MKMapRectMake(mapRect.origin.x - (expandedWidth - mapRect.size.width) * 0.5 - horizontalShift,
                                       mapRect.origin.y - (expandedHeight - mapRect.size.height) * 0.5 - verticalShift,
                                       expandedWidth, expandedHeight);
    MKCoordinateRegion fittedRegion = [self regionThatFits:TGIOS3RegionForMapRect(expanded)];
    return TGIOS3MapRectForRegion(fittedRegion);
}

- (void)setVisibleMapRect:(MKMapRect)mapRect animated:(BOOL)animated
{
    if (MKMapRectIsNull(mapRect))
        return;
    [self setRegion:[self regionThatFits:TGIOS3RegionForMapRect(mapRect)] animated:animated];
}

- (void)setVisibleMapRect:(MKMapRect)mapRect edgePadding:(UIEdgeInsets)insets animated:(BOOL)animated
{
    [self setVisibleMapRect:[self mapRectThatFits:mapRect edgePadding:insets] animated:animated];
}

#endif

@end
