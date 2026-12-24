#import "TLRPCrpc_drop_answer.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLRpcDropAnswer.h"

@implementation TLRPCrpc_drop_answer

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
    return [TLRpcDropAnswer class];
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

@implementation TLRPCrpc_drop_answer$rpc_drop_answer

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x58e4a740U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3d4df5cfU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCrpc_drop_answer$rpc_drop_answer *instance = [[TLRPCrpc_drop_answer$rpc_drop_answer alloc] init];
    [instance setReq_msg_id:metaObject->getInt64((int32_t)0x96e02a8bU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.req_msg_id;
        values->insert(std::make_pair((int32_t)0x96e02a8bU, slot));
    }
}

@end
