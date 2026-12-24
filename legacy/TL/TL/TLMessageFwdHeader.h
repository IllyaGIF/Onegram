#ifndef OG_TL_TLMESSAGEFWDHEADER_DECLARED
#define OG_TL_TLMESSAGEFWDHEADER_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPeer;

@interface TLMessageFwdHeader : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t from_id;
@property (retain, nonatomic) NSString *from_name;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int64_t channel_id;
@property (assign, nonatomic) int32_t channel_post;
@property (retain, nonatomic) NSString *post_author;
@property (retain, nonatomic) TLPeer *saved_from_peer;
@property (assign, nonatomic) int32_t saved_from_msg_id;

@end

@interface TLMessageFwdHeader$messageFwdHeaderMeta : TLMessageFwdHeader


@end

#endif
