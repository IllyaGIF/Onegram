#import "TLPhoneCall.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPhoneCallProtocol.h"
#import "TLPhoneCallDiscardReason.h"
#import "TLPhoneConnection.h"

struct OGCompatCallHeader
{
    int32_t flags;
    int64_t callId;
    int64_t accessHash;
    int32_t date;
    int64_t adminId;
    int64_t participantId;
    TLPhoneCallProtocol *protocol;
};

static OGCompatCallHeader OGCompatReadCallHeader(std::tr1::shared_ptr<TLMetaObject> metaObject)
{
    OGCompatCallHeader header;
    header.flags = metaObject->getInt32((int32_t)0x81915c23U);
    header.callId = metaObject->getInt64((int32_t)0x7a5601fbU);
    header.accessHash = metaObject->getInt64((int32_t)0x8f305224U);
    header.date = metaObject->getInt32((int32_t)0xb76958baU);
    header.adminId = metaObject->getInt64((int32_t)0xdf3d1ee7U);
    header.participantId = metaObject->getInt64((int32_t)0x9abadf01U);
    header.protocol = metaObject->getObject((int32_t)0xd45aa5f2U);
    return header;
}

static NSArray *OGCompatConnectionVector(std::tr1::shared_ptr<TLMetaObject> metaObject)
{
    if (!(metaObject && metaObject->values))
        return nil;
    
    for (std::vector<TLConstructedValue>::iterator it = metaObject->values->begin(); it != metaObject->values->end(); ++it)
    {
        if (it->type != TLConstructedValueTypeVector || ![it->nativeObject isKindOfClass:[NSArray class]])
            continue;
        
        for (id item in (NSArray *)it->nativeObject)
        {
            if ([item isKindOfClass:[TLPhoneConnection class]])
                return (NSArray *)it->nativeObject;
        }
    }
    
    return nil;
}

@implementation TLPhoneCall


- (int32_t)TLconstructorSignature
{
    return 0;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    OGCompatCallHeader header = OGCompatReadCallHeader(metaObject);
    
    NSData *hashOfA = metaObject->getBytes((int32_t)0xb39b1140U);
    if (hashOfA)
    {
        TLPhoneCall$phoneCallRequested *requested = [[TLPhoneCall$phoneCallRequested alloc] init];
        requested.flags = header.flags;
        requested.n_id = header.callId;
        requested.access_hash = header.accessHash;
        requested.date = header.date;
        requested.admin_id = header.adminId;
        requested.participant_id = header.participantId;
        requested.g_a_hash = hashOfA;
        requested.protocol = header.protocol;
        return requested;
    }
    
    NSData *secretB = metaObject->getBytes((int32_t)0x5643e234U);
    if (secretB)
    {
        TLPhoneCall$phoneCallAccepted *accepted = [[TLPhoneCall$phoneCallAccepted alloc] init];
        accepted.flags = header.flags;
        accepted.n_id = header.callId;
        accepted.access_hash = header.accessHash;
        accepted.date = header.date;
        accepted.admin_id = header.adminId;
        accepted.participant_id = header.participantId;
        accepted.g_b = secretB;
        accepted.protocol = header.protocol;
        return accepted;
    }
    
    NSData *secretAOrB = metaObject->getBytes((int32_t)0x817dfd4aU);
    if (secretAOrB)
    {
        TLPhoneCall$phoneCall *established = [[TLPhoneCall$phoneCall alloc] init];
        established.flags = header.flags;
        established.n_id = header.callId;
        established.access_hash = header.accessHash;
        established.date = header.date;
        established.admin_id = header.adminId;
        established.participant_id = header.participantId;
        established.g_a_or_b = secretAOrB;
        established.key_fingerprint = metaObject->getInt64((int32_t)0x3633de43U);
        established.protocol = header.protocol;
        established.connection = metaObject->getObject((int32_t)0xb5b12f84U);
        established.alternative_connections = metaObject->getArray((int32_t)0x39153642U);
        established.connections = OGCompatConnectionVector(metaObject);
        established.start_date = metaObject->getInt32((int32_t)0x1c46df41U);
        return established;
    }
    
    id reason = metaObject->getObject((int32_t)0x3405f57U);
    int32_t callDuration = metaObject->getInt32((int32_t)0xac00f752U);
    if (reason != nil || callDuration != 0 || (header.flags & 0xf) != 0)
    {
        TLPhoneCall$phoneCallDiscardedMeta *discarded = [[TLPhoneCall$phoneCallDiscardedMeta alloc] init];
        discarded.flags = header.flags;
        discarded.n_id = header.callId;
        discarded.reason = reason;
        discarded.duration = callDuration;
        return discarded;
    }
    
    TLPhoneCall$phoneCallWaitingMeta *waiting = [[TLPhoneCall$phoneCallWaitingMeta alloc] init];
    waiting.flags = header.flags;
    waiting.n_id = header.callId;
    waiting.access_hash = header.accessHash;
    waiting.date = header.date;
    waiting.admin_id = header.adminId;
    waiting.participant_id = header.participantId;
    waiting.protocol = header.protocol;
    waiting.receive_date = metaObject->getInt32((int32_t)0xeedcab88U);
    return waiting;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}


@end

