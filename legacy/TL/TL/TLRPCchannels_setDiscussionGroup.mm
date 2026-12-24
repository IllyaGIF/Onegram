#import "TLRPCchannels_setDiscussionGroup.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"

@implementation TLRPCchannels_setDiscussionGroup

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

@implementation TLRPCchannels_setDiscussionGroup$channels_setDiscussionGroup

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x40582bb2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9b5080ddU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_setDiscussionGroup$channels_setDiscussionGroup *instance = [[TLRPCchannels_setDiscussionGroup$channels_setDiscussionGroup alloc] init];
    [instance setBroadcast:metaObject->getObject((int32_t)0x325b36bU)];
    [instance setGroup:metaObject->getObject((int32_t)0x5a6e0b4U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.broadcast;
        values->insert(std::make_pair((int32_t)0x325b36bU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.group;
        values->insert(std::make_pair((int32_t)0x5a6e0b4U, slot));
    }
}

@end
