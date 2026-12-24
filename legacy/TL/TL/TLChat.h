#ifndef OG_TL_TLCHAT_DECLARED
#define OG_TL_TLCHAT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLChatPhoto;
@class TLChannelAdminRights;

@interface TLChat : NSObject <TLObject>

@property (assign, nonatomic) int64_t n_id;

@end

@interface TLChat$chatEmpty : TLChat


@end

@interface TLChat$chatForbidden : TLChat

@property (retain, nonatomic) NSString *title;

@end

@interface TLChat$channelMeta : TLChat

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t access_hash;
@property (retain, nonatomic) NSString *title;
@property (retain, nonatomic) NSString *username;
@property (retain, nonatomic) TLChatPhoto *photo;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t version;
@property (retain, nonatomic) NSString *restriction_reason;
@property (retain, nonatomic) TLChannelAdminRights *admin_rights;
@end

@interface TLChat$channelForbiddenMeta : TLChat

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int64_t access_hash;
@property (retain, nonatomic) NSString *title;
@property (assign, nonatomic) int32_t until_date;

@end

#endif
