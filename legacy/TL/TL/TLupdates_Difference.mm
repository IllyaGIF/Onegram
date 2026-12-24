#import "TLupdates_Difference.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLupdates_State.h"

@implementation TLupdates_Difference


- (int32_t)TLconstructorSignature
{
    return 0;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}


@end

@implementation TLupdates_Difference$updates_differenceEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5d75a138U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe47016d4U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLupdates_Difference$updates_differenceEmpty *instance = [[TLupdates_Difference$updates_differenceEmpty alloc] init];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setSeq:metaObject->getInt32((int32_t)0xc769ed79U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.seq;
        values->insert(std::make_pair((int32_t)0xc769ed79U, slot));
    }
}

@end

@implementation TLupdates_Difference$updates_difference

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf49ca0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc92fa56dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLupdates_Difference$updates_difference *instance = [[TLupdates_Difference$updates_difference alloc] init];
    [instance setN_new_messages:metaObject->getArray((int32_t)0xe7cf9f7cU)];
    [instance setN_new_encrypted_messages:metaObject->getArray((int32_t)0xff8a59e6U)];
    [instance setOther_updates:metaObject->getArray((int32_t)0x91aa7dcdU)];
    [instance setChats:metaObject->getArray((int32_t)0x4240ad02U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    [instance setState:metaObject->getObject((int32_t)0x449b9b4eU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.n_new_messages;
        values->insert(std::make_pair((int32_t)0xe7cf9f7cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.n_new_encrypted_messages;
        values->insert(std::make_pair((int32_t)0xff8a59e6U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.other_updates;
        values->insert(std::make_pair((int32_t)0x91aa7dcdU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.chats;
        values->insert(std::make_pair((int32_t)0x4240ad02U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.state;
        values->insert(std::make_pair((int32_t)0x449b9b4eU, slot));
    }
}

@end

@implementation TLupdates_Difference$updates_differenceSlice

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa8fb1981U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb6d9f085U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLupdates_Difference$updates_differenceSlice *instance = [[TLupdates_Difference$updates_differenceSlice alloc] init];
    [instance setN_new_messages:metaObject->getArray((int32_t)0xe7cf9f7cU)];
    [instance setN_new_encrypted_messages:metaObject->getArray((int32_t)0xff8a59e6U)];
    [instance setOther_updates:metaObject->getArray((int32_t)0x91aa7dcdU)];
    [instance setChats:metaObject->getArray((int32_t)0x4240ad02U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    [instance setIntermediate_state:metaObject->getObject((int32_t)0xc976b11cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.n_new_messages;
        values->insert(std::make_pair((int32_t)0xe7cf9f7cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.n_new_encrypted_messages;
        values->insert(std::make_pair((int32_t)0xff8a59e6U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.other_updates;
        values->insert(std::make_pair((int32_t)0x91aa7dcdU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.chats;
        values->insert(std::make_pair((int32_t)0x4240ad02U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.intermediate_state;
        values->insert(std::make_pair((int32_t)0xc976b11cU, slot));
    }
}

@end

@implementation TLupdates_Difference$updates_differenceTooLong

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4afe8f6dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3105285bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLupdates_Difference$updates_differenceTooLong *instance = [[TLupdates_Difference$updates_differenceTooLong alloc] init];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
}

@end
