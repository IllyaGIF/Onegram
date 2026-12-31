#import "TLUserFull.h"

@class TLUser;
@class TLcontacts_Link;
@class TLPhoto;
@class TLPeerNotifySettings;
@class TLBotInfo;
@class TLDocument;
@class TGCachedUserData;

@interface TLUserFull$userFull : TLUserFull

@property (nonatomic) int32_t flags;
@property (nonatomic, readonly) bool blocked;
@property (nonatomic, strong) TLUser *user;
@property (nonatomic, strong) NSString *about;
@property (nonatomic, strong) TLcontacts_Link *link;
@property (nonatomic, strong) TLPhoto *profile_photo;
@property (nonatomic, strong) TLPeerNotifySettings *notify_settings;
@property (nonatomic, strong) TLBotInfo *bot_info;
@property (nonatomic) int32_t pinned_msg_id;
@property (nonatomic) int32_t common_chats_count;
@property (nonatomic, strong) TLDocument *saved_music;
@property (nonatomic) int64_t send_paid_messages_stars;
@property (nonatomic, strong) id wallet_card;
@property (nonatomic, strong) id business_work_hours;
@property (nonatomic, strong) id business_location;
@property (nonatomic, strong) id business_intro;
@property (nonatomic, strong) id bot_verification;
@property (nonatomic) int32_t flags2;
@property (nonatomic, strong) TLPhoto *personal_photo;
@property (nonatomic, strong) id note;

- (TGCachedUserData *)updateContactFieldsInCachedData:(TGCachedUserData *)data;

@end
