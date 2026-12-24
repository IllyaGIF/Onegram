#import "TLRPCmessages_installStickerSet.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputStickerSet.h"
#import "TLmessages_StickerSetInstallResult.h"

@implementation TLRPCmessages_installStickerSet

- (int)layerVersion
{
    return 54;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLmessages_StickerSetInstallResult class];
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

@implementation TLRPCmessages_installStickerSet$messages_installStickerSet

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc78fe460U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x76680a3cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_installStickerSet$messages_installStickerSet *instance = [[TLRPCmessages_installStickerSet$messages_installStickerSet alloc] init];
    [instance setStickerset:metaObject->getObject((int32_t)0xaac37694U)];
    [instance setArchived:metaObject->getBool((int32_t)0x7c48a39fU)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveBool;
        slot.primitive.boolValue = self.archived;
        values->insert(std::make_pair((int32_t)0x7c48a39fU, slot));
    }
}

@end
