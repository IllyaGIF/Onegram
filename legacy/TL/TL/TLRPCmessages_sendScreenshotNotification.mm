#import "TLRPCmessages_sendScreenshotNotification.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"
#import "TLInputReplyTo.h"
#import "TLUpdates.h"

@implementation TLRPCmessages_sendScreenshotNotification

- (int)layerVersion
{
    return 228;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLUpdates class];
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

@implementation TLRPCmessages_sendScreenshotNotification$messages_sendScreenshotNotification

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa1405817U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb97dbb08U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_sendScreenshotNotification$messages_sendScreenshotNotification *instance = [[TLRPCmessages_sendScreenshotNotification$messages_sendScreenshotNotification alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setReply_to:metaObject->getObject((int32_t)0x5776d75aU)];
    [instance setRandom_id:metaObject->getInt64((int32_t)0xca5a160aU)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.reply_to;
        values->insert(std::make_pair((int32_t)0x5776d75aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.random_id;
        values->insert(std::make_pair((int32_t)0xca5a160aU, slot));
    }
}

@end
