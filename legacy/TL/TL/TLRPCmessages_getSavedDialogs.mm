#import "TLRPCmessages_getSavedDialogs.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLmessages_SavedDialogs.h"

@implementation TLRPCmessages_getSavedDialogs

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
    return [TLmessages_SavedDialogs class];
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

@implementation TLRPCmessages_getSavedDialogs$messages_getSavedDialogs

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1e91fc99U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x49f8b434U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_getSavedDialogs$messages_getSavedDialogs *instance = [[TLRPCmessages_getSavedDialogs$messages_getSavedDialogs alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setParent_peer:metaObject->getObject((int32_t)0x6b8ffdf3U)];
    [instance setOffset_date:metaObject->getInt32((int32_t)0xe37adfc2U)];
    [instance setOffset_id:metaObject->getInt32((int32_t)0x1120a8cdU)];
    [instance setOffset_peer:metaObject->getObject((int32_t)0xfcfce48fU)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
    [instance setN_hash:metaObject->getInt64((int32_t)0xc152e470U)];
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
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.parent_peer;
        values->insert(std::make_pair((int32_t)0x6b8ffdf3U, slot));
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
        values->insert(std::make_pair((int32_t)0xc152e470U, slot));
    }
}

@end
