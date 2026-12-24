#import "TLChannelAdminLogEvent.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLChannelAdminLogEventAction.h"

@implementation TLChannelAdminLogEvent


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

@implementation TLChannelAdminLogEvent$channelAdminLogEvent

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3b5a3e40U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xea4139daU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChannelAdminLogEvent$channelAdminLogEvent *instance = [[TLChannelAdminLogEvent$channelAdminLogEvent alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setAction:metaObject->getObject((int32_t)0xc2d4a0f7U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.action;
        values->insert(std::make_pair((int32_t)0xc2d4a0f7U, slot));
    }
}

@end

