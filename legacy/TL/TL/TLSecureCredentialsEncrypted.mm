#import "TLSecureCredentialsEncrypted.h"

@implementation TLSecureCredentialsEncrypted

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

@implementation TLSecureCredentialsEncrypted$secureCredentialsEncrypted

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x33f0ea47U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x68791032U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSecureCredentialsEncrypted$secureCredentialsEncrypted *instance = [[TLSecureCredentialsEncrypted$secureCredentialsEncrypted alloc] init];
    [instance setData:metaObject->getBytes((int32_t)0xa361765dU)];
    [instance setN_hash:metaObject->getBytes((int32_t)0xc152e470U)];
    [instance setSecret:metaObject->getBytes((int32_t)0x6706b4b7U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.data;
        values->insert(std::make_pair((int32_t)0xa361765dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.n_hash;
        values->insert(std::make_pair((int32_t)0xc152e470U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.secret;
        values->insert(std::make_pair((int32_t)0x6706b4b7U, slot));
    }
}

@end
