#import "TGStatsGraphCollectionItem.h"

#import "TGStatsGraphCollectionItemView.h"
#import "TGStatsGraphView.h"

@implementation TGStatsGraphCollectionItem

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        self.selectable = false;
        self.highlightable = false;
    }
    return self;
}

- (Class)itemViewClass {
    return [TGStatsGraphCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize {
    return CGSizeMake(containerSize.width, [TGStatsGraphView heightForGraph:_graph]);
}

- (void)bindView:(TGCollectionItemView *)view {
    [super bindView:view];
    
    [(TGStatsGraphCollectionItemView *)view setGraph:_graph placeholderText:_placeholderText];
}

- (void)setGraph:(TGStatsGraph *)graph {
    _graph = graph;
    [(TGStatsGraphCollectionItemView *)[self boundView] setGraph:_graph placeholderText:_placeholderText];
}

- (void)setPlaceholderText:(NSString *)placeholderText {
    _placeholderText = placeholderText;
    [(TGStatsGraphCollectionItemView *)[self boundView] setGraph:_graph placeholderText:_placeholderText];
}

@end
