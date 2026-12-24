#ifndef OG_TL_TLSTATSGRAPH_DECLARED
#define OG_TL_TLSTATSGRAPH_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLDataJSON;

@interface TLStatsGraph : NSObject <TLObject>
@end

@interface TLStatsGraph$statsGraphAsync : TLStatsGraph
@property (retain, nonatomic) NSString *token;
@end

@interface TLStatsGraph$statsGraphError : TLStatsGraph
@property (retain, nonatomic) NSString *error;
@end

@interface TLStatsGraph$statsGraph : TLStatsGraph
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLDataJSON *json;
@property (retain, nonatomic) NSString *zoom_token;
@end

#endif
