#ifndef OG_TL_TLSTATS_BROADCASTSTATS_DECLARED
#define OG_TL_TLSTATS_BROADCASTSTATS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLStatsAbsValueAndPrev;
@class TLStatsDateRangeDays;
@class TLStatsGraph;
@class TLStatsPercentValue;

@interface TLstats_BroadcastStats : NSObject <TLObject>
@property (retain, nonatomic) TLStatsDateRangeDays *period;
@property (retain, nonatomic) TLStatsAbsValueAndPrev *followers;
@property (retain, nonatomic) TLStatsAbsValueAndPrev *views_per_post;
@property (retain, nonatomic) TLStatsAbsValueAndPrev *shares_per_post;
@property (retain, nonatomic) TLStatsAbsValueAndPrev *reactions_per_post;
@property (retain, nonatomic) TLStatsAbsValueAndPrev *views_per_story;
@property (retain, nonatomic) TLStatsAbsValueAndPrev *shares_per_story;
@property (retain, nonatomic) TLStatsAbsValueAndPrev *reactions_per_story;
@property (retain, nonatomic) TLStatsPercentValue *enabled_notifications;
@property (retain, nonatomic) TLStatsGraph *growth_graph;
@property (retain, nonatomic) TLStatsGraph *followers_graph;
@property (retain, nonatomic) TLStatsGraph *mute_graph;
@property (retain, nonatomic) TLStatsGraph *top_hours_graph;
@property (retain, nonatomic) TLStatsGraph *interactions_graph;
@property (retain, nonatomic) TLStatsGraph *iv_interactions_graph;
@property (retain, nonatomic) TLStatsGraph *views_by_source_graph;
@property (retain, nonatomic) TLStatsGraph *n_new_followers_by_source_graph;
@property (retain, nonatomic) TLStatsGraph *languages_graph;
@property (retain, nonatomic) TLStatsGraph *reactions_by_emotion_graph;
@property (retain, nonatomic) TLStatsGraph *story_interactions_graph;
@property (retain, nonatomic) TLStatsGraph *story_reactions_by_emotion_graph;
@property (retain, nonatomic) NSArray *recent_posts_interactions;
@end

@interface TLstats_BroadcastStats$stats_broadcastStats : TLstats_BroadcastStats
@end

#endif
