#import "TLpayments_PaymentResult.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLUpdates.h"

@implementation TLpayments_PaymentResult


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

@implementation TLpayments_PaymentResult$payments_paymentResult

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4e5f810dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7783ed5eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLpayments_PaymentResult$payments_paymentResult *instance = [[TLpayments_PaymentResult$payments_paymentResult alloc] init];
    [instance setUpdates:metaObject->getObject((int32_t)0x9ae046f4U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.updates;
        values->insert(std::make_pair((int32_t)0x9ae046f4U, slot));
    }
}

@end

@implementation TLpayments_PaymentResult$payments_paymentVerficationNeeded

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6b56b921U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4aeb3c30U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLpayments_PaymentResult$payments_paymentVerficationNeeded *instance = [[TLpayments_PaymentResult$payments_paymentVerficationNeeded alloc] init];
    [instance setUrl:metaObject->getString((int32_t)0xeaf7861eU)];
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
}

@end
