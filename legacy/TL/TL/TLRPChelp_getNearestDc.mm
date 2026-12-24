#import "TLRPChelp_getNearestDc.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLNearestDc.h"

@implementation TLRPChelp_getNearestDc

- (int)layerVersion
{
    return 8;
}

- (int)impliedResponseSignature
{
    return (int)0x8e1a1775U;
}

- (Class)responseClass
{
    return [TLNearestDc class];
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

@implementation TLRPChelp_getNearestDc$help_getNearestDc

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1fb33026U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xded6b405U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPChelp_getNearestDc$help_getNearestDc *instance = [[TLRPChelp_getNearestDc$help_getNearestDc alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
