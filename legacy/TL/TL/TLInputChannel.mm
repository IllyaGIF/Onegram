#import "TLInputChannel.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLInputChannel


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

@implementation TLInputChannel$inputChannelEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xee8c1e86U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe8e89274U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputChannel$inputChannelEmpty *instance = [[TLInputChannel$inputChannelEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputChannel$inputChannel

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf35aec28U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x59bec2a2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputChannel$inputChannel *instance = [[TLInputChannel$inputChannel alloc] init];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
}

@end
