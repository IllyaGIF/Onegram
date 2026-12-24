#import "TLRPCcontacts_resetTopPeerRating.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLTopPeerCategory.h"

@implementation TLRPCcontacts_resetTopPeerRating

- (int)layerVersion
{
    return 52;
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

@implementation TLRPCcontacts_resetTopPeerRating$contacts_resetTopPeerRating

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1ae373acU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb208e389U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCcontacts_resetTopPeerRating$contacts_resetTopPeerRating *instance = [[TLRPCcontacts_resetTopPeerRating$contacts_resetTopPeerRating alloc] init];
    [instance setCategory:metaObject->getObject((int32_t)0xa9546794U)];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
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
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
}

@end
