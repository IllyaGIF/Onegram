#ifndef OG_TL_TLSTATS_MEGAGROUPSTATS_DECLARED
#define OG_TL_TLSTATS_MEGAGROUPSTATS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLStatsAbsValueAndPrev;
@class TLStatsDateRangeDays;
@class TLStatsGraph;

@interface TLstats_MegagroupStats : NSObject <TLObject>
@property (retain, nonatomic) TLStatsDateRangeDays *period;
@property (retain, nonatomic) TLStatsAbsValueAndPrev *members;
@property (retain, nonatomic) TLStatsAbsValueAndPrev *messages;
@property (retain, nonatomic) TLStatsAbsValueAndPrev *viewers;
@property (retain, nonatomic) TLStatsAbsValueAndPrev *posters;
@property (retain, nonatomic) TLStatsGraph *growth_graph;
@property (retain, nonatomic) TLStatsGraph *members_graph;
@property (retain, nonatomic) TLStatsGraph *n_new_members_by_source_graph;
@property (retain, nonatomic) TLStatsGraph *languages_graph;
@property (retain, nonatomic) TLStatsGraph *messages_graph;
@property (retain, nonatomic) TLStatsGraph *actions_graph;
@property (retain, nonatomic) TLStatsGraph *top_hours_graph;
@property (retain, nonatomic) TLStatsGraph *weekdays_graph;
@property (retain, nonatomic) NSArray *top_posters;
@property (retain, nonatomic) NSArray *top_admins;
@property (retain, nonatomic) NSArray *top_inviters;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLstats_MegagroupStats$stats_megagroupStats : TLstats_MegagroupStats
@end

#endif
