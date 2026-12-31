#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>

@class SSignal;

@interface TGOpenStreetMapTileStore : NSObject

+ (instancetype)instance;

- (UIImage *)cachedTileWithX:(NSInteger)x y:(NSInteger)y zoom:(NSInteger)zoom;
- (SSignal *)tileWithX:(NSInteger)x y:(NSInteger)y zoom:(NSInteger)zoom;
- (SSignal *)mapImageWithCenter:(CLLocationCoordinate2D)center zoom:(NSInteger)zoom size:(CGSize)size;

@end
