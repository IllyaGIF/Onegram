#import "TLRPCmessages_uninstallStickerSet.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputStickerSet.h"

@implementation TLRPCmessages_uninstallStickerSet

- (int)layerVersion
{
    return 29;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [NSNumber class];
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

@implementation TLRPCmessages_uninstallStickerSet$messages_uninstallStickerSet

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf96e55deU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa74a7ebbU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_uninstallStickerSet$messages_uninstallStickerSet *instance = [[TLRPCmessages_uninstallStickerSet$messages_uninstallStickerSet alloc] init];
    [instance setStickerset:metaObject->getObject((int32_t)0xaac37694U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.stickerset;
        values->insert(std::make_pair((int32_t)0xaac37694U, slot));
    }
}

@end
