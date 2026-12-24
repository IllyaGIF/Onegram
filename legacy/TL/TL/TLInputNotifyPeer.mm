#import "TLInputNotifyPeer.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"

@implementation TLInputNotifyPeer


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

@implementation TLInputNotifyPeer$inputNotifyPeer

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb8bc5b0cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb7c88cfbU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputNotifyPeer$inputNotifyPeer *instance = [[TLInputNotifyPeer$inputNotifyPeer alloc] init];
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

@implementation TLInputNotifyPeer$inputNotifyUsers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x193b4417U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8682a419U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputNotifyPeer$inputNotifyUsers *instance = [[TLInputNotifyPeer$inputNotifyUsers alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputNotifyPeer$inputNotifyChats

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4a95e84eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xdf8b004eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputNotifyPeer$inputNotifyChats *instance = [[TLInputNotifyPeer$inputNotifyChats alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputNotifyPeer$inputNotifyBroadcasts

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xb1db7c7eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4e013e4fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputNotifyPeer$inputNotifyBroadcasts *instance = [[TLInputNotifyPeer$inputNotifyBroadcasts alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
