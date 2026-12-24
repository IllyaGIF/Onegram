#import "TGCollectionItem.h"

@class TGStatsGraph;

@interface TGStatsGraphCollectionItem : TGCollectionItem

@property (nonatomic, strong) TGStatsGraph *graph;
@property (nonatomic, strong) NSString *placeholderText;

@end
