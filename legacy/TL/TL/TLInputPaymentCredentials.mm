#import "TLInputPaymentCredentials.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLDataJSON.h"

@implementation TLInputPaymentCredentials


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

@implementation TLInputPaymentCredentials$inputPaymentCredentialsSaved

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc10eb2cfU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb4b18174U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputPaymentCredentials$inputPaymentCredentialsSaved *instance = [[TLInputPaymentCredentials$inputPaymentCredentialsSaved alloc] init];
    [instance setN_id:metaObject->getString((int32_t)0x7a5601fbU)];
    [instance setTmp_password:metaObject->getBytes((int32_t)0xfdc77144U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.tmp_password;
        values->insert(std::make_pair((int32_t)0xfdc77144U, slot));
    }
}

@end

@implementation TLInputPaymentCredentials$inputPaymentCredentials

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3417d728U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe941b9bcU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputPaymentCredentials$inputPaymentCredentials *instance = [[TLInputPaymentCredentials$inputPaymentCredentials alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setData:metaObject->getObject((int32_t)0xa361765dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.data;
        values->insert(std::make_pair((int32_t)0xa361765dU, slot));
    }
}

@end

@implementation TLInputPaymentCredentials$inputPaymentCredentialsApplePay

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xaa1c39fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc3a14b22U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputPaymentCredentials$inputPaymentCredentialsApplePay *instance = [[TLInputPaymentCredentials$inputPaymentCredentialsApplePay alloc] init];
    [instance setPayment_data:metaObject->getObject((int32_t)0x90a8fd6cU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.payment_data;
        values->insert(std::make_pair((int32_t)0x90a8fd6cU, slot));
    }
}

@end
