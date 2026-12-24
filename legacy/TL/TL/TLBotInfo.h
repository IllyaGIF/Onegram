#ifndef OG_TL_TLBOTINFO_DECLARED
#define OG_TL_TLBOTINFO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLBotInfo : NSObject <TLObject>

@property (assign, nonatomic) int64_t user_id;
@property (retain, nonatomic) NSString *n_description;
@property (retain, nonatomic) NSArray *commands;

@end

@interface TLBotInfo$botInfo : TLBotInfo


@end

#endif
