#import "TLNotifyPeer.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPeer.h"

@implementation TLNotifyPeer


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

@implementation TLNotifyPeer$notifyPeer

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9fd40bd8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3164b8cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLNotifyPeer$notifyPeer *instance = [[TLNotifyPeer$notifyPeer alloc] init];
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

@implementation TLNotifyPeer$notifyUsers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb4c83b4cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd6283d7fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLNotifyPeer$notifyUsers *instance = [[TLNotifyPeer$notifyUsers alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLNotifyPeer$notifyChats

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc007cec3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xfc446803U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLNotifyPeer$notifyChats *instance = [[TLNotifyPeer$notifyChats alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLNotifyPeer$notifyBroadcasts

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd612e8efU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1bfab52fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLNotifyPeer$notifyBroadcasts *instance = [[TLNotifyPeer$notifyBroadcasts alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
