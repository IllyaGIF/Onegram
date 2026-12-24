#import "TLRPCphone_confirmCall.h"
#import "TLRPCphone_sendSignalingData.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPhoneCall.h"
#import "TLPhoneCallProtocol.h"
#import "TLphone_PhoneCall.h"
#import "TLBool.h"

static void OGTLInsertNativeField(std::map<int32_t, TLConstructedValue> *values, int32_t fieldName, TLConstructedValueType valueType, id nativeObject)
{
    TLConstructedValue slot;
    slot.type = valueType;
    slot.nativeObject = nativeObject;
    values->insert(std::make_pair(fieldName, slot));
}

@implementation TLRPCphone_confirmCall


- (Class)responseClass
{
    return [TLphone_PhoneCall class];
}

- (int)impliedResponseSignature
{
    return (int)0xec82e140;
}

- (int)layerVersion
{
    return 92;
}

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

@implementation TLRPCphone_sendSignalingData : TLMetaRpc


- (Class)responseClass
{
    return [TLBool class];
}

- (int)impliedResponseSignature
{
    return (int)0x997275b5U;
}

- (int)layerVersion
{
    return 117;
}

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

@implementation TLRPCphone_sendSignalingData$phone_sendSignalingData

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xff7a9383U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x19468a40U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_sendSignalingData$phone_sendSignalingData *instance = [[TLRPCphone_sendSignalingData$phone_sendSignalingData alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setData:metaObject->getBytes((int32_t)0xa361765dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    OGTLInsertNativeField(values, (int32_t)0x9344c37dU, TLConstructedValueTypeObject, self.peer);
    OGTLInsertNativeField(values, (int32_t)0xa361765dU, TLConstructedValueTypeBytes, self.data);
}

@end

@implementation TLRPCphone_confirmCall$phone_confirmCall

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2efe1722U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x753ccb0eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_confirmCall$phone_confirmCall *instance = [[TLRPCphone_confirmCall$phone_confirmCall alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setG_a:metaObject->getBytes((int32_t)0xa6887fe5U)];
    [instance setKey_fingerprint:metaObject->getInt64((int32_t)0x3633de43U)];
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
        slot.nativeObject = self.g_a;
        values->insert(std::make_pair((int32_t)0xa6887fe5U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.key_fingerprint;
        values->insert(std::make_pair((int32_t)0x3633de43U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.protocol;
        values->insert(std::make_pair((int32_t)0xd45aa5f2U, slot));
    }
}

@end
