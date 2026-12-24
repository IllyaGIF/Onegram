#ifndef OG_TL_TLSTATS_PUBLICFORWARDS_DECLARED
#define OG_TL_TLSTATS_PUBLICFORWARDS_DECLARED

#import <Foundation/Foundation.h>
#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLstats_PublicForwards : NSObject <TLObject>
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t count;
@property (retain, nonatomic) NSArray *forwards;
@property (retain, nonatomic) NSString *next_offset;
@property (retain, nonatomic) NSArray *chats;
@property (retain, nonatomic) NSArray *users;
@end

@interface TLstats_PublicForwards$stats_publicForwards : TLstats_PublicForwards
@end

#endif
