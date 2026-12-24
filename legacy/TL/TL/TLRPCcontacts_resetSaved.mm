#import "TLRPCcontacts_resetSaved.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCcontacts_resetSaved

- (int)layerVersion
{
    return 71;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [NSNumber class];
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

@implementation TLRPCcontacts_resetSaved$contacts_resetSaved

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x879537f1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa4c6a25bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCcontacts_resetSaved$contacts_resetSaved *instance = [[TLRPCcontacts_resetSaved$contacts_resetSaved alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
