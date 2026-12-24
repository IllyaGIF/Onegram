#ifndef OG_TL_TLPHONE_GROUPPARTICIPANTS_DECLARED
#define OG_TL_TLPHONE_GROUPPARTICIPANTS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLphone_GroupParticipants : NSObject <TLObject>
@property (assign, nonatomic) int32_t count;
@property (retain, nonatomic) NSArray *participants;
@property (retain, nonatomic) NSString *next_offset;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;
@property (assign, nonatomic) int32_t version;
@end

@interface TLphone_GroupParticipants$phone_groupParticipants : TLphone_GroupParticipants
@end

#endif
