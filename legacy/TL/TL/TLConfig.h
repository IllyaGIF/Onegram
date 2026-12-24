#ifndef OG_TL_TLCONFIG_DECLARED
#define OG_TL_TLCONFIG_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLConfig : NSObject <TLObject>

@property (assign, nonatomic) int32_t flags;
@property (assign, nonatomic) int32_t date;
@property (assign, nonatomic) int32_t expires;
@property (assign, nonatomic) bool test_mode;
@property (assign, nonatomic) int32_t this_dc;
@property (retain, nonatomic) NSArray *dc_options;
@property (retain, nonatomic) NSString *dc_txt_domain_name;
@property (assign, nonatomic) int32_t chat_size_max;
@property (assign, nonatomic) int32_t megagroup_size_max;
@property (assign, nonatomic) int32_t forwarded_count_max;
@property (assign, nonatomic) int32_t online_update_period_ms;
@property (assign, nonatomic) int32_t offline_blur_timeout_ms;
@property (assign, nonatomic) int32_t offline_idle_timeout_ms;
@property (assign, nonatomic) int32_t online_cloud_timeout_ms;
@property (assign, nonatomic) int32_t notify_cloud_delay_ms;
@property (assign, nonatomic) int32_t notify_default_delay_ms;
@property (assign, nonatomic) int32_t push_chat_period_ms;
@property (assign, nonatomic) int32_t push_chat_limit;
@property (assign, nonatomic) int32_t saved_gifs_limit;
@property (assign, nonatomic) int32_t edit_time_limit;
@property (assign, nonatomic) int32_t revoke_time_limit;
@property (assign, nonatomic) int32_t revoke_pm_time_limit;
@property (assign, nonatomic) int32_t rating_e_decay;
@property (assign, nonatomic) int32_t stickers_recent_limit;
@property (assign, nonatomic) int32_t stickers_faved_limit;
@property (assign, nonatomic) int32_t channels_read_media_period;
@property (assign, nonatomic) int32_t tmp_sessions;
@property (assign, nonatomic) int32_t pinned_dialogs_count_max;
@property (assign, nonatomic) int32_t call_receive_timeout_ms;
@property (assign, nonatomic) int32_t call_ring_timeout_ms;
@property (assign, nonatomic) int32_t call_connect_timeout_ms;
@property (assign, nonatomic) int32_t call_packet_timeout_ms;
@property (retain, nonatomic) NSString *me_url_prefix;
@property (retain, nonatomic) NSString *autoupdate_url_prefix;
@property (retain, nonatomic) NSString *gif_search_username;
@property (retain, nonatomic) NSString *venue_search_username;
@property (retain, nonatomic) NSString *img_search_username;
@property (retain, nonatomic) NSString *static_maps_provider;
@property (assign, nonatomic) int32_t caption_length_max;
@property (assign, nonatomic) int32_t message_length_max;
@property (assign, nonatomic) int32_t webfile_dc_id;
@property (retain, nonatomic) NSString *suggested_lang_code;
@property (assign, nonatomic) int32_t lang_pack_version;
@property (retain, nonatomic) NSString *reactions_default;

@end

@interface TLConfig$configMeta : TLConfig


@end

#endif
