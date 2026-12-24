#ifndef OG_TL_TLSTATS_MESSAGESTATS_DECLARED
#define OG_TL_TLSTATS_MESSAGESTATS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLStatsGraph;

@interface TLstats_MessageStats : NSObject <TLObject>
@property (retain, nonatomic) TLStatsGraph *views_graph;
@property (retain, nonatomic) TLStatsGraph *reactions_by_emotion_graph;
@end

@interface TLstats_MessageStats$stats_messageStats : TLstats_MessageStats
@end

#endif
