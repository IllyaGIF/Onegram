#ifndef OG_TL_TLPHONE_JOINASPEERS_DECLARED
#define OG_TL_TLPHONE_JOINASPEERS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLphone_JoinAsPeers : NSObject <TLObject>
@property (retain, nonatomic) NSArray *peers;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLphone_JoinAsPeers$phone_joinAsPeers : TLphone_JoinAsPeers
@end

#endif
