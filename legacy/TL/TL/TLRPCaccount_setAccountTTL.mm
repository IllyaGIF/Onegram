#import "TLRPCaccount_setAccountTTL.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLAccountDaysTTL.h"

@implementation TLRPCaccount_setAccountTTL

- (int)layerVersion
{
    return 19;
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

@implementation TLRPCaccount_setAccountTTL$account_setAccountTTL

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2442485eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc18e8d78U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_setAccountTTL$account_setAccountTTL *instance = [[TLRPCaccount_setAccountTTL$account_setAccountTTL alloc] init];
    [instance setTtl:metaObject->getObject((int32_t)0x6e7be5afU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.ttl;
        values->insert(std::make_pair((int32_t)0x6e7be5afU, slot));
    }
}

@end
