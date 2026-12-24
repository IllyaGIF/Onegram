#ifndef OG_TL_TLINPUTREPLYTO_DECLARED
#define OG_TL_TLINPUTREPLYTO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputPeer;

@interface TLInputReplyTo : NSObject <TLObject>


@end

@interface TLInputReplyTo$inputReplyToMessage : TLInputReplyTo
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t reply_to_msg_id;
@property (assign, nonatomic) int32_t top_msg_id;
@property (retain, nonatomic) TLInputPeer *reply_to_peer_id;
@property (retain, nonatomic) NSString *quote_text;
@property (retain, nonatomic) NSArray *quote_entities;
@property (assign, nonatomic) int32_t quote_offset;
@property (retain, nonatomic) TLInputPeer *monoforum_peer_id;
@property (assign, nonatomic) int32_t todo_item_id;
@property (retain, nonatomic) NSData *poll_option;
@property (retain, nonatomic) NSArray *quote_rich;
@end

#endif
