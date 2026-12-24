#import "TLhelp_PeerColorSet.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLhelp_PeerColorSet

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

@implementation TLhelp_PeerColorSet$help_peerColorSet

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x26219a58U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb7e04bd0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLhelp_PeerColorSet$help_peerColorSet *instance = [[TLhelp_PeerColorSet$help_peerColorSet alloc] init];
    [instance setColors:metaObject->getArray((int32_t)0x9b93eb30U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.colors;
        values->insert(std::make_pair((int32_t)0x9b93eb30U, slot));
    }
}

@end

@implementation TLhelp_PeerColorSet$help_peerColorProfileSet

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x767d61ebU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3c598913U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLhelp_PeerColorSet$help_peerColorProfileSet *instance = [[TLhelp_PeerColorSet$help_peerColorProfileSet alloc] init];
    [instance setPalette_colors:metaObject->getArray((int32_t)0xc7dd7d4dU)];
    [instance setBg_colors:metaObject->getArray((int32_t)0x407bd5c2U)];
    [instance setStory_colors:metaObject->getArray((int32_t)0x47611bc7U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.palette_colors;
        values->insert(std::make_pair((int32_t)0xc7dd7d4dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.bg_colors;
        values->insert(std::make_pair((int32_t)0x407bd5c2U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.story_colors;
        values->insert(std::make_pair((int32_t)0x47611bc7U, slot));
    }
}

@end
