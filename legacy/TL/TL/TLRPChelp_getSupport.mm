#import "TLRPChelp_getSupport.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLhelp_Support.h"

@implementation TLRPChelp_getSupport

- (int)layerVersion
{
    return 12;
}

- (int)impliedResponseSignature
{
    return (int)0x17c6b5f6U;
}

- (Class)responseClass
{
    return [TLhelp_Support class];
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (int32_t)TLconstructorSignature
{
    return 0;
}

@end

@implementation TLRPChelp_getSupport$help_getSupport

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9cdf08cdU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x98d22080U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPChelp_getSupport$help_getSupport *instance = [[TLRPChelp_getSupport$help_getSupport alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
