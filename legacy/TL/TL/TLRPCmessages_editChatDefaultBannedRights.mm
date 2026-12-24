#import "TLRPCmessages_editChatDefaultBannedRights.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLChatBannedRights.h"
#import "TLInputPeer.h"
#import "TLUpdates.h"

@implementation TLRPCmessages_editChatDefaultBannedRights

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

@implementation TLRPCmessages_editChatDefaultBannedRights$messages_editChatDefaultBannedRights

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa5866b41U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9f8bb55cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_editChatDefaultBannedRights$messages_editChatDefaultBannedRights *instance = [[TLRPCmessages_editChatDefaultBannedRights$messages_editChatDefaultBannedRights alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setBanned_rights:metaObject->getObject((int32_t)0x7ecb6900U)];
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
        slot.nativeObject = self.banned_rights;
        values->insert(std::make_pair((int32_t)0x7ecb6900U, slot));
    }
}

@end
