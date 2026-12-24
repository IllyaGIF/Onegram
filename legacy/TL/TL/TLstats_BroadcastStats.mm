#import "TLstats_BroadcastStats.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLstats_BroadcastStats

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

@implementation TLstats_BroadcastStats$stats_broadcastStats

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x396ca5fcU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa67b2759U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLstats_BroadcastStats$stats_broadcastStats *instance = [[TLstats_BroadcastStats$stats_broadcastStats alloc] init];
    [instance setPeriod:metaObject->getObject((int32_t)0xc19ffb71U)];
    [instance setFollowers:metaObject->getObject((int32_t)0xa16436eU)];
    [instance setViews_per_post:metaObject->getObject((int32_t)0x6819da1fU)];
    [instance setShares_per_post:metaObject->getObject((int32_t)0xcde745ccU)];
    [instance setReactions_per_post:metaObject->getObject((int32_t)0xaff5e7faU)];
    [instance setViews_per_story:metaObject->getObject((int32_t)0xab14c363U)];
    [instance setShares_per_story:metaObject->getObject((int32_t)0x16017f1dU)];
    [instance setReactions_per_story:metaObject->getObject((int32_t)0x2ef6d9edU)];
    [instance setEnabled_notifications:metaObject->getObject((int32_t)0x669e0506U)];
    [instance setGrowth_graph:metaObject->getObject((int32_t)0xc4637a36U)];
    [instance setFollowers_graph:metaObject->getObject((int32_t)0xc993a81fU)];
    [instance setMute_graph:metaObject->getObject((int32_t)0xfe44ae26U)];
    [instance setTop_hours_graph:metaObject->getObject((int32_t)0xf8fa2f48U)];
    [instance setInteractions_graph:metaObject->getObject((int32_t)0x987c52b2U)];
    [instance setIv_interactions_graph:metaObject->getObject((int32_t)0xdd7e82a1U)];
    [instance setViews_by_source_graph:metaObject->getObject((int32_t)0xd93c0d95U)];
    [instance setN_new_followers_by_source_graph:metaObject->getObject((int32_t)0xf202644aU)];
    [instance setLanguages_graph:metaObject->getObject((int32_t)0x7997b137U)];
    [instance setReactions_by_emotion_graph:metaObject->getObject((int32_t)0x7a9d1097U)];
    [instance setStory_interactions_graph:metaObject->getObject((int32_t)0xcdb13bc4U)];
    [instance setStory_reactions_by_emotion_graph:metaObject->getObject((int32_t)0x10460a31U)];
    [instance setRecent_posts_interactions:metaObject->getArray((int32_t)0xc4c00686U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.period;
        values->insert(std::make_pair((int32_t)0xc19ffb71U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.followers;
        values->insert(std::make_pair((int32_t)0xa16436eU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.views_per_post;
        values->insert(std::make_pair((int32_t)0x6819da1fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.shares_per_post;
        values->insert(std::make_pair((int32_t)0xcde745ccU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.reactions_per_post;
        values->insert(std::make_pair((int32_t)0xaff5e7faU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.views_per_story;
        values->insert(std::make_pair((int32_t)0xab14c363U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.shares_per_story;
        values->insert(std::make_pair((int32_t)0x16017f1dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.reactions_per_story;
        values->insert(std::make_pair((int32_t)0x2ef6d9edU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.enabled_notifications;
        values->insert(std::make_pair((int32_t)0x669e0506U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.growth_graph;
        values->insert(std::make_pair((int32_t)0xc4637a36U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.followers_graph;
        values->insert(std::make_pair((int32_t)0xc993a81fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.mute_graph;
        values->insert(std::make_pair((int32_t)0xfe44ae26U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.top_hours_graph;
        values->insert(std::make_pair((int32_t)0xf8fa2f48U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.interactions_graph;
        values->insert(std::make_pair((int32_t)0x987c52b2U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.iv_interactions_graph;
        values->insert(std::make_pair((int32_t)0xdd7e82a1U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.views_by_source_graph;
        values->insert(std::make_pair((int32_t)0xd93c0d95U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_new_followers_by_source_graph;
        values->insert(std::make_pair((int32_t)0xf202644aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.languages_graph;
        values->insert(std::make_pair((int32_t)0x7997b137U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.reactions_by_emotion_graph;
        values->insert(std::make_pair((int32_t)0x7a9d1097U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.story_interactions_graph;
        values->insert(std::make_pair((int32_t)0xcdb13bc4U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.story_reactions_by_emotion_graph;
        values->insert(std::make_pair((int32_t)0x10460a31U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.recent_posts_interactions;
        values->insert(std::make_pair((int32_t)0xc4c00686U, slot));
    }
}

@end
