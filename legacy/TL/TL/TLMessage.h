#ifndef OG_TL_TLMESSAGE_DECLARED
#define OG_TL_TLMESSAGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPeer;
@class TLMessageMedia;
@class TLMessageFwdHeader;
@class TLReplyMarkup;

@interface TLMessage : NSObject <TLObject>

@property (assign, nonatomic) int32_t n_id;

@end

@interface TLMessage$messageEmpty : TLMessage


@end

@interface TLMessage$message : TLMessage

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t from_id;
@property (retain, nonatomic) TLPeer *to_id;
@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) NSString *message;
@property (retain, nonatomic) TLMessageMedia *media;

@end

@interface TLMessage$messageMeta : TLMessage

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t from_id;
@property (retain, nonatomic) TLPeer *to_id;
@property (retain, nonatomic) TLMessageFwdHeader *fwd_from;
@property (assign, nonatomic) int64_t via_bot_id;
@property (assign, nonatomic) int32_t reply_to_msg_id;
@property (assign, nonatomic) int32_t date;
@property (retain, nonatomic) NSString *message;
@property (retain, nonatomic) TLMessageMedia *media;
@property (retain, nonatomic) TLReplyMarkup *reply_markup;
@property (retain, nonatomic) NSArray *entities;
@property (assign, nonatomic) int32_t views;
@property (assign, nonatomic) int32_t edit_date;
@property (retain, nonatomic) NSString *post_author;
@property (assign, nonatomic) int64_t grouped_id;

@end

#endif
