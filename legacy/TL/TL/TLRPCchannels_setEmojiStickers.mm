#import "TLRPCchannels_setEmojiStickers.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputChannel.h"
#import "TLInputStickerSet.h"

@implementation TLRPCchannels_setEmojiStickers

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

@implementation TLRPCchannels_setEmojiStickers$channels_setEmojiStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3cd930b7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd8d5a97dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCchannels_setEmojiStickers$channels_setEmojiStickers *instance = [[TLRPCchannels_setEmojiStickers$channels_setEmojiStickers alloc] init];
    [instance setChannel:metaObject->getObject((int32_t)0xe11f3d41U)];
    [instance setStickerset:metaObject->getObject((int32_t)0xaac37694U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.channel;
        values->insert(std::make_pair((int32_t)0xe11f3d41U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.stickerset;
        values->insert(std::make_pair((int32_t)0xaac37694U, slot));
    }
}

@end
