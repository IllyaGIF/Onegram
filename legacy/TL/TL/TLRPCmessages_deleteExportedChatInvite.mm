#import "TLRPCmessages_deleteExportedChatInvite.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"

@implementation TLRPCmessages_deleteExportedChatInvite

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

@implementation TLRPCmessages_deleteExportedChatInvite$messages_deleteExportedChatInvite

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd464a42bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbfbc0f11U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_deleteExportedChatInvite$messages_deleteExportedChatInvite *instance = [[TLRPCmessages_deleteExportedChatInvite$messages_deleteExportedChatInvite alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setLink:metaObject->getString((int32_t)0xc58224f9U)];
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
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.link;
        values->insert(std::make_pair((int32_t)0xc58224f9U, slot));
    }
}

@end
