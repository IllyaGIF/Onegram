#import "TLRPCmessages_deleteRevokedExportedChatInvites.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLInputUser.h"

@implementation TLRPCmessages_deleteRevokedExportedChatInvites

- (int)layerVersion
{
    return 233;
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

@implementation TLRPCmessages_deleteRevokedExportedChatInvites$messages_deleteRevokedExportedChatInvites

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x56987bd5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcb0da26aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_deleteRevokedExportedChatInvites$messages_deleteRevokedExportedChatInvites *instance = [[TLRPCmessages_deleteRevokedExportedChatInvites$messages_deleteRevokedExportedChatInvites alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setAdmin_id:metaObject->getObject((int32_t)0xdf3d1ee7U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.admin_id;
        values->insert(std::make_pair((int32_t)0xdf3d1ee7U, slot));
    }
}

@end
