#import "TLphone_JoinAsPeers.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLphone_JoinAsPeers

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

@implementation TLphone_JoinAsPeers$phone_joinAsPeers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xafe5623fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x74904d3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLphone_JoinAsPeers$phone_joinAsPeers *instance = [[TLphone_JoinAsPeers$phone_joinAsPeers alloc] init];
    [instance setPeers:metaObject->getArray((int32_t)0x7cd8de36U)];
    [instance setChats:metaObject->getArray((int32_t)0x4240ad02U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.peers;
        values->insert(std::make_pair((int32_t)0x7cd8de36U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.chats;
        values->insert(std::make_pair((int32_t)0x4240ad02U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
