#import "TLInputDialogPeer.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"

@implementation TLInputDialogPeer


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

@implementation TLInputDialogPeer$inputDialogPeerFeed

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2c38b8cfU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x0321e581U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputDialogPeer$inputDialogPeerFeed *instance = [[TLInputDialogPeer$inputDialogPeerFeed alloc] init];
    [instance setFeed_id:metaObject->getInt32((int32_t)0xf204bed5U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.feed_id;
        values->insert(std::make_pair((int32_t)0xf204bed5U, slot));
    }
}

@end

@implementation TLInputDialogPeer$inputDialogPeer

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfcaafeb7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x66e410beU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputDialogPeer$inputDialogPeer *instance = [[TLInputDialogPeer$inputDialogPeer alloc] init];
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
