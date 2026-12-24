#import "TLRPCmessages_getDialogs.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLmessages_Dialogs.h"

@implementation TLRPCmessages_getDialogsMeta

- (Class)responseClass
{
    return [TLmessages_Dialogs class];
}

- (int)impliedResponseSignature
{
    return 0;
}

- (int)layerVersion
{
    return 61;
}

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa0f4cb4fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x91f2a746U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_getDialogsMeta *instance = [[TLRPCmessages_getDialogsMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setFolder_id:metaObject->getInt32((int32_t)0xa8f1f444U)];
    [instance setOffset_date:metaObject->getInt32((int32_t)0xe37adfc2U)];
    [instance setOffset_id:metaObject->getInt32((int32_t)0x1120a8cdU)];
    [instance setOffset_peer:metaObject->getObject((int32_t)0xfcfce48fU)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
    [instance setN_hash:metaObject->getInt64((int32_t)0xec5a7d63U)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.folder_id;
        values->insert(std::make_pair((int32_t)0xa8f1f444U, slot));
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
        slot.primitive.int32Value = self.offset_id;
        values->insert(std::make_pair((int32_t)0x1120a8cdU, slot));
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
        slot.primitive.int32Value = self.limit;
        values->insert(std::make_pair((int32_t)0xb8433fcaU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_hash;
        values->insert(std::make_pair((int32_t)0xec5a7d63U, slot));
    }
}

@end
