#import "TLInputWebFileLocation.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLInputWebFileLocation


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

@implementation TLInputWebFileLocation$inputWebFileLocation

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc239d686U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xafe24346U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputWebFileLocation$inputWebFileLocation *instance = [[TLInputWebFileLocation$inputWebFileLocation alloc] init];
    [instance setUrl:metaObject->getString((int32_t)0xeaf7861eU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.url;
        values->insert(std::make_pair((int32_t)0xeaf7861eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
}

@end
