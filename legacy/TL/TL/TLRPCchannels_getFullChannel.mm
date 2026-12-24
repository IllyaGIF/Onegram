#import "TLRPCchannels_getFullChannel.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"
#import "TLmessages_ChatFull.h"

@implementation TLRPCchannels_getFullChannel

- (int)layerVersion
{
    return 38;
}

- (int)impliedResponseSignature
{
    return (int)0xe5d7d19cU;
}

- (Class)responseClass
{
    return [TLmessages_ChatFull class];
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

@implementation TLRPCchannels_getFullChannel$channels_getFullChannel

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8736a09U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1851eb5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_getFullChannel$channels_getFullChannel *instance = [[TLRPCchannels_getFullChannel$channels_getFullChannel alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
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
}

@end
