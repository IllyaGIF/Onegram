#import "TLphotos_Photo.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLPhoto.h"

@implementation TLphotos_Photo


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

@implementation TLphotos_Photo$photos_photo

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x20212ca8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x65a56615U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLphotos_Photo$photos_photo *instance = [[TLphotos_Photo$photos_photo alloc] init];
    [instance setPhoto:metaObject->getObject((int32_t)0xe6c52372U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.photo;
        values->insert(std::make_pair((int32_t)0xe6c52372U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
