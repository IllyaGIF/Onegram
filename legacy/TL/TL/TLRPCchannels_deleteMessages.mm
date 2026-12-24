#import "TLRPCchannels_deleteMessages.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"
#import "TLmessages_AffectedMessages.h"

@implementation TLRPCchannels_deleteMessages

- (int)layerVersion
{
    return 38;
}

- (int)impliedResponseSignature
{
    return (int)0x84d19185U;
}

- (Class)responseClass
{
    return [TLmessages_AffectedMessages class];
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

@implementation TLRPCchannels_deleteMessages$channels_deleteMessages

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x84c1fd4eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf15395a8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_deleteMessages$channels_deleteMessages *instance = [[TLRPCchannels_deleteMessages$channels_deleteMessages alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setN_id:metaObject->getArray((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.channel;
        values->insert(std::make_pair((int32_t)0xe11f3d41U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end
