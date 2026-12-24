#import "TLmessages_ChatInviteImporters.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLmessages_ChatInviteImporters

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

@implementation TLmessages_ChatInviteImporters$messages_chatInviteImporters

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x81b6b00aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x20c5128dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_ChatInviteImporters$messages_chatInviteImporters *instance = [[TLmessages_ChatInviteImporters$messages_chatInviteImporters alloc] init];
    [instance setCount:metaObject->getInt32((int32_t)0x5fa6aa74U)];
    [instance setImporters:metaObject->getArray((int32_t)0x840bbc0aU)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.count;
        values->insert(std::make_pair((int32_t)0x5fa6aa74U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.importers;
        values->insert(std::make_pair((int32_t)0x840bbc0aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
