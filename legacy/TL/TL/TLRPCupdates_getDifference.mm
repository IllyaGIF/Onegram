#import "TLRPCupdates_getDifference.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLupdates_Difference.h"

@implementation TLRPCupdates_getDifference


- (Class)responseClass
{
    return [TLupdates_Difference class];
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

@implementation TLRPCupdates_getDifference$updates_getDifference

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x19c2f763U;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCupdates_getDifference$updates_getDifference *instance = [[TLRPCupdates_getDifference$updates_getDifference alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setPts:metaObject->getInt32((int32_t)0x4fc5f572U)];
    [instance setPts_limit:metaObject->getInt32((int32_t)0x68d4ea5fU)];
    [instance setPts_total_limit:metaObject->getInt32((int32_t)0x0f4d5d27U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setQts:metaObject->getInt32((int32_t)0x3c528e55U)];
    [instance setQts_limit:metaObject->getInt32((int32_t)0x6c0132caU)];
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
        slot.primitive.int32Value = self.pts;
        values->insert(std::make_pair((int32_t)0x4fc5f572U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_limit;
        values->insert(std::make_pair((int32_t)0x68d4ea5fU, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.pts_total_limit;
        values->insert(std::make_pair((int32_t)0x0f4d5d27U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.qts;
        values->insert(std::make_pair((int32_t)0x3c528e55U, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.qts_limit;
        values->insert(std::make_pair((int32_t)0x6c0132caU, slot));
    }
}

- (void)TLserialize:(NSOutputStream *)stream
{
    bool hasPtsLimit = self.pts_limit != 0;
    bool hasPtsTotalLimit = self.pts_total_limit != 0;
    bool hasQtsLimit = self.qts_limit != 0;
    self.flags = (hasPtsTotalLimit ? 1 : 0) | (hasPtsLimit ? 2 : 0) | (hasQtsLimit ? 4 : 0);

    [stream writeInt32:self.flags];
    [stream writeInt32:self.pts];
    if (hasPtsLimit)
        [stream writeInt32:self.pts_limit];
    if (hasPtsTotalLimit)
        [stream writeInt32:self.pts_total_limit];
    [stream writeInt32:self.date];
    [stream writeInt32:self.qts];
    if (hasQtsLimit)
        [stream writeInt32:self.qts_limit];
}

@end
