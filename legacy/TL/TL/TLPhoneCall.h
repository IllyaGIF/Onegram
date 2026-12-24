#ifndef OG_TL_TLPHONECALL_DECLARED
#define OG_TL_TLPHONECALL_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLPhoneCallProtocol;
@class TLPhoneCallDiscardReason;
@class TLPhoneConnection;

@interface TLPhoneCall : NSObject <TLObject>

@property (assign, nonatomic) int64_t n_id;

@end

@interface TLPhoneCall$phoneCallEmpty : TLPhoneCall
@end

@interface TLPhoneCall$phoneCallWaitingMeta : TLPhoneCall

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int64_t admin_id;
@property (assign, nonatomic) int64_t participant_id;
@property (retain, nonatomic) TLPhoneCallProtocol *protocol;
@property (assign, nonatomic) int32_t receive_date;

@end

@interface TLPhoneCall$phoneCallRequested : TLPhoneCall
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int64_t admin_id;
@property (assign, nonatomic) int64_t participant_id;
@property (retain, nonatomic) NSData *g_a_hash;
@property (retain, nonatomic) TLPhoneCallProtocol *protocol;
@end

@interface TLPhoneCall$phoneCallDiscardedMeta : TLPhoneCall

@property (assign, nonatomic) int32_t flags;
@property (retain, nonatomic) TLPhoneCallDiscardReason *reason;
@property (assign, nonatomic) int32_t duration;

@end

@interface TLPhoneCall$phoneCallAccepted : TLPhoneCall
@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int64_t admin_id;
@property (assign, nonatomic) int64_t participant_id;
@property (retain, nonatomic) NSData *g_b;
@property (retain, nonatomic) TLPhoneCallProtocol *protocol;
@end

@interface TLPhoneCall$phoneCall : TLPhoneCall

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t access_hash;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int64_t admin_id;
@property (assign, nonatomic) int64_t participant_id;
@property (retain, nonatomic) NSData *g_a_or_b;
@property (assign, nonatomic) int64_t key_fingerprint;
@property (retain, nonatomic) TLPhoneCallProtocol *protocol;
@property (retain, nonatomic) TLPhoneConnection *connection;
@property (retain, nonatomic) NSArray *alternative_connections;
@property (retain, nonatomic) NSArray *connections;
@property (assign, nonatomic) int32_t start_date;

@end

#endif
