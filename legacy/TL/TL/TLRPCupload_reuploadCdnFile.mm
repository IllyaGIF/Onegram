#import "TLRPCupload_reuploadCdnFile.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCupload_reuploadCdnFile

- (int)layerVersion
{
    return 70;
}

- (int)impliedResponseSignature
{
    return (int)0x81b9f1abU;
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

@implementation TLRPCupload_reuploadCdnFile$upload_reuploadCdnFile

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9b2754a8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe88add26U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCupload_reuploadCdnFile$upload_reuploadCdnFile *instance = [[TLRPCupload_reuploadCdnFile$upload_reuploadCdnFile alloc] init];
    [instance setFile_token:metaObject->getBytes((int32_t)0x12624663U)];
    [instance setRequest_token:metaObject->getBytes((int32_t)0xc2bcf157U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.file_token;
        values->insert(std::make_pair((int32_t)0x12624663U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.request_token;
        values->insert(std::make_pair((int32_t)0xc2bcf157U, slot));
    }
}

@end
