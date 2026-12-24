#import "TGStatsGraphView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGStatsGraph.h"

static const CGFloat TGStatsGraphChartHeight = 190.0f;
static const CGFloat TGStatsGraphLegendRowHeight = 20.0f;

static NSDateFormatter *TGStatsGraphFormatter(bool hourly) {
    static NSDateFormatter *dayFormatter = nil;
    static NSDateFormatter *hourFormatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dayFormatter = [[NSDateFormatter alloc] init];
        dayFormatter.dateFormat = @"d MMM";
        hourFormatter = [[NSDateFormatter alloc] init];
        hourFormatter.dateFormat = @"HH:mm";
    });
    return hourly ? hourFormatter : dayFormatter;
}

@implementation TGStatsGraphView

+ (CGFloat)heightForGraph:(TGStatsGraph *)graph {
    NSUInteger rows = (graph.series.count + 1) / 2;
    return TGStatsGraphChartHeight + 16.0f + rows * TGStatsGraphLegendRowHeight + 8.0f;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = false;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)setGraph:(TGStatsGraph *)graph {
    _graph = graph;
    [self setNeedsDisplay];
}

- (void)setPlaceholderText:(NSString *)placeholderText {
    _placeholderText = placeholderText;
    [self setNeedsDisplay];
}

- (double)valueAt:(NSUInteger)index series:(TGStatsGraphSeries *)series {
    if (index >= series.values.count)
        return 0.0;
    id value = series.values[index];
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : 0.0;
}

- (void)drawText:(NSString *)text atPoint:(CGPoint)point font:(UIFont *)font color:(UIColor *)color {
    [color set];
    [text drawAtPoint:point withFont:font];
}

