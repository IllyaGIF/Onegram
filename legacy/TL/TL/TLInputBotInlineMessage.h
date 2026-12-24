#ifndef OG_TL_TLINPUTBOTINLINEMESSAGE_DECLARED
#define OG_TL_TLINPUTBOTINLINEMESSAGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLReplyMarkup;

@interface TLInputBotInlineMessage : NSObject <TLObject>

@property (retain, nonatomic) TLReplyMarkup *reply_markup;

@end

@interface TLInputBotInlineMessage$inputBotInlineMessageGame : TLInputBotInlineMessage


@end

#endif
