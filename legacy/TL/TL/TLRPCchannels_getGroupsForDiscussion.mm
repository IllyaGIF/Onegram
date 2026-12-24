#import "TLRPCchannels_getGroupsForDiscussion.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLmessages_Chats.h"

@implementation TLRPCchannels_getGroupsForDiscussion

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLmessages_Chats class];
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

@implementation TLRPCchannels_getGroupsForDiscussion$channels_getGroupsForDiscussion

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf5dad378U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb1fb7078U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLRPCchannels_getGroupsForDiscussion$channels_getGroupsForDiscussion *instance = [[TLRPCchannels_getGroupsForDiscussion$channels_getGroupsForDiscussion alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
