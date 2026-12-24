#import "TLRPCchannels_updateUsername.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"

@implementation TLRPCchannels_updateUsername

- (int)layerVersion
{
    return 38;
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

@implementation TLRPCchannels_updateUsername$channels_updateUsername

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3514b3deU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x83bc28baU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_updateUsername$channels_updateUsername *instance = [[TLRPCchannels_updateUsername$channels_updateUsername alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setUsername:metaObject->getString((int32_t)0x626830caU)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.username;
        values->insert(std::make_pair((int32_t)0x626830caU, slot));
    }
}

@end
