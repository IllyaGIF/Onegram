#import "TGStatsGraphCollectionItemView.h"

#import "TGStatsGraphView.h"
#import "TGPresentation.h"

@interface TGStatsGraphCollectionItemView () {
    TGStatsGraphView *_graphView;
}

@end

@implementation TGStatsGraphCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _graphView = [[TGStatsGraphView alloc] initWithFrame:self.bounds];
        [self.contentView addSubview:_graphView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation {
    [super setPresentation:presentation];
    
    _graphView.textColor = presentation.pallete.collectionMenuVariantColor;
    _graphView.gridColor = presentation.pallete.collectionMenuSeparatorColor;
    [_graphView setNeedsDisplay];
}

- (void)setGraph:(TGStatsGraph *)graph placeholderText:(NSString *)placeholderText {
    _graphView.placeholderText = placeholderText;
    _graphView.graph = graph;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    
    CGFloat classicInset = [TGPresentation classicThemeStyle] ? 10.0f : 0.0f;
    _graphView.frame = CGRectMake(classicInset + self.safeAreaInset.left, 0.0f, self.bounds.size.width - classicInset * 2.0f - self.safeAreaInset.left - self.safeAreaInset.right, self.bounds.size.height);
}

@end
