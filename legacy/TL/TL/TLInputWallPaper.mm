#import "TLInputWallPaper.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLInputWallPaper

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

@implementation TLInputWallPaper$inputWallPaper

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe630b979U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4280c0f3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputWallPaper$inputWallPaper *instance = [[TLInputWallPaper$inputWallPaper alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
}

@end

@implementation TLInputWallPaper$inputWallPaperSlug

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x72091c80U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbf8a269eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputWallPaper$inputWallPaperSlug *instance = [[TLInputWallPaper$inputWallPaperSlug alloc] init];
    [instance setSlug:metaObject->getString((int32_t)0x72835c9dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.slug;
        values->insert(std::make_pair((int32_t)0x72835c9dU, slot));
    }
}

@end

@implementation TLInputWallPaper$inputWallPaperNoFile

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x967a462eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc4883d02U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputWallPaper$inputWallPaperNoFile *instance = [[TLInputWallPaper$inputWallPaperNoFile alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end
