#import "TLRPCaccount_getNotifySettings.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputNotifyPeer.h"
#import "TLPeerNotifySettings.h"

@implementation TLRPCaccount_getNotifySettings

- (int)layerVersion
{
    return 8;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLPeerNotifySettings class];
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

@implementation TLRPCaccount_getNotifySettings$account_getNotifySettings

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x12b3ad31U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2d42db16U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_getNotifySettings$account_getNotifySettings *instance = [[TLRPCaccount_getNotifySettings$account_getNotifySettings alloc] init];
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
