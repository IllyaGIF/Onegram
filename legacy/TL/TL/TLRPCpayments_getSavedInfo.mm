#import "TLRPCpayments_getSavedInfo.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLpayments_SavedInfo.h"

@implementation TLRPCpayments_getSavedInfo

- (int)layerVersion
{
    return 64;
}

- (int)impliedResponseSignature
{
    return (int)0xa2ffb0daU;
}

- (Class)responseClass
{
    return [TLpayments_SavedInfo class];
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

@implementation TLRPCpayments_getSavedInfo$payments_getSavedInfo

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x227d824bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x27af031bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCpayments_getSavedInfo$payments_getSavedInfo *instance = [[TLRPCpayments_getSavedInfo$payments_getSavedInfo alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
