#import "TLCdnPublicKey.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLCdnPublicKey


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

@implementation TLCdnPublicKey$cdnPublicKey

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc982eabaU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4c493829U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLCdnPublicKey$cdnPublicKey *instance = [[TLCdnPublicKey$cdnPublicKey alloc] init];
    [instance setDc_id:metaObject->getInt32((int32_t)0xae973dc4U)];
    [instance setPublic_key:metaObject->getString((int32_t)0x2f97cb8aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.dc_id;
        values->insert(std::make_pair((int32_t)0xae973dc4U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.public_key;
        values->insert(std::make_pair((int32_t)0x2f97cb8aU, slot));
    }
}

@end
