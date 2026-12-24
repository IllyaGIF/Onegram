#import "TLRPCmessages_getMessageEditData.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLmessages_MessageEditData.h"

@implementation TLRPCmessages_getMessageEditData

- (int)layerVersion
{
    return 51;
}

- (int)impliedResponseSignature
{
    return (int)0x26b5dde6U;
}

- (Class)responseClass
{
    return [TLmessages_MessageEditData class];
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

@implementation TLRPCmessages_getMessageEditData$messages_getMessageEditData

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfda68d36U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x86e85509U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_getMessageEditData$messages_getMessageEditData *instance = [[TLRPCmessages_getMessageEditData$messages_getMessageEditData alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setN_id:metaObject->getInt32((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end
