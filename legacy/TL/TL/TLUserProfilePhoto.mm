#import "TLUserProfilePhoto.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLFileLocation.h"

@implementation TLUserProfilePhoto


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

@implementation TLUserProfilePhoto$userProfilePhotoEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4f11bae1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x32a9eac7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUserProfilePhoto$userProfilePhotoEmpty *instance = [[TLUserProfilePhoto$userProfilePhotoEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUserProfilePhoto$userProfilePhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd559d8c8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x633f7034U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUserProfilePhoto$userProfilePhoto *instance = [[TLUserProfilePhoto$userProfilePhoto alloc] init];
    [instance setPhoto_id:metaObject->getInt64((int32_t)0xa4b26129U)];
    [instance setPhoto_small:metaObject->getObject((int32_t)0x139af8d6U)];
    [instance setPhoto_big:metaObject->getObject((int32_t)0x764b3bbcU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.photo_id;
        values->insert(std::make_pair((int32_t)0xa4b26129U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.photo_small;
        values->insert(std::make_pair((int32_t)0x139af8d6U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.photo_big;
        values->insert(std::make_pair((int32_t)0x764b3bbcU, slot));
    }
}

@end
