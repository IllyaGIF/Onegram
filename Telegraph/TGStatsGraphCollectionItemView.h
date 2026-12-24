#import "TGCollectionItemView.h"

@class TGStatsGraph;

@interface TGStatsGraphCollectionItemView : TGCollectionItemView

- (void)setGraph:(TGStatsGraph *)graph placeholderText:(NSString *)placeholderText;

@end
