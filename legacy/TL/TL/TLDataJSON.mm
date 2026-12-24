#import "TLDataJSON.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLDataJSON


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

@implementation TLDataJSON$dataJSON

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7d748d04U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa51fe2aeU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLDataJSON$dataJSON *instance = [[TLDataJSON$dataJSON alloc] init];
    [instance setData:metaObject->getString((int32_t)0xa361765dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.data;
        values->insert(std::make_pair((int32_t)0xa361765dU, slot));
    }
}

@end
