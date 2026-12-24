#import "TGStatsGraph.h"

@interface TGStatsGraphSeries ()

- (instancetype)initWithName:(NSString *)name color:(UIColor *)color values:(NSArray *)values type:(TGStatsGraphType)type;

@end

@implementation TGStatsGraphSeries

- (instancetype)initWithName:(NSString *)name color:(UIColor *)color values:(NSArray *)values type:(TGStatsGraphType)type {
    self = [super init];
    if (self != nil) {
        _name = name;
        _color = color;
        _values = values;
        _type = type;
    }
    return self;
}

@end

static UIColor *TGStatsGraphColor(NSString *string) {
    NSRange range = [string rangeOfString:@"#" options:NSBackwardsSearch];
    NSString *hex = range.location == NSNotFound ? string : [string substringFromIndex:range.location + 1];
    unsigned int value = 0;
    if (hex.length != 6 || ![[NSScanner scannerWithString:hex] scanHexInt:&value])
        return [UIColor colorWithRed:0.2f green:0.55f blue:0.9f alpha:1.0f];
    return [UIColor colorWithRed:((value >> 16) & 0xff) / 255.0f green:((value >> 8) & 0xff) / 255.0f blue:(value & 0xff) / 255.0f alpha:1.0f];
}

static TGStatsGraphType TGStatsGraphTypeFromString(NSString *string) {
    if ([string isEqualToString:@"bar"])
        return TGStatsGraphTypeBar;
    if ([string isEqualToString:@"area"])
        return TGStatsGraphTypeArea;
    if ([string isEqualToString:@"step"])
        return TGStatsGraphTypeStep;
    return TGStatsGraphTypeLine;
}

@implementation TGStatsGraph

+ (TGStatsGraph *)graphWithJSON:(NSString *)json {
    NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
    if (data == nil)
        return nil;
    id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![object isKindOfClass:[NSDictionary class]])
        return nil;
    NSDictionary *dict = object;
    NSArray *columns = dict[@"columns"];
    NSDictionary *types = dict[@"types"];
    NSDictionary *names = dict[@"names"];
    NSDictionary *colors = dict[@"colors"];
    if (![columns isKindOfClass:[NSArray class]] || ![types isKindOfClass:[NSDictionary class]])
        return nil;
    
    TGStatsGraph *graph = [[TGStatsGraph alloc] init];
    NSMutableArray *series = [[NSMutableArray alloc] init];
    for (NSArray *column in columns) {
        if (![column isKindOfClass:[NSArray class]] || column.count < 1 || ![column[0] isKindOfClass:[NSString class]])
            continue;
        NSString *key = column[0];
        NSArray *values = [column subarrayWithRange:NSMakeRange(1, column.count - 1)];
        NSString *type = [types[key] isKindOfClass:[NSString class]] ? types[key] : @"line";
        if ([type isEqualToString:@"x"]) {
            graph->_xValues = values;
        } else {
            NSString *name = [names isKindOfClass:[NSDictionary class]] && [names[key] isKindOfClass:[NSString class]] ? names[key] : key;
            NSString *color = [colors isKindOfClass:[NSDictionary class]] && [colors[key] isKindOfClass:[NSString class]] ? colors[key] : @"";
            [series addObject:[[TGStatsGraphSeries alloc] initWithName:name color:TGStatsGraphColor(color) values:values type:TGStatsGraphTypeFromString(type)]];
        }
    }
    graph->_series = series;
    graph->_percentage = [dict[@"percentage"] respondsToSelector:@selector(boolValue)] && [dict[@"percentage"] boolValue];
    graph->_stacked = [dict[@"stacked"] respondsToSelector:@selector(boolValue)] && [dict[@"stacked"] boolValue];
    graph->_yScaled = [dict[@"y_scaled"] respondsToSelector:@selector(boolValue)] && [dict[@"y_scaled"] boolValue];
    if (graph->_xValues.count >= 2) {
        double first = [graph->_xValues[0] doubleValue];
        double second = [graph->_xValues[1] doubleValue];
        graph->_hourly = second - first < 24.0 * 60.0 * 60.0 * 1000.0 - 1.0;
    }
    if (graph->_xValues.count == 0 || series.count == 0)
        return nil;
    return graph;
}

- (TGStatsGraphType)type {
    TGStatsGraphSeries *first = _series.firstObject;
    return first.type;
}

+ (NSString *)compactValueString:(double)value {
    double absValue = fabs(value);
    if (absValue >= 1000000.0)
        return [NSString stringWithFormat:@"%.1fM", value / 1000000.0];
    if (absValue >= 10000.0)
        return [NSString stringWithFormat:@"%.0fK", value / 1000.0];
    if (absValue >= 1000.0)
        return [NSString stringWithFormat:@"%.1fK", value / 1000.0];
    if (absValue - floor(absValue) > 0.01)
        return [NSString stringWithFormat:@"%.1f", value];
    return [NSString stringWithFormat:@"%.0f", value];
}

+ (NSString *)valueString:(double)value {
    if (fabs(value - round(value)) > 0.01)
        return [NSString stringWithFormat:@"%.1f", value];
    static NSNumberFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSNumberFormatter alloc] init];
        formatter.numberStyle = NSNumberFormatterDecimalStyle;
    });
    return [formatter stringFromNumber:@((long long)round(value))];
}

+ (NSString *)valueString:(double)current previous:(double)previous {
    double diff = current - previous;
    if (fabs(diff) < 0.01)
        return [self valueString:current];
    NSString *percent = previous > 0.0 ? [NSString stringWithFormat:@" (%.1f%%)", fabs(diff) / previous * 100.0] : @"";
    return [NSString stringWithFormat:@"%@  %@%@%@", [self valueString:current], diff > 0.0 ? @"+" : @"−", [self compactValueString:fabs(diff)], percent];
}

@end
