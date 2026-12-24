#import "TLhelp_PeerColorOption.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLhelp_PeerColorOption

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

@implementation TLhelp_PeerColorOption$help_peerColorOption

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xadec6ebeU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x871fc1f3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLhelp_PeerColorOption$help_peerColorOption *instance = [[TLhelp_PeerColorOption$help_peerColorOption alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setColor_id:metaObject->getInt32((int32_t)0x407a37b4U)];
    [instance setColors:metaObject->getObject((int32_t)0x9b93eb30U)];
    [instance setDark_colors:metaObject->getObject((int32_t)0x559ca183U)];
    [instance setChannel_min_level:metaObject->getInt32((int32_t)0x880dbe28U)];
    [instance setGroup_min_level:metaObject->getInt32((int32_t)0x7ecfd269U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.color_id;
        values->insert(std::make_pair((int32_t)0x407a37b4U, slot));
    }
    if ((self.flags >> 1) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.colors;
        values->insert(std::make_pair((int32_t)0x9b93eb30U, slot));
    }
    if ((self.flags >> 2) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.dark_colors;
        values->insert(std::make_pair((int32_t)0x559ca183U, slot));
    }
    if ((self.flags >> 3) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.channel_min_level;
        values->insert(std::make_pair((int32_t)0x880dbe28U, slot));
    }
    if ((self.flags >> 4) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.group_min_level;
        values->insert(std::make_pair((int32_t)0x7ecfd269U, slot));
    }
}

@end
