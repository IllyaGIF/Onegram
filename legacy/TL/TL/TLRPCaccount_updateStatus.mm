#import "TLRPCaccount_updateStatus.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCaccount_updateStatus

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

@implementation TLRPCaccount_updateStatus$account_updateStatus

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6628562cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xfded5077U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_updateStatus$account_updateStatus *instance = [[TLRPCaccount_updateStatus$account_updateStatus alloc] init];
    [instance setOffline:metaObject->getBool((int32_t)0x4b79ae7eU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.offline;
        values->insert(std::make_pair((int32_t)0x4b79ae7eU, slot));
    }
}

@end
