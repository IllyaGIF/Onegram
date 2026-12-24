#import "TLStickerSetCovered.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLStickerSet.h"
#import "TLDocument.h"

@implementation TLStickerSetCovered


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

@implementation TLStickerSetCovered$stickerSetCovered

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6410a5d2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x41bf2fa7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStickerSetCovered$stickerSetCovered *instance = [[TLStickerSetCovered$stickerSetCovered alloc] init];
    [instance setSet:metaObject->getObject((int32_t)0xb2c820f9U)];
    [instance setCover:metaObject->getObject((int32_t)0x7c051309U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.set;
        values->insert(std::make_pair((int32_t)0xb2c820f9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.cover;
        values->insert(std::make_pair((int32_t)0x7c051309U, slot));
    }
}

@end

@implementation TLStickerSetCovered$stickerSetMultiCovered

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3407e51bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x511fc2e1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStickerSetCovered$stickerSetMultiCovered *instance = [[TLStickerSetCovered$stickerSetMultiCovered alloc] init];
    [instance setSet:metaObject->getObject((int32_t)0xb2c820f9U)];
    [instance setCovers:metaObject->getArray((int32_t)0xc1ab3692U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.set;
        values->insert(std::make_pair((int32_t)0xb2c820f9U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.covers;
        values->insert(std::make_pair((int32_t)0xc1ab3692U, slot));
    }
}

@end
