#import "TLChatInvite.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLChat.h"
#import "TLChatPhoto.h"

@implementation TLChatInvite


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

@implementation TLChatInvite$chatInviteAlready

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5a686d7cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1601d4c5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChatInvite$chatInviteAlready *instance = [[TLChatInvite$chatInviteAlready alloc] init];
    [instance setChat:metaObject->getObject((int32_t)0xa8950b16U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.chat;
        values->insert(std::make_pair((int32_t)0xa8950b16U, slot));
    }
}

@end

@implementation TLChatInvite$chatInviteMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7b4b5b37U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9906c635U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChatInvite$chatInviteMeta *instance = [[TLChatInvite$chatInviteMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
    [instance setPhoto:metaObject->getObject((int32_t)0xe6c52372U)];
    [instance setParticipants_count:metaObject->getInt32((int32_t)0xeb6aa445U)];
    [instance setParticipants:metaObject->getArray((int32_t)0xe0e25c28U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.photo;
        values->insert(std::make_pair((int32_t)0xe6c52372U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.participants_count;
        values->insert(std::make_pair((int32_t)0xeb6aa445U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.participants;
        values->insert(std::make_pair((int32_t)0xe0e25c28U, slot));
    }
}

@end
