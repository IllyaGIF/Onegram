#import "TLRPCmessages_getAllDrafts.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLUpdates.h"

@implementation TLRPCmessages_getAllDrafts

- (int)layerVersion
{
    return 53;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLUpdates class];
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

@implementation TLRPCmessages_getAllDrafts$messages_getAllDrafts

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x6a3f8d65U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7c339028U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCmessages_getAllDrafts$messages_getAllDrafts *instance = [[TLRPCmessages_getAllDrafts$messages_getAllDrafts alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
