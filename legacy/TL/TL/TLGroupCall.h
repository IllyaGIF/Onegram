#ifndef OG_TL_TLGROUPCALL_DECLARED
#define OG_TL_TLGROUPCALL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPeer;

@interface TLRPCphone_sendGroupCallMessage : TLMetaRpc
@property (nonatomic) int64_t callId;
@property (nonatomic) int64_t accessHash;
@property (nonatomic) int64_t randomId;
@property (nonatomic, copy) NSString *text;
@end

@interface TLGroupCall : NSObject <TLObject>


@end

@interface TLGroupCall$groupCall : TLGroupCall
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int32_t participants_count;
@property (retain, nonatomic) NSString *title;
@property (assign, nonatomic) int32_t stream_dc_id;
@property (assign, nonatomic) int32_t record_start_date;
@property (assign, nonatomic) int32_t schedule_date;
@property (assign, nonatomic) int32_t unmuted_video_count;
@property (assign, nonatomic) int32_t unmuted_video_limit;
@property (assign, nonatomic) int32_t version;
@property (retain, nonatomic) NSString *invite_link;
@property (assign, nonatomic) int64_t send_paid_messages_stars;
@property (retain, nonatomic) TLPeer *default_send_as;
@end

@interface TLGroupCall$groupCallDiscarded : TLGroupCall
@property (assign, nonatomic) int64_t n_id;
@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int32_t duration;
@end

#endif
