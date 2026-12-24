#import "TLhelp_PromoData.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPeer.h"

@implementation TLhelp_PromoData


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

@implementation TLhelp_PromoData$help_promoDataEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x98f6ac75U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xef297b1fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLhelp_PromoData$help_promoDataEmpty *instance = [[TLhelp_PromoData$help_promoDataEmpty alloc] init];
    [instance setExpires:metaObject->getInt32((int32_t)0x4743fb6bU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.expires;
        values->insert(std::make_pair((int32_t)0x4743fb6bU, slot));
    }
}

@end

@implementation TLhelp_PromoData$help_promoData

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8a4d87aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x342f3742U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLhelp_PromoData$help_promoData *instance = [[TLhelp_PromoData$help_promoData alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setExpires:metaObject->getInt32((int32_t)0x4743fb6bU)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setPsa_type:metaObject->getString((int32_t)0x92938dd4U)];
    [instance setPsa_message:metaObject->getString((int32_t)0xbf2dfaa9U)];
    [instance setPending_suggestions:metaObject->getArray((int32_t)0xfae8fba3U)];
    [instance setDismissed_suggestions:metaObject->getArray((int32_t)0x516a9e2aU)];
    [instance setCustom_pending_suggestion:metaObject->getObject((int32_t)0xa8690817U)];
    [instance setChats:metaObject->getArray((int32_t)0x4240ad02U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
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
        slot.primitive.int32Value = self.expires;
        values->insert(std::make_pair((int32_t)0x4743fb6bU, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.psa_type;
        values->insert(std::make_pair((int32_t)0x92938dd4U, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.psa_message;
        values->insert(std::make_pair((int32_t)0xbf2dfaa9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.pending_suggestions;
        values->insert(std::make_pair((int32_t)0xfae8fba3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.dismissed_suggestions;
        values->insert(std::make_pair((int32_t)0x516a9e2aU, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.custom_pending_suggestion;
        values->insert(std::make_pair((int32_t)0xa8690817U, slot));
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
