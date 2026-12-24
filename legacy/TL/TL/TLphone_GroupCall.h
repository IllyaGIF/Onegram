#ifndef OG_TL_TLPHONE_GROUPCALL_DECLARED
#define OG_TL_TLPHONE_GROUPCALL_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLGroupCall;

@interface TLphone_GroupCall : NSObject <TLObject>
@property (retain, nonatomic) TLGroupCall *call;
@property (retain, nonatomic) NSArray *participants;
@property (retain, nonatomic) NSString *participants_next_offset;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLphone_GroupCall$phone_groupCall : TLphone_GroupCall
@end

#endif
