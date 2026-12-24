#import "TLRPCphone_inviteToGroupCall.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputGroupCall.h"
#import "TLUpdates.h"

@implementation TLRPCphone_inviteToGroupCall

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

@implementation TLRPCphone_inviteToGroupCall$phone_inviteToGroupCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7b393160U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc79e97adU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_inviteToGroupCall$phone_inviteToGroupCall *instance = [[TLRPCphone_inviteToGroupCall$phone_inviteToGroupCall alloc] init];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.call;
        values->insert(std::make_pair((int32_t)0xd4cc3434U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
