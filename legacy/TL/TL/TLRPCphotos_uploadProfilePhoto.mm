#import "TLRPCphotos_uploadProfilePhoto.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputFile.h"
#import "TLInputUser.h"
#import "TLphotos_Photo.h"

@implementation TLRPCphotos_uploadProfilePhoto

- (int)layerVersion
{
    return 228;
}

- (int)impliedResponseSignature
{
    return (int)0x20212ca8U;
}

- (Class)responseClass
{
    return [TLphotos_Photo class];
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

@implementation TLRPCphotos_uploadProfilePhoto$photos_uploadProfilePhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x388a3b5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa5a4710U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphotos_uploadProfilePhoto$photos_uploadProfilePhoto *instance = [[TLRPCphotos_uploadProfilePhoto$photos_uploadProfilePhoto alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setBot:metaObject->getObject((int32_t)0x5b476accU)];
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
    if ((self.flags >> 5) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.bot;
        values->insert(std::make_pair((int32_t)0x5b476accU, slot));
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
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.video_emoji_markup;
        values->insert(std::make_pair((int32_t)0xfd2a65a4U, slot));
    }
}

@end
