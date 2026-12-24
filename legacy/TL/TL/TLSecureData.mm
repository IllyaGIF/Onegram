#import "TLSecureData.h"

@implementation TLSecureData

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

@implementation TLSecureData$secureData

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8aeabec3U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x52433039U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSecureData$secureData *instance = [[TLSecureData$secureData alloc] init];
    [instance setData:metaObject->getBytes((int32_t)0xa361765dU)];
    [instance setData_hash:metaObject->getBytes((int32_t)0x6f8539a2U)];
    [instance setSecret:metaObject->getBytes((int32_t)0x6706b4b7U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.data;
        values->insert(std::make_pair((int32_t)0xa361765dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.data_hash;
        values->insert(std::make_pair((int32_t)0x6f8539a2U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.secret;
        values->insert(std::make_pair((int32_t)0x6706b4b7U, slot));
    }
}

@end
