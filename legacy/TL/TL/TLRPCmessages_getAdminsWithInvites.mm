#import "TLRPCmessages_getAdminsWithInvites.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLmessages_ChatAdminsWithInvites.h"

@implementation TLRPCmessages_getAdminsWithInvites

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0xb69b72d7U;
}

- (Class)responseClass
{
    return [TLmessages_ChatAdminsWithInvites class];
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

@implementation TLRPCmessages_getAdminsWithInvites$messages_getAdminsWithInvites

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3920e6efU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x20741f5aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_getAdminsWithInvites$messages_getAdminsWithInvites *instance = [[TLRPCmessages_getAdminsWithInvites$messages_getAdminsWithInvites alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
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
}

@end
