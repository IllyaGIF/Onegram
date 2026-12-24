#import "TLChannelAdminLogEventsFilter.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLChannelAdminLogEventsFilter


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

@implementation TLChannelAdminLogEventsFilter$channelAdminLogEventsFilter

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xea107ae4U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbf0b5d6bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEventsFilter$channelAdminLogEventsFilter *instance = [[TLChannelAdminLogEventsFilter$channelAdminLogEventsFilter alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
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
}

@end
