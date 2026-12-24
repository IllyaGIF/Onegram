#import "TLPhoneCallDiscardReason.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLPhoneCallDiscardReason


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

@implementation TLPhoneCallDiscardReason$phoneCallDiscardReasonMissed

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x85e42301U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x45f41192U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPhoneCallDiscardReason$phoneCallDiscardReasonMissed *instance = [[TLPhoneCallDiscardReason$phoneCallDiscardReasonMissed alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLPhoneCallDiscardReason$phoneCallDiscardReasonDisconnect

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe095c1a0U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x957ab535U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPhoneCallDiscardReason$phoneCallDiscardReasonDisconnect *instance = [[TLPhoneCallDiscardReason$phoneCallDiscardReasonDisconnect alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLPhoneCallDiscardReason$phoneCallDiscardReasonHangup

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x57adc690U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x36169835U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPhoneCallDiscardReason$phoneCallDiscardReasonHangup *instance = [[TLPhoneCallDiscardReason$phoneCallDiscardReasonHangup alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLPhoneCallDiscardReason$phoneCallDiscardReasonBusy

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfaf7e8c9U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xcce41369U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLPhoneCallDiscardReason$phoneCallDiscardReasonBusy *instance = [[TLPhoneCallDiscardReason$phoneCallDiscardReasonBusy alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
