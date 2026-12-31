#import "TGLocationSignals.h"

#import "LegacyComponentsInternal.h"
#import "TGStringUtils.h"

#import <UIKit/UIKit.h>

#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>
#import "OGPlatformLocation.h"

#import "TGLocationVenue.h"
#import "TGLocationReverseGeocodeResult.h"

@interface TGLocationHelper : NSObject <CLLocationManagerDelegate> {
    CLLocationManager *_locationManager;
    void (^_locationDetermined)(CLLocation *);
    bool _startedUpdating;
}

@end

@implementation TGLocationHelper

- (instancetype)initWithLocationDetermined:(void (^)(CLLocation *))locationDetermined {
    self = [super init];
    if (self != nil) {
        _locationDetermined = [locationDetermined copy];
        
        _locationManager = [[CLLocationManager alloc] init];
        _locationManager.delegate = self;
        _locationManager.distanceFilter = kCLDistanceFilterNone;
        _locationManager.desiredAccuracy = kCLLocationAccuracyBest;
        
        if (OGPlatformLocationAuthorizationAllowsWhenInUse())
            [self startUpdating];
    }
    return self;
}

- (void)dealloc {
    [_locationManager stopUpdatingLocation];
}

- (void)startUpdating {
    if (!_startedUpdating) {
        _startedUpdating = true;
        OGPlatformRequestWhenInUseLocationAuthorization(_locationManager);
        [_locationManager startUpdatingLocation];
    }
}

- (void)applyLocation:(CLLocation *)location {
    if (location != nil && _locationDetermined)
        _locationDetermined(location);
}

- (void)locationManager:(CLLocationManager *)__unused manager didUpdateLocations:(NSArray *)locations {
    [self applyLocation:[locations lastObject]];
}

- (void)locationManager:(CLLocationManager *)__unused manager didUpdateToLocation:(CLLocation *)newLocation fromLocation:(CLLocation *)__unused oldLocation {
    [self applyLocation:newLocation];
}

@end

#if !defined(ONEGRAM_ARMV6)

static SSignal *TGLocationGeocodeSignal(void (^startGeocoding)(CLGeocoder *geocoder, void (^completion)(NSArray *placemarks, NSError *error)))
{
    if (iosMajorVersion() < 5)
        return [SSignal fail:nil];
    
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        CLGeocoder *geocoder = [[CLGeocoder alloc] init];
        startGeocoding(geocoder, ^(NSArray *placemarks, NSError *error)
        {
            if (error != nil || placemarks.count == 0)
                [subscriber putError:error];
            else
            {
                [subscriber putNext:placemarks[0]];
                [subscriber putCompletion];
            }
        });
        
        return [[SBlockDisposable alloc] initWithBlock:^
        {
            [geocoder cancelGeocode];
        }];
    }];
}

#endif

@implementation TGLocationSignals

#if defined(ONEGRAM_ARMV6)

+ (SSignal *)geocodeAddressDictionary:(NSDictionary *)__unused dictionary
{
    return [SSignal fail:nil];
}

+ (SSignal *)reverseGeocodeCoordinate:(CLLocationCoordinate2D)__unused coordinate
{
    return [SSignal fail:nil];
}

#else

+ (SSignal *)geocodeAddressDictionary:(NSDictionary *)dictionary
{
    return TGLocationGeocodeSignal(^(CLGeocoder *geocoder, void (^completion)(NSArray *, NSError *))
    {
        [geocoder geocodeAddressDictionary:dictionary completionHandler:completion];
    });
}

+ (SSignal *)reverseGeocodeCoordinate:(CLLocationCoordinate2D)coordinate
{
    CLLocation *location = [[CLLocation alloc] initWithLatitude:coordinate.latitude longitude:coordinate.longitude];
    return [TGLocationGeocodeSignal(^(CLGeocoder *geocoder, void (^completion)(NSArray *, NSError *))
    {
        [geocoder reverseGeocodeLocation:location completionHandler:completion];
    }) map:^id(CLPlacemark *placemark)
    {
        return [TGLocationReverseGeocodeResult reverseGeocodeResultWithPlacemark:placemark];
    }];
}

#endif

+ (SSignal *)cityForCoordinate:(CLLocationCoordinate2D)coordinate
{
    return [[self reverseGeocodeCoordinate:coordinate] map:^id(TGLocationReverseGeocodeResult *result)
    {
        if (result.city.length != 0)
            return result.city;
        if (result.state.length != 0)
            return result.state;
        return result.country;
    }];
}

+ (SSignal *)driveEta:(CLLocationCoordinate2D)destinationCoordinate
{
    SSignal *unavailable = [SSignal single:@0];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
    if (iosMajorVersion() < 7)
        return unavailable;
    
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        MKPlacemark *destinationPlacemark = [[MKPlacemark alloc] initWithCoordinate:destinationCoordinate addressDictionary:nil];
        MKMapItem *destinationMapItem = [[MKMapItem alloc] initWithPlacemark:destinationPlacemark];
        
        MKDirectionsRequest *request = [[MKDirectionsRequest alloc] init];
        request.source = [MKMapItem mapItemForCurrentLocation];
        request.destination = destinationMapItem;
        request.transportType = MKDirectionsTransportTypeAutomobile;
        request.requestsAlternateRoutes = false;

        MKDirections *directions = [[MKDirections alloc] initWithRequest:request];
        [directions calculateETAWithCompletionHandler:^(MKETAResponse *response, NSError *error)
        {
             if (error != nil)
             {
                 [subscriber putError:error];
                 return;
             }
            
            [subscriber putNext:@(response.expectedTravelTime)];
            [subscriber putCompletion];
        }];
        
        
        return [[SBlockDisposable alloc] initWithBlock:^
        {
            [directions cancel];
        }];
    }];
#else
    (void)destinationCoordinate;
    return unavailable;
#endif
}

#pragma mark -

static CLLocation *lastKnownUserLocation;

+ (void)storeLastKnownUserLocation:(CLLocation *)location
{
    lastKnownUserLocation = location;
}

+ (CLLocation *)lastKnownUserLocation
{
    NSTimeInterval locationAge = -[lastKnownUserLocation.timestamp timeIntervalSinceNow];
    if (locationAge > 600)
        lastKnownUserLocation = nil;
    
    return lastKnownUserLocation;
}

+ (SSignal *)userLocation:(SVariable *)locationRequired {
    return [[[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber) {
        TGLocationHelper *helper = [[TGLocationHelper alloc] initWithLocationDetermined:^(CLLocation *location) {
            [subscriber putNext:location];
        }];
        
        id<SDisposable> requiredDisposable = [[[[locationRequired signal] take:1] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next) {
            [helper startUpdating];
        }];
        
        return [[SBlockDisposable alloc] initWithBlock:^{
            [helper description];
            [requiredDisposable dispose];
        }];
    }] startOn:[SQueue mainQueue]];
}

@end
