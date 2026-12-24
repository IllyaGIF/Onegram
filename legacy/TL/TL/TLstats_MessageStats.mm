#import "TLstats_MessageStats.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLStatsGraph.h"

@implementation TLstats_MessageStats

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

@implementation TLstats_MessageStats$stats_messageStats

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x7fe91c14U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xac6ee54U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLstats_MessageStats$stats_messageStats *instance = [[TLstats_MessageStats$stats_messageStats alloc] init];
    [instance setViews_graph:metaObject->getObject((int32_t)0x7073ca2bU)];
    [instance setReactions_by_emotion_graph:metaObject->getObject((int32_t)0x7a9d1097U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.views_graph;
        values->insert(std::make_pair((int32_t)0x7073ca2bU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.reactions_by_emotion_graph;
        values->insert(std::make_pair((int32_t)0x7a9d1097U, slot));
    }
}

@end
