#ifndef OG_TL_TLWEBAUTHORIZATION_DECLARED
#define OG_TL_TLWEBAUTHORIZATION_DECLARED

#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLWebAuthorization : NSObject <TLObject>

@property (assign, nonatomic) int64_t n_hash;
@property (assign, nonatomic) int64_t bot_id;
@property (retain, nonatomic) NSString *domain;
@property (retain, nonatomic) NSString *browser;
@property (retain, nonatomic) NSString *platform;
@property (assign, nonatomic) int32_t date_created;
@property (assign, nonatomic) int32_t date_active;
@property (retain, nonatomic) NSString *ip;
@property (retain, nonatomic) NSString *region;

@end


@interface TLWebAuthorization$webAuthorization : TLWebAuthorization

@end

#endif
