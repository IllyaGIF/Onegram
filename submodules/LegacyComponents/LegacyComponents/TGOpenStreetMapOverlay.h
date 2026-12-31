#import <MapKit/MapKit.h>

#if !defined(ONEGRAM_ARMV6)

@interface TGOpenStreetMapOverlay : NSObject <MKOverlay>

@end

@interface TGOpenStreetMapOverlayView : MKOverlayView

@end

#endif
