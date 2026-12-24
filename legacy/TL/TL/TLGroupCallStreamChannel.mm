#import "TLGroupCallStreamChannel.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLGroupCallStreamChannel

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

@implementation TLGroupCallStreamChannel$groupCallStreamChannel

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x80eb48afU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd49ab5baU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLGroupCallStreamChannel$groupCallStreamChannel *instance = [[TLGroupCallStreamChannel$groupCallStreamChannel alloc] init];
    [instance setChannel:metaObject->getInt32((int32_t)0xe11f3d41U)];
    [instance setScale:metaObject->getInt32((int32_t)0xf63dc96U)];
    [instance setLast_timestamp_ms:metaObject->getInt64((int32_t)0x6398c623U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.channel;
        values->insert(std::make_pair((int32_t)0xe11f3d41U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.scale;
        values->insert(std::make_pair((int32_t)0xf63dc96U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.last_timestamp_ms;
        values->insert(std::make_pair((int32_t)0x6398c623U, slot));
    }
}

@end
