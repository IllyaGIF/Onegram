#import <MapKit/MapKit.h>
#import "LegacyComponentsIos6Compat.h"

extern const NSInteger TGOpenStreetMapMaximumZoom;
extern const CGFloat TGOpenStreetMapTileSide;

@interface TGOpenStreetMapTile : NSObject

@property (nonatomic, readonly) NSInteger x;
@property (nonatomic, readonly) NSInteger y;
@property (nonatomic, readonly) NSInteger zoom;
@property (nonatomic, readonly) NSString *key;
@property (nonatomic, readonly) MKMapRect mapRect;

- (instancetype)initWithX:(NSInteger)x y:(NSInteger)y zoom:(NSInteger)zoom;

+ (NSArray *)tilesInMapRect:(MKMapRect)mapRect zoom:(NSInteger)zoom;
+ (NSInteger)zoomForPointsPerMapPoint:(double)pointsPerMapPoint;

@end
