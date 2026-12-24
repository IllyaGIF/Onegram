#import "TLUserStatus.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLUserStatus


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

@implementation TLUserStatus$userStatusEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9d05049U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa7e91cbfU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUserStatus$userStatusEmpty *instance = [[TLUserStatus$userStatusEmpty alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUserStatus$userStatusOnline

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xedb93949U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa545e562U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUserStatus$userStatusOnline *instance = [[TLUserStatus$userStatusOnline alloc] init];
    [instance setExpires:metaObject->getInt32((int32_t)0x4743fb6bU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.expires;
        values->insert(std::make_pair((int32_t)0x4743fb6bU, slot));
    }
}

@end

@implementation TLUserStatus$userStatusOffline

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8c703fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc74fd9fU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLUserStatus$userStatusOffline *instance = [[TLUserStatus$userStatusOffline alloc] init];
    [instance setWas_online:metaObject->getInt32((int32_t)0xb68b1788U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.was_online;
        values->insert(std::make_pair((int32_t)0xb68b1788U, slot));
    }
}

@end

@implementation TLUserStatus$userStatusRecently

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe26f42f1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x87ba0780U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUserStatus$userStatusRecently *instance = [[TLUserStatus$userStatusRecently alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUserStatus$userStatusLastWeek

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7bf09fcU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa4dc11f5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUserStatus$userStatusLastWeek *instance = [[TLUserStatus$userStatusLastWeek alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLUserStatus$userStatusLastMonth

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x77ebc742U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd9c9a73aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLUserStatus$userStatusLastMonth *instance = [[TLUserStatus$userStatusLastMonth alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
