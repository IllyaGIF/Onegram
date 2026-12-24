#import "TLRPCdestroy_session.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLDestroySessionRes.h"

@implementation TLRPCdestroy_session

- (int)layerVersion
{
    return 0;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLDestroySessionRes class];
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

@implementation TLRPCdestroy_session$destroy_session

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe7512126U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7b8fe314U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCdestroy_session$destroy_session *instance = [[TLRPCdestroy_session$destroy_session alloc] init];
    [instance setSession_id:metaObject->getInt64((int32_t)0xacf0d2ddU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.session_id;
        values->insert(std::make_pair((int32_t)0xacf0d2ddU, slot));
    }
}

@end
