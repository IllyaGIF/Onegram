#ifndef OG_TL_TLINPUTBOTINLINERESULT_DECLARED
#define OG_TL_TLINPUTBOTINLINERESULT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputBotInlineMessage;

@interface TLInputBotInlineResult : NSObject <TLObject>

@property (retain, nonatomic) NSString *n_id;
@property (retain, nonatomic) NSString *short_name;
@property (retain, nonatomic) TLInputBotInlineMessage *send_message;

@end

@interface TLInputBotInlineResult$inputBotInlineResultGame : TLInputBotInlineResult
@end

#endif
