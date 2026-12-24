#import "TLmessages_SavedDialogs.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLmessages_SavedDialogs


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

@implementation TLmessages_SavedDialogs$messages_savedDialogs

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf83ae221U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x586f90e0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_SavedDialogs$messages_savedDialogs *instance = [[TLmessages_SavedDialogs$messages_savedDialogs alloc] init];
    [instance setDialogs:metaObject->getArray((int32_t)0x708be67U)];
    [instance setMessages:metaObject->getArray((int32_t)0x8c97b94fU)];
    [instance setChats:metaObject->getArray((int32_t)0x4240ad02U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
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
}

@end

@implementation TLmessages_SavedDialogs$messages_savedDialogsSlice

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x44ba9dd9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1c4b899dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_SavedDialogs$messages_savedDialogsSlice *instance = [[TLmessages_SavedDialogs$messages_savedDialogsSlice alloc] init];
    [instance setCount:metaObject->getInt32((int32_t)0x5fa6aa74U)];
    [instance setDialogs:metaObject->getArray((int32_t)0x708be67U)];
    [instance setMessages:metaObject->getArray((int32_t)0x8c97b94fU)];
    [instance setChats:metaObject->getArray((int32_t)0x4240ad02U)];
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
}

@end

@implementation TLmessages_SavedDialogs$messages_savedDialogsNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc01f6fe8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1049b875U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_SavedDialogs$messages_savedDialogsNotModified *instance = [[TLmessages_SavedDialogs$messages_savedDialogsNotModified alloc] init];
    [instance setCount:metaObject->getInt32((int32_t)0x5fa6aa74U)];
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
}

@end
