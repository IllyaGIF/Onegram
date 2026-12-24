#import "TLRPCphone_getCallConfig.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLDataJSON.h"

@implementation TLRPCphone_getCallConfig

- (int)layerVersion
{
    return 64;
}

- (int)impliedResponseSignature
{
    return (int)0x7d748d04U;
}

- (Class)responseClass
{
    return [TLDataJSON class];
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

@implementation TLRPCphone_getCallConfig$phone_getCallConfig

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x55451fa9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x28c34829U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCphone_getCallConfig$phone_getCallConfig *instance = [[TLRPCphone_getCallConfig$phone_getCallConfig alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
