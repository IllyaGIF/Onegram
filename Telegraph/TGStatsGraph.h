#import <UIKit/UIKit.h>

typedef enum {
    TGStatsGraphTypeLine = 0,
    TGStatsGraphTypeBar = 1,
    TGStatsGraphTypeArea = 2,
    TGStatsGraphTypeStep = 3
} TGStatsGraphType;

@interface TGStatsGraphSeries : NSObject

@property (nonatomic, strong, readonly) NSString *name;
@property (nonatomic, strong, readonly) UIColor *color;
@property (nonatomic, strong, readonly) NSArray *values;
@property (nonatomic, readonly) TGStatsGraphType type;

@end

@interface TGStatsGraph : NSObject

@property (nonatomic, strong, readonly) NSArray *xValues;
@property (nonatomic, strong, readonly) NSArray *series;
@property (nonatomic, readonly) bool percentage;
@property (nonatomic, readonly) bool stacked;
@property (nonatomic, readonly) bool yScaled;
@property (nonatomic, readonly) bool hourly;

+ (TGStatsGraph *)graphWithJSON:(NSString *)json;

+ (NSString *)compactValueString:(double)value;
+ (NSString *)valueString:(double)value;
+ (NSString *)valueString:(double)current previous:(double)previous;

- (TGStatsGraphType)type;

@end
