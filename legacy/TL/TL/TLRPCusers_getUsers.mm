#import "TLRPCusers_getUsers.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCusers_getUsers

- (int)layerVersion
{
    return 8;
}

- (int)impliedResponseSignature
{
    return (int)0x3e274d79U;
}

- (Class)responseClass
{
    return [NSArray class];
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

@implementation TLRPCusers_getUsers$users_getUsers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd91a548U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x61bc1078U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCusers_getUsers$users_getUsers *instance = [[TLRPCusers_getUsers$users_getUsers alloc] init];
    [instance setN_id:metaObject->getArray((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end
