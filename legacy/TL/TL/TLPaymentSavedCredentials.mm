#import "TLPaymentSavedCredentials.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLPaymentSavedCredentials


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

@implementation TLPaymentSavedCredentials$paymentSavedCredentialsCard

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcdc27a1fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd7567874U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLPaymentSavedCredentials$paymentSavedCredentialsCard *instance = [[TLPaymentSavedCredentials$paymentSavedCredentialsCard alloc] init];
    [instance setN_id:metaObject->getString((int32_t)0x7a5601fbU)];
    [instance setTitle:metaObject->getString((int32_t)0xcdebf414U)];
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
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.title;
        values->insert(std::make_pair((int32_t)0xcdebf414U, slot));
    }
}

@end
