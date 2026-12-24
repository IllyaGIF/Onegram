#import "TLPopularContact.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLPopularContact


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

@implementation TLPopularContact$popularContact

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5ce14175U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6f7a8174U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPopularContact$popularContact *instance = [[TLPopularContact$popularContact alloc] init];
    [instance setClient_id:metaObject->getInt64((int32_t)0x78ae14eaU)];
    [instance setImporters:metaObject->getInt32((int32_t)0x840bbc0aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.client_id;
        values->insert(std::make_pair((int32_t)0x78ae14eaU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.importers;
        values->insert(std::make_pair((int32_t)0x840bbc0aU, slot));
    }
}

@end
