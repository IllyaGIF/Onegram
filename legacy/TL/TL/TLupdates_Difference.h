#ifndef OG_TL_TLUPDATES_DIFFERENCE_DECLARED
#define OG_TL_TLUPDATES_DIFFERENCE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLupdates_State;

@interface TLupdates_Difference : NSObject <TLObject>


@end

@interface TLupdates_Difference$updates_differenceEmpty : TLupdates_Difference
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t seq;
@end

@interface TLupdates_Difference$updates_difference : TLupdates_Difference
@property (retain, nonatomic) NSArray *n_new_messages;
@property (retain, nonatomic) NSArray *n_new_encrypted_messages;
@property (retain, nonatomic) NSArray *other_updates;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;
@property (retain, nonatomic) TLupdates_State *state;
@end

@interface TLupdates_Difference$updates_differenceSlice : TLupdates_Difference
@property (retain, nonatomic) NSArray *n_new_messages;
@property (retain, nonatomic) NSArray *n_new_encrypted_messages;
@property (retain, nonatomic) NSArray *other_updates;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;
@property (retain, nonatomic) TLupdates_State *intermediate_state;
@end

@interface TLupdates_Difference$updates_differenceTooLong : TLupdates_Difference
@property (assign, nonatomic) int32_t pts;
@end

#endif