- (void)drawRect:(CGRect)__unused rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    UIFont *labelFont = TGSystemFontOfSize(10.0f);
    UIColor *textColor = _textColor ?: [UIColor grayColor];
    UIColor *gridColor = _gridColor ?: [UIColor colorWithWhite:0.85f alpha:1.0f];
    
    CGRect chartRect = CGRectMake(12.0f, 10.0f, self.bounds.size.width - 24.0f, TGStatsGraphChartHeight - 30.0f);
    
    if (_graph == nil) {
        NSString *text = _placeholderText ?: @"";
        CGSize size = [text sizeWithFont:TGSystemFontOfSize(14.0f)];
        [self drawText:text atPoint:CGPointMake(CGFloor((self.bounds.size.width - size.width) / 2.0f), CGFloor(chartRect.origin.y + (chartRect.size.height - size.height) / 2.0f)) font:TGSystemFontOfSize(14.0f) color:textColor];
        return;
    }
    
    NSUInteger count = _graph.xValues.count;
    if (count == 0)
        return;
    TGStatsGraphType type = [_graph type];
    bool percentage = _graph.percentage || type == TGStatsGraphTypeArea;
    bool stacked = _graph.stacked || type == TGStatsGraphTypeBar;
    
    double maxValue = 0.0;
    if (percentage) {
        maxValue = 100.0;
    } else if (stacked) {
        for (NSUInteger i = 0; i < count; i++) {
            double sum = 0.0;
            for (TGStatsGraphSeries *series in _graph.series)
                sum += [self valueAt:i series:series];
            maxValue = MAX(maxValue, sum);
        }
    } else {
        for (TGStatsGraphSeries *series in _graph.series) {
            for (NSUInteger i = 0; i < count; i++)
                maxValue = MAX(maxValue, [self valueAt:i series:series]);
        }
    }
    if (maxValue <= 0.0)
        maxValue = 1.0;
    
    CGContextSetLineWidth(context, 0.5f);
    CGContextSetStrokeColorWithColor(context, gridColor.CGColor);
    for (int i = 0; i <= 4; i++) {
        CGFloat y = CGRectGetMaxY(chartRect) - chartRect.size.height * i / 4.0f;
        CGContextMoveToPoint(context, chartRect.origin.x, y);
        CGContextAddLineToPoint(context, CGRectGetMaxX(chartRect), y);
        CGContextStrokePath(context);
        NSString *label = percentage ? [NSString stringWithFormat:@"%d%%", i * 25] : [TGStatsGraph compactValueString:maxValue * i / 4.0];
        [self drawText:label atPoint:CGPointMake(chartRect.origin.x, y - 13.0f) font:labelFont color:textColor];
    }
    
    CGFloat step = count > 1 ? chartRect.size.width / (CGFloat)(count - 1) : chartRect.size.width;
    CGFloat (^xAt)(NSUInteger) = ^CGFloat(NSUInteger index) {
        return count > 1 ? chartRect.origin.x + step * index : CGRectGetMidX(chartRect);
    };
    CGFloat (^yAt)(double, double) = ^CGFloat(double value, double maximum) {
        return CGRectGetMaxY(chartRect) - (CGFloat)(value / maximum) * chartRect.size.height;
    };
    
    if (type == TGStatsGraphTypeBar) {
        CGFloat barWidth = MAX(1.0f, chartRect.size.width / (CGFloat)count * 0.8f);
        for (NSUInteger i = 0; i < count; i++) {
            double base = 0.0;
            CGFloat x = chartRect.origin.x + chartRect.size.width * i / (CGFloat)count + (chartRect.size.width / (CGFloat)count - barWidth) / 2.0f;
            for (TGStatsGraphSeries *series in _graph.series) {
                double value = [self valueAt:i series:series];
                CGFloat top = yAt(base + value, maxValue);
                CGFloat bottom = yAt(base, maxValue);
                CGContextSetFillColorWithColor(context, series.color.CGColor);
                CGContextFillRect(context, CGRectMake(x, top, barWidth, bottom - top));
                base += value;
            }
        }
    } else if (percentage) {
        double *totals = calloc(count, sizeof(double));
        for (NSUInteger i = 0; i < count; i++) {
            for (TGStatsGraphSeries *series in _graph.series)
                totals[i] += [self valueAt:i series:series];
        }
        double *lower = calloc(count, sizeof(double));
        for (TGStatsGraphSeries *series in _graph.series) {
            CGMutablePathRef path = CGPathCreateMutable();
            for (NSUInteger i = 0; i < count; i++) {
                double share = totals[i] > 0.0 ? [self valueAt:i series:series] / totals[i] * 100.0 : 0.0;
                CGFloat y = yAt(lower[i] + share, 100.0);
                if (i == 0)
                    CGPathMoveToPoint(path, NULL, xAt(i), y);
                else
                    CGPathAddLineToPoint(path, NULL, xAt(i), y);
            }
            for (NSInteger i = (NSInteger)count - 1; i >= 0; i--)
                CGPathAddLineToPoint(path, NULL, xAt((NSUInteger)i), yAt(lower[i], 100.0));
            CGPathCloseSubpath(path);
            CGContextAddPath(context, path);
            CGContextSetFillColorWithColor(context, series.color.CGColor);
            CGContextFillPath(context);
            CGPathRelease(path);
            for (NSUInteger i = 0; i < count; i++)
                lower[i] += totals[i] > 0.0 ? [self valueAt:i series:series] / totals[i] * 100.0 : 0.0;
        }
        free(lower);
        free(totals);
    } else {
        CGContextSetLineWidth(context, 2.0f);
        CGContextSetLineJoin(context, kCGLineJoinRound);
        for (TGStatsGraphSeries *series in _graph.series) {
            double seriesMax = maxValue;
            if (_graph.yScaled) {
                seriesMax = 0.0;
                for (NSUInteger i = 0; i < count; i++)
                    seriesMax = MAX(seriesMax, [self valueAt:i series:series]);
                if (seriesMax <= 0.0)
                    seriesMax = 1.0;
            }
            CGContextBeginPath(context);
            for (NSUInteger i = 0; i < count; i++) {
                CGFloat y = yAt([self valueAt:i series:series], seriesMax);
                if (i == 0) {
                    CGContextMoveToPoint(context, xAt(i), y);
                } else if (series.type == TGStatsGraphTypeStep) {
                    CGContextAddLineToPoint(context, xAt(i), yAt([self valueAt:i - 1 series:series], seriesMax));
                    CGContextAddLineToPoint(context, xAt(i), y);
                } else {
                    CGContextAddLineToPoint(context, xAt(i), y);
                }
            }
            CGContextSetStrokeColorWithColor(context, series.color.CGColor);
            CGContextStrokePath(context);
        }
    }
    
    NSUInteger labelCount = MIN((NSUInteger)5, count);
    NSDateFormatter *formatter = TGStatsGraphFormatter(_graph.hourly);
    for (NSUInteger i = 0; i < labelCount; i++) {
        NSUInteger index = labelCount > 1 ? (count - 1) * i / (labelCount - 1) : 0;
        double timestamp = [_graph.xValues[index] doubleValue] / 1000.0;
        NSString *label = [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:timestamp]];
        CGSize size = [label sizeWithFont:labelFont];
        CGFloat x = xAt(index) - size.width / 2.0f;
        x = MAX(chartRect.origin.x, MIN(CGRectGetMaxX(chartRect) - size.width, x));
        [self drawText:label atPoint:CGPointMake(x, CGRectGetMaxY(chartRect) + 5.0f) font:labelFont color:textColor];
    }
    
    UIFont *legendFont = TGSystemFontOfSize(13.0f);
    CGFloat legendTop = TGStatsGraphChartHeight + 8.0f;
    CGFloat columnWidth = (self.bounds.size.width - 24.0f) / 2.0f;
    for (NSUInteger i = 0; i < _graph.series.count; i++) {
        TGStatsGraphSeries *series = _graph.series[i];
        CGFloat x = 12.0f + columnWidth * (i % 2);
        CGFloat y = legendTop + TGStatsGraphLegendRowHeight * (i / 2);
        CGContextSetFillColorWithColor(context, series.color.CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(x, y + 5.0f, 8.0f, 8.0f));
        [textColor set];
        [series.name drawInRect:CGRectMake(x + 14.0f, y, columnWidth - 18.0f, TGStatsGraphLegendRowHeight) withFont:legendFont lineBreakMode:NSLineBreakByTruncatingTail];
    }
}

@end
