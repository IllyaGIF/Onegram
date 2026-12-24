#import "TLPeer.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLPeer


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

@implementation TLPeer$peerUser

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9db1bc6dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xceb751baU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPeer$peerUser *instance = [[TLPeer$peerUser alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
}

@end

@implementation TLPeer$peerChat

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbad0e5bbU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6d0b2f31U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPeer$peerChat *instance = [[TLPeer$peerChat alloc] init];
    [instance setChat_id:metaObject->getInt64((int32_t)0x7234457cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.chat_id;
        values->insert(std::make_pair((int32_t)0x7234457cU, slot));
    }
}

@end

@implementation TLPeer$peerChannel

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbddde532U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc6cb4351U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPeer$peerChannel *instance = [[TLPeer$peerChannel alloc] init];
    [instance setChannel_id:metaObject->getInt64((int32_t)0x1cfcdb86U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.channel_id;
        values->insert(std::make_pair((int32_t)0x1cfcdb86U, slot));
    }
}

@end

