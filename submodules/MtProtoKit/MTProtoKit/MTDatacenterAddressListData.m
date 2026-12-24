#import "MTDatacenterAddressListData.h"

@implementation MTDatacenterAddressListData

- (instancetype)initWithAddressList:(NSDictionary *)addresses
{
    self = [super init];
    if (self != nil)
    {
        _addressList = addresses;
    }
    return self;
}

- (NSString *)description {
    return _addressList.description;
}

@end
