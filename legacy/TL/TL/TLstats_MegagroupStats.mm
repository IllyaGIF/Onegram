#import "TLstats_MegagroupStats.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLStatsAbsValueAndPrev.h"
#import "TLStatsDateRangeDays.h"
#import "TLStatsGraph.h"

@implementation TLstats_MegagroupStats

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

@implementation TLstats_MegagroupStats$stats_megagroupStats

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xef7ff916U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb9c1f654U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLstats_MegagroupStats$stats_megagroupStats *instance = [[TLstats_MegagroupStats$stats_megagroupStats alloc] init];
    [instance setPeriod:metaObject->getObject((int32_t)0xc19ffb71U)];
    [instance setMembers:metaObject->getObject((int32_t)0x7e4f31c2U)];
    [instance setMessages:metaObject->getObject((int32_t)0x8c97b94fU)];
    [instance setViewers:metaObject->getObject((int32_t)0x6d12a8c8U)];
    [instance setPosters:metaObject->getObject((int32_t)0x375dfc92U)];
    [instance setGrowth_graph:metaObject->getObject((int32_t)0xc4637a36U)];
    [instance setMembers_graph:metaObject->getObject((int32_t)0x945b3539U)];
    [instance setN_new_members_by_source_graph:metaObject->getObject((int32_t)0xb6a01739U)];
    [instance setLanguages_graph:metaObject->getObject((int32_t)0x7997b137U)];
    [instance setMessages_graph:metaObject->getObject((int32_t)0x48677f35U)];
    [instance setActions_graph:metaObject->getObject((int32_t)0xe5676572U)];
    [instance setTop_hours_graph:metaObject->getObject((int32_t)0xf8fa2f48U)];
    [instance setWeekdays_graph:metaObject->getObject((int32_t)0x2b1f3c3U)];
    [instance setTop_posters:metaObject->getArray((int32_t)0x841e3066U)];
    [instance setTop_admins:metaObject->getArray((int32_t)0xb1b86f4dU)];
    [instance setTop_inviters:metaObject->getArray((int32_t)0xbd7ba95cU)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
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
        slot.nativeObject = self.members;
        values->insert(std::make_pair((int32_t)0x7e4f31c2U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.messages;
        values->insert(std::make_pair((int32_t)0x8c97b94fU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.viewers;
        values->insert(std::make_pair((int32_t)0x6d12a8c8U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.posters;
        values->insert(std::make_pair((int32_t)0x375dfc92U, slot));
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
        slot.nativeObject = self.members_graph;
        values->insert(std::make_pair((int32_t)0x945b3539U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.n_new_members_by_source_graph;
        values->insert(std::make_pair((int32_t)0xb6a01739U, slot));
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
        slot.nativeObject = self.messages_graph;
        values->insert(std::make_pair((int32_t)0x48677f35U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.actions_graph;
        values->insert(std::make_pair((int32_t)0xe5676572U, slot));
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
        slot.nativeObject = self.weekdays_graph;
        values->insert(std::make_pair((int32_t)0x2b1f3c3U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.top_posters;
        values->insert(std::make_pair((int32_t)0x841e3066U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.top_admins;
        values->insert(std::make_pair((int32_t)0xb1b86f4dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.top_inviters;
        values->insert(std::make_pair((int32_t)0xbd7ba95cU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
