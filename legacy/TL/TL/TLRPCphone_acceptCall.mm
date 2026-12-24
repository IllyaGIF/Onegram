#import "TLRPCphone_acceptCall.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPhoneCall.h"
#import "TLPhoneCallProtocol.h"
#import "TLphone_PhoneCall.h"

@implementation TLRPCphone_acceptCall

- (int)layerVersion
{
    return 92;
}

- (int)impliedResponseSignature
{
    return (int)0xec82e140U;
}

- (Class)responseClass
{
    return [TLphone_PhoneCall class];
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

@implementation TLRPCphone_acceptCall$phone_acceptCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3bd2b4a0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xeaead4cbU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_acceptCall$phone_acceptCall *instance = [[TLRPCphone_acceptCall$phone_acceptCall alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setG_b:metaObject->getBytes((int32_t)0x5643e234U)];
    [instance setProtocol:metaObject->getObject((int32_t)0xd45aa5f2U)];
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
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.g_b;
        values->insert(std::make_pair((int32_t)0x5643e234U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.protocol;
        values->insert(std::make_pair((int32_t)0xd45aa5f2U, slot));
    }
}

@end
