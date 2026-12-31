#import "TGOpenStreetMapTileView.h"

#if defined(ONEGRAM_ARMV6)

#import "LegacyComponentsInternal.h"
#import "SSignalKitCompat/SSignalKit.h"
#import "TGOpenStreetMapGeometry.h"

static const NSTimeInterval TGOpenStreetMapRegionCheckInterval = 0.3;

@interface TGOpenStreetMapTileView ()
{
    __weak MKMapView *_mapView;
    NSTimer *_regionTimer;
    CLLocationCoordinate2D _displayedCenter;
    MKCoordinateSpan _displayedSpan;
    NSMutableDictionary *_tileViews;
    NSMutableDictionary *_disposables;
}

@end

@implementation TGOpenStreetMapTileView

- (instancetype)initWithMapView:(MKMapView *)mapView
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _mapView = mapView;
        _tileViews = [[NSMutableDictionary alloc] init];
        _disposables = [[NSMutableDictionary alloc] init];
        self.userInteractionEnabled = false;
    }
    return self;
}

- (void)dealloc
{
    [_regionTimer invalidate];
    for (id<SDisposable> disposable in _disposables.allValues)
        [disposable dispose];
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    [_regionTimer invalidate];
    _regionTimer = nil;
    if (self.window == nil)
        return;
    _regionTimer = [NSTimer scheduledTimerWithTimeInterval:TGOpenStreetMapRegionCheckInterval target:self selector:@selector(checkRegion) userInfo:nil repeats:true];
    [self checkRegion];
}

- (void)checkRegion
{
    MKMapView *mapView = _mapView;
    if (mapView == nil || mapView.bounds.size.width < 1.0f)
        return;
    MKCoordinateRegion region = mapView.region;
    if (region.span.longitudeDelta <= 0.0)
        return;
    if (region.center.latitude == _displayedCenter.latitude && region.center.longitude == _displayedCenter.longitude && region.span.longitudeDelta == _displayedSpan.longitudeDelta && region.span.latitudeDelta == _displayedSpan.latitudeDelta)
        return;
    _displayedCenter = region.center;
    _displayedSpan = region.span;
    [self displayTilesForMapView:mapView];
}

- (void)displayTilesForMapView:(MKMapView *)mapView
{
    MKMapRect mapRect = mapView.visibleMapRect;
    NSInteger zoom = [TGOpenStreetMapTile zoomForPointsPerMapPoint:mapView.bounds.size.width / mapRect.size.width];
    NSArray *tiles = [TGOpenStreetMapTile tilesInMapRect:mapRect zoom:zoom];
    
    NSMutableSet *visibleKeys = [[NSMutableSet alloc] init];
    for (TGOpenStreetMapTile *tile in tiles)
        [visibleKeys addObject:tile.key];
    for (NSString *key in _tileViews.allKeys)
    {
        if ([visibleKeys containsObject:key])
            continue;
        [_tileViews[key] removeFromSuperview];
        [_tileViews removeObjectForKey:key];
        [_disposables[key] dispose];
        [_disposables removeObjectForKey:key];
    }
    
    for (TGOpenStreetMapTile *tile in tiles)
    {
        UIImageView *tileView = _tileViews[tile.key];
        if (tileView == nil)
        {
            tileView = [[UIImageView alloc] init];
            [self addSubview:tileView];
            _tileViews[tile.key] = tileView;
        }
        MKMapRect tileRect = tile.mapRect;
        CGPoint topLeft = [mapView convertCoordinate:MKCoordinateForMapPoint(tileRect.origin) toPointToView:self];
        CGPoint bottomRight = [mapView convertCoordinate:MKCoordinateForMapPoint(MKMapPointMake(tileRect.origin.x + tileRect.size.width, tileRect.origin.y + tileRect.size.height)) toPointToView:self];
        tileView.frame = CGRectMake(topLeft.x, topLeft.y, bottomRight.x - topLeft.x, bottomRight.y - topLeft.y);
        if (tileView.image == nil)
            [self loadTile:tile intoView:tileView];
    }
}

- (void)loadTile:(TGOpenStreetMapTile *)tile intoView:(UIImageView *)tileView
{
    [_disposables[tile.key] dispose];
    __weak UIImageView *weakTileView = tileView;
    SMetaDisposable *disposable = [[SMetaDisposable alloc] init];
    _disposables[tile.key] = disposable;
    [disposable setDisposable:[[[[LegacyComponentsGlobals provider] openStreetMapTileWithX:tile.x y:tile.y zoom:tile.zoom] deliverOn:[SQueue mainQueue]] startWithNext:^(UIImage *image)
    {
        weakTileView.image = image;
    }]];
}

@end

#endif
