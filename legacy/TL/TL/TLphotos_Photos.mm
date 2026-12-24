#import "TLphotos_Photos.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLphotos_Photos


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

@implementation TLphotos_Photos$photos_photos

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8dca6aa5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6e41eb76U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLphotos_Photos$photos_photos *instance = [[TLphotos_Photos$photos_photos alloc] init];
    [instance setPhotos:metaObject->getArray((int32_t)0x26b9c95fU)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.photos;
        values->insert(std::make_pair((int32_t)0x26b9c95fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end

@implementation TLphotos_Photos$photos_photosSlice

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x15051f54U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x261480f9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLphotos_Photos$photos_photosSlice *instance = [[TLphotos_Photos$photos_photosSlice alloc] init];
    [instance setCount:metaObject->getInt32((int32_t)0x5fa6aa74U)];
    [instance setPhotos:metaObject->getArray((int32_t)0x26b9c95fU)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.count;
        values->insert(std::make_pair((int32_t)0x5fa6aa74U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.photos;
        values->insert(std::make_pair((int32_t)0x26b9c95fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
