#import "TLStickerPack.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLStickerPack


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

@implementation TLStickerPack$stickerPack

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x12b299d4U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6cdf9cefU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStickerPack$stickerPack *instance = [[TLStickerPack$stickerPack alloc] init];
    [instance setEmoticon:metaObject->getString((int32_t)0x9458ad3aU)];
    [instance setDocuments:metaObject->getArray((int32_t)0xbf7d927dU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.emoticon;
        values->insert(std::make_pair((int32_t)0x9458ad3aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.documents;
        values->insert(std::make_pair((int32_t)0xbf7d927dU, slot));
    }
}

@end
