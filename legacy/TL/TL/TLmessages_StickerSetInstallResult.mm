#import "TLmessages_StickerSetInstallResult.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLmessages_StickerSetInstallResult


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

@implementation TLmessages_StickerSetInstallResult$messages_stickerSetInstallResultSuccess

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x38641628U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x73b60230U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLmessages_StickerSetInstallResult$messages_stickerSetInstallResultSuccess *instance = [[TLmessages_StickerSetInstallResult$messages_stickerSetInstallResultSuccess alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLmessages_StickerSetInstallResult$messages_stickerSetInstallResultArchive

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x35e410a8U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x2dd4853eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_StickerSetInstallResult$messages_stickerSetInstallResultArchive *instance = [[TLmessages_StickerSetInstallResult$messages_stickerSetInstallResultArchive alloc] init];
    [instance setSets:metaObject->getArray((int32_t)0xc535ffc6U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.sets;
        values->insert(std::make_pair((int32_t)0xc535ffc6U, slot));
    }
}

@end
