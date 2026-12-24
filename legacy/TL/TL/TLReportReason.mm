#import "TLReportReason.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLReportReason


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

@implementation TLReportReason$inputReportReasonSpam

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x58dbcab8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xed7d341eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLReportReason$inputReportReasonSpam *instance = [[TLReportReason$inputReportReasonSpam alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLReportReason$inputReportReasonViolence

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x1e22c78dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc48824f5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLReportReason$inputReportReasonViolence *instance = [[TLReportReason$inputReportReasonViolence alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLReportReason$inputReportReasonPornography

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2e59d922U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xebc89a31U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLReportReason$inputReportReasonPornography *instance = [[TLReportReason$inputReportReasonPornography alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLReportReason$inputReportReasonOther

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe1746d0aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc92626edU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLReportReason$inputReportReasonOther *instance = [[TLReportReason$inputReportReasonOther alloc] init];
    [instance setText:metaObject->getString((int32_t)0x94f1580dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.text;
        values->insert(std::make_pair((int32_t)0x94f1580dU, slot));
    }
}

@end

@implementation TLReportReason$inputReportReasonCopyright

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9b89f93aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x08d871e9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLReportReason$inputReportReasonCopyright *instance = [[TLReportReason$inputReportReasonCopyright alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end
