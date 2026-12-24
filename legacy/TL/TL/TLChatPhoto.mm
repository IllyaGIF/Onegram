#import "TLChatPhoto.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLFileLocation.h"

@implementation TLChatPhoto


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

@implementation TLChatPhoto$chatPhotoEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x37c1011cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x276a59a0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLChatPhoto$chatPhotoEmpty *instance = [[TLChatPhoto$chatPhotoEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLChatPhoto$chatPhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6153276aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x39bae953U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLChatPhoto$chatPhoto *instance = [[TLChatPhoto$chatPhoto alloc] init];
    [instance setPhoto_small:metaObject->getObject((int32_t)0x139af8d6U)];
    [instance setPhoto_big:metaObject->getObject((int32_t)0x764b3bbcU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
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
