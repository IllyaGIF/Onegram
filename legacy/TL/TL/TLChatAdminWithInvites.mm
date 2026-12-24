#import "TLChatAdminWithInvites.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLChatAdminWithInvites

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

@implementation TLChatAdminWithInvites$chatAdminWithInvites

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf2ecef23U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9b54a070U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChatAdminWithInvites$chatAdminWithInvites *instance = [[TLChatAdminWithInvites$chatAdminWithInvites alloc] init];
    [instance setAdmin_id:metaObject->getInt64((int32_t)0xdf3d1ee7U)];
    [instance setInvites_count:metaObject->getInt32((int32_t)0x53fb298cU)];
    [instance setRevoked_invites_count:metaObject->getInt32((int32_t)0x999d1b41U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.admin_id;
        values->insert(std::make_pair((int32_t)0xdf3d1ee7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.invites_count;
        values->insert(std::make_pair((int32_t)0x53fb298cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.revoked_invites_count;
        values->insert(std::make_pair((int32_t)0x999d1b41U, slot));
    }
}

@end
