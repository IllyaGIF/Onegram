#import "TLRPChelp_getCdnConfig.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLCdnConfig.h"

@implementation TLRPChelp_getCdnConfig

- (int)layerVersion
{
    return 66;
}

- (int)impliedResponseSignature
{
    return (int)0x5725e40aU;
}

- (Class)responseClass
{
    return [TLCdnConfig class];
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

@implementation TLRPChelp_getCdnConfig$help_getCdnConfig

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x52029342U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xab2a23fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPChelp_getCdnConfig$help_getCdnConfig *instance = [[TLRPChelp_getCdnConfig$help_getCdnConfig alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
