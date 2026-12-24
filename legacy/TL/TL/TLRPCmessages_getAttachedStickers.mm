#import "TLRPCmessages_getAttachedStickers.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputStickeredMedia.h"

@implementation TLRPCmessages_getAttachedStickers

- (int)layerVersion
{
    return 56;
}

- (int)impliedResponseSignature
{
    return (int)0x5ccdb726U;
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

@implementation TLRPCmessages_getAttachedStickers$messages_getAttachedStickers

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcc5b67ccU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xbcb4fbc5U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_getAttachedStickers$messages_getAttachedStickers *instance = [[TLRPCmessages_getAttachedStickers$messages_getAttachedStickers alloc] init];
    [instance setMedia:metaObject->getObject((int32_t)0x598de2e7U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.media;
        values->insert(std::make_pair((int32_t)0x598de2e7U, slot));
    }
}

@end
