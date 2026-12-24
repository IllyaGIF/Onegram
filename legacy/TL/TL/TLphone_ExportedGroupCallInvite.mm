#import "TLphone_ExportedGroupCallInvite.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLphone_ExportedGroupCallInvite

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

@implementation TLphone_ExportedGroupCallInvite$phone_exportedGroupCallInvite

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x204bd158U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x38e74c65U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLphone_ExportedGroupCallInvite$phone_exportedGroupCallInvite *instance = [[TLphone_ExportedGroupCallInvite$phone_exportedGroupCallInvite alloc] init];
    [instance setLink:metaObject->getString((int32_t)0xc58224f9U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.link;
        values->insert(std::make_pair((int32_t)0xc58224f9U, slot));
    }
}

@end
