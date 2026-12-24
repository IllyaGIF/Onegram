#ifndef OG_TL_TLINPUTGAME_DECLARED
#define OG_TL_TLINPUTGAME_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;

@interface TLInputGame : NSObject <TLObject>


@end

@interface TLInputGame$inputGameID : TLInputGame
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@end

@interface TLInputGame$inputGameShortName : TLInputGame
@property (retain, nonatomic) TLInputUser *bot_id;
@property (retain, nonatomic) NSString *short_name;
@end

#endif
