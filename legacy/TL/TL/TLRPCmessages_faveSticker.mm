#import "TLRPCmessages_faveSticker.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputDocument.h"

@implementation TLRPCmessages_faveSticker

- (int)layerVersion
{
    return 71;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [NSNumber class];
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

@implementation TLRPCmessages_faveSticker$messages_faveSticker

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb9ffc55bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x39c46b9aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_faveSticker$messages_faveSticker *instance = [[TLRPCmessages_faveSticker$messages_faveSticker alloc] init];
    [instance setN_id:metaObject->getObject((int32_t)0x7a5601fbU)];
    [instance setUnfave:metaObject->getBool((int32_t)0x7d88abaeU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.unfave;
        values->insert(std::make_pair((int32_t)0x7d88abaeU, slot));
    }
}

@end