@implementation TLPhoneCall$phoneCallEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5366c915U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc76344fcU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoneCall$phoneCallEmpty *instance = [[TLPhoneCall$phoneCallEmpty alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end

@implementation TLPhoneCall$phoneCallWaitingMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc5226f17U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xdc7555abU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoneCall$phoneCallWaitingMeta *instance = [[TLPhoneCall$phoneCallWaitingMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setAdmin_id:metaObject->getInt64((int32_t)0xdf3d1ee7U)];
    [instance setParticipant_id:metaObject->getInt64((int32_t)0x9abadf01U)];
    [instance setProtocol:metaObject->getObject((int32_t)0xd45aa5f2U)];
    [instance setReceive_date:metaObject->getInt32((int32_t)0xeedcab88U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.admin_id;
        values->insert(std::make_pair((int32_t)0xdf3d1ee7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.participant_id;
        values->insert(std::make_pair((int32_t)0x9abadf01U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.protocol;
        values->insert(std::make_pair((int32_t)0xd45aa5f2U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.receive_date;
        values->insert(std::make_pair((int32_t)0xeedcab88U, slot));
    }
}

@end

@implementation TLPhoneCall$phoneCallRequested

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x14b0ed0cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9627ce57U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoneCall$phoneCallRequested *instance = [[TLPhoneCall$phoneCallRequested alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setAdmin_id:metaObject->getInt64((int32_t)0xdf3d1ee7U)];
    [instance setParticipant_id:metaObject->getInt64((int32_t)0x9abadf01U)];
    [instance setG_a_hash:metaObject->getBytes((int32_t)0xb39b1140U)];
    [instance setProtocol:metaObject->getObject((int32_t)0xd45aa5f2U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.admin_id;
        values->insert(std::make_pair((int32_t)0xdf3d1ee7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.participant_id;
        values->insert(std::make_pair((int32_t)0x9abadf01U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.g_a_hash;
        values->insert(std::make_pair((int32_t)0xb39b1140U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.protocol;
        values->insert(std::make_pair((int32_t)0xd45aa5f2U, slot));
    }
}

@end

@implementation TLPhoneCall$phoneCallDiscardedMeta

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc9d59addU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf01017dfU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoneCall$phoneCallDiscardedMeta *instance = [[TLPhoneCall$phoneCallDiscardedMeta alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setReason:metaObject->getObject((int32_t)0x3405f57U)];
    [instance setDuration:metaObject->getInt32((int32_t)0xac00f752U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.reason;
        values->insert(std::make_pair((int32_t)0x3405f57U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.duration;
        values->insert(std::make_pair((int32_t)0xac00f752U, slot));
    }
}

@end

@implementation TLPhoneCall$phoneCallAccepted

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3660c311U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd149f2bdU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoneCall$phoneCallAccepted *instance = [[TLPhoneCall$phoneCallAccepted alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    [instance setDate:metaObject->getInt32((int32_t)0xb76958baU)];
    [instance setAdmin_id:metaObject->getInt64((int32_t)0xdf3d1ee7U)];
    [instance setParticipant_id:metaObject->getInt64((int32_t)0x9abadf01U)];
    [instance setG_b:metaObject->getBytes((int32_t)0x5643e234U)];
    [instance setProtocol:metaObject->getObject((int32_t)0xd45aa5f2U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.date;
        values->insert(std::make_pair((int32_t)0xb76958baU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.admin_id;
        values->insert(std::make_pair((int32_t)0xdf3d1ee7U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.participant_id;
        values->insert(std::make_pair((int32_t)0x9abadf01U, slot));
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

@implementation TLPhoneCall$phoneCall


- (int32_t)TLconstructorSignature
{
    return (int32_t)0x30535af5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc9908a15U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPhoneCall$phoneCall *object = [[TLPhoneCall$phoneCall alloc] init];
    object.flags = metaObject->getInt32((int32_t)0x81915c23U);
    object.n_id = metaObject->getInt64((int32_t)0x7a5601fbU);
    object.access_hash = metaObject->getInt64((int32_t)0x8f305224U);
    object.date = metaObject->getInt32((int32_t)0xb76958baU);
    object.admin_id = metaObject->getInt64((int32_t)0xdf3d1ee7U);
    object.participant_id = metaObject->getInt64((int32_t)0x9abadf01U);
    object.g_a_or_b = metaObject->getBytes((int32_t)0x817dfd4aU);
    object.key_fingerprint = metaObject->getInt64((int32_t)0x3633de43U);
    object.protocol = metaObject->getObject((int32_t)0xd45aa5f2U);
    object.connection = metaObject->getObject((int32_t)0xb5b12f84U);
    object.alternative_connections = metaObject->getArray((int32_t)0x39153642U);
    object.connections = OGCompatConnectionVector(metaObject);
    object.start_date = metaObject->getInt32((int32_t)0x1c46df41U);
    return object;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypePrimitiveInt32;
        value.primitive.int32Value = self.flags;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x81915c23U, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypePrimitiveInt64;
        value.primitive.int64Value = self.n_id;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x7a5601fbU, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypePrimitiveInt64;
        value.primitive.int64Value = self.access_hash;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x8f305224U, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypePrimitiveInt32;
        value.primitive.int32Value = self.date;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0xb76958baU, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypePrimitiveInt64;
        value.primitive.int64Value = self.admin_id;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0xdf3d1ee7U, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypePrimitiveInt64;
        value.primitive.int64Value = self.participant_id;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x9abadf01U, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypeBytes;
        value.nativeObject = self.g_a_or_b;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x817dfd4aU, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypePrimitiveInt64;
        value.primitive.int64Value = self.key_fingerprint;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x3633de43U, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypeObject;
        value.nativeObject = self.protocol;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0xd45aa5f2U, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypeObject;
        value.nativeObject = self.connection;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0xb5b12f84U, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypeVector;
        value.nativeObject = self.alternative_connections;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x39153642U, value));
    }
    {
        TLConstructedValue value;
        value.type = TLConstructedValueTypePrimitiveInt32;
        value.primitive.int32Value = self.start_date;
        values->insert(std::pair<int32_t, TLConstructedValue>((int32_t)0x1c46df41U, value));
    }
}


@end
