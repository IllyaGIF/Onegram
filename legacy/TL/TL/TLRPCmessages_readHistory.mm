#import "TLRPCmessages_readHistory.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLmessages_AffectedMessages.h"

@implementation TLRPCmessages_readHistory


- (Class)responseClass
{
    return [TLmessages_AffectedMessages class];
}

- (int)impliedResponseSignature
{
    return (int)0x84d19185;
}

- (int)layerVersion
{
    return 51;
}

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

@implementation TLRPCmessages_readHistory$messages_readHistory

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x0e306d3aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x594626ceU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_readHistory$messages_readHistory *instance = [[TLRPCmessages_readHistory$messages_readHistory alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setMax_id:metaObject->getInt32((int32_t)0xe2c00aceU)];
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
        slot.primitive.int32Value = self.max_id;
        values->insert(std::make_pair((int32_t)0xe2c00aceU, slot));
    }
}

@end
