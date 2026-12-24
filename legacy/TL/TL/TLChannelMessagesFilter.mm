#import "TLChannelMessagesFilter.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLChannelMessagesFilter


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

@implementation TLChannelMessagesFilter$channelMessagesFilterEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x94d42ee7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9f28b489U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLChannelMessagesFilter$channelMessagesFilterEmpty *instance = [[TLChannelMessagesFilter$channelMessagesFilterEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLChannelMessagesFilter$channelMessagesFilter

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcd77d957U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x72760d0cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelMessagesFilter$channelMessagesFilter *instance = [[TLChannelMessagesFilter$channelMessagesFilter alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setRanges:metaObject->getArray((int32_t)0x70729714U)];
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
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.ranges;
        values->insert(std::make_pair((int32_t)0x70729714U, slot));
    }
}

@end

@implementation TLChannelMessagesFilter$channelMessagesFilterCollapsed

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfa01232eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc072b842U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLChannelMessagesFilter$channelMessagesFilterCollapsed *instance = [[TLChannelMessagesFilter$channelMessagesFilterCollapsed alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
