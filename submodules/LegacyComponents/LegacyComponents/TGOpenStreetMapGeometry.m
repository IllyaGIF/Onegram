#import "TGOpenStreetMapGeometry.h"

const NSInteger TGOpenStreetMapMaximumZoom = 19;
const CGFloat TGOpenStreetMapTileSide = 256.0f;

@implementation TGOpenStreetMapTile

- (instancetype)initWithX:(NSInteger)x y:(NSInteger)y zoom:(NSInteger)zoom
{
    self = [super init];
    if (self != nil)
    {
        _x = x;
        _y = y;
        _zoom = zoom;
        _key = [[NSString alloc] initWithFormat:@"%d_%d_%d", (int)zoom, (int)x, (int)y];
    }
    return self;
}

- (MKMapRect)mapRect
{
    double side = MKMapRectWorld.size.width / pow(2.0, _zoom);
    return MKMapRectMake(_x * side, _y * side, side, side);
}

+ (NSArray *)tilesInMapRect:(MKMapRect)mapRect zoom:(NSInteger)zoom
{
    NSInteger tilesPerSide = (NSInteger)1 << zoom;
    double side = MKMapRectWorld.size.width / tilesPerSide;
    double edgeTolerance = side * 0.001;
    NSInteger firstX = MAX(0, (NSInteger)floor((mapRect.origin.x + edgeTolerance) / side));
    NSInteger firstY = MAX(0, (NSInteger)floor((mapRect.origin.y + edgeTolerance) / side));
    NSInteger lastX = MIN(tilesPerSide - 1, (NSInteger)floor((mapRect.origin.x + mapRect.size.width - edgeTolerance) / side));
    NSInteger lastY = MIN(tilesPerSide - 1, (NSInteger)floor((mapRect.origin.y + mapRect.size.height - edgeTolerance) / side));
    
    NSMutableArray *tiles = [[NSMutableArray alloc] init];
    for (NSInteger y = firstY; y <= lastY; y++)
    {
        for (NSInteger x = firstX; x <= lastX; x++)
            [tiles addObject:[[TGOpenStreetMapTile alloc] initWithX:x y:y zoom:zoom]];
    }
    return tiles;
}

+ (NSInteger)zoomForPointsPerMapPoint:(double)pointsPerMapPoint
{
    double zoom = log2(MKMapRectWorld.size.width / TGOpenStreetMapTileSide * pointsPerMapPoint);
    return MAX(0, MIN(TGOpenStreetMapMaximumZoom, (NSInteger)floor(zoom + 0.5)));
}

@end
