#import "TLmessages_ChatAdminsWithInvites.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLmessages_ChatAdminsWithInvites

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

@implementation TLmessages_ChatAdminsWithInvites$messages_chatAdminsWithInvites

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb69b72d7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd158063cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_ChatAdminsWithInvites$messages_chatAdminsWithInvites *instance = [[TLmessages_ChatAdminsWithInvites$messages_chatAdminsWithInvites alloc] init];
    [instance setAdmins:metaObject->getArray((int32_t)0x32ffdf76U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.admins;
        values->insert(std::make_pair((int32_t)0x32ffdf76U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
