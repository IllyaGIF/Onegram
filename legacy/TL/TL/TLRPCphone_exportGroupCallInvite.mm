#import "TLRPCphone_exportGroupCallInvite.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputGroupCall.h"
#import "TLphone_ExportedGroupCallInvite.h"

@implementation TLRPCphone_exportGroupCallInvite

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return (int)0x204bd158U;
}

- (Class)responseClass
{
    return [TLphone_ExportedGroupCallInvite class];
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

@implementation TLRPCphone_exportGroupCallInvite$phone_exportGroupCallInvite

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe6aa647fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4b515b27U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_exportGroupCallInvite$phone_exportGroupCallInvite *instance = [[TLRPCphone_exportGroupCallInvite$phone_exportGroupCallInvite alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setCall:metaObject->getObject((int32_t)0xd4cc3434U)];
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
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.call;
        values->insert(std::make_pair((int32_t)0xd4cc3434U, slot));
    }
}

@end
