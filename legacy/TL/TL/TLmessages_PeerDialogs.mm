#import "TLmessages_PeerDialogs.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLupdates_State.h"

@implementation TLmessages_PeerDialogs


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

@implementation TLmessages_PeerDialogs$messages_peerDialogs

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3371c354U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xad5ec18bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_PeerDialogs$messages_peerDialogs *instance = [[TLmessages_PeerDialogs$messages_peerDialogs alloc] init];
    [instance setDialogs:metaObject->getArray((int32_t)0x708be67U)];
    [instance setMessages:metaObject->getArray((int32_t)0x8c97b94fU)];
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
        slot.nativeObject = self.dialogs;
        values->insert(std::make_pair((int32_t)0x708be67U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.messages;
        values->insert(std::make_pair((int32_t)0x8c97b94fU, slot));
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
