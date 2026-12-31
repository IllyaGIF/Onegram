#import <MapKit/MapKit.h>

#if defined(ONEGRAM_ARMV6)

@interface TGOpenStreetMapTileView : UIView

- (instancetype)initWithMapView:(MKMapView *)mapView;

@end

#endif
