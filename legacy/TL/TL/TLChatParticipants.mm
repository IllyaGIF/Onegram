#import "TLChatParticipants.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLChatParticipants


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

@implementation TLChatParticipants$chatParticipants

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3f460fedU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x520973aeU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChatParticipants$chatParticipants *instance = [[TLChatParticipants$chatParticipants alloc] init];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    [instance setParticipants:metaObject->getArray((int32_t)0xe0e25c28U)];
    [instance setVersion:metaObject->getInt32((int32_t)0x4ea810e9U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.chat_id;
        values->insert(std::make_pair((int32_t)0x7234457cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.participants;
        values->insert(std::make_pair((int32_t)0xe0e25c28U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.version;
        values->insert(std::make_pair((int32_t)0x4ea810e9U, slot));
    }
}

@end

