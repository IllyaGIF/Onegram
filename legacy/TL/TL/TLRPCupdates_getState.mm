#import "TLRPCupdates_getState.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLupdates_State.h"

@implementation TLRPCupdates_getState

- (int)layerVersion
{
    return 8;
}

- (int)impliedResponseSignature
{
    return (int)0xa56c2a3eU;
}

- (Class)responseClass
{
    return [TLupdates_State class];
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

@implementation TLRPCupdates_getState$updates_getState

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xedd4882aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa67b40eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCupdates_getState$updates_getState *instance = [[TLRPCupdates_getState$updates_getState alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
