#import "TLUpdates.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLUpdate.h"

@implementation TLUpdates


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

@implementation TLUpdates$updatesTooLong

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe317af7eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbd35b7eeU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUpdates$updatesTooLong *instance = [[TLUpdates$updatesTooLong alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUpdates$updateShort

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x78d4dec1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xccd3026bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdates$updateShort *instance = [[TLUpdates$updateShort alloc] init];
    [instance setUpdate:metaObject->getObject((int32_t)0x88b36c62U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.update;
        values->insert(std::make_pair((int32_t)0x88b36c62U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
}

@end

@implementation TLUpdates$updatesCombined

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x725b04c3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x83479e5fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdates$updatesCombined *instance = [[TLUpdates$updatesCombined alloc] init];
    [instance setUpdates:metaObject->getArray((int32_t)0x9ae046f4U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    [instance setChats:metaObject->getArray((int32_t)0x4240ad02U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setSeq_start:metaObject->getInt32((int32_t)0x4cae688bU)];
    [instance setSeq:metaObject->getInt32((int32_t)0xc769ed79U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.updates;
        values->insert(std::make_pair((int32_t)0x9ae046f4U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.chats;
        values->insert(std::make_pair((int32_t)0x4240ad02U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.seq_start;
        values->insert(std::make_pair((int32_t)0x4cae688bU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.seq;
        values->insert(std::make_pair((int32_t)0xc769ed79U, slot));
    }
}

@end

@implementation TLUpdates$updates

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x74ae4240U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9ae046f4U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUpdates$updates *instance = [[TLUpdates$updates alloc] init];
    [instance setUpdates:metaObject->getArray((int32_t)0x9ae046f4U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    [instance setChats:metaObject->getArray((int32_t)0x4240ad02U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setSeq:metaObject->getInt32((int32_t)0xc769ed79U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.updates;
        values->insert(std::make_pair((int32_t)0x9ae046f4U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.chats;
        values->insert(std::make_pair((int32_t)0x4240ad02U, slot));
    }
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
