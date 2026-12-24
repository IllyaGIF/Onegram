#import "TLRPCmessages_searchGlobal.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"
#import "TLInputPeer.h"
#import "TLMessagesFilter.h"
#import "TLmessages_Messages.h"

@implementation TLRPCmessages_searchGlobal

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

@implementation TLRPCmessages_searchGlobal$messages_searchGlobal

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6126a43cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x43461509U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_searchGlobal$messages_searchGlobal *instance = [[TLRPCmessages_searchGlobal$messages_searchGlobal alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setFolder_id:metaObject->getInt32((int32_t)0xa8f1f444U)];
    [instance setCommunity:metaObject->getObject((int32_t)0x5ce8ef8U)];
    [instance setQ:metaObject->getString((int32_t)0xcd45cb1cU)];
    [instance setFilter:metaObject->getObject((int32_t)0x834de586U)];
    [instance setMin_date:metaObject->getInt32((int32_t)0x5d407234U)];
    [instance setMax_date:metaObject->getInt32((int32_t)0xf4d47b51U)];
    [instance setOffset_rate:metaObject->getInt32((int32_t)0x3f7b18d9U)];
    [instance setOffset_peer:metaObject->getObject((int32_t)0xfcfce48fU)];
    [instance setOffset_id:metaObject->getInt32((int32_t)0x1120a8cdU)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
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
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.folder_id;
        values->insert(std::make_pair((int32_t)0xa8f1f444U, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.community;
        values->insert(std::make_pair((int32_t)0x5ce8ef8U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.q;
        values->insert(std::make_pair((int32_t)0xcd45cb1cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.filter;
        values->insert(std::make_pair((int32_t)0x834de586U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.min_date;
        values->insert(std::make_pair((int32_t)0x5d407234U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.max_date;
        values->insert(std::make_pair((int32_t)0xf4d47b51U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.offset_rate;
        values->insert(std::make_pair((int32_t)0x3f7b18d9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.offset_peer;
        values->insert(std::make_pair((int32_t)0xfcfce48fU, slot));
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
        slot.primitive.int32Value = self.limit;
        values->insert(std::make_pair((int32_t)0xb8433fcaU, slot));
    }
}

@end
