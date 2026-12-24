#import "TLphone_GroupCallStreamChannels.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLphone_GroupCallStreamChannels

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

@implementation TLphone_GroupCallStreamChannels$phone_groupCallStreamChannels

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd0e482b2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8a726449U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLphone_GroupCallStreamChannels$phone_groupCallStreamChannels *instance = [[TLphone_GroupCallStreamChannels$phone_groupCallStreamChannels alloc] init];
    [instance setChannels:metaObject->getArray((int32_t)0xae18efdU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.channels;
        values->insert(std::make_pair((int32_t)0xae18efdU, slot));
    }
}

@end
