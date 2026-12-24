#import "TLRPCphotos_deletePhotos.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCphotos_deletePhotos

- (int)layerVersion
{
    return 8;
}

- (int)impliedResponseSignature
{
    return (int)0xc734a64eU;
}

- (Class)responseClass
{
    return [NSArray class];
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

@implementation TLRPCphotos_deletePhotos$photos_deletePhotos

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x87cf7f2fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xf9c8a529U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphotos_deletePhotos$photos_deletePhotos *instance = [[TLRPCphotos_deletePhotos$photos_deletePhotos alloc] init];
    [instance setN_id:metaObject->getArray((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end
