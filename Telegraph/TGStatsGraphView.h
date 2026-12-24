#import <UIKit/UIKit.h>

@class TGStatsGraph;

@interface TGStatsGraphView : UIView

@property (nonatomic, strong) TGStatsGraph *graph;
@property (nonatomic, strong) UIColor *textColor;
@property (nonatomic, strong) UIColor *gridColor;
@property (nonatomic, strong) NSString *placeholderText;

+ (CGFloat)heightForGraph:(TGStatsGraph *)graph;

@end
