#import "TLupload_CdnFile.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLupload_CdnFile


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

@implementation TLupload_CdnFile$upload_cdnFileReuploadNeeded

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xeea8e46eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xea5b6634U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLupload_CdnFile$upload_cdnFileReuploadNeeded *instance = [[TLupload_CdnFile$upload_cdnFileReuploadNeeded alloc] init];
    [instance setRequest_token:metaObject->getBytes((int32_t)0xc2bcf157U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.request_token;
        values->insert(std::make_pair((int32_t)0xc2bcf157U, slot));
    }
}

@end

@implementation TLupload_CdnFile$upload_cdnFile

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa99fca4fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb9a72f80U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLupload_CdnFile$upload_cdnFile *instance = [[TLupload_CdnFile$upload_cdnFile alloc] init];
    [instance setBytes:metaObject->getBytes((int32_t)0xec5ef20aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.bytes;
        values->insert(std::make_pair((int32_t)0xec5ef20aU, slot));
    }
}

@end
