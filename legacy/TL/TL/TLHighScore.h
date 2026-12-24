#ifndef OG_TL_TLHIGHSCORE_DECLARED
#define OG_TL_TLHIGHSCORE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLHighScore : NSObject <TLObject>

@property (assign, nonatomic) int32_t pos;
@property (assign, nonatomic) int64_t user_id;
@property (assign, nonatomic) int32_t score;

@end

@interface TLHighScore$highScore : TLHighScore


@end

#endif
