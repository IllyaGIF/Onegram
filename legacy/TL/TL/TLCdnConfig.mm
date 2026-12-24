#import "TLCdnConfig.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLCdnConfig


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

@implementation TLCdnConfig$cdnConfig

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x5725e40aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd033a8d7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLCdnConfig$cdnConfig *instance = [[TLCdnConfig$cdnConfig alloc] init];
    [instance setPublic_keys:metaObject->getArray((int32_t)0xae719ecdU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.public_keys;
        values->insert(std::make_pair((int32_t)0xae719ecdU, slot));
    }
}

@end
