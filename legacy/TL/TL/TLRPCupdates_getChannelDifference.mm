#import "TLRPCupdates_getChannelDifference.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"
#import "../TLMetaClassStore.h"

#import "TLInputChannel.h"
#import "TLChannelMessagesFilter.h"
#import "TLupdates_ChannelDifference.h"

@implementation TLRPCupdates_getChannelDifference


- (Class)responseClass
{
    return [TLupdates_ChannelDifference class];
}

- (int)impliedResponseSignature
{
    return 0;
}

- (int)layerVersion
{
    return 214;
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

@implementation TLRPCupdates_getChannelDifference$updates_getChannelDifference

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x03173d78U;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCupdates_getChannelDifference$updates_getChannelDifference *instance = [[TLRPCupdates_getChannelDifference$updates_getChannelDifference alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setFilter:metaObject->getObject((int32_t)0x834de586U)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setLimit:metaObject->getInt32((int32_t)0xb8433fcaU)];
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
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.filter;
        values->insert(std::make_pair((int32_t)0x834de586U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.limit;
        values->insert(std::make_pair((int32_t)0xb8433fcaU, slot));
    }
}

- (void)TLserialize:(NSOutputStream *)stream
{
    [stream writeInt32:self.flags];
    TLMetaClassStore::serializeObject(stream, self.channel, true);
    TLMetaClassStore::serializeObject(stream, self.filter, true);
    [stream writeInt32:self.pts];
    [stream writeInt32:self.limit];
}

@end
