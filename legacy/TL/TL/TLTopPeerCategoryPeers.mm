#import "TLTopPeerCategoryPeers.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLTopPeerCategory.h"

@implementation TLTopPeerCategoryPeers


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

@implementation TLTopPeerCategoryPeers$topPeerCategoryPeers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfb834291U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd125dd73U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLTopPeerCategoryPeers$topPeerCategoryPeers *instance = [[TLTopPeerCategoryPeers$topPeerCategoryPeers alloc] init];
    [instance setCategory:metaObject->getObject((int32_t)0xa9546794U)];
    [instance setCount:metaObject->getInt32((int32_t)0x5fa6aa74U)];
    [instance setPeers:metaObject->getArray((int32_t)0x7cd8de36U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.category;
        values->insert(std::make_pair((int32_t)0xa9546794U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.count;
        values->insert(std::make_pair((int32_t)0x5fa6aa74U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.peers;
        values->insert(std::make_pair((int32_t)0x7cd8de36U, slot));
    }
}

@end
