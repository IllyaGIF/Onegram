#import "TLRPCmessages_saveGif.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputDocument.h"

@implementation TLRPCmessages_saveGif

- (int)layerVersion
{
    return 44;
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

@implementation TLRPCmessages_saveGif$messages_saveGif

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x327a30cbU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x23635cd6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_saveGif$messages_saveGif *instance = [[TLRPCmessages_saveGif$messages_saveGif alloc] init];
    [instance setN_id:metaObject->getObject((int32_t)0x7a5601fbU)];
    [instance setUnsave:metaObject->getBool((int32_t)0xb4a6ae0cU)];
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
        slot.primitive.boolValue = self.unsave;
        values->insert(std::make_pair((int32_t)0xb4a6ae0cU, slot));
    }
}

@end
