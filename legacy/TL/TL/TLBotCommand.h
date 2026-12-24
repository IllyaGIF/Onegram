#ifndef OG_TL_TLBOTCOMMAND_DECLARED
#define OG_TL_TLBOTCOMMAND_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLBotCommand : NSObject <TLObject>

@property (retain, nonatomic) NSString *command;
@property (retain, nonatomic) NSString *n_description;

@end

@interface TLBotCommand$botCommand : TLBotCommand


@end

#endif
