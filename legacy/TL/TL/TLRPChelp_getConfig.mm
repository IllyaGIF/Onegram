#import "TLRPChelp_getConfig.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLConfig.h"

@implementation TLRPChelp_getConfig

- (int)layerVersion
{
    return 8;
}

- (int)impliedResponseSignature
{
    return (int)0x1a65a4a8U;
}

- (Class)responseClass
{
    return [TLConfig class];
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

@implementation TLRPChelp_getConfig$help_getConfig

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc4f9186bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd393702cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPChelp_getConfig$help_getConfig *instance = [[TLRPChelp_getConfig$help_getConfig alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
