#import "TLRPCmessages_getHistory.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLmessages_Messages.h"

@implementation TLRPCmessages_getHistory

- (int)layerVersion
{
    return 228;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLmessages_Messages class];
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

@implementation TLRPCmessages_getHistory$messages_getHistory

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4423e6c5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa186939bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_getHistory$messages_getHistory *instance = [[TLRPCmessages_getHistory$messages_getHistory alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setOffset_id:metaObject->getInt32((int32_t)0x1120a8cdU)];
    [instance setOffset_date:metaObject->getInt32((int32_t)0xe37adfc2U)];
    [instance setAdd_offset:metaObject->getInt32((int32_t)0xb3d4dff0U)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
    [instance setMax_id:metaObject->getInt32((int32_t)0xe2c00aceU)];
    [instance setMin_id:metaObject->getInt32((int32_t)0x52b518c0U)];
    [instance setN_hash:metaObject->getInt64((int32_t)0xc152e470U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset_id;
        values->insert(std::make_pair((int32_t)0x1120a8cdU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset_date;
        values->insert(std::make_pair((int32_t)0xe37adfc2U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.add_offset;
        values->insert(std::make_pair((int32_t)0xb3d4dff0U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.limit;
        values->insert(std::make_pair((int32_t)0xb8433fcaU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.max_id;
        values->insert(std::make_pair((int32_t)0xe2c00aceU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.min_id;
        values->insert(std::make_pair((int32_t)0x52b518c0U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_hash;
        values->insert(std::make_pair((int32_t)0xc152e470U, slot));
    }
}

@end
