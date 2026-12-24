#ifndef OG_TL_TLMESSAGES_HIGHSCORES_DECLARED
#define OG_TL_TLMESSAGES_HIGHSCORES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLmessages_HighScores : NSObject <TLObject>

@property (retain, nonatomic) NSArray *scores;
@property (retain, nonatomic) NSArray *users;

@end

@interface TLmessages_HighScores$messages_highScores : TLmessages_HighScores
@end

#endif
