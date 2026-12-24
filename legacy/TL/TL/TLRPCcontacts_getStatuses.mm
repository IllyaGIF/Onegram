#import "TLRPCcontacts_getStatuses.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCcontacts_getStatuses

- (int)layerVersion
{
    return 8;
}

- (int)impliedResponseSignature
{
    return (int)0xa830f459U;
}

- (Class)responseClass
{
    return [NSArray class];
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

@implementation TLRPCcontacts_getStatuses$contacts_getStatuses

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc4a353eeU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5e3d34fbU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCcontacts_getStatuses$contacts_getStatuses *instance = [[TLRPCcontacts_getStatuses$contacts_getStatuses alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
