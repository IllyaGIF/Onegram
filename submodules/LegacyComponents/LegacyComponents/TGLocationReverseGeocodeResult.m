#import "TGLocationReverseGeocodeResult.h"

@implementation TGLocationReverseGeocodeResult

#if !defined(ONEGRAM_ARMV6)

+ (TGLocationReverseGeocodeResult *)reverseGeocodeResultWithPlacemark:(CLPlacemark *)placemark
{
    TGLocationReverseGeocodeResult *result = [[TGLocationReverseGeocodeResult alloc] init];
    result->_country = placemark.country;
    result->_countryAbbr = placemark.ISOcountryCode;
    result->_state = placemark.administrativeArea;
    result->_city = placemark.locality;
    result->_district = placemark.subLocality;
    result->_street = placemark.thoroughfare;
    return result;
}

#endif

- (NSString *)displayAddress
{
    if (self.street.length > 0)
        return self.street;
    else if (self.city.length > 0)
        return self.city;
    else if (self.country.length > 0)
        return self.country;
    
    return nil;
}

@end