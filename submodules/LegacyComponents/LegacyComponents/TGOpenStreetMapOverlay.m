#import "TGOpenStreetMapOverlay.h"

#if !defined(ONEGRAM_ARMV6)

#import "LegacyComponentsInternal.h"
#import "SSignalKitCompat/SSignalKit.h"
#import "TGOpenStreetMapGeometry.h"

static const NSTimeInterval TGOpenStreetMapRetryInterval = 30.0;

@implementation TGOpenStreetMapOverlay

- (CLLocationCoordinate2D)coordinate
{
    return CLLocationCoordinate2DMake(0.0, 0.0);
}

- (MKMapRect)boundingMapRect
{
    return MKMapRectWorld;
}

@end

@interface TGOpenStreetMapOverlayView ()
{
    NSMutableDictionary *_disposables;
    NSMutableDictionary *_failureDates;
}

@end

@implementation TGOpenStreetMapOverlayView

- (id)initWithOverlay:(id<MKOverlay>)overlay
{
    self = [super initWithOverlay:overlay];
    if (self != nil)
    {
        _disposables = [[NSMutableDictionary alloc] init];
        _failureDates = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (void)dealloc
{
    for (id<SDisposable> disposable in _disposables.allValues)
        [disposable dispose];
}

- (BOOL)canDrawMapRect:(MKMapRect)mapRect zoomScale:(MKZoomScale)zoomScale
{
    bool hasEveryTile = true;
    for (TGOpenStreetMapTile *tile in [TGOpenStreetMapTile tilesInMapRect:mapRect zoom:[TGOpenStreetMapTile zoomForPointsPerMapPoint:zoomScale]])
    {
        if ([[LegacyComponentsGlobals provider] cachedOpenStreetMapTileWithX:tile.x y:tile.y zoom:tile.zoom] != nil)
            continue;
        hasEveryTile = false;
        [self requestTile:tile mapRect:mapRect zoomScale:zoomScale];
    }
    return hasEveryTile;
}

- (void)requestTile:(TGOpenStreetMapTile *)tile mapRect:(MKMapRect)mapRect zoomScale:(MKZoomScale)zoomScale
{
    SMetaDisposable *disposable = [[SMetaDisposable alloc] init];
    @synchronized(_disposables)
    {
        NSDate *failureDate = _failureDates[tile.key];
        if (_disposables[tile.key] != nil || (failureDate != nil && -[failureDate timeIntervalSinceNow] < TGOpenStreetMapRetryInterval))
            return;
        _disposables[tile.key] = disposable;
    }
    
    __weak TGOpenStreetMapOverlayView *weakSelf = self;
    SSignal *signal = [[[LegacyComponentsGlobals provider] openStreetMapTileWithX:tile.x y:tile.y zoom:tile.zoom] deliverOn:[SQueue mainQueue]];
    [disposable setDisposable:[signal startWithNext:^(__unused id next)
    {
        __strong TGOpenStreetMapOverlayView *strongSelf = weakSelf;
        [strongSelf finishTile:tile failed:false];
        [strongSelf setNeedsDisplayInMapRect:mapRect zoomScale:zoomScale];
    } error:^(__unused id error)
    {
        __strong TGOpenStreetMapOverlayView *strongSelf = weakSelf;
        [strongSelf finishTile:tile failed:true];
    } completed:nil]];
}

- (void)finishTile:(TGOpenStreetMapTile *)tile failed:(bool)failed
{
    @synchronized(_disposables)
    {
        [_disposables removeObjectForKey:tile.key];
        if (failed)
            _failureDates[tile.key] = [NSDate date];
        else
            [_failureDates removeObjectForKey:tile.key];
    }
}

- (void)drawMapRect:(MKMapRect)mapRect zoomScale:(MKZoomScale)zoomScale inContext:(CGContextRef)context
{
    UIGraphicsPushContext(context);
    for (TGOpenStreetMapTile *tile in [TGOpenStreetMapTile tilesInMapRect:mapRect zoom:[TGOpenStreetMapTile zoomForPointsPerMapPoint:zoomScale]])
    {
        UIImage *image = [[LegacyComponentsGlobals provider] cachedOpenStreetMapTileWithX:tile.x y:tile.y zoom:tile.zoom];
        [image drawInRect:[self rectForMapRect:tile.mapRect]];
    }
    UIGraphicsPopContext();
}

@end

#endif
