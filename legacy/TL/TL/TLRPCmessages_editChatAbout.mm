#import "TLRPCmessages_editChatAbout.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPeer.h"

@implementation TLRPCmessages_editChatAbout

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

@implementation TLRPCmessages_editChatAbout$messages_editChatAbout

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdef60797U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa79b4c68U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_editChatAbout$messages_editChatAbout *instance = [[TLRPCmessages_editChatAbout$messages_editChatAbout alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setAbout:metaObject->getString((int32_t)0xdf4f0b19U)];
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
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.about;
        values->insert(std::make_pair((int32_t)0xdf4f0b19U, slot));
    }
}

@end
