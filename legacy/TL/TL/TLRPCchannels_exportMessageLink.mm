#import "TLRPCchannels_exportMessageLink.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLExportedMessageLink.h"
#import "TLInputChannel.h"

@implementation TLRPCchannels_exportMessageLink

- (int)layerVersion
{
    return 228;
}

- (int)impliedResponseSignature
{
    return (int)0x5dab1af4U;
}

- (Class)responseClass
{
    return [TLExportedMessageLink class];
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

@implementation TLRPCchannels_exportMessageLink$channels_exportMessageLink

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe63fadebU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xfec5c7bcU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_exportMessageLink$channels_exportMessageLink *instance = [[TLRPCchannels_exportMessageLink$channels_exportMessageLink alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setN_id:metaObject->getInt32((int32_t)0x7a5601fbU)];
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
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.channel;
        values->insert(std::make_pair((int32_t)0xe11f3d41U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end
