#ifndef OG_TL_TLREPLYMARKUP_DECLARED
#define OG_TL_TLREPLYMARKUP_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLReplyMarkup : NSObject <TLObject>


@end

@interface TLReplyMarkup$replyKeyboardHide : TLReplyMarkup
@property (assign, nonatomic) int32_t flags;
@end

@interface TLReplyMarkup$replyKeyboardForceReply : TLReplyMarkup

@property (assign, nonatomic) int32_t flags;

@end

@interface TLReplyMarkup$replyKeyboardMarkup : TLReplyMarkup

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSArray *rows;

@end

@interface TLReplyMarkup$replyInlineMarkup : TLReplyMarkup
@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) NSArray *rows;
@end

#endif
