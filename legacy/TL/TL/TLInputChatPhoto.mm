#import "TLInputChatPhoto.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputFile.h"
#import "TLInputPhoto.h"

@implementation TLInputChatPhoto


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

@implementation TLInputChatPhoto$inputChatPhotoEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1ca48f57U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa748307cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLInputChatPhoto$inputChatPhotoEmpty *instance = [[TLInputChatPhoto$inputChatPhotoEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLInputChatPhoto$inputChatUploadedPhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbdcdaec0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xfa544488U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputChatPhoto$inputChatUploadedPhoto *instance = [[TLInputChatPhoto$inputChatUploadedPhoto alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setFile:metaObject->getObject((int32_t)0x3187ec9U)];
    [instance setVideo:metaObject->getObject((int32_t)0x2182fe3cU)];
    [instance setVideo_start_ts:metaObject->getDouble((int32_t)0xb3e89406U)];
    [instance setVideo_emoji_markup:metaObject->getObject((int32_t)0xfd2a65a4U)];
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
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.file;
        values->insert(std::make_pair((int32_t)0x3187ec9U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.video;
        values->insert(std::make_pair((int32_t)0x2182fe3cU, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveDouble;
        slot.primitive.doubleValue = self.video_start_ts;
        values->insert(std::make_pair((int32_t)0xb3e89406U, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.video_emoji_markup;
        values->insert(std::make_pair((int32_t)0xfd2a65a4U, slot));
    }
}

@end

@implementation TLInputChatPhoto$inputChatPhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8953ad37U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x93b721caU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputChatPhoto$inputChatPhoto *instance = [[TLInputChatPhoto$inputChatPhoto alloc] init];
    [instance setN_id:metaObject->getObject((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end
