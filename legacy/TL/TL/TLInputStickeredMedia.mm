#import "TLInputStickeredMedia.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputPhoto.h"
#import "TLInputDocument.h"

@implementation TLInputStickeredMedia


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

@implementation TLInputStickeredMedia$inputStickeredMediaPhoto

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4a992157U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xeb3eac5aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputStickeredMedia$inputStickeredMediaPhoto *instance = [[TLInputStickeredMedia$inputStickeredMediaPhoto alloc] init];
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

@implementation TLInputStickeredMedia$inputStickeredMediaDocument

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x438865bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd84687abU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputStickeredMedia$inputStickeredMediaDocument *instance = [[TLInputStickeredMedia$inputStickeredMediaDocument alloc] init];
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
