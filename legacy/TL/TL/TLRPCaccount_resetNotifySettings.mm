#import "TLRPCaccount_resetNotifySettings.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCaccount_resetNotifySettings

- (int)layerVersion
{
    return 8;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [NSNumber class];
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

@implementation TLRPCaccount_resetNotifySettings$account_resetNotifySettings

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdb7e1747U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x94330ad5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCaccount_resetNotifySettings$account_resetNotifySettings *instance = [[TLRPCaccount_resetNotifySettings$account_resetNotifySettings alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
