#import "TLRPChelp_getPromoData.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLhelp_PromoData.h"

@implementation TLRPChelp_getPromoData

- (int)layerVersion
{
    return 228;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLhelp_PromoData class];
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

@implementation TLRPChelp_getPromoData$help_getPromoData

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc0977421U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x8ade739cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPChelp_getPromoData$help_getPromoData *instance = [[TLRPChelp_getPromoData$help_getPromoData alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
