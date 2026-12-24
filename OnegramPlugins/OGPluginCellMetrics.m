#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <Foundation/Foundation.h>
#import <pthread.h>
#import <string.h>

typedef struct
{
    uint64_t count;
    double total;
    double peak;
} OGCellMetric;

static pthread_mutex_t OGMetricLock = PTHREAD_MUTEX_INITIALIZER;
static OGCellMetric OGMetricValues[3];
static NSString *const OGMetricNames[] = {@"dialog_layout", @"message_decoration", @"comment_cell"};

void OGPluginCellMetricsRecord(unsigned int kind, double elapsedMilliseconds)
{
    if (kind >= 3 || elapsedMilliseconds < 0.0 || elapsedMilliseconds > 60000.0)
        return;
    if (pthread_mutex_trylock(&OGMetricLock) != 0)
        return;
    OGCellMetric *value = &OGMetricValues[kind];
    value->count++;
    value->total += elapsedMilliseconds;
    if (value->peak < elapsedMilliseconds)
        value->peak = elapsedMilliseconds;
    pthread_mutex_unlock(&OGMetricLock);
}

@interface OGPluginCellMetrics : NSObject

+ (NSDictionary *)snapshot;
+ (void)clear;

@end

@implementation OGPluginCellMetrics

+ (NSDictionary *)snapshot
{
    OGCellMetric values[3];
    pthread_mutex_lock(&OGMetricLock);
    memcpy(values, OGMetricValues, sizeof(values));
    pthread_mutex_unlock(&OGMetricLock);
    NSMutableDictionary *result = [[NSMutableDictionary alloc] initWithCapacity:3];
    for (NSUInteger index = 0; index < 3; index++)
    {
        OGCellMetric value = values[index];
        if (value.count != 0)
            [result setObject:@{ @"samples": @(value.count),
                                 @"average_ms": @(value.total / value.count),
                                 @"peak_ms": @(value.peak) } forKey:OGMetricNames[index]];
    }
    return result;
}

+ (void)clear
{
    pthread_mutex_lock(&OGMetricLock);
    memset(OGMetricValues, 0, sizeof(OGMetricValues));
    pthread_mutex_unlock(&OGMetricLock);
}

@end

#endif
