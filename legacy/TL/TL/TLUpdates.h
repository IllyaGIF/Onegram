#ifndef OG_TL_TLUPDATES_DECLARED
#define OG_TL_TLUPDATES_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLUpdate;

@interface TLUpdates : NSObject <TLObject>


@end

@interface TLUpdates$updatesTooLong : TLUpdates
@end

@interface TLUpdates$updateShort : TLUpdates
@property (retain, nonatomic) TLUpdate *update;
@property (assign, nonatomic) int32_t date;
@end

@interface TLUpdates$updatesCombined : TLUpdates
@property (retain, nonatomic) NSArray *updates;
@property (retain, nonatomic) NSArray *users;
@property (retain, nonatomic) NSArray *chats;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t seq_start;
@property (assign, nonatomic) int32_t seq;
@end

@interface TLUpdates$updates : TLUpdates
@property (retain, nonatomic) NSArray *updates;
@property (retain, nonatomic) NSArray *users;
@property (retain, nonatomic) NSArray *chats;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t seq;
@end

#endif
