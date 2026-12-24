#import "TLRPCchannels_editAdmin.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLChatAdminRights.h"
#import "TLInputChannel.h"
#import "TLInputUser.h"
#import "TLUpdates.h"

@implementation TLRPCchannels_editAdmin

- (int)layerVersion
{
    return 228;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLUpdates class];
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

@implementation TLRPCchannels_editAdmin$channels_editAdmin

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9a98ad68U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcdb8de75U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_editAdmin$channels_editAdmin *instance = [[TLRPCchannels_editAdmin$channels_editAdmin alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setUser_id:metaObject->getObject((int32_t)0xafdf4073U)];
    [instance setAdmin_rights:metaObject->getObject((int32_t)0x86c3114fU)];
    [instance setRank:metaObject->getString((int32_t)0x89ff708U)];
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
        slot.nativeObject = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.admin_rights;
        values->insert(std::make_pair((int32_t)0x86c3114fU, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.rank;
        values->insert(std::make_pair((int32_t)0x89ff708U, slot));
    }
}

@end
