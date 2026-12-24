#import "TLcontacts_TopPeers.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLcontacts_TopPeers


- (int32_t)TLconstructorSignature
{
    return 0;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}


@end

@implementation TLcontacts_TopPeers$contacts_topPeersNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xde266ef5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x117aade4U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLcontacts_TopPeers$contacts_topPeersNotModified *instance = [[TLcontacts_TopPeers$contacts_topPeersNotModified alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLcontacts_TopPeers$contacts_topPeers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x70b772a8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x53b8afb8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLcontacts_TopPeers$contacts_topPeers *instance = [[TLcontacts_TopPeers$contacts_topPeers alloc] init];
    [instance setCategories:metaObject->getArray((int32_t)0xbf9f79e5U)];
    [instance setChats:metaObject->getArray((int32_t)0x4240ad02U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.categories;
        values->insert(std::make_pair((int32_t)0xbf9f79e5U, slot));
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

@implementation TLcontacts_TopPeers$contacts_topPeersDisabled

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb52c939dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc8e1bdfeU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLcontacts_TopPeers$contacts_topPeersDisabled *instance = [[TLcontacts_TopPeers$contacts_topPeersDisabled alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
