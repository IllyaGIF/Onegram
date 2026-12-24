#import "TLRPCchannels_reportAntiSpamFalsePositive.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"

@implementation TLRPCchannels_reportAntiSpamFalsePositive

- (int)layerVersion
{
    return 233;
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

@implementation TLRPCchannels_reportAntiSpamFalsePositive$channels_reportAntiSpamFalsePositive

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa850a693U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8bc0dcb1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_reportAntiSpamFalsePositive$channels_reportAntiSpamFalsePositive *instance = [[TLRPCchannels_reportAntiSpamFalsePositive$channels_reportAntiSpamFalsePositive alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setMsg_id:metaObject->getInt32((int32_t)0xf1cc383fU)];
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
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.msg_id;
        values->insert(std::make_pair((int32_t)0xf1cc383fU, slot));
    }
}

@end
